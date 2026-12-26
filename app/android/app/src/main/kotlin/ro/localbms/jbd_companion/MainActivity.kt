package ro.localbms.jbd_companion

import android.Manifest
import android.content.Intent
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.pm.PackageManager
import android.os.Build
import android.net.Uri
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

class MainActivity: FlutterActivity() {
    private var alertLinks: MethodChannel? = null
    private val pendingAlertLinks = linkedMapOf<String, Map<String, Any>>()
    private fun receiveAlert(intent: Intent?) {
        if (intent?.action != "ro.localbms.OPEN_BATTERY_ALERT") return
        val id = intent.getStringExtra("alertId") ?: return
        val device = intent.getStringExtra("device") ?: return
        val kind = intent.getStringExtra("kind") ?: return
        val title = intent.getStringExtra("title") ?: return
        val message = intent.getStringExtra("message") ?: return
        if (id.length !in 1..128 || device.length !in 1..128 || title.length !in 1..256 || message.length !in 1..2048 ||
            kind !in setOf("soc", "lowTemperature", "temperature", "delta", "connection", "fullCharge", "test")) return
        val payload = mapOf<String, Any>("id" to id, "device" to device, "kind" to kind,
            "title" to title, "message" to message, "time" to intent.getLongExtra("time", 0))
        pendingAlertLinks[id] = payload
        while (pendingAlertLinks.size > 20) pendingAlertLinks.remove(pendingAlertLinks.keys.first())
        alertLinks?.invokeMethod("openAlert", payload)
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveAlert(intent)
    }
    private var alertPermissionResult: MethodChannel.Result? = null
    private fun notificationsAllowed(): Boolean {
        return NotificationManagerCompat.from(this).areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)
    }
    private fun alertsAllowed(): Boolean {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        return notificationsAllowed() && (Build.VERSION.SDK_INT < 26 ||
            manager.getNotificationChannel("bms_alerts")?.importance != NotificationManager.IMPORTANCE_NONE)
    }
    private fun createAlertChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(NotificationChannel("bms_alerts", "Alerte baterii", NotificationManager.IMPORTANCE_DEFAULT))
        }
    }
    private fun postAlert(tag: String, title: String, message: String, device: String, kind: String): Boolean {
        createAlertChannel()
        if (!alertsAllowed()) return false
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val intent = Intent(this, MainActivity::class.java)
            .setAction("ro.localbms.OPEN_BATTERY_ALERT")
            .setData(Uri.parse("ronic://battery-alert/${Uri.encode(device)}/${Uri.encode(kind)}"))
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("alertId", UUID.randomUUID().toString()).putExtra("device", device)
            .putExtra("kind", kind).putExtra("title", title).putExtra("message", message)
            .putExtra("time", System.currentTimeMillis())
        val open = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "bms_alerts") else Notification.Builder(this)
        manager.notify(tag, 20, builder.setSmallIcon(R.drawable.battery_icon)
            .setContentTitle(title).setContentText(message)
            .setStyle(Notification.BigTextStyle().bigText(message))
            .setContentIntent(open).setAutoCancel(true).setCategory(Notification.CATEGORY_STATUS).build())
        return true
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 89) {
            alertPermissionResult?.success(alertsAllowed())
            alertPermissionResult = null
        }
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        alertLinks = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ro.localbms/notification_links")
        alertLinks?.setMethodCallHandler { call, result ->
            when (call.method) {
                "pendingAlert" -> result.success(pendingAlertLinks.values.firstOrNull())
                "ackAlert" -> { call.argument<String>("id")?.let { id ->
                        pendingAlertLinks.remove(id)
                        if (intent?.getStringExtra("alertId") == id) intent?.removeExtra("alertId")
                    }; result.success(null)
                    pendingAlertLinks.values.firstOrNull()?.let { alertLinks?.invokeMethod("openAlert", it) } }
                else -> result.notImplemented()
            }
        }
        receiveAlert(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ro.localbms/monitor")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "diagnosticScreenOn" -> {
                            if (call.argument<Boolean>("enabled") == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            result.success(null)
                        }
                        "requestAlertPermission" -> {
                            createAlertChannel()
                            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                if (alertPermissionResult != null) result.error("BUSY", "Permisiune deja solicitată", null)
                                else {
                                    alertPermissionResult = result
                                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 89)
                                }
                            } else result.success(alertsAllowed())
                        }
                        "alertStatus" -> result.success(alertsAllowed())
                        "openBluetoothSettings" -> { startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS)); result.success(null) }
                        "openAppSettings" -> { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))); result.success(null) }
                        "openAlertSettings" -> {
                            createAlertChannel()
                            val intent = if (Build.VERSION.SDK_INT >= 26) {
                                if (notificationsAllowed()) Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                    .putExtra(Settings.EXTRA_CHANNEL_ID, "bms_alerts")
                                else Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            } else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                            startActivity(intent)
                            result.success(null)
                        }
                        "testAlert" -> result.success(postAlert(
                            "test:${call.argument<String>("device")}",
                            call.argument<String>("title") ?: "Test notificare RONIC",
                            call.argument<String>("message") ?: "Aceasta este o notificare de test.",
                            call.argument<String>("device") ?: "", "test"))
                        "showAlert", "cancelAlert" -> {
                            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                            val tag = "${call.argument<String>("device")}:${call.argument<String>("kind")}"
                            if (call.method == "cancelAlert") manager.cancel(tag, 20)
                            else postAlert(tag, call.argument<String>("title") ?: "RONIC", call.argument<String>("message") ?: "Alertă baterie",
                                call.argument<String>("device") ?: "", call.argument<String>("kind") ?: "")
                            result.success(null)
                        }
                        "start" -> {
                            MonitorService.owners[call.argument<String>("owner") ?: "primary"] = call.argument<String>("name") ?: "Baterie"
                            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 88)
                            }
                            val intent = Intent(this, MonitorService::class.java).putExtra("name", call.argument<String>("name") ?: "Baterie")
                            if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                            result.success(null)
                        }
                        "stop" -> {
                            MonitorService.owners.remove(call.argument<String>("owner") ?: "primary")
                            if (MonitorService.owners.isEmpty()) stopService(Intent(this, MonitorService::class.java))
                            result.success(null)
                        }
                        "isRunning" -> result.success(MonitorService.active)
                        "appInfo" -> result.success(AppUpdates.info(this))
                        "installUpdate" -> result.success(AppUpdates.install(this, call.argument<String>("path") ?: ""))
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) { result.error("MONITOR", e.message, null) }
            }
    }
}
