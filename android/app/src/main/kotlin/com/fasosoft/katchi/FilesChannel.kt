package com.fasosoft.katchi

import android.content.ActivityNotFoundException
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.system.ErrnoException
import android.system.OsConstants
import android.webkit.MimeTypeMap
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * Lecture des fichiers choisis, et écriture dans Téléchargements/KATCHI par
 * MediaStore. Tout passe bloc par bloc : aucun fichier n'est chargé en entier.
 * Les appels arrivent un par un, hors du fil d'affichage.
 */
class FilesChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    private val resolver = context.contentResolver
    private val inputs = HashMap<Int, InputStream>()
    private var nextInput = 0

    private val batch = ArrayList<Uri>()
    private val roots = HashMap<String, String>()
    private var output: OutputStream? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(
            messenger,
            "katchi/files",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "sdk" -> result.success(Build.VERSION.SDK_INT)
                "openInput" -> result.success(
                    openInput(
                        Uri.parse(call.argument("uri")!!),
                        call.argument<Number>("start")!!.toLong(),
                    ),
                )
                "read" -> result.success(read(call.argument("id")!!, call.argument("count")!!))
                "closeInput" -> {
                    inputs.remove(call.arguments<Int>()!!)?.close()
                    result.success(null)
                }
                else ->
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        receive(call, result)
                    } else {
                        result.notImplemented()
                    }
            }
        } catch (error: Exception) {
            result.error(if (isDiskFull(error)) "full" else "denied", error.message, null)
        }
    }

    private fun openInput(uri: Uri, start: Long): Int {
        val input = resolver.openInputStream(uri) ?: throw IOException("illisible")
        // « skip » peut avancer moins que demandé.
        var left = start
        while (left > 0) {
            val skipped = input.skip(left)
            if (skipped > 0) {
                left -= skipped
            } else {
                if (input.read() < 0) break
                left--
            }
        }
        inputs[++nextInput] = input
        return nextInput
    }

    /** Un bloc complet, plus court seulement à la fin du fichier. */
    private fun read(id: Int, count: Int): ByteArray {
        val input = inputs[id] ?: throw IOException("fermé")
        val buffer = ByteArray(count)
        var length = 0
        while (length < count) {
            val n = input.read(buffer, length, count - length)
            if (n < 0) break
            length += n
        }
        return if (length == count) buffer else buffer.copyOf(length)
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun receive(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "begin" -> {
                discard()
                deleteLeftovers()
                result.success(null)
            }
            "create" -> {
                create(call.arguments()!!)
                result.success(null)
            }
            "write" -> {
                (output ?: throw IOException("fermé")).write(call.arguments<ByteArray>()!!)
                result.success(null)
            }
            "close" -> {
                closeOutput()
                result.success(null)
            }
            "createFolder" -> {
                val path = place(call.arguments()!!)
                val folder = File(Environment.getExternalStorageDirectory(), path)
                if (!folder.isDirectory && !folder.mkdirs()) throw IOException("dossier")
                result.success(null)
            }
            "commit" -> {
                val visible = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                for (uri in batch) resolver.update(uri, visible, null, null)
                batch.clear()
                roots.clear()
                result.success(null)
            }
            "discard" -> {
                discard()
                result.success(null)
            }
            "reveal" -> {
                reveal()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun create(path: String) {
        closeOutput()
        val name = path.substringAfterLast('/')
        val folder = path.substringBeforeLast('/', "")
        val extension = name.substringAfterLast('.', "").lowercase()
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(
                MediaStore.MediaColumns.MIME_TYPE,
                MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
                    ?: "application/octet-stream",
            )
            put(
                MediaStore.MediaColumns.RELATIVE_PATH,
                if (folder.isEmpty()) ROOT else place(folder),
            )
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("création")
        batch.add(uri)
        output = resolver.openOutputStream(uri, "w") ?: throw IOException("écriture")
    }

    /** Un dossier déjà présent n'est jamais complété : « nom (2) » est créé. */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun place(folder: String): String {
        val root = folder.substringBefore('/')
        val free = roots.getOrPut(root) {
            generateSequence(1) { it + 1 }
                .map { if (it == 1) root else "$root ($it)" }
                .first { !exists(it) }
        }
        return "$ROOT/$free${folder.removePrefix(root)}"
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun exists(folder: String): Boolean {
        val path = "$ROOT/$folder"
        if (File(Environment.getExternalStorageDirectory(), path).exists()) return true
        val escaped = path.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        return resolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.MediaColumns._ID),
            "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ? ESCAPE '\\'",
            arrayOf("$escaped/%"),
            null,
        )?.use { it.count > 0 } ?: false
    }

    private fun closeOutput() {
        val current = output
        output = null
        current?.close()
    }

    private fun discard() {
        try {
            closeOutput()
        } catch (_: IOException) {
            // Le fichier est effacé juste après.
        }
        for (uri in batch) resolver.delete(uri, null, null)
        batch.clear()
        roots.clear()
    }

    /** Fichiers provisoires d'une réception interrompue par un arrêt brutal. */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun deleteLeftovers() {
        val downloads = MediaStore.Downloads.EXTERNAL_CONTENT_URI
        val id = arrayOf(MediaStore.MediaColumns._ID)
        val where = "${MediaStore.MediaColumns.IS_PENDING} = 1 AND " +
            "${MediaStore.MediaColumns.OWNER_PACKAGE_NAME} = ?"
        val owner = arrayOf(context.packageName)
        val cursor = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val query = Bundle().apply {
                putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE)
                putString(android.content.ContentResolver.QUERY_ARG_SQL_SELECTION, where)
                putStringArray(
                    android.content.ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                    owner,
                )
            }
            resolver.query(downloads, id, query, null)
        } else {
            @Suppress("DEPRECATION")
            resolver.query(MediaStore.setIncludePending(downloads), id, where, owner, null)
        }
        val found = ArrayList<Uri>()
        cursor?.use {
            while (it.moveToNext()) found.add(ContentUris.withAppendedId(downloads, it.getLong(0)))
        }
        for (uri in found) resolver.delete(uri, null, null)
    }

    private fun reveal() {
        val folder = Uri.parse(
            "content://com.android.externalstorage.documents/document/primary%3ADownload%2FKATCHI",
        )
        val precise = Intent(Intent.ACTION_VIEW)
            .setDataAndType(folder, "vnd.android.document/directory")
        val general = Intent(android.app.DownloadManager.ACTION_VIEW_DOWNLOADS)
        try {
            context.startActivity(precise.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: ActivityNotFoundException) {
            context.startActivity(general.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    private fun isDiskFull(error: Throwable): Boolean =
        generateSequence(error) { it.cause }
            .any { it is ErrnoException && it.errno == OsConstants.ENOSPC }

    private companion object {
        val ROOT = "${Environment.DIRECTORY_DOWNLOADS}/KATCHI"
    }
}
