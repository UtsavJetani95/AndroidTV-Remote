package com.androidsmart.remote

import com.waysol.android_tv_remote_package.AndroidTVRemotePlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var remotePlugin: AndroidTVRemotePlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        remotePlugin = AndroidTVRemotePlugin(this).also { it.setupChannel(flutterEngine) }
    }

    override fun onDestroy() {
        remotePlugin?.destroy()
        remotePlugin = null
        super.onDestroy()
    }
}
