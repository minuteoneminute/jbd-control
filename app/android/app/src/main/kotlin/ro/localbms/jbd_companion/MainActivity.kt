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

class MainActivity: FlutterActivity() {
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
    private fun postAlert(tag: String, title: String, message: String): Boolean {
        createAlertChannel()
        if (!alertsAllowed()) return false
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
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
                            call.argument<String>("message") ?: "Aceasta este o notificare de test."))
                        "showAlert", "cancelAlert" -> {
                            val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                            val tag = "${call.argument<String>("device")}:${call.argument<String>("kind")}"
                            if (call.method == "cancelAlert") manager.cancel(tag, 20)
                            else postAlert(tag, call.argument<String>("title") ?: "RONIC", call.argument<String>("message") ?: "Alertă baterie")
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
