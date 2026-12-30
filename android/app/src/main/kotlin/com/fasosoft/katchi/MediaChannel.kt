package com.fasosoft.katchi

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Photos, vidéos et musiques du téléphone, pour les choisir dans KATCHI.
 * L'accès n'est demandé qu'à l'ouverture de la catégorie concernée.
 */
class MediaChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val resolver = activity.applicationContext.contentResolver
    private val thumbnails = Executors.newFixedThreadPool(3)
    private var asking: MethodChannel.Result? = null
    private var askedKind = ""

    fun register(messenger: BinaryMessenger) {
        // L'autorisation passe par l'activité, donc par le fil d'affichage.
        MethodChannel(messenger, "katchi/media_access").setMethodCallHandler { call, result ->
            when (call.method) {
                "access" -> result.success(access(call.arguments()!!))
                "request" -> request(call.arguments()!!, result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            messenger,
            "katchi/media",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler(this)
    }

    fun close() {
        asking = null
        thumbnails.shutdownNow()
    }

    private fun permissions(kind: String): Array<String> = when {
        Build.VERSION.SDK_INT < 33 -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        kind == "all" ->
            listOf("image", "video", "audio").flatMap { permissions(it).toList() }
                .distinct()
                .toTypedArray()
        kind == "audio" -> arrayOf(Manifest.permission.READ_MEDIA_AUDIO)
        else -> buildList {
            add(
                if (kind == "video") {
                    Manifest.permission.READ_MEDIA_VIDEO
                } else {
                    Manifest.permission.READ_MEDIA_IMAGES
                },
            )
            if (Build.VERSION.SDK_INT >= 34) {
                add(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
            }
        }.toTypedArray()
    }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** « all », « some » si la personne n'a donné que certaines photos, ou « none ». */
    private fun access(kind: String): String {
        val wanted = permissions(kind)
        if (kind == "all") {
            val whole = listOf("image", "video", "audio").count { access(it) == "all" }
            return when {
                whole == 3 -> "all"
                wanted.any(::granted) -> "some"
                else -> "none"
            }
        }
        return when {
            granted(wanted[0]) -> "all"
            wanted.size > 1 && granted(wanted[1]) -> "some"
            else -> "none"
        }
    }

    private fun request(kind: String, result: MethodChannel.Result) {
        if (asking != null) return result.success(access(kind))
        asking = result
        askedKind = kind
        activity.requestPermissions(permissions(kind), REQUEST)
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != REQUEST) return
        val waiting = asking
        asking = null
        waiting?.success(access(askedKind))
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "list" -> try {
                result.success(
                    list(
                        call.argument("kind")!!,
                        call.argument("offset")!!,
                        call.argument("limit")!!,
                        call.argument("search") ?: "",
                    ),
                )
            } catch (error: Exception) {
                result.error("denied", error.message, null)
            }
            "thumbnail" -> {
                val uri = Uri.parse(call.argument("uri")!!)
                val size: Int = call.argument("size")!!
                thumbnails.execute {
                    // Une vignette impossible laisse simplement l'icône.
                    val bytes = try {
                        thumbnail(uri, size)
                    } catch (_: Exception) {
                        null
                    }
                    result.success(bytes)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun list(
        kind: String,
        offset: Int,
        limit: Int,
        search: String,
    ): List<Map<String, Any?>> {
        val source = when (kind) {
            "image" -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            "video" -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            "all" -> MediaStore.Files.getContentUri("external")
            else -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }
        val timed = kind != "image"
        val columns = buildList {
            add(MediaStore.MediaColumns._ID)
            add(MediaStore.MediaColumns.DISPLAY_NAME)
            add(MediaStore.MediaColumns.SIZE)
            if (timed) add("duration")
            if (kind == "all") add(MediaStore.Files.FileColumns.MEDIA_TYPE)
        }.toTypedArray()
        // Les sonneries et alertes du système ne sont pas de la musique.
        val where = "${MediaStore.MediaColumns.SIZE} > 0" +
            when (kind) {
                "audio" -> " AND ${MediaStore.Audio.Media.IS_MUSIC} != 0"
                "all" -> " AND ${MediaStore.Files.FileColumns.MEDIA_TYPE} IN ($IMAGE, $AUDIO, $VIDEO)"
                else -> ""
            } + if (search.isEmpty()) {
                ""
            } else {
                " AND ${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ? ESCAPE '\\'"
            }
        // Le texte tapé reste une valeur : il ne change jamais la requête.
        val values = if (search.isEmpty()) {
            null
        } else {
            arrayOf("%${search.replace(Regex("[\\\\%_]")) { "\\" + it.value }}%")
        }
        val order = "${MediaStore.MediaColumns.DATE_ADDED} DESC, ${MediaStore.MediaColumns._ID} DESC"
        val cursor = if (Build.VERSION.SDK_INT >= 26) {
            val query = Bundle().apply {
                putString(android.content.ContentResolver.QUERY_ARG_SQL_SELECTION, where)
                putStringArray(
                    android.content.ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS,
                    values,
                )
                putString(android.content.ContentResolver.QUERY_ARG_SQL_SORT_ORDER, order)
                putInt(android.content.ContentResolver.QUERY_ARG_LIMIT, limit)
                putInt(android.content.ContentResolver.QUERY_ARG_OFFSET, offset)
            }
            resolver.query(source, columns, query, null)
        } else {
            resolver.query(source, columns, where, values, "$order LIMIT $limit OFFSET $offset")
        }
        val found = ArrayList<Map<String, Any?>>()
        cursor?.use {
            // Avant Android 11, « limite » et « début » peuvent être ignorés.
            val honored = it.count <= limit &&
                (Build.VERSION.SDK_INT >= 30 || Build.VERSION.SDK_INT < 26)
            if (!honored) it.moveToPosition(offset - 1)
            while (found.size < limit && it.moveToNext()) {
                val collection = if (kind != "all") {
                    source
                } else {
                    when (it.getInt(4)) {
                        IMAGE -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                        VIDEO -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                        else -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                    }
                }
                val uri = ContentUris.withAppendedId(collection, it.getLong(0)).toString()
                found.add(
                    mapOf(
                        "uri" to uri,
                        "name" to (it.getString(1) ?: uri.substringAfterLast('/')),
                        "bytes" to it.getLong(2),
                        "duration" to if (timed) it.getLong(3) else null,
                    ),
                )
            }
        }
        return found
    }

    @Suppress("DEPRECATION")
    private fun thumbnail(uri: Uri, size: Int): ByteArray? {
        val image: Bitmap = if (Build.VERSION.SDK_INT >= 29) {
            resolver.loadThumbnail(uri, Size(size, size), null)
        } else {
            val id = ContentUris.parseId(uri)
            if (uri.toString().contains("/video/")) {
                MediaStore.Video.Thumbnails.getThumbnail(
                    resolver,
                    id,
                    MediaStore.Video.Thumbnails.MINI_KIND,
                    null,
                )
            } else {
                MediaStore.Images.Thumbnails.getThumbnail(
                    resolver,
                    id,
                    MediaStore.Images.Thumbnails.MINI_KIND,
                    null,
                )
            } ?: return null
        }
        return ByteArrayOutputStream().use {
            image.compress(Bitmap.CompressFormat.JPEG, 82, it)
            image.recycle()
            it.toByteArray()
        }
    }

    private companion object {
        const val REQUEST = 4107
        const val IMAGE = MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE
        const val AUDIO = MediaStore.Files.FileColumns.MEDIA_TYPE_AUDIO
        const val VIDEO = MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO
    }
}
