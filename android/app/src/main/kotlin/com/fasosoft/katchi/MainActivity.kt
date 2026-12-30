package com.fasosoft.katchi

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var wifi: WifiChannel? = null
    private var media: MediaChannel? = null
    private var previews: PreviewChannel? = null
    private var apps: AppsChannel? = null
    private var share: ShareChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        FilesChannel(applicationContext).register(messenger)
        wifi = WifiChannel(this).also { it.register(messenger) }
        media = MediaChannel(this).also { it.register(messenger) }
        HashChannel().register(messenger)
        previews = PreviewChannel(applicationContext).also { it.register(messenger) }
        apps = AppsChannel(this).also { it.register(messenger) }
        share = ShareChannel(this).also {
            it.register(messenger)
            it.read(intent)
        }
        val standBy = MethodChannel(messenger, "katchi/standby")
        StandByService.onStopped = { standBy.invokeMethod("stopped", null) }
        standBy.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "begin" -> StandByService.begin(
                        applicationContext,
                        call.argument("title")!!,
                        call.argument("text")!!,
                    )
                    "end" -> StandByService.end()
                    "leave" -> moveTaskToBack(true)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (error: RuntimeException) {
                result.error("unavailable", error.message, null)
            }
        }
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
        previews?.close()
        previews = null
        apps?.close()
        apps = null
        share?.close()
        share = null
        TransferService.end()
        StandByService.onStopped = null
        StandByService.end()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        share?.read(intent)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        apps?.onActivityResult(requestCode)
        wifi?.onActivityResult(requestCode)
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
