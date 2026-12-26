package com.nadeem.baqty

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPermission: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (QuotaCore.prefs(this).getBoolean(QuotaCore.KEY_COUNTING, true)) {
            QuotaCore.startService(this)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "baqty/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "state" -> result.success(QuotaCore.stateMap(this))
                    // نبضة من الواجهة: لو الخدمة واقفة (ColorOS بيوقفها) الأرقام
                    // لسه بتتحرك والتطبيق مفتوح، مش تفضل صفر.
                    "tick" -> Thread {
                        try {
                            QuotaCore.tick(this)
                        } catch (e: Exception) {
                        }
                        runOnUiThread { result.success(true) }
                    }.start()
                    "setQuota" -> {
                        val bytes = (call.argument<Number>("bytes") ?: 0).toLong()
                        val remain = (call.argument<Number>("remain") ?: -1).toLong()
                        QuotaCore.setQuotaStart(
                            this,
                            if (bytes < 0) 0 else bytes,
                            remain
                        )
                        result.success(true)
                    }
                    "addNetwork" -> {
                        QuotaCore.addNetwork(
                            this,
                            call.argument<String>("ssid") ?: "",
                            call.argument<String>("bssid") ?: ""
                        )
                        result.success(true)
                    }
                    "removeNetwork" -> {
                        QuotaCore.removeNetwork(this, call.argument<String>("ssid") ?: "")
                        result.success(true)
                    }
                    "setCounting" -> {
                        QuotaCore.setCounting(this, call.argument<Boolean>("on") ?: true)
                        result.success(true)
                    }
                    "setRenewDay" -> {
                        val day = (call.argument<Number>("day") ?: 0).toInt()
                        QuotaCore.setRenewDay(this, day)
                        result.success(true)
                    }
                    "resetMonth" -> {
                        QuotaCore.resetMonth(this)
                        result.success(true)
                    }
                    "setOnboarded" -> {
                        QuotaCore.prefs(this).edit().putBoolean(QuotaCore.KEY_ONBOARDED, true).apply()
                        result.success(true)
                    }
                    "openUsageAccess" -> {
                        openUsageAccess()
                        result.success(true)
                    }
                    "openWifi" -> {
                        openWifi()
                        result.success(true)
                    }
                    "registerRouter" -> {
                        Thread {
                            val ok = QuotaCore.registerRouter(this)
                            runOnUiThread { result.success(ok) }
                        }.start()
                    }
                    "clearRouter" -> {
                        QuotaCore.clearRouter(this)
                        result.success(true)
                    }
                    "probeNow" -> {
                        Thread {
                            val ip = QuotaCore.gatewayIp(this)
                            val ok = QuotaCore.probeRouter(ip, 2500)
                            runOnUiThread { result.success(ok) }
                        }.start()
                    }
                    "openLocationSettings" -> {
                        openLocationSettings()
                        result.success(true)
                    }
                    "openBattery" -> {
                        openBattery()
                        result.success(true)
                    }
                    "openAppSettings" -> {
                        openAppSettings()
                        result.success(true)
                    }
                    "requestPermissions" -> askPermissions(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun openUsageAccess() {
        try {
            val i = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (e: Exception) {
        }
    }

    private fun openWifi() {
        try {
            val i = if (Build.VERSION.SDK_INT >= 29) {
                Intent(Settings.Panel.ACTION_WIFI)
            } else {
                Intent(Settings.ACTION_WIFI_SETTINGS)
            }
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (e: Exception) {
            try {
                val i = Intent(Settings.ACTION_WIFI_SETTINGS)
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(i)
            } catch (e2: Exception) {
            }
        }
    }

    private fun openLocationSettings() {
        try {
            val i = Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (e: Exception) {
        }
    }

    private fun openBattery() {
        try {
            val i = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (e: Exception) {
            openAppSettings()
        }
    }

    private fun openAppSettings() {
        try {
            val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            i.data = Uri.parse("package:$packageName")
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(i)
        } catch (e: Exception) {
        }
    }

    private fun askPermissions(result: MethodChannel.Result) {
        val wanted = ArrayList<String>()
        if (Build.VERSION.SDK_INT >= 33) {
            // أندرويد ١٣+ : الأجهزة القريبة بس، من غير أي إذن موقع.
            if (!QuotaCore.hasNearbyWifi(this)) {
                wanted.add(Manifest.permission.NEARBY_WIFI_DEVICES)
            }
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                wanted.add(Manifest.permission.POST_NOTIFICATIONS)
            }
        } else if (!QuotaCore.hasLocation(this)) {
            // أندرويد ١٢ وأقدم: مفيش بديل غير إذن الموقع.
            wanted.add(Manifest.permission.ACCESS_FINE_LOCATION)
            wanted.add(Manifest.permission.ACCESS_COARSE_LOCATION)
        }
        if (wanted.isEmpty()) {
            result.success(true)
            return
        }
        if (pendingPermission != null) {
            result.success(false)
            return
        }
        pendingPermission = result
        requestPermissions(wanted.toTypedArray(), REQ_PERMS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_PERMS) return
        val r = pendingPermission
        pendingPermission = null
        r?.success(QuotaCore.hasLocation(this))
    }

    companion object {
        private const val REQ_PERMS = 7101
    }
}
