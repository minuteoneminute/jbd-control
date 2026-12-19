package ro.localbms.jbd_companion

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

class MonitorService : Service() {
    companion object {
        @Volatile var active: Boolean = false
        val owners = java.util.concurrent.ConcurrentHashMap<String, String>()
    }
    private var wakeLock: PowerManager.WakeLock? = null
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
            NotificationChannel("bms_monitor", "Monitorizare baterie", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "bms_monitor") else Notification.Builder(this)
        val notification = builder.setSmallIcon(ro.localbms.jbd_companion.R.drawable.battery_icon)
            .setContentTitle("${applicationInfo.loadLabel(packageManager)} · ${intent?.getStringExtra("name") ?: "Baterie"}")
            .setContentText("Monitorizare Bluetooth activă. Atinge pentru starea bateriei.")
            .setContentIntent(open).setOngoing(true).setCategory(Notification.CATEGORY_SERVICE).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(11, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        else startForeground(11, notification)
        if (wakeLock == null) {
            wakeLock = (getSystemService(POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "JBDControl:monitor")
            wakeLock?.acquire()
        }
        active = true
        return START_NOT_STICKY
    }
    override fun onDestroy() {
        active = false
        owners.clear()
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }
}
