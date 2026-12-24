package ru.alchetech.alchetech_store

// Мост между экраном магазина (Flutter) и Android.

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ru.alchetech.store/native")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "installedBuilds" -> {
                            val pkgs = call.argument<List<String>>("packages") ?: emptyList()
                            result.success(pkgs.associateWith { StoreCore.installedBuild(this, it) })
                        }
                        "state" -> {
                            StoreCore.reconcile(this)
                            StoreCore.clearStuckDownloads(this)
                            result.success(StoreCore.state(this).toString())
                        }
                        "runNow" -> {
                            UpdateWorker.runNow(this, call.argument<String>("pkg"))
                            result.success(null)
                        }
                        "schedule" -> {
                            UpdateWorker.schedule(this)
                            result.success(null)
                        }
                        "canInstall" -> result.success(
                            Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()
                        )
                        "openInstallSettings" -> {
                            if (Build.VERSION.SDK_INT >= 26) {
                                startActivity(
                                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                                        .setData(Uri.parse("package:$packageName"))
                                )
                            }
                            result.success(null)
                        }
                        "notificationsAllowed" -> result.success(
                            Build.VERSION.SDK_INT < 33 ||
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                                PackageManager.PERMISSION_GRANTED
                        )
                        "requestNotifications" -> {
                            if (Build.VERSION.SDK_INT >= 33) {
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7)
                            }
                            result.success(null)
                        }
                        "isIgnoringBattery" -> {
                            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                            result.success(pm.isIgnoringBatteryOptimizations(packageName))
                        }
                        "requestIgnoreBattery" -> {
                            startActivity(
                                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                                    .setData(Uri.parse("package:$packageName"))
                            )
                            result.success(null)
                        }
                        "launch" -> {
                            val pkg = call.argument<String>("pkg") ?: ""
                            val intent = packageManager.getLaunchIntentForPackage(pkg)
                            if (intent != null) startActivity(intent)
                            result.success(intent != null)
                        }
                        "downloadsSize" -> result.success(StoreCore.downloadsSize(this))
                        "clearDownloads" -> result.success(StoreCore.clearDownloads(this))
                        "deviceInfo" -> result.success(
                            mapOf(
                                "manufacturer" to Build.MANUFACTURER,
                                "brand" to Build.BRAND,
                                "model" to Build.MODEL,
                                "os" to "Android ${Build.VERSION.RELEASE}",
                                "sdk" to Build.VERSION.SDK_INT,
                                "rom" to Build.DISPLAY,
                            )
                        )
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("STORE", e.message, null)
                }
            }
    }

    override fun onResume() {
        super.onResume()
        StoreCore.isForeground = true
    }

    override fun onPause() {
        StoreCore.isForeground = false
        super.onPause()
    }
}
