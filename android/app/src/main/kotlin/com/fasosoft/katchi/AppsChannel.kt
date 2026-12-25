package com.fasosoft.katchi

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.text.Collator
import java.util.concurrent.Executors

/**
 * Applications du téléphone à envoyer, et installation de celles reçues. Rien
 * ne s'installe sans l'accord demandé par Android lui-même.
 */
class AppsChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val context: Context = activity.applicationContext
    private val packages = context.packageManager
    private val installer = packages.packageInstaller
    private val work = Executors.newFixedThreadPool(2)

    private var permission: MethodChannel.Result? = null
    private val sessions = HashMap<Int, MethodChannel.Result>()

    private val answers = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = onInstallAnswer(intent)
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "katchi/apps").setMethodCallHandler(this)
        ContextCompat.registerReceiver(
            context,
            answers,
            IntentFilter(ANSWER),
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
    }

    fun close() {
        context.unregisterReceiver(answers)
        permission = null
        sessions.clear()
        work.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "list" -> background(result) { list() }
            "icon" -> background(result) {
                png(packages.getApplicationIcon(call.arguments<String>()!!))
            }
            "received" -> background(result) { received() }
            "canInstall" -> result.success(canInstall())
            "askInstall" -> askInstall(result)
            "install" -> install(call.arguments()!!, result)
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, action: () -> Any?) = work.execute {
        val answer = try {
            Result.success(action())
        } catch (error: Exception) {
            Result.failure(error)
        }
        activity.runOnUiThread {
            answer.fold(result::success) { result.error("failed", it.message, null) }
        }
    }

    // Envoi

    /** Applications ouvrables que la personne a installées, par ordre alphabétique. */
    @Suppress("DEPRECATION")
    private fun list(): List<Map<String, Any?>> {
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val order = Collator.getInstance()
        return packages.queryIntentActivities(launcher, 0)
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.flags and ApplicationInfo.FLAG_SYSTEM == 0 }
            .mapNotNull { app ->
                // Une application récente est faite de plusieurs morceaux : sans
                // eux tous, elle ne s'installerait pas.
                val files = (listOf(app.sourceDir) + app.splitSourceDirs.orEmpty()).map(::File)
                if (!files.all { it.canRead() }) return@mapNotNull null
                mapOf(
                    "package" to app.packageName,
                    "name" to packages.getApplicationLabel(app).toString(),
                    "parts" to files.map {
                        mapOf("name" to it.name, "path" to it.path, "bytes" to it.length())
                    },
                )
            }
            .sortedWith { a, b -> order.compare(a["name"] as String, b["name"] as String) }
    }

    private fun png(icon: Drawable): ByteArray {
        val bitmap = Bitmap.createBitmap(ICON, ICON, Bitmap.Config.ARGB_8888)
        icon.setBounds(0, 0, ICON, ICON)
        icon.draw(Canvas(bitmap))
        return ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            bitmap.recycle()
            it.toByteArray()
        }
    }

    // Réception

    private class Received(val folder: String, val name: String, val uri: String, val path: String?, val bytes: Long)

    /** Applications reçues et toujours présentes dans le dossier de KATCHI. */
    private fun received(): List<Map<String, Any?>> {
        val files = if (Build.VERSION.SDK_INT >= 29) downloads() else folder()
        val split = files.filter { it.name == BASE && it.folder.isNotEmpty() }
            .map { it.folder }
            .toSet()
        return files
            .groupBy { if (it.folder in split) "${it.folder}/" else "${it.folder}/${it.name}" }
            .map { (key, parts) ->
                val base = parts.firstOrNull { it.name == BASE } ?: parts.first()
                val info = base.path?.let(::describe)
                val app = info?.applicationInfo
                val installed = info?.let { installedVersion(it.packageName) }
                mapOf(
                    "id" to key,
                    // Le vrai nom de l'application, pas celui du fichier.
                    "name" to (
                        app?.let { packages.getApplicationLabel(it).toString() }
                            ?: key.trimEnd('/').substringAfterLast('/').removeSuffix(".apk")
                        ),
                    "bytes" to parts.sumOf { it.bytes },
                    "uris" to parts.map { it.uri },
                    "icon" to app?.let {
                        try {
                            png(packages.getApplicationIcon(it))
                        } catch (_: Exception) {
                            null
                        }
                    },
                    "state" to when {
                        installed == null || info == null -> "new"
                        installed < PackageInfoCompat.getLongVersionCode(info) -> "update"
                        else -> "installed"
                    },
                )
            }
    }

    @Suppress("DEPRECATION")
    private fun downloads(): List<Received> {
        val root = "${Environment.DIRECTORY_DOWNLOADS}/KATCHI/"
        val source = MediaStore.Downloads.EXTERNAL_CONTENT_URI
        val found = ArrayList<Received>()
        context.contentResolver.query(
            source,
            arrayOf(
                MediaStore.MediaColumns._ID,
                MediaStore.MediaColumns.RELATIVE_PATH,
                MediaStore.MediaColumns.DISPLAY_NAME,
                MediaStore.MediaColumns.SIZE,
                MediaStore.MediaColumns.DATA,
            ),
            "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ? AND " +
                "${MediaStore.MediaColumns.DISPLAY_NAME} LIKE '%.apk'",
            arrayOf("$root%"),
            "${MediaStore.MediaColumns._ID} DESC",
        )?.use {
            while (it.moveToNext()) {
                found.add(
                    Received(
                        folder = it.getString(1).removePrefix(root).trimEnd('/'),
                        name = it.getString(2),
                        uri = ContentUris.withAppendedId(source, it.getLong(0)).toString(),
                        path = it.getString(4),
                        bytes = it.getLong(3),
                    ),
                )
            }
        }
        return found
    }

    private fun folder(): List<Received> {
        val root = context.getExternalFilesDir(null) ?: return emptyList()
        return root.walkTopDown()
            .filter { it.isFile && it.extension.equals("apk", ignoreCase = true) }
            .sortedByDescending { it.lastModified() }
            .map {
                Received(
                    folder = it.parentFile!!.toRelativeString(root),
                    name = it.name,
                    uri = Uri.fromFile(it).toString(),
                    path = it.path,
                    bytes = it.length(),
                )
            }
            .toList()
    }

    @Suppress("DEPRECATION")
    private fun describe(path: String): PackageInfo? = try {
        packages.getPackageArchiveInfo(path, 0)?.also {
            it.applicationInfo?.sourceDir = path
            it.applicationInfo?.publicSourceDir = path
        }
    } catch (_: RuntimeException) {
        null
    }

    @Suppress("DEPRECATION")
    private fun installedVersion(name: String): Long? = try {
        PackageInfoCompat.getLongVersionCode(packages.getPackageInfo(name, 0))
    } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
        null
    }

    // Installation

    private fun canInstall() =
        Build.VERSION.SDK_INT < 26 || packages.canRequestPackageInstalls()

    /** Ouvre le réglage d'Android qui autorise KATCHI à proposer une installation. */
    private fun askInstall(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 26 || permission != null) return result.success(canInstall())
        permission = result
        try {
            activity.startActivityForResult(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.fromParts("package", context.packageName, null),
                ),
                REQUEST,
            )
        } catch (_: android.content.ActivityNotFoundException) {
            onActivityResult(REQUEST)
        }
    }

    fun onActivityResult(requestCode: Int) {
        if (requestCode != REQUEST) return
        val waiting = permission
        permission = null
        waiting?.success(canInstall())
    }

    private fun install(uris: List<String>, result: MethodChannel.Result) = work.execute {
        var id = -1
        try {
            val parameters = PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL,
            )
            id = installer.createSession(parameters)
            installer.openSession(id).use { session ->
                uris.forEachIndexed { index, uri ->
                    val input = context.contentResolver.openInputStream(Uri.parse(uri))
                        ?: throw IOException("illisible")
                    input.use {
                        session.openWrite("$index.apk", 0, -1).use { output ->
                            it.copyTo(output, 1 shl 16)
                            session.fsync(output)
                        }
                    }
                }
                activity.runOnUiThread { sessions[id] = result }
                val answer = PendingIntent.getBroadcast(
                    context,
                    id,
                    Intent(ANSWER).setPackage(context.packageName),
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0,
                )
                session.commit(answer.intentSender)
            }
        } catch (error: Exception) {
            val full = generateSequence(error as Throwable) { it.cause }
                .any { it.message.orEmpty().contains("ENOSPC") }
            if (id >= 0) {
                try {
                    installer.abandonSession(id)
                } catch (_: SecurityException) {
                    // Déjà terminée.
                }
            }
            activity.runOnUiThread {
                sessions.remove(id)
                result.success(if (full) "full" else "failed")
            }
        }
    }

    private fun onInstallAnswer(intent: Intent) {
        val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -1)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            // La question « Installer ? » est posée par Android.
            val question = IntentCompat.getParcelableExtra(
                intent,
                Intent.EXTRA_INTENT,
                Intent::class.java,
            )
            if (question != null) activity.startActivity(question)
            return
        }
        sessions.remove(id)?.success(
            when (status) {
                PackageInstaller.STATUS_SUCCESS -> "installed"
                PackageInstaller.STATUS_FAILURE_ABORTED -> "cancelled"
                PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "incompatible"
                PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
                PackageInstaller.STATUS_FAILURE_STORAGE -> "full"
                else -> "failed"
            },
        )
    }

    private companion object {
        const val REQUEST = 4108
        const val ANSWER = "com.fasosoft.katchi.INSTALLATION"
        const val BASE = "base.apk"
        const val ICON = 144
    }
}
