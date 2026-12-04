package com.livewall.studio

import android.app.Activity
import android.app.WallpaperManager
import android.content.*
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import android.os.Handler
import android.os.Looper

class PlatformHost(private val context: Context, engine: FlutterEngine, private val activity: Activity? = null, private val preview: Boolean = false) {
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var recorder: Mp4Recorder? = null
    private var charging = false
    private var low = false
    var visible = true
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "livewall/platform")
    private val eventChannel = EventChannel(engine.dartExecutor.binaryMessenger, "livewall/events")
    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context?, intent: Intent?) {
            when (intent?.action) {
                "com.livewall.studio.PROJECT_UPDATED" -> {
                    if (!preview) context.getSharedPreferences("livewall",Context.MODE_PRIVATE).getString("project",null)?.let { emit(mapOf("type" to "project", "project" to it)) }
                }
                Intent.ACTION_USER_PRESENT -> emit(mapOf("type" to "unlock"))
                Intent.ACTION_BATTERY_CHANGED -> {
                    val plug = intent.getIntExtra("plugged", 0) != 0
                    val scale = intent.getIntExtra("scale", 100).coerceAtLeast(1)
                    val isLow = intent.getIntExtra("level", 100) * 100 / scale <= 20
                    if (plug && !charging) emit(mapOf("type" to "charging"))
                    if (isLow && !low) emit(mapOf("type" to "lowBattery"))
                    charging = plug; low = isLow
                }
            }
        }
    }
    init {
        val filter = IntentFilter().apply { addAction(Intent.ACTION_USER_PRESENT); addAction(Intent.ACTION_BATTERY_CHANGED); addAction("com.livewall.studio.PROJECT_UPDATED") }
        if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        else @Suppress("DEPRECATION") context.registerReceiver(receiver, filter)
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
                emit(mapOf("type" to "visibility", "visible" to visible))
                val prefs = context.getSharedPreferences("livewall", Context.MODE_PRIVATE)
                val quality = prefs.getString("quality", "High")
                val fps = when(quality) {"Low" -> 20; "Medium" -> 30; "Ultra" -> 60; else -> 45}.let { if (prefs.getBoolean("saver",false)) minOf(30,it) else it }
                emit(mapOf("type" to "config", "fps" to fps))
                if (charging) emit(mapOf("type" to "charging"))
                if (low) emit(mapOf("type" to "lowBattery"))
            }
            override fun onCancel(arguments: Any?) { sink = null }
        })
        channel.setMethodCallHandler { call, result ->
            try {
                when(call.method) {
                    "loadActive" -> result.success(context.getSharedPreferences("livewall", Context.MODE_PRIVATE).getString(if(preview) "pending" else "project", null) ?: context.getSharedPreferences("livewall", Context.MODE_PRIVATE).getString("project",null))
                    "apply" -> {
                        val a = activity ?: error("Open the Studio app to apply a wallpaper")
                        val project = requireNotNull(call.argument<String>("project"))
                        val prefs = context.getSharedPreferences("livewall", Context.MODE_PRIVATE)
                        prefs.edit().putString("pending", project).putString("quality",call.argument<String>("quality"))
                            .putBoolean("saver",call.argument<Boolean>("saver") ?: false).apply()
                        // Android's system picker, not apps, controls Home/Lock/Both.
                        // The requested target remains visible in the Flutter explanation.
                        val intent = Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER).putExtra(
                            WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT, ComponentName(context, StudioWallpaperService::class.java))
                        a.startActivityForResult(intent,4102); result.success(null)
                    }
                    "vibrate" -> {
                        @Suppress("DEPRECATION")
                        val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as android.os.Vibrator
                        if (Build.VERSION.SDK_INT >= 26) vibrator.vibrate(android.os.VibrationEffect.createOneShot(35,android.os.VibrationEffect.DEFAULT_AMPLITUDE))
                        else @Suppress("DEPRECATION") vibrator.vibrate(35)
                        result.success(null)
                    }
                    "share" -> {
                        val a = activity ?: error("Sharing requires the Studio activity")
                        val file = File(requireNotNull(call.argument<String>("path")))
                        require(file.canonicalPath.startsWith(context.cacheDir.canonicalPath + File.separator)) { "Only exported files may be shared" }
                        val uri = FileProvider.getUriForFile(context,"${context.packageName}.exports",file)
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = call.argument<String>("mime") ?: "application/octet-stream"
                            putExtra(Intent.EXTRA_STREAM,uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            clipData = ClipData.newRawUri("LIVEWALL export", uri)
                        }
                        a.startActivity(Intent.createChooser(intent,"Share LIVEWALL export")); result.success(null)
                    }
                    "startVideo", "videoFrame", "finishVideo", "cancelVideo" -> worker.execute {
                        try {
                            val response: Any? = when(call.method) {
                                "startVideo" -> {
                                    recorder?.cancel()
                                    val file = File(context.cacheDir, "livewall-${System.currentTimeMillis()}.mp4")
                                    recorder = Mp4Recorder(file,call.argument<Int>("width") ?: 360,call.argument<Int>("height") ?: 780,call.argument<Int>("fps") ?: 30)
                                    file.path
                                }
                                "videoFrame" -> { requireNotNull(recorder).frame(requireNotNull(call.argument<ByteArray>("png")),call.argument<Int>("index") ?: 0); null }
                                "finishVideo" -> { requireNotNull(recorder).finish(); recorder = null; null }
                                else -> { recorder?.cancel(); recorder = null; null }
                            }
                            main.post { result.success(response) }
                        } catch(e: Exception) { recorder?.cancel(); recorder=null; main.post { result.error("export",e.message,null) } }
                    }
                    else -> result.notImplemented()
                }
            } catch(e: Exception) { result.error("platform",e.message,null) }
        }
    }
    fun wallpaperResult(success: Boolean) {
        val prefs = context.getSharedPreferences("livewall",Context.MODE_PRIVATE)
        if (success) prefs.getString("pending",null)?.let { prefs.edit().putString("project",it).apply() }
        prefs.edit().remove("pending").apply()
        if (success) context.sendBroadcast(Intent("com.livewall.studio.PROJECT_UPDATED").setPackage(context.packageName))
    }
    fun emit(event: Map<String, Any>) { sink?.success(event) }
    fun visibility(value: Boolean) { visible=value; emit(mapOf("type" to "visibility", "visible" to value)) }
    fun dispose() {
        channel.setMethodCallHandler(null); eventChannel.setStreamHandler(null); sink=null
        context.unregisterReceiver(receiver)
        worker.execute { recorder?.cancel(); recorder = null }; worker.shutdown()
    }
}
