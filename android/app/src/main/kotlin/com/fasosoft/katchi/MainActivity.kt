package com.fasosoft.katchi

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var wifi: WifiChannel? = null
    private var media: MediaChannel? = null
    private var apps: AppsChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        FilesChannel(applicationContext).register(messenger)
        wifi = WifiChannel(this).also { it.register(messenger) }
        media = MediaChannel(this).also { it.register(messenger) }
        apps = AppsChannel(this).also { it.register(messenger) }
        MethodChannel(messenger, "katchi/background").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "begin" -> TransferService.begin(applicationContext, call.argument("title")!!)
                    "progress" -> TransferService.update(
                        applicationContext,
                        call.argument("text")!!,
                        call.argument("percent")!!,
                    )
                    "end" -> TransferService.end()
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (error: RuntimeException) {
                // Par exemple un démarrage refusé en arrière-plan.
                result.error("unavailable", error.message, null)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        wifi?.close()
        wifi = null
        media?.close()
        media = null
        apps?.close()
        apps = null
        TransferService.end()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        apps?.onActivityResult(requestCode)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        wifi?.onPermissionResult(requestCode, grantResults)
        media?.onPermissionResult(requestCode)
    }
}
