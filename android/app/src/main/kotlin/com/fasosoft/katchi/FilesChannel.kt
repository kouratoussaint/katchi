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
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.OsConstants
import android.webkit.MimeTypeMap
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.FileNotFoundException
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

    /** Fichiers encore invisibles, chacun avec son élément principal. */
    private val pending = LinkedHashMap<Uri, String>()
    private val roots = HashMap<String, String>()
    private var current: Pair<Uri, String>? = null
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
                "describe" -> result.success(describe(Uri.parse(call.arguments()!!)))
                "exists" -> result.success(exists(call.arguments()!!))
                "open" -> {
                    open(call.arguments()!!)
                    result.success(null)
                }
                "openPath" -> {
                    val file = File(call.arguments<String>()!!)
                    view(FileProvider.getUriForFile(context, "${context.packageName}.recus", file))
                    result.success(null)
                }
                else ->
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        receive(call, result)
                    } else {
                        result.notImplemented()
                    }
            }
        } catch (_: FileNotFoundException) {
            result.error("missing", null, null)
        } catch (_: ActivityNotFoundException) {
            result.error("viewer", null, null)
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
                roots.putAll(call.arguments<Map<String, String>>()!!)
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
                val wanted = call.arguments<String>()!!
                val path = place(wanted)
                val folder = File(Environment.getExternalStorageDirectory(), path)
                if (!folder.isDirectory && !folder.mkdirs()) throw IOException("dossier")
                result.success(placeOf(wanted))
            }
            "keep" -> {
                val (uri, path) = current ?: throw IOException("fermé")
                closeOutput()
                show(uri)
                current = null
                result.success(if ('/' in path) placeOf(path) else uri.toString())
            }
            "keepGroup" -> {
                val root = call.arguments<String>()!!
                for (uri in pending.filterValues { it == root }.keys.toList()) show(uri)
                result.success(placeOf(root))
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
        pending[uri] = path.substringBefore('/')
        current = uri to path
        output = resolver.openOutputStream(uri, "w") ?: throw IOException("écriture")
    }

    /** Rend un fichier visible aux autres applications. */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun show(uri: Uri) {
        val visible = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
        if (resolver.update(uri, visible, null, null) == 0) throw IOException("effacé")
        pending.remove(uri)
    }

    /** Un dossier est désigné par son nom, un fichier par son adresse. */
    private fun placeOf(path: String) =
        FOLDER + (roots[path.substringBefore('/')] ?: path.substringBefore('/'))

    /**
     * Un dossier déjà présent n'est jamais complété, sauf s'il vient du même
     * envoi : « nom (2) » est créé.
     */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun place(folder: String): String {
        val root = folder.substringBefore('/')
        val free = roots.getOrPut(root) {
            generateSequence(1) { it + 1 }
                .map { if (it == 1) root else "$root ($it)" }
                .first { !isTaken(it) }
        }
        return "$ROOT/$free${folder.removePrefix(root)}"
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun isTaken(folder: String): Boolean {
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
        for (uri in pending.keys) resolver.delete(uri, null, null)
        pending.clear()
        current = null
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

    /** Nom et taille d'un document donné par une autre application. */
    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var bytes = -1L
        val columns = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        resolver.query(uri, columns, null, null, null)?.use {
            if (it.moveToFirst()) {
                val nameAt = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeAt = it.getColumnIndex(OpenableColumns.SIZE)
                if (nameAt >= 0) name = it.getString(nameAt)
                if (sizeAt >= 0 && !it.isNull(sizeAt)) bytes = it.getLong(sizeAt)
            }
        }
        // La taille réelle passe avant celle qu'annonce l'application.
        val real = try {
            resolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: -1L
        } catch (_: FileNotFoundException) {
            -1L
        }
        if (real >= 0) bytes = real
        if (bytes < 0) bytes = measure(uri)
        return mapOf("name" to complete(name ?: uri.lastPathSegment ?: "Fichier", uri), "bytes" to bytes)
    }

    /** Certaines applications donnent un nom sans extension. */
    private fun complete(name: String, uri: Uri): String {
        if (name.substringAfterLast('.', "").length in 1..5) return name
        val type = resolver.getType(uri) ?: return name
        val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(type) ?: return name
        return "$name.$extension"
    }

    private fun measure(uri: Uri): Long {
        val input = resolver.openInputStream(uri) ?: throw FileNotFoundException()
        return input.use {
            val buffer = ByteArray(64 * 1024)
            var total = 0L
            while (true) {
                val n = it.read(buffer)
                if (n < 0) break
                total += n
            }
            total
        }
    }

    private fun exists(place: String): Boolean {
        if (place.startsWith(FOLDER)) return folderOf(place).isDirectory
        return try {
            resolver.query(
                Uri.parse(place),
                arrayOf(MediaStore.MediaColumns._ID),
                null,
                null,
                null,
            )?.use { it.count > 0 } ?: false
        } catch (_: RuntimeException) {
            false
        }
    }

    private fun folderOf(place: String) = File(
        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
        "KATCHI/${place.removePrefix(FOLDER)}",
    )

    private fun open(place: String) {
        if (!exists(place)) throw FileNotFoundException()
        if (place.startsWith(FOLDER)) {
            reveal("/${place.removePrefix(FOLDER)}")
        } else {
            view(Uri.parse(place))
        }
    }

    private fun view(uri: Uri) = context.startActivity(
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, resolver.getType(uri) ?: "*/*")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION),
    )

    private fun reveal(inside: String = "") {
        val folder = DocumentsContract.buildDocumentUri(
            "com.android.externalstorage.documents",
            "primary:Download/KATCHI$inside",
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
        const val FOLDER = "dossier:"
    }
}
