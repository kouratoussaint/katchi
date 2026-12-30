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
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Garde KATCHI joignable par les appareils proches quand son écran n'est plus
 * affiché. Ne démarre que si la personne recevait déjà, et s'arrête à son
 * retour ou d'un appui dans la notification.
 */
class StandByService : Service() {
    private var wifi: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            wanted = false
            onStopped?.invoke()
        }
        ServiceCompat.startForeground(
            this,
            NOTIFICATION,
            notification(),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            } else {
                0
            },
        )
        running = this
        // Arrêté avant d'avoir commencé : seulement maintenant, sinon Android
        // tue l'application.
        if (!wanted) stopSelf() else if (wifi == null) hold()
        return START_NOT_STICKY
    }

    /** Sans cela, le Wi-Fi s'endort avec l'écran sur certains téléphones. */
    private fun hold() {
        val manager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        @Suppress("DEPRECATION")
        val mode = WifiManager.WIFI_MODE_FULL_HIGH_PERF
        wifi = manager.createWifiLock(mode, "katchi:ecoute").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    override fun onDestroy() {
        running = null
        wifi?.takeIf { it.isHeld }?.release()
        super.onDestroy()
    }

    private fun notification(): Notification {
        val open = packageManager.getLaunchIntentForPackage(packageName)
        val stop = Intent(this, StandByService::class.java).setAction(STOP)
        return NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(
                PendingIntent.getActivity(this, 0, open, PendingIntent.FLAG_IMMUTABLE),
            )
            .addAction(
                0,
                "Arrêter",
                PendingIntent.getService(this, 0, stop, PendingIntent.FLAG_IMMUTABLE),
            )
            .build()
    }

    companion object {
        private const val NOTIFICATION = 4102
        private const val CHANNEL = "ecoute"
        private const val STOP = "com.fasosoft.katchi.ARRETER"
        private var wanted = false
        private var running: StandByService? = null
        private var title = ""
        private var text = ""
        var onStopped: (() -> Unit)? = null

        fun begin(context: Context, title: String, text: String) {
            this.title = title
            this.text = text
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.getSystemService(NotificationManager::class.java)
                    .createNotificationChannel(
                        NotificationChannel(
                            CHANNEL,
                            "Prêt à recevoir",
                            NotificationManager.IMPORTANCE_LOW,
                        ),
                    )
            }
            wanted = true
            try {
                ContextCompat.startForegroundService(
                    context,
                    Intent(context, StandByService::class.java),
                )
            } catch (error: RuntimeException) {
                wanted = false
                throw error
            }
        }

        fun end() {
            wanted = false
            running?.stopSelf()
        }
    }
}
