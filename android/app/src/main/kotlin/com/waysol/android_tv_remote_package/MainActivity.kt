package com.waysol.android_tv_remote_package

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var plugin: AndroidTVRemotePlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // ✅ THIS LINE WAS MISSING - Initialize plugin!
        plugin = AndroidTVRemotePlugin(this)
        plugin?.setupChannel(flutterEngine)  // ← Registers MethodChannel
    }

    override fun onDestroy() {
        plugin?.destroy()
        super.onDestroy()
    }
}
