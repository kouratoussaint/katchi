package com.fasosoft.katchi

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Première page d'un PDF, image d'une vidéo, pochette d'une musique. */
class PreviewChannel(private val context: Context) {
    private val workers = Executors.newFixedThreadPool(2)

    fun register(messenger: BinaryMessenger) {
        MethodChannel(
            messenger,
            "katchi/previews",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            if (call.method != "preview") return@setMethodCallHandler result.notImplemented()
            val source: String = call.argument("source")!!
            val kind: String = call.argument("kind")!!
            val size: Int = call.argument("size")!!
            workers.execute {
                // Protégé, abîmé ou inconnu : l'icône reste.
                val bytes = try {
                    make(source, kind, size)?.let(::jpeg)
                } catch (_: Exception) {
                    null
                } catch (_: OutOfMemoryError) {
                    null
                }
                result.success(bytes)
            }
        }
    }

    fun close() {
        workers.shutdownNow()
    }

    private fun make(source: String, kind: String, size: Int): Bitmap? {
        val uri = if (source.startsWith("content://")) {
            Uri.parse(source)
        } else {
            Uri.fromFile(File(source))
        }
        return when (kind) {
            "pdf" -> page(uri, size)
            "video" -> read(uri) { frame(it, size) }
            "audio" -> read(uri) { cover(it, size) }
            else -> null
        }
    }

    private fun page(uri: Uri, size: Int): Bitmap? {
        val file = context.contentResolver.openFileDescriptor(uri, "r") ?: return null
        // Un seul PDF à la fois : c'est la règle de ce composant d'Android.
        return synchronized(PDF) {
            file.use { opened ->
                PdfRenderer(opened).use { document ->
                    if (document.pageCount == 0) return@use null
                    document.openPage(0).use { page ->
                        val scale = size / min(page.width, page.height).toFloat()
                        // Une page très longue montre son début.
                        val image = Bitmap.createBitmap(
                            min((page.width * scale).roundToInt(), size * 2),
                            min((page.height * scale).roundToInt(), size * 2),
                            Bitmap.Config.ARGB_8888,
                        )
                        image.eraseColor(Color.WHITE)
                        page.render(
                            image,
                            null,
                            Matrix().apply { setScale(scale, scale) },
                            PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY,
                        )
                        image
                    }
                }
            }
        }
    }

    private fun read(uri: Uri, use: (MediaMetadataRetriever) -> Bitmap?): Bitmap? {
        val media = MediaMetadataRetriever()
        return try {
            media.setDataSource(context, uri)
            use(media)
        } finally {
            media.release()
        }
    }

    /** Un peu après le début, qui est souvent noir. */
    private fun frame(media: MediaMetadataRetriever, size: Int): Bitmap? {
        val image = if (Build.VERSION.SDK_INT >= 27) {
            media.getScaledFrameAtTime(
                1_000_000,
                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                size,
                size,
            )
        } else {
            null
        }
        return image ?: (media.getFrameAtTime(1_000_000) ?: media.frameAtTime)?.let { fit(it, size) }
    }

    private fun cover(media: MediaMetadataRetriever, size: Int): Bitmap? {
        val data = media.embeddedPicture ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val options = BitmapFactory.Options()
        while (max(bounds.outWidth, bounds.outHeight) / (options.inSampleSize.coerceAtLeast(1) * 2) >= size) {
            options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
        }
        return BitmapFactory.decodeByteArray(data, 0, data.size, options)
    }

    private fun fit(image: Bitmap, size: Int): Bitmap {
        val scale = size / max(image.width, image.height).toFloat()
        if (scale >= 1) return image
        return Bitmap.createScaledBitmap(
            image,
            (image.width * scale).roundToInt().coerceAtLeast(1),
            (image.height * scale).roundToInt().coerceAtLeast(1),
            true,
        )
    }

    private fun jpeg(image: Bitmap): ByteArray = ByteArrayOutputStream().use {
        image.compress(Bitmap.CompressFormat.JPEG, 84, it)
        image.recycle()
        it.toByteArray()
    }

    private companion object {
        val PDF = Any()
    }
}
