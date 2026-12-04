package com.livewall.studio
import android.content.Intent
import android.app.Activity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
class MainActivity : FlutterActivity() {
    private var host: PlatformHost? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) { super.configureFlutterEngine(flutterEngine); host=PlatformHost(this,flutterEngine,this) }
    @Deprecated("Android wallpaper picker uses the activity result contract")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if(requestCode==4102) host?.wallpaperResult(resultCode==Activity.RESULT_OK)
    }
    override fun onResume() { super.onResume(); host?.visibility(true) }
    override fun onPause() { host?.visibility(false); super.onPause() }
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) { host?.dispose(); host=null; super.cleanUpFlutterEngine(flutterEngine) }
}
