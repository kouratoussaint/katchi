package com.fasosoft.katchi

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle

/**
 * Entrée de KATCHI dans le menu « Partager » des autres applications. Sans
 * écran : elle passe les fichiers à la fenêtre déjà ouverte, ou l'ouvre.
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val files = files(intent)
        val open = Intent(this, MainActivity::class.java)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
        if (files.isNotEmpty()) {
            open.action = ACTION
            // L'autorisation de lire suit les fichiers jusqu'à la fenêtre.
            open.clipData = ClipData.newRawUri(null, files.first()).apply {
                for (file in files.drop(1)) addItem(ClipData.Item(file))
            }
            open.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            startActivity(open)
        } catch (_: SecurityException) {
            // L'application n'a pas donné le droit de lire : KATCHI le dira.
            open.flags = open.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION.inv()
            startActivity(open)
        }
        finish()
    }

    @Suppress("DEPRECATION")
    private fun files(intent: Intent): List<Uri> {
        val recent = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        val found = when (intent.action) {
            Intent.ACTION_SEND -> listOf(
                if (recent) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                },
            )
            Intent.ACTION_SEND_MULTIPLE ->
                (
                    if (recent) {
                        intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                    } else {
                        intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                    }
                    ).orEmpty()
            else -> emptyList()
        }
        return found.filterNotNull().distinct()
    }

    companion object {
        const val ACTION = "com.fasosoft.katchi.PARTAGE"
    }
}
