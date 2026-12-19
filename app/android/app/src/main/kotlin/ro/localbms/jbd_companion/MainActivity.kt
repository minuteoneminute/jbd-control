package ro.localbms.jbd_companion

import android.Manifest
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ro.localbms/monitor")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start" -> {
                            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 88)
                            }
                            val intent = Intent(this, MonitorService::class.java).putExtra("name", call.argument<String>("name") ?: "Baterie")
                            if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                            result.success(null)
                        }
                        "stop" -> { stopService(Intent(this, MonitorService::class.java)); result.success(null) }
                        "isRunning" -> result.success(MonitorService.active)
                        "appInfo" -> result.success(AppUpdates.info(this))
                        "installUpdate" -> result.success(AppUpdates.install(this, call.argument<String>("path") ?: ""))
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) { result.error("MONITOR", e.message, null) }
            }
    }
}
