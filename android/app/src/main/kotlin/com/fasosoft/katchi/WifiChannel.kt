package com.fasosoft.katchi

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Wi-Fi sans Internet créé pour KATCHI, et connexion à celui d'un autre
 * appareil. Voir [WifiGroup] ; à défaut, un point d'accès local, dont Android
 * choisit lui-même le nom et le mot de passe.
 */
class WifiChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val context: Context = activity.applicationContext
    private val wifi = context.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val connectivity =
        context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private lateinit var channel: MethodChannel

    private var reservation: WifiManager.LocalOnlyHotspotReservation? = null
    private var group: WifiGroup? = null
    private var afterWifi: (() -> Unit)? = null
    private var joined: ConnectivityManager.NetworkCallback? = null
    private var afterPermission: ((Boolean) -> Unit)? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "katchi/wifi")
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canHost" -> result.success(
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                    context.packageManager.hasSystemFeature(PackageManager.FEATURE_WIFI),
            )
            "canJoin" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
            "host" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    host(
                        call.argument("ssid")!!,
                        call.argument("passphrase")!!,
                        call.argument("fast")!!,
                        result,
                    )
                } else {
                    result.error("unsupported", null, null)
                }
            "stopHosting" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) reservation?.close()
                reservation = null
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) group?.close()
                group = null
                result.success(null)
            }
            "join" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    join(call.argument("ssid")!!, call.argument("passphrase")!!, result)
                } else {
                    result.error("unsupported", null, null)
                }
            "leave" -> {
                leave()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    @RequiresApi(Build.VERSION_CODES.O)
    private fun host(
        ssid: String,
        passphrase: String,
        fast: Boolean,
        result: MethodChannel.Result,
    ) {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.NEARBY_WIFI_DEVICES
        } else {
            // Avant Android 13, le système range le Wi-Fi sous « position ».
            Manifest.permission.ACCESS_FINE_LOCATION
        }
        withPermission(permission) { granted ->
            when {
                !granted -> result.error("permission", null, null)
                Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU && !locationIsOn() ->
                    result.error("location", null, null)
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ->
                    startGroup(ssid, passphrase, fast, result)
                else -> startHotspot(result)
            }
        }
    }

    /** Le Wi-Fi doit être allumé, même sans être connecté à rien. */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun startGroup(
        ssid: String,
        passphrase: String,
        fast: Boolean,
        result: MethodChannel.Result,
    ) {
        val create = {
            val wanted = WifiGroup(context) { channel.invokeMethod("hostingStopped", null) }
            wanted.open(ssid, passphrase, fast && wifi.is5GHzBandSupported) { access ->
                if (access == null) {
                    startHotspot(result)
                } else {
                    group = wanted
                    result.success(access)
                }
            }
        }
        if (wifi.isWifiEnabled) return create()
        afterWifi?.invoke()
        afterWifi = {
            val main = Handler(Looper.getMainLooper())
            // La carte met un instant à s'allumer après le choix.
            fun check(left: Int) {
                when {
                    wifi.isWifiEnabled -> create()
                    left > 0 -> main.postDelayed({ check(left - 1) }, 500)
                    else -> startHotspot(result)
                }
            }
            check(6)
        }
        try {
            activity.startActivityForResult(Intent(Settings.Panel.ACTION_WIFI), WIFI_REQUEST)
        } catch (_: ActivityNotFoundException) {
            onActivityResult(WIFI_REQUEST)
        }
    }

    fun onActivityResult(requestCode: Int) {
        if (requestCode != WIFI_REQUEST) return
        val next = afterWifi
        afterWifi = null
        next?.invoke()
    }

    private fun locationIsOn(): Boolean {
        val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            manager.isLocationEnabled
        } else {
            manager.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
                manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        }
    }

    @RequiresApi(Build.VERSION_CODES.O)
    private fun startHotspot(result: MethodChannel.Result) {
        var answered = false
        fun answer(action: MethodChannel.Result.() -> Unit) {
            if (!answered) result.action()
            answered = true
        }
        val main = Handler(Looper.getMainLooper())
        // Certains téléphones ne répondent jamais : ne pas attendre sans fin.
        main.postDelayed({ answer { error("failed", "sans réponse", null) } }, PATIENCE)
        try {
            wifi.startLocalOnlyHotspot(
                object : WifiManager.LocalOnlyHotspotCallback() {
                    override fun onStarted(started: WifiManager.LocalOnlyHotspotReservation) {
                        // Trop tard : la personne a déjà vu un refus.
                        if (answered) return started.close()
                        reservation = started
                        val access = access(started)
                        if (access == null) {
                            started.close()
                            reservation = null
                            answer { error("failed", null, null) }
                        } else {
                            answer { success(access) }
                        }
                    }

                    override fun onStopped() {
                        reservation = null
                        channel.invokeMethod("hostingStopped", null)
                    }

                    override fun onFailed(reason: Int) = answer {
                        // Le plus souvent : partage de connexion déjà actif.
                        error(
                            if (reason == ERROR_INCOMPATIBLE_MODE) "busy" else "failed",
                            "raison $reason",
                            null,
                        )
                    }
                },
                main,
            )
        } catch (_: SecurityException) {
            answer { error("permission", null, null) }
        } catch (error: IllegalStateException) {
            answer { error("busy", error.message, null) }
        }
    }

    @RequiresApi(Build.VERSION_CODES.O)
    @Suppress("DEPRECATION")
    private fun access(started: WifiManager.LocalOnlyHotspotReservation): Map<String, String>? {
        val ssid: String?
        val passphrase: String?
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val configuration = started.softApConfiguration
            ssid = configuration.ssid
            passphrase = configuration.passphrase
        } else {
            val configuration = started.wifiConfiguration
            ssid = configuration?.SSID?.removeSurrounding("\"")
            passphrase = configuration?.preSharedKey?.removeSurrounding("\"")
        }
        if (ssid.isNullOrEmpty() || passphrase.isNullOrEmpty()) return null
        return mapOf("ssid" to ssid, "passphrase" to passphrase)
    }

    /** Le système montre le réseau et demande lui-même l'accord. */
    @RequiresApi(Build.VERSION_CODES.Q)
    private fun join(ssid: String, passphrase: String, result: MethodChannel.Result) {
        leave()
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(
                WifiNetworkSpecifier.Builder().setSsid(ssid).setWpa2Passphrase(passphrase).build(),
            )
            .build()
        val main = Handler(Looper.getMainLooper())
        var answered = false
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                // Ce réseau n'existe que pour KATCHI ; les autres applications
                // gardent le leur.
                connectivity.bindProcessToNetwork(network)
                main.post {
                    if (!answered) result.success(null)
                    answered = true
                }
            }

            override fun onUnavailable() {
                main.post {
                    joined = null
                    if (!answered) result.error("refused", null, null)
                    answered = true
                }
            }

            override fun onLost(network: Network) {
                connectivity.bindProcessToNetwork(null)
                main.post { channel.invokeMethod("wifiLost", null) }
            }
        }
        joined = callback
        try {
            connectivity.requestNetwork(request, callback, JOIN_TIMEOUT)
        } catch (error: RuntimeException) {
            joined = null
            result.error("failed", error.message, null)
        }
    }

    private fun leave() {
        val callback = joined ?: return
        joined = null
        connectivity.bindProcessToNetwork(null)
        try {
            connectivity.unregisterNetworkCallback(callback)
        } catch (_: IllegalArgumentException) {
            // Déjà retiré par le système.
        }
    }

    private fun withPermission(permission: String, next: (Boolean) -> Unit) {
        if (context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            return next(true)
        }
        afterPermission?.invoke(false)
        afterPermission = next
        val asked = if (permission == Manifest.permission.ACCESS_FINE_LOCATION) {
            // Android 12 exige de demander les deux ensemble.
            arrayOf(permission, Manifest.permission.ACCESS_COARSE_LOCATION)
        } else {
            arrayOf(permission)
        }
        activity.requestPermissions(asked, PERMISSION_REQUEST)
    }

    fun onPermissionResult(requestCode: Int, grants: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        val next = afterPermission
        afterPermission = null
        next?.invoke(grants.firstOrNull() == PackageManager.PERMISSION_GRANTED)
    }

    fun close() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) reservation?.close()
        reservation = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) group?.close()
        group = null
        leave()
    }

    private companion object {
        const val PATIENCE = 25_000L
        const val PERMISSION_REQUEST = 4102
        const val WIFI_REQUEST = 4103
        const val JOIN_TIMEOUT = 60_000
    }
}
