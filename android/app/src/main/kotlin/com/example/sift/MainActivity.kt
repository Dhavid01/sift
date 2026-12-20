package com.example.sift

import android.Manifest
import android.app.usage.StorageStatsManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.os.storage.StorageManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingAccess: MethodChannel.Result? = null
    private var pendingUninstall: Pair<String, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sift/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStorage" -> result.success(readStorage())
                    "externalRoot" -> result.success(Environment.getExternalStorageDirectory().absolutePath)
                    "hasAllFilesAccess" -> result.success(hasAllFilesAccess())
                    "requestAllFilesAccess" -> requestAllFilesAccess(result)
                    "openAppSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        )
                        result.success(null)
                    }
                    "listApps" -> Thread {
                        val apps = try { listApps() } catch (_: Exception) { emptyList() }
                        runOnUiThread { result.success(apps) }
                    }.start()
                    "appIcon" -> result.success(appIcon(call.argument<String>("key") ?: ""))
                    "isInstalled" -> result.success(isInstalled(call.argument<String>("id") ?: ""))
                    "uninstall" -> uninstall(call.argument<String>("id") ?: "", result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun readStorage(): Map<String, Long> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                // Matches the "128 GB" figure people see in Settings.
                val ssm = getSystemService(StorageStatsManager::class.java)
                return mapOf(
                    "total" to ssm.getTotalBytes(StorageManager.UUID_DEFAULT),
                    "free" to ssm.getFreeBytes(StorageManager.UUID_DEFAULT),
                )
            } catch (_: Exception) {
            }
        }
        val stat = StatFs(Environment.getDataDirectory().path)
        return mapOf("total" to stat.totalBytes, "free" to stat.availableBytes)
    }

    /// Apps the user installed (not ones that ship with the phone), with sizes when Android shares them.
    @Suppress("DEPRECATION")
    private fun listApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val ssm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) getSystemService(StorageStatsManager::class.java) else null
        return pm.getInstalledApplications(0)
            .filter { it.flags and ApplicationInfo.FLAG_SYSTEM == 0 && it.packageName != packageName }
            .map { ai ->
                var appBytes: Long? = null
                var dataBytes: Long? = null
                var cacheBytes: Long? = null
                if (ssm != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    try {
                        // Needs Usage access; without it Android throws and Sift falls back to the APK size.
                        val st = ssm.queryStatsForPackage(ai.storageUuid, ai.packageName, android.os.Process.myUserHandle())
                        appBytes = st.appBytes
                        dataBytes = st.dataBytes
                        cacheBytes = st.cacheBytes
                    } catch (_: Exception) {
                    }
                }
                val apk = (listOf(ai.sourceDir) + (ai.splitSourceDirs?.toList() ?: emptyList()))
                    .sumOf { File(it).length() }
                val pi = try { pm.getPackageInfo(ai.packageName, 0) } catch (_: Exception) { null }
                mapOf(
                    "id" to ai.packageName,
                    "name" to pm.getApplicationLabel(ai).toString(),
                    "version" to (pi?.versionName ?: ""),
                    "apkBytes" to apk,
                    "appBytes" to appBytes,
                    "dataBytes" to dataBytes,
                    "cacheBytes" to cacheBytes,
                )
            }
    }

    private fun appIcon(id: String): ByteArray? = try {
        val d = packageManager.getApplicationIcon(id)
        val side = 96
        val bmp = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        d.setBounds(0, 0, side, side)
        d.draw(Canvas(bmp))
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        out.toByteArray()
    } catch (_: Exception) {
        null
    }

    @Suppress("DEPRECATION")
    private fun isInstalled(id: String): Boolean = try {
        packageManager.getPackageInfo(id, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private fun uninstall(id: String, result: MethodChannel.Result) {
        pendingUninstall?.let { (old, r) -> r.success(!isInstalled(old)) }
        pendingUninstall = id to result
        @Suppress("DEPRECATION")
        val intent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$id"))
            .putExtra(Intent.EXTRA_RETURN_RESULT, true)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_UNINSTALL)
        } catch (_: Exception) {
            pendingUninstall = null
            result.success(false)
        }
    }

    private fun hasAllFilesAccess(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED &&
                checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
        }

    private fun requestAllFilesAccess(result: MethodChannel.Result) {
        if (hasAllFilesAccess()) {
            result.success(true)
            return
        }
        pendingAccess?.success(false)
        pendingAccess = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val intent = try {
                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:$packageName"))
            } catch (_: Exception) {
                Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
            }
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(intent, REQUEST_ALL_FILES)
            } catch (_: Exception) {
                @Suppress("DEPRECATION")
                startActivityForResult(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION), REQUEST_ALL_FILES)
            }
        } else {
            requestPermissions(
                arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE),
                REQUEST_ALL_FILES,
            )
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_ALL_FILES) finishAccessRequest()
        if (requestCode == REQUEST_UNINSTALL) {
            pendingUninstall?.let { (id, r) -> r.success(!isInstalled(id)) }
            pendingUninstall = null
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_ALL_FILES) finishAccessRequest()
    }

    private fun finishAccessRequest() {
        pendingAccess?.success(hasAllFilesAccess())
        pendingAccess = null
    }

    companion object {
        private const val REQUEST_ALL_FILES = 4711
        private const val REQUEST_UNINSTALL = 4712
    }
}
