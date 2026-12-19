package ro.localbms.jbd_companion

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

object AppUpdates {
    fun info(activity: Activity): Map<String, Any> {
        val p = activity.packageManager.getPackageInfo(activity.packageName, 0)
        return mapOf("name" to (p.versionName ?: ""), "code" to version(p))
    }
    private fun version(p: android.content.pm.PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) p.longVersionCode else p.versionCode.toLong()

    @Suppress("DEPRECATION")
    fun install(activity: Activity, path: String): String {
        val file = File(path).canonicalFile
        val directory = File(activity.cacheDir, "updates").canonicalFile
        require(file.parentFile == directory && file.isFile && file.name.endsWith(".apk")) { "Fișier de actualizare invalid." }
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val current = activity.packageManager.getPackageInfo(activity.packageName, flags)
        val candidate = activity.packageManager.getPackageArchiveInfo(file.path, flags)
            ?: throw IllegalArgumentException("APK-ul nu poate fi citit de Android.")
        require(candidate.packageName == activity.packageName && version(candidate) > version(current)) { "APK-ul nu este o versiune mai nouă a acestei aplicații." }
        val currentSigners = if (Build.VERSION.SDK_INT >= 28) current.signingInfo?.apkContentsSigners else current.signatures
        val candidateSigners = if (Build.VERSION.SDK_INT >= 28) candidate.signingInfo?.apkContentsSigners else candidate.signatures
        require(!currentSigners.isNullOrEmpty() && !candidateSigners.isNullOrEmpty() &&
            currentSigners.map { it.toCharsString() }.toSet() == candidateSigners.map { it.toCharsString() }.toSet()) { "Semnătura APK-ului diferă de aplicația instalată." }
        if (Build.VERSION.SDK_INT >= 26 && !activity.packageManager.canRequestPackageInstalls()) {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}")))
            return "permission"
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", file)
        activity.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        return "installer"
    }
}
