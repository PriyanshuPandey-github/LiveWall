package com.livewall.studio

import android.service.wallpaper.WallpaperService
import android.view.MotionEvent
import android.view.SurfaceHolder
import android.content.Context
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.embedding.engine.renderer.FlutterRenderer

class StudioWallpaperService : WallpaperService() {
    override fun onCreateEngine(): Engine = SceneEngine()
    inner class SceneEngine : Engine() {
        private var flutter: FlutterEngine? = null
        private var host: PlatformHost? = null
        private var width = 1
        private var height = 1
        override fun onCreate(holder: SurfaceHolder) {
            super.onCreate(holder)
            setTouchEventsEnabled(true); setOffsetNotificationsEnabled(true)
            // Direct SurfaceHolder rendering uses Skia; Impeller requires a
            // different render-target lifecycle. It is disabled in the manifest.
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, arrayOf("--enable-impeller=false"))
            val engine = FlutterEngine(applicationContext)
            flutter=engine; host=PlatformHost(applicationContext,engine,preview=isPreview)
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(),"wallpaperMain"))
        }
        override fun onSurfaceCreated(holder: SurfaceHolder) {
            super.onSurfaceCreated(holder)
            flutter?.renderer?.startRenderingToSurface(holder.surface,false)
        }
        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            super.onSurfaceChanged(holder,format,width,height)
            this.width=width; this.height=height
            val quality = getSharedPreferences("livewall",Context.MODE_PRIVATE).getString("quality","High")
            val factor = when(quality) { "Low" -> .5; "Medium" -> .65; "Ultra" -> 1.0; else -> .85 }
            val targetW = (resources.displayMetrics.widthPixels * factor).toInt().coerceAtLeast(1)
            val targetH = (resources.displayMetrics.heightPixels * factor).toInt().coerceAtLeast(1)
            if(width != targetW || height != targetH) { holder.setFixedSize(targetW,targetH); return }
            flutter?.renderer?.surfaceChanged(width,height)
            val metrics = FlutterRenderer.ViewportMetrics().apply {
                this.width=width; this.height=height
                devicePixelRatio=resources.displayMetrics.density * factor.toFloat()
            }
            flutter?.renderer?.setViewportMetrics(metrics)
        }
        override fun onVisibilityChanged(visible: Boolean) {
            super.onVisibilityChanged(visible)
            host?.visibility(visible)
            if(visible) flutter?.lifecycleChannel?.appIsResumed() else flutter?.lifecycleChannel?.appIsPaused()
        }
        override fun onTouchEvent(event: MotionEvent) {
            val phase = when(event.actionMasked) {MotionEvent.ACTION_DOWN->"down"; MotionEvent.ACTION_MOVE->"move"; MotionEvent.ACTION_UP->"up"; else->"cancel"}
            // Touch coordinates are display pixels even with reduced surface size.
            val display = resources.displayMetrics
            host?.emit(mapOf("type" to "touch","phase" to phase,"x" to event.x/display.widthPixels,"y" to event.y/display.heightPixels))
        }
        override fun onOffsetsChanged(xOffset: Float,yOffset: Float,xOffsetStep: Float,yOffsetStep: Float,xPixelOffset: Int,yPixelOffset: Int) {
            host?.emit(mapOf("type" to "offset","x" to xOffset))
        }
        override fun onSurfaceDestroyed(holder: SurfaceHolder) { host?.visibility(false); flutter?.renderer?.stopRenderingToSurface(); super.onSurfaceDestroyed(holder) }
        override fun onDestroy() { host?.dispose(); host=null; flutter?.destroy(); flutter=null; super.onDestroy() }
    }
}
