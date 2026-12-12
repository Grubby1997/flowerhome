package com.chengbiao.flowerhome

import android.media.MediaScannerConnection
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.chengbiao.flowerhome/media"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 让系统相册立刻看到新写入的文件
                    "scan" -> {
                        val paths = call.argument<List<String>>("paths") ?: emptyList()
                        if (paths.isEmpty()) {
                            result.success(0)
                            return@setMethodCallHandler
                        }
                        var remaining = paths.size
                        val handler = Handler(Looper.getMainLooper())
                        MediaScannerConnection.scanFile(
                            applicationContext,
                            paths.toTypedArray(),
                            null
                        ) { _, _ ->
                            remaining -= 1
                            if (remaining == 0) {
                                handler.post { result.success(paths.size) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
