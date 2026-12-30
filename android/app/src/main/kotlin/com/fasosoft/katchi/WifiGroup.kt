package com.fasosoft.katchi

import android.annotation.SuppressLint
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.wifi.p2p.WifiP2pConfig
import android.net.wifi.p2p.WifiP2pGroup
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.RequiresApi

/**
 * Groupe Wi-Fi Direct dont KATCHI choisit le nom et le mot de passe. Pour les
 * autres appareils, c'est un Wi-Fi ordinaire. L'accord a déjà été donné.
 */
@RequiresApi(Build.VERSION_CODES.Q)
@SuppressLint("MissingPermission")
class WifiGroup(private val context: Context, private val onStopped: () -> Unit) {
    private val manager = context.getSystemService(Context.WIFI_P2P_SERVICE) as WifiP2pManager?
    private val main = Handler(Looper.getMainLooper())
    private var channel: WifiP2pManager.Channel? = null
    private var watcher: BroadcastReceiver? = null
    private var ssid = ""

    /** Répond nul si ce téléphone n'y arrive pas. */
    fun open(
        ssid: String,
        passphrase: String,
        fast: Boolean,
        done: (Map<String, Any>?) -> Unit,
    ) {
        this.ssid = ssid
        channel = manager?.initialize(context, Looper.getMainLooper(), null)
        if (channel == null) return done(null)
        var answered = false
        val answer = { access: Map<String, Any>? ->
            if (!answered) {
                answered = true
                if (access == null) close() else watch()
                done(access)
            }
        }
        // Certains téléphones ne répondent jamais : ne pas attendre sans fin.
        main.postDelayed({ answer(null) }, PATIENCE)
        try {
            fun config(band: Int) = WifiP2pConfig.Builder()
                .setNetworkName(ssid)
                .setPassphrase(passphrase)
                .setGroupOperatingBand(band)
                .build()
            val usual = {
                create(config(WifiP2pConfig.GROUP_OWNER_BAND_AUTO), 5, { answered }, answer)
            }
            if (fast) {
                // Refusé dans certains pays, ou si la carte sert déjà un Wi-Fi
                // en 2,4 GHz : la création habituelle prend alors le relais.
                create(config(WifiP2pConfig.GROUP_OWNER_BAND_5GHZ), 1, { answered }) { access ->
                    if (access == null) usual() else answer(access)
                }
            } else {
                usual()
            }
        } catch (error: RuntimeException) {
            Log.w(TAG, "groupe impossible", error)
            answer(null)
        }
    }

    private fun create(
        config: WifiP2pConfig,
        left: Int,
        over: () -> Boolean,
        answer: (Map<String, Any>?) -> Unit,
    ) {
        if (over()) return
        manager!!.createGroup(
            channel!!,
            config,
            object : WifiP2pManager.ActionListener {
                override fun onSuccess() = waitForGroup(over, answer)

                override fun onFailure(reason: Int) {
                    Log.w(TAG, "groupe refusé : $reason, encore $left")
                    if (reason == WifiP2pManager.P2P_UNSUPPORTED || left == 0) {
                        return answer(null)
                    }
                    // Carte pas encore prête, ou groupe oublié par un arrêt
                    // brutal de KATCHI. Celui d'une autre application reste.
                    group { old ->
                        val again = {
                            main.postDelayed({ create(config, left - 1, over, answer) }, 1000)
                            Unit
                        }
                        if (old == null) {
                            again()
                        } else if (old.networkName?.startsWith(NAME) == true) {
                            manager.removeGroup(channel, whenDone(again))
                        } else {
                            answer(null)
                        }
                    }
                }
            },
        )
    }

    private fun waitForGroup(over: () -> Boolean, answer: (Map<String, Any>?) -> Unit) {
        if (over()) return
        group { group ->
            val passphrase = group?.passphrase
            if (group?.isGroupOwner == true && passphrase != null) {
                answer(
                    mapOf(
                        "ssid" to group.networkName,
                        "passphrase" to passphrase,
                        "fast" to (group.frequency > 4000),
                    ),
                )
            } else {
                main.postDelayed({ waitForGroup(over, answer) }, 400)
            }
        }
    }

    private fun group(next: (WifiP2pGroup?) -> Unit) {
        val channel = channel ?: return next(null)
        manager!!.requestGroupInfo(channel) { next(it) }
    }

    /** Wi-Fi éteint dans les réglages rapides, par exemple. */
    private fun watch() {
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = group { group ->
                if (watcher != null && group?.networkName != ssid) {
                    close()
                    onStopped()
                }
            }
        }
        watcher = receiver
        val filter = IntentFilter(WifiP2pManager.WIFI_P2P_CONNECTION_CHANGED_ACTION)
        filter.addAction(WifiP2pManager.WIFI_P2P_STATE_CHANGED_ACTION)
        context.registerReceiver(receiver, filter)
    }

    fun close() {
        watcher?.let(context::unregisterReceiver)
        watcher = null
        val open = channel ?: return
        channel = null
        manager!!.removeGroup(open, whenDone { open.close() })
    }

    private fun whenDone(next: () -> Unit) = object : WifiP2pManager.ActionListener {
        override fun onSuccess() = next()

        override fun onFailure(reason: Int) = next()
    }

    private companion object {
        const val TAG = "KatchiWifi"
        const val NAME = "DIRECT-KA-KATCHI"
        const val PATIENCE = 20_000L
    }
}
