package com.fasosoft.katchi

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Garde KATCHI actif pendant un transfert, écran éteint ou autre application
 * ouverte. N'existe que le temps du transfert : rien ne tourne ensuite.
 */
class TransferService : Service() {
    private var cpu: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ServiceCompat.startForeground(
            this,
            NOTIFICATION,
            notification(this, title, text, percent),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            } else {
                0
            },
        )
        running = this
        // Transfert déjà fini : s'arrêter seulement maintenant. Android tue
        // l'application si un service demandé est retiré avant ce point.
        if (!wanted) {
            stopSelf()
        } else if (cpu == null) {
            hold()
        }
        // Le système l'arrête : le transfert est déjà perdu, ne pas relancer.
        return START_NOT_STICKY
    }

    private fun hold() {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        cpu = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "katchi:transfert").apply {
            setReferenceCounted(false)
            // Garde-fou, bien au-delà d'un transfert normal.
            acquire(6 * 60 * 60 * 1000L)
        }
        val manager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        @Suppress("DEPRECATION")
        val mode = WifiManager.WIFI_MODE_FULL_HIGH_PERF
        wifi = manager.createWifiLock(mode, "katchi:transfert").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    /** Durée maximale permise par Android 15 : s'arrêter plutôt que planter. */
    override fun onTimeout(startId: Int, fgsType: Int) = stopSelf()

    override fun onDestroy() {
        running = null
        cpu?.takeIf { it.isHeld }?.release()
        wifi?.takeIf { it.isHeld }?.release()
        super.onDestroy()
    }

    companion object {
        private const val NOTIFICATION = 4101
        private const val CHANNEL = "transfert_en_cours"
        private var wanted = false
        private var running: TransferService? = null
        private var title = ""
        private var text = ""
        private var percent = -1

        fun begin(context: Context, title: String) {
            wanted = true
            this.title = title
            text = ""
            percent = -1
            val manager = context.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL,
                        "Transfert en cours",
                        NotificationManager.IMPORTANCE_LOW,
                    ),
                )
            }
            ContextCompat.startForegroundService(
                context,
                Intent(context, TransferService::class.java),
            )
        }

        fun update(context: Context, text: String, percent: Int) {
            this.text = text
            this.percent = percent
            // Avant ou après le service, elle resterait seule à l'écran.
            if (running == null || !wanted) return
            context.getSystemService(NotificationManager::class.java)
                .notify(NOTIFICATION, notification(context, title, text, percent))
        }

        fun end() {
            wanted = false
            running?.stopSelf()
        }

        private fun notification(
            context: Context,
            title: String,
            text: String,
            percent: Int,
        ): Notification {
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            return NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title)
                .setContentText(text)
                .setProgress(100, percent.coerceAtLeast(0), percent < 0)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(
                    PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE),
                )
                .build()
        }
    }
}
