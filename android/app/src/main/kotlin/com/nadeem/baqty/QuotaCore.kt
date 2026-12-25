package com.nadeem.baqty

import android.Manifest
import android.app.AppOpsManager
import android.app.usage.NetworkStatsManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.location.LocationManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Process
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

data class WifiState(
    val connected: Boolean,
    val nameKnown: Boolean,
    val ssid: String,
    val bssid: String
)

object QuotaCore {
    const val PREFS = "baqty"
    const val KEY_QUOTA = "quota_bytes"
    const val KEY_USED = "used_bytes"
    const val KEY_MONTH = "month_key"
    const val KEY_LAST = "last_cum"
    const val KEY_COUNTING = "counting"
    const val KEY_NETS = "networks"
    const val KEY_NOTIFIED = "notified_month"
    const val KEY_ONBOARDED = "onboarded"
    const val KEY_LAST_AT = "last_at"
    const val KEY_DAILY = "daily"

    /** لو الخدمة اتأخرت أكتر من كده (النظام وقّفها) بنبدأ عدّ جديد بدل ما نحسب فترة مش متأكدين منها. */
    private const val MAX_GAP_MS = 10 * 60 * 1000L

    fun prefs(c: Context): SharedPreferences =
        c.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun monthKey(now: Long = System.currentTimeMillis()): String {
        val cal = Calendar.getInstance()
        cal.timeInMillis = now
        val y = cal.get(Calendar.YEAR)
        val m = cal.get(Calendar.MONTH) + 1
        return if (m < 10) "$y-0$m" else "$y-$m"
    }

    fun monthStart(now: Long = System.currentTimeMillis()): Long {
        val cal = Calendar.getInstance()
        cal.timeInMillis = now
        cal.set(Calendar.DAY_OF_MONTH, 1)
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    fun dayKey(now: Long): String {
        val cal = Calendar.getInstance()
        cal.timeInMillis = now
        return String.format(
            Locale.US,
            "%04d-%02d-%02d",
            cal.get(Calendar.YEAR),
            cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH)
        )
    }

    fun dailyJson(c: Context): JSONObject {
        return try {
            JSONObject(prefs(c).getString(KEY_DAILY, "{}"))
        } catch (e: Exception) {
            JSONObject()
        }
    }

    /** بيضيف بايتات النهاردة في سجل الأيام (عشان الرسم البياني بعدين). */
    fun addDaily(c: Context, bytes: Long, now: Long) {
        if (bytes <= 0L) return
        val o = dailyJson(c)
        val k = dayKey(now)
        o.put(k, o.optLong(k, 0L) + bytes)
        val cutoffKey = dayKey(now - 70L * 24L * 60L * 60L * 1000L)
        val drop = ArrayList<String>()
        val it = o.keys()
        while (it.hasNext()) {
            val key = it.next()
            if (key < cutoffKey) drop.add(key)
        }
        for (d in drop) o.remove(d)
        prefs(c).edit().putString(KEY_DAILY, o.toString()).apply()
    }

    fun ensureMonth(c: Context) {
        val p = prefs(c)
        val k = monthKey()
        if (p.getString(KEY_MONTH, "") != k) {
            p.edit()
                .putString(KEY_MONTH, k)
                .putLong(KEY_USED, 0L)
                .putLong(KEY_LAST, -1L)
                .putString(KEY_NOTIFIED, "")
                .apply()
        }
    }

    fun hasUsageAccess(c: Context): Boolean {
        return try {
            val appOps = c.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val uid = Process.myUid()
            val mode: Int = if (Build.VERSION.SDK_INT >= 29) {
                appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, uid, c.packageName)
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, uid, c.packageName)
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (e: Exception) {
            false
        }
    }

    fun hasLocation(c: Context): Boolean {
        return try {
            c.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
                PackageManager.PERMISSION_GRANTED
        } catch (e: Exception) {
            false
        }
    }

    /** هل فيه اتصال واي فاي شغال دلوقتي؟ (من غير أي إذن) */
    fun isWifiTransportActive(c: Context): Boolean {
        try {
            val cm = c.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return false
            val net = cm.activeNetwork
            if (net != null) {
                val caps = cm.getNetworkCapabilities(net)
                if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return true
            }
            // لو فيه VPN، الشبكة النشطة بتبقى الـ VPN نفسها؛ بندور على أي شبكة واي فاي متصلة.
            @Suppress("DEPRECATION")
            val all = cm.allNetworks
            if (all != null) {
                for (n in all) {
                    val caps = cm.getNetworkCapabilities(n) ?: continue
                    if (caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return true
                }
            }
        } catch (e: Exception) {
        }
        return false
    }

    /** هل خدمات الموقع مفتوحة على مستوى النظام؟ (أندرويد بيحتاجها عشان يدينا اسم الشبكة) */
    fun locationServicesOn(c: Context): Boolean {
        return try {
            val lm = c.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                ?: return false
            if (Build.VERSION.SDK_INT >= 28) {
                lm.isLocationEnabled
            } else {
                @Suppress("DEPRECATION")
                lm.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
                    lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
            }
        } catch (e: Exception) {
            false
        }
    }

    fun hasNearbyWifi(c: Context): Boolean {
        if (Build.VERSION.SDK_INT < 33) return true
        return try {
            c.checkSelfPermission(Manifest.permission.NEARBY_WIFI_DEVICES) ==
                PackageManager.PERMISSION_GRANTED
        } catch (e: Exception) {
            false
        }
    }

    /**
     * الإذن المطلوب فعلاً على إصدار أندرويد ده عشان نقرا اسم الشبكة.
     * "nearby" على أندرويد ١٣+، و"location" على ١٢ وأقدم، و"none" لو ممنوح.
     */
    fun requiredWifiPermission(c: Context): String {
        return if (Build.VERSION.SDK_INT >= 33) {
            if (hasNearbyWifi(c)) "none" else "nearby"
        } else {
            if (hasLocation(c)) "none" else "location"
        }
    }

    private fun readable(ssid: String, bssid: String): Boolean {
        return ssid.isNotEmpty() && ssid != "<unknown ssid>" && ssid != "0x" &&
            bssid.isNotEmpty() && bssid != "02:00:00:00:00:00"
    }

    /**
     * بيقرا حالة الواي فاي. بيفرّق بين "مش متصل" و"متصل بس مش قادرين نقرا الاسم"
     * عشان الواجهة تقول للمستخدم السبب الحقيقي.
     */
    fun wifiInfo(c: Context): WifiState {
        val connected = isWifiTransportActive(c)
        var ssid = ""
        var bssid = ""

        // الطريقة الحديثة الأول (أندرويد 10+): NetworkCapabilities.transportInfo
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                val cm = c.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                val net = cm?.activeNetwork
                val caps = if (cm != null && net != null) cm.getNetworkCapabilities(net) else null
                val ti = caps?.transportInfo
                if (ti is WifiInfo) {
                    val s1 = (ti.ssid ?: "").trim('"')
                    val b1 = ti.bssid ?: ""
                    if (readable(s1, b1)) {
                        ssid = s1
                        bssid = b1
                    }
                }
            } catch (e: Exception) {
            }
        }

        // وبعدها الطريقة القديمة كخطة بديلة
        if (!readable(ssid, bssid)) {
            try {
                val wm = c.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                @Suppress("DEPRECATION")
                val info = wm?.connectionInfo
                if (info != null) {
                    @Suppress("DEPRECATION")
                    val s2 = (info.ssid ?: "").trim('"')
                    @Suppress("DEPRECATION")
                    val b2 = info.bssid ?: ""
                    if (readable(s2, b2)) {
                        ssid = s2
                        bssid = b2
                    }
                }
            } catch (e: Exception) {
            }
        }

        val known = readable(ssid, bssid)
        return WifiState(
            connected = connected,
            nameKnown = known,
            ssid = if (known) ssid else "",
            bssid = if (known) bssid else ""
        )
    }

    /** إجمالي بايتات الواي فاي للجهاز من بداية الشهر لحد دلوقتي، أو -1 لو مفيش إذن. */
    fun wifiBytesSince(c: Context, start: Long): Long {
        if (!hasUsageAccess(c)) return -1L
        return try {
            val nsm = c.getSystemService(Context.NETWORK_STATS_SERVICE) as? NetworkStatsManager
                ?: return -1L
            val end = System.currentTimeMillis()
            if (end <= start) return 0L
            // querySummaryForDevice بترجع Bucket فيه rx/tx، مش رقم.
            val bucket = nsm.querySummaryForDevice(ConnectivityManager.TYPE_WIFI, null, start, end)
                ?: return -1L
            bucket.rxBytes + bucket.txBytes
        } catch (e: Exception) {
            -1L
        }
    }

    fun networksArray(c: Context): JSONArray {
        return try {
            JSONArray(prefs(c).getString(KEY_NETS, "[]"))
        } catch (e: Exception) {
            JSONArray()
        }
    }

    fun addNetwork(c: Context, ssidIn: String, bssidIn: String) {
        val ssid = ssidIn.trim()
        val bssid = bssidIn.trim().uppercase()
        if (ssid.isEmpty() && bssid.isEmpty()) return
        val arr = networksArray(c)
        val out = JSONArray()
        var replaced = false
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val s = o.optString("ssid", "")
            if (!replaced && ssid.isNotEmpty() && s.equals(ssid, ignoreCase = true)) {
                val n = JSONObject()
                n.put("ssid", ssid)
                n.put("bssid", bssid)
                out.put(n)
                replaced = true
            } else {
                out.put(o)
            }
        }
        if (!replaced) {
            val n = JSONObject()
            n.put("ssid", ssid)
            n.put("bssid", bssid)
            out.put(n)
        }
        prefs(c).edit().putString(KEY_NETS, out.toString()).apply()
    }

    fun removeNetwork(c: Context, ssidIn: String) {
        val ssid = ssidIn.trim()
        val arr = networksArray(c)
        val out = JSONArray()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            if (o.optString("ssid", "").equals(ssid, ignoreCase = true)) continue
            out.put(o)
        }
        prefs(c).edit().putString(KEY_NETS, out.toString()).apply()
    }

    fun isHome(c: Context, ssid: String, bssid: String): Boolean {
        if (ssid.isEmpty() && bssid.isEmpty()) return false
        val arr = networksArray(c)
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val s = o.optString("ssid", "")
            val b = o.optString("bssid", "")
            if (ssid.isNotEmpty() && s.isNotEmpty() && s.equals(ssid, ignoreCase = true)) return true
            if (bssid.isNotEmpty() && b.isNotEmpty() && b.equals(bssid, ignoreCase = true)) return true
        }
        return false
    }

    /**
     * نبضة العدّ. بترجع true لو التليفون دلوقتي على شبكة البيت.
     *
     * الفكرة: بنقرا عدّاد الواي فاي التراكمي للجهاز من أول الشهر، وبنحسب الفرق بين
     * القراية دي والقراية اللي قبلها — بس لو التليفون كان على شبكة البيت في القرايتين.
     * أول ما يفصل (أو يروح شبكة تانية أو داتا) بنرمي نقطة البداية، فأي بايتات على
     * شبكة تانية أو على الموبايل داتا مبتتحسبش أبدا. ولما يرجع لشبكة البيت بنبدأ
     * نقطة جديدة من غير ما نضيف حاجة، فمفيش عدّ مزدوج ولا فترة مش محسوبة.
     */
    fun tick(c: Context): Boolean {
        ensureMonth(c)
        val p = prefs(c)
        val now = System.currentTimeMillis()
        val w = wifiInfo(c)
        val home = isHome(c, w.ssid, w.bssid)

        if (!p.getBoolean(KEY_COUNTING, true)) {
            p.edit().putLong(KEY_LAST, -1L).putLong(KEY_LAST_AT, now).apply()
            return home
        }

        val cum = wifiBytesSince(c, monthStart())
        if (cum < 0L) {
            p.edit().putLong(KEY_LAST_AT, now).apply()
            return home
        }

        if (home) {
            val last = p.getLong(KEY_LAST, -1L)
            val lastAt = p.getLong(KEY_LAST_AT, 0L)
            val fresh = lastAt > 0L && (now - lastAt) <= MAX_GAP_MS
            var used = p.getLong(KEY_USED, 0L)
            var delta = 0L
            if (fresh && last in 0..cum) delta = cum - last
            if (delta > 0L) {
                used += delta
                addDaily(c, delta, now)
            }
            p.edit()
                .putLong(KEY_USED, used)
                .putLong(KEY_LAST, cum)
                .putLong(KEY_LAST_AT, now)
                .apply()
        } else {
            // مش على شبكة البيت: بنصفّر نقطة البداية، فمفيش أي بايت من بره هيتحسب.
            p.edit().putLong(KEY_LAST, -1L).putLong(KEY_LAST_AT, now).apply()
        }
        return home
    }

    fun setQuota(c: Context, bytes: Long) {
        prefs(c).edit().putLong(KEY_QUOTA, bytes).apply()
    }

    fun setCounting(c: Context, on: Boolean) {
        prefs(c).edit().putBoolean(KEY_COUNTING, on).putLong(KEY_LAST, -1L).apply()
        if (on) startService(c) else stopService(c)
    }

    fun resetMonth(c: Context) {
        val p = prefs(c)
        p.edit()
            .putString(KEY_DAILY, "{}")
            .putLong(KEY_USED, 0L)
            .putLong(KEY_LAST, -1L)
            .putLong(KEY_LAST_AT, 0L)
            .putString(KEY_MONTH, monthKey())
            .putString(KEY_NOTIFIED, "")
            .apply()
    }

    fun startService(c: Context) {
        try {
            val i = Intent(c, QuotaService::class.java)
            c.startForegroundService(i)
        } catch (e: Exception) {
        }
    }

    fun stopService(c: Context) {
        try {
            c.stopService(Intent(c, QuotaService::class.java))
        } catch (e: Exception) {
        }
    }

    fun stateMap(c: Context): Map<String, Any?> {
        ensureMonth(c)
        val p = prefs(c)
        val w = wifiInfo(c)
        val nets = ArrayList<Map<String, String>>()
        val arr = networksArray(c)
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            nets.add(mapOf("ssid" to o.optString("ssid", ""), "bssid" to o.optString("bssid", "")))
        }
        val nowMs = System.currentTimeMillis()
        val daily = dailyJson(c)
        val dailyList = ArrayList<Map<String, Any?>>()
        val monthPrefix = monthKey(nowMs) + "-"
        val todayK = dayKey(nowMs)
        val weekStartKey = dayKey(nowMs - 6L * 24L * 60L * 60L * 1000L)
        var todayBytes = 0L
        var weekBytes = 0L
        val dk = daily.keys()
        while (dk.hasNext()) {
            val k = dk.next()
            val v = daily.optLong(k, 0L)
            if (k.startsWith(monthPrefix)) {
                dailyList.add(mapOf("date" to k, "bytes" to v))
            }
            if (k == todayK) todayBytes = v
            if (k >= weekStartKey && k <= todayK) weekBytes += v
        }
        return mapOf(
            "usedBytes" to p.getLong(KEY_USED, 0L),
            "todayBytes" to todayBytes,
            "weekBytes" to weekBytes,
            "daily" to dailyList,
            "quotaBytes" to p.getLong(KEY_QUOTA, 0L),
            "counting" to p.getBoolean(KEY_COUNTING, true),
            "usageAccess" to hasUsageAccess(c),
            "locationGranted" to hasLocation(c),
            "onboarded" to p.getBoolean(KEY_ONBOARDED, false),
            "ssid" to w.ssid,
            "bssid" to w.bssid,
            "wifiConnected" to w.connected,
            "nameKnown" to w.nameKnown,
            "locationEnabled" to locationServicesOn(c),
            "sdkInt" to Build.VERSION.SDK_INT,
            "requiredPermission" to requiredWifiPermission(c),
            "nearbyGranted" to hasNearbyWifi(c),
            "isHome" to isHome(c, w.ssid, w.bssid),
            "networks" to nets,
            "now" to nowMs
        )
    }
}
