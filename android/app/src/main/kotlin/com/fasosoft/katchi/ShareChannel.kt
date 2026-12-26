package com.fasosoft.katchi

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Fichiers venus du menu « Partager », gardés jusqu'à ce que KATCHI les lise. */
class ShareChannel(private val activity: Activity) {
    private val waiting = ArrayList<String>()
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "katchi/partage").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(ArrayList(waiting))
                    waiting.clear()
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    fun read(intent: Intent) {
        if (intent.action != ShareActivity.ACTION) return
        // Rouverte depuis les applications récentes : déjà traité.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val clip = intent.clipData ?: return
        for (i in 0 until clip.itemCount) {
            val uri = clip.getItemAt(i).uri ?: continue
            // Une autre application ne doit pas pouvoir faire envoyer les
            // fichiers privés de KATCHI.
            val foreign = uri.scheme == ContentResolver.SCHEME_CONTENT &&
                uri.authority?.contains(activity.packageName) == false
            if (foreign) waiting.add(uri.toString())
        }
        activity.intent = Intent(activity, activity.javaClass)
        channel?.invokeMethod("arrived", null)
    }

    fun close() {
        channel?.setMethodCallHandler(null)
        channel = null
    }
}
