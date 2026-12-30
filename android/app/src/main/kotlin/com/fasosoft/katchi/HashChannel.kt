package com.fasosoft.katchi

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.security.MessageDigest

/** Empreintes SHA-256 des transferts, par le composant rapide d'Android. */
class HashChannel {
    /** Les appels arrivent un par un, hors du fil d'affichage. */
    private val running = HashMap<Int, MessageDigest>()
    private var next = 0

    fun register(messenger: BinaryMessenger) {
        MethodChannel(
            messenger,
            "katchi/hash",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    running[++next] = MessageDigest.getInstance("SHA-256")
                    result.success(next)
                }
                "add" -> {
                    val (id, bytes) = call.arguments<List<Any>>()!!
                    val digest = running[id as Int]
                        ?: return@setMethodCallHandler result.error("closed", null, null)
                    digest.update(bytes as ByteArray)
                    result.success(null)
                }
                // Rend l'empreinte, et repart de zéro pour le fichier suivant.
                "finish" -> {
                    val digest = running[call.arguments<Int>()!!]
                        ?: return@setMethodCallHandler result.error("closed", null, null)
                    result.success(digest.digest())
                }
                "stop" -> {
                    running.remove(call.arguments<Int>()!!)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
