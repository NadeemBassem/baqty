package com.nadeem.baqty

import android.Manifest
import android.app.AppOpsManager
import android.app.usage.NetworkStats
import android.app.usage.NetworkStatsManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.location.LocationManager
import android.net.NetworkCapabilities
import android.net.TrafficStats
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Process
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.Inet4Address
import java.net.URL
import java.security.MessageDigest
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
    // يوم التجديد في الشهر (١..٣١)، و٠ معناها مش محدد فنحسب بالشهر الميلادي.
    const val KEY_RENEW_DAY = "renew_day"
    // مفتاح الدورة الحالية (تاريخ أول يوم فيها) — بيتغيّر لما نبدأ دورة جديدة.
    const val KEY_CYCLE = "cycle_key"
    const val KEY_LAST = "last_cum"
    const val KEY_COUNTING = "counting"
    const val KEY_NETS = "networks"
    const val KEY_NOTIFIED = "notified_month"
    const val KEY_ONBOARDED = "onboarded"
    const val KEY_ROUTER_HASH = "router_hash"
    const val KEY_ROUTER_TITLE = "router_title"
    const val KEY_ROUTER_IP = "router_ip"
    const val KEY_ROUTER_PORT = "router_port"
    const val KEY_ROUTER_MODEL = "router_model"

    // مصدر القراية الحالي: عدادات النظام (ns)، عدادات واجهة الواي فاي في النظام (sys)،
    // أو إجمالي الجهاز من TrafficStats (tr) كآخر حل.
    const val KEY_SRC = "src"
    const val KEY_LAST_SYS = "last_sys"
    const val KEY_LAST_TR = "last_tr"
    const val KEY_SRC_SINCE = "src_since"
    const val KEY_LAST_POS = "last_pos"
    // عدد مرات تغيّر شبكة الواي فاي (من الـ callback) — بنعرف بيه إذا كان العدّ اتقطع.
    const val KEY_NET_EV = "net_ev"
    const val KEY_LAST_EV = "last_ev"
    // اتأكدنا إن الشبكة الحالية هي شبكة البيت في الجلسة دي.
    const val KEY_HOME_SESSION = "home_session"
    // آخر نبضة من الخدمة نفسها — للتشخيص: هل الخدمة شغالة ولا واقفة؟
    const val KEY_SVC_AT = "svc_at"

    // آخر قراية وصلت من NetworkCallback مسجّل بـ FLAG_INCLUDE_LOCATION_INFO
    @Volatile var cbSsid: String = ""
    @Volatile var cbBssid: String = ""
    @Volatile var cbAt: Long = 0L

    // آخر قراية من WifiManager.getConnectionInfo مباشرة (للتشخيص)
    @Volatile var wmSsid: String = ""

    // كاش فحص الراوتر (البصمة)
    @Volatile var probeOk: Boolean = false
    @Volatile var probeCode: Int = 0
    @Volatile var probeServer: String = ""
    @Volatile var probeTitle: String = ""
    @Volatile var probeHash: String = ""
    @Volatile var probeGateway: String = ""
    @Volatile var probeAt: Long = 0L
    @Volatile var probeModel: String = ""
    @Volatile var probeRealm: String = ""
    @Volatile var probeSize: Int = 0
    @Volatile var probePort: Int = 0
    @Volatile var probeError: String = ""
    @Volatile private var probeBusy: Boolean = false
    @Volatile private var lastProbeStart: Long = 0L
    @Volatile var transportSsid: String = ""
    const val KEY_LAST_AT = "last_at"
    const val KEY_DAILY = "daily"
    // عدّاد النبضات ووقت آخر نبضة والفرق الأخير — للتشخيص.
    const val KEY_TICKS = "ticks"
    const val KEY_TICK_AT = "tick_at"
    const val KEY_LAST_DELTA = "last_delta"
    // بداية يدوية من نص الدورة: «باقي منها كام جيجا».
    const val KEY_MANUAL = "manual_start"
    const val KEY_MANUAL_AT = "manual_start_at"
    const val KEY_MANUAL_REMAIN = "manual_remain"

    /**
     * أقصى فترة بين قرايتين بنحسبها. طول ما مفيش تغيّر في شبكة الواي فاي بينهم،
     * الفرق بيتحسب كله — حتى لو النظام جمّد الخدمة ساعات (Doze / ColorOS).
     */
    private const val MAX_GAP_MS = 12 * 60 * 60 * 1000L

    /** لو المصدر الحالي مش بيرجّع أي زيادة للمدة دي، بنجرّب المصدر اللي بعده. */
    private const val STUCK_MS = 6 * 60 * 1000L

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

    /** يوم التجديد اللي اختاره (١..٣١)، أو ٠ لو مش محدد. */
    fun renewDay(c: Context): Int {
        val d = prefs(c).getInt(KEY_RENEW_DAY, 0)
        return if (d in 1..31) d else 0
    }

    fun setRenewDay(c: Context, day: Int) {
        val d = if (day in 1..31) day else 0
        prefs(c).edit().putInt(KEY_RENEW_DAY, d).apply()
        ensureCycle(c)
    }

    /**
     * أول لحظة في يوم التجديد في شهر معيّن. لو الشهر أقصر من اليوم المختار
     * (٣١ في شهر ٣٠ يوم، أو ٢٩/٣٠ في فبراير) بناخد آخر يوم في الشهر.
     */
    private fun renewAt(y: Int, m0: Int, day: Int): Long {
        val cal = Calendar.getInstance()
        cal.set(y, m0, 1, 0, 0, 0)
        cal.set(Calendar.MILLISECOND, 0)
        val last = cal.getActualMaximum(Calendar.DAY_OF_MONTH)
        cal.set(Calendar.DAY_OF_MONTH, if (day > last) last else day)
        return cal.timeInMillis
    }

    /** بداية الدورة اللي إحنا فيها دلوقتي. من غير تاريخ تجديد = أول الشهر الميلادي. */
    fun cycleStart(now: Long, day: Int): Long {
        if (day !in 1..31) return monthStart(now)
        val cal = Calendar.getInstance()
        cal.timeInMillis = now
        val y = cal.get(Calendar.YEAR)
        val m = cal.get(Calendar.MONTH)
        val thisMonth = renewAt(y, m, day)
        return if (now >= thisMonth) thisMonth else renewAt(y, m - 1, day)
    }

    fun cycleStart(c: Context): Long = cycleStart(System.currentTimeMillis(), renewDay(c))

    /** لحظة التجديد الجاية — يعني نهاية الدورة الحالية (مش داخلة فيها). */
    fun cycleEnd(now: Long, day: Int): Long {
        if (day !in 1..31) {
            val cal = Calendar.getInstance()
            cal.timeInMillis = monthStart(now)
            cal.add(Calendar.MONTH, 1)
            return cal.timeInMillis
        }
        val cal = Calendar.getInstance()
        cal.timeInMillis = cycleStart(now, day)
        return renewAt(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, day)
    }

    private fun daysBetween(fromMs: Long, toMs: Long): Int {
        val d = Math.round((toMs - fromMs).toDouble() / 86400000.0).toInt()
        return if (d < 1) 1 else d
    }

    /** عدد أيام الدورة كلها. */
    fun cycleDays(now: Long, day: Int): Int =
        daysBetween(cycleStart(now, day), cycleEnd(now, day))

    /** فاضل كام يوم لحد التجديد (النهاردة محسوب). */
    fun daysLeft(now: Long, day: Int): Int {
        val cal = Calendar.getInstance()
        cal.timeInMillis = now
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        return daysBetween(cal.timeInMillis, cycleEnd(now, day))
    }

    /** أول لحظة في النهاردة (بالساعة المحلية). */
    fun startOfToday(now: Long): Long {
        val cal = Calendar.getInstance()
        cal.timeInMillis = now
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

    /**
     * بيضمن إن إحنا على الدورة الصح: لو الدورة اتغيّرت (عدّى تاريخ التجديد)
     * بيصفّر المستهلك بس — سجل الأيام القديم بيفضل محفوظ للرسم البياني.
     */
    fun ensureCycle(c: Context) {
        val p = prefs(c)
        val day = if (p.getInt(KEY_RENEW_DAY, 0) in 1..31) p.getInt(KEY_RENEW_DAY, 0) else 0
        val k = dayKey(cycleStart(System.currentTimeMillis(), day))
        if (p.getString(KEY_CYCLE, "") != k) {
            p.edit()
                .putString(KEY_CYCLE, k)
                .putString(KEY_MONTH, monthKey())
                .putLong(KEY_USED, 0L)
                .putLong(KEY_LAST, -1L)
                .putLong(KEY_LAST_SYS, -1L)
                .putLong(KEY_LAST_TR, -1L)
                .putLong(KEY_LAST_POS, 0L)
                .putLong(KEY_SRC_SINCE, 0L)
                .putString(KEY_SRC, "")
                .putBoolean(KEY_MANUAL, false)
                .putLong(KEY_MANUAL_REMAIN, -1L)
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

        // المسار ١ (أندرويد ١٠+): NetworkCapabilities.transportInfo
        transportSsid = ""
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                val cm = c.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                val net = cm?.activeNetwork
                val caps = if (cm != null && net != null) cm.getNetworkCapabilities(net) else null
                val ti = caps?.transportInfo
                if (ti is WifiInfo) {
                    val s1 = (ti.ssid ?: "").trim('"')
                    val b1 = ti.bssid ?: ""
                    transportSsid = s1
                    if (readable(s1, b1)) {
                        ssid = s1
                        bssid = b1
                    }
                }
            } catch (e: Exception) {
            }
        }

        // المسار ٢: WifiManager.getConnectionInfo مباشرة
        wmSsid = ""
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
                    wmSsid = s2
                    if (readable(s2, b2)) {
                        ssid = s2
                        bssid = b2
                    }
                }
            } catch (e: Exception) {
            }
        }

        // المسار ٣: NetworkCallback مسجّل بـ FLAG_INCLUDE_LOCATION_INFO (بيحدّثه الـ service)
        if (!readable(ssid, bssid) && cbAt > 0L && (System.currentTimeMillis() - cbAt) < 180_000L) {
            if (readable(cbSsid, cbBssid)) {
                ssid = cbSsid
                bssid = cbBssid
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

    // ---------- مسار الراوتر (من غير أي إذن) ----------

    /** عنوان الراوتر (gateway) من LinkProperties، من غير أي إذن. */
    fun gatewayIp(c: Context): String {
        return try {
            val cm = c.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return ""
            val net = cm.activeNetwork ?: return ""
            val lp = cm.getLinkProperties(net) ?: return ""
            if (Build.VERSION.SDK_INT >= 30) {
                val dhcp = lp.dhcpServerAddress
                if (dhcp is Inet4Address) {
                    val h = dhcp.hostAddress
                    if (!h.isNullOrEmpty()) return h
                }
            }
            for (r in lp.routes) {
                if (r.isDefaultRoute) {
                    val g = r.gateway
                    if (g is Inet4Address) {
                        val h = g.hostAddress
                        if (!h.isNullOrEmpty()) return h
                    }
                }
            }
            ""
        } catch (e: Exception) {
            ""
        }
    }

    private fun readBody(conn: HttpURLConnection, max: Int): String {
        return try {
            val stream = if (conn.responseCode >= 400) conn.errorStream else conn.inputStream
            if (stream == null) return ""
            stream.use { input ->
                val buf = ByteArray(4096)
                val sb = StringBuilder()
                var total = 0
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    total += n
                    sb.append(String(buf, 0, n, Charsets.UTF_8))
                    if (total >= max) break
                }
                sb.toString()
            }
        } catch (e: Exception) {
            ""
        }
    }

    private fun sha1(text: String): String {
        return try {
            val md = MessageDigest.getInstance("SHA-1")
            val bytes = md.digest(text.toByteArray(Charsets.UTF_8))
            val sb = StringBuilder()
            for (b in bytes) sb.append(String.format(Locale.US, "%02x", b))
            sb.toString()
        } catch (e: Exception) {
            ""
        }
    }

    /** مسار الريدايركت من غير أي كويري/توكن، ولو مش مسار بسيط بنرجّع فاضي. */
    private fun cleanLocation(loc: String): String {
        var p = loc.trim()
        val schemeIdx = p.indexOf("://")
        if (schemeIdx >= 0) {
            val slash = p.indexOf('/', schemeIdx + 3)
            p = if (slash >= 0) p.substring(slash) else "/"
        }
        val q = p.indexOf('?')
        if (q >= 0) p = p.substring(0, q)
        val hash = p.indexOf('#')
        if (hash >= 0) p = p.substring(0, hash)
        if (p.isEmpty()) return "/"
        if (!p.startsWith("/")) p = "/" + p
        if (p.length > 80) return ""
        if (!Regex("^/[A-Za-z0-9_\\-./]*$").matches(p)) return ""
        return p
    }

    private fun realmOf(header: String): String {
        val m = Regex("realm=\"([^\"]*)\"").find(header)
        return if (m != null) m.groupValues[1].trim() else header.trim()
    }

    /** اسم الموديل لو ظاهر في صفحة الراوتر (حاجة ثابتة، بتفرّق الراوترات عن بعض). */
    private fun modelOf(body: String): String {
        val patterns = listOf(
            Regex("(DN\\d{4}[A-Z0-9\\-]*)", RegexOption.IGNORE_CASE),
            Regex("(HG\\d{4}[A-Z0-9\\-]*)", RegexOption.IGNORE_CASE),
            Regex("(EG\\d{4}[A-Z0-9\\-]*)", RegexOption.IGNORE_CASE),
            Regex("(EchoLife\\s*[A-Z0-9\\-]*)", RegexOption.IGNORE_CASE),
            Regex("(Huawei|ZTE|TP-?Link|D-?Link|Netgear|Tenda|MERCURY)", RegexOption.IGNORE_CASE)
        )
        for (p in patterns) {
            val m = p.find(body)
            if (m != null) return m.groupValues[1].trim().uppercase()
        }
        return ""
    }

    /** بيجرّب البورتات المعتادة (80 و8080) على المسار الجذري. */
    fun probeRouter(ip: String, timeoutMs: Int): Boolean {
        // فحص واحد بس في نفس الوقت، وبحد أدنى ١٠ ثواني بين كل فحص والتاني.
        val nowMs = System.currentTimeMillis()
        if (probeBusy) return probeOk
        if (lastProbeStart > 0L && (nowMs - lastProbeStart) < 10_000L) return probeOk
        probeBusy = true
        lastProbeStart = nowMs
        try {
            return probeRouterInner(ip, timeoutMs)
        } finally {
            probeBusy = false
        }
    }

    private fun probeRouterInner(ip: String, timeoutMs: Int): Boolean {
        probeGateway = ip
        probeAt = System.currentTimeMillis()
        probeHash = ""
        probeOk = false
        probeCode = 0
        probeServer = ""
        probeTitle = ""
        probeModel = ""
        probeRealm = ""
        probeSize = 0
        probePort = 0
        probeError = ""
        if (ip.isEmpty()) return false
        if (!privateIp(ip)) {
            probeError = "gateway مش عنوان محلي: " + ip
            return false
        }
        for (port in intArrayOf(80, 8080, 443, 8443)) {
            if (probeOne(ip, port, timeoutMs)) return true
        }
        return false
    }

    private fun privateIp(ip: String): Boolean {
        val parts = ip.split(".")
        if (parts.size != 4) return false
        val a = parts[0].toIntOrNull() ?: return false
        val b = parts[1].toIntOrNull() ?: return false
        if (a == 10) return true
        if (a == 192 && b == 168) return true
        if (a == 172 && b in 16..31) return true
        if (a == 127) return true
        if (a == 169 && b == 254) return true
        return false
    }

    // اتصال محلي بصفحة الراوتر بس. الشهادة مش متحققة واسم المضيف مش متحقق،
    // يعني مفيش أي ضمان أمان في الاتصال ده — ومفيش أي بيانات بتطلع بره الشبكة المحلية.
    private fun insecureTrust(): javax.net.ssl.SSLSocketFactory {
        val tm = object : javax.net.ssl.X509TrustManager {
            override fun checkClientTrusted(
                chain: Array<java.security.cert.X509Certificate>?,
                authType: String?
            ) {
            }

            override fun checkServerTrusted(
                chain: Array<java.security.cert.X509Certificate>?,
                authType: String?
            ) {
            }

            override fun getAcceptedIssuers(): Array<java.security.cert.X509Certificate> =
                arrayOf()
        }
        val ctx = javax.net.ssl.SSLContext.getInstance("TLS")
        ctx.init(null, arrayOf<javax.net.ssl.TrustManager>(tm), java.security.SecureRandom())
        return ctx.socketFactory
    }

    private fun probeOne(ip: String, port: Int, timeoutMs: Int): Boolean {
        val https = port == 443 || port == 8443
        val scheme = if (https) "https" else "http"
        var conn: HttpURLConnection? = null
        try {
            val url = URL(scheme + "://" + ip + ":" + port + "/")
            conn = url.openConnection() as HttpURLConnection
            if (conn is javax.net.ssl.HttpsURLConnection) {
                conn.sslSocketFactory = insecureTrust()
                conn.hostnameVerifier = javax.net.ssl.HostnameVerifier { _, _ -> true }
            }
            conn.connectTimeout = timeoutMs
            conn.readTimeout = timeoutMs
            conn.instanceFollowRedirects = false
            conn.requestMethod = "GET"
            // User-Agent عام لمتصفح كروم موبايل، مفيهوش أي معرف شخصي ولا اسم جهاز.
            conn.setRequestProperty(
                "User-Agent",
                "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) " +
                    "Chrome/120.0 Mobile Safari/537.36"
            )
            conn.setRequestProperty("Accept", "text/html,application/xhtml+xml,*/*")
            val code = conn.responseCode
            val server = conn.getHeaderField("Server") ?: ""
            val auth = conn.getHeaderField("WWW-Authenticate") ?: ""
            var body = readBody(conn, 16000)
            var finalCode = code
            val loc = conn.getHeaderField("Location") ?: ""
            if (code in 300..399 && loc.isNotEmpty()) {
                val path = cleanLocation(loc)
                if (path.isNotEmpty()) {
                    var conn2: HttpURLConnection? = null
                    try {
                        conn2 = URL(scheme + "://" + ip + ":" + port + path)
                            .openConnection() as HttpURLConnection
                        if (conn2 is javax.net.ssl.HttpsURLConnection) {
                            conn2.sslSocketFactory = insecureTrust()
                            conn2.hostnameVerifier =
                                javax.net.ssl.HostnameVerifier { _, _ -> true }
                        }
                        conn2.connectTimeout = timeoutMs
                        conn2.readTimeout = timeoutMs
                        conn2.instanceFollowRedirects = false
                        conn2.requestMethod = "GET"
                        // User-Agent عام لمتصفح كروم موبايل، مفيهوش أي معرف شخصي ولا اسم جهاز.
                        conn2.setRequestProperty(
                            "User-Agent",
                            "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) " +
                                "Chrome/120.0 Mobile Safari/537.36"
                        )
                        finalCode = conn2.responseCode
                        val b2 = readBody(conn2, 16000)
                        if (b2.isNotEmpty()) body = b2
                    } catch (e: Exception) {
                    } finally {
                        try {
                            conn2?.disconnect()
                        } catch (e: Exception) {
                        }
                    }
                }
            }
            val titleRaw = Regex(
                "<title[^>]*>(.*?)</title>",
                setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
            ).find(body)?.groupValues?.get(1) ?: ""
            val title = titleRaw.replace(Regex("\\s+"), " ").trim()
            val model = modelOf(body)
            val realm = realmOf(auth)
            probePort = port
            probeCode = code
            probeServer = server
            probeTitle = title
            probeModel = model
            probeRealm = realm
            probeSize = body.length
            probeError = ""
            probeHash = sha1(
                code.toString() + "|" + finalCode + "|" + server + "|" + title + "|" +
                    realm + "|" + model
            )
            probeOk = probeHash.isNotEmpty()
            return probeOk
        } catch (e: Exception) {
            probeCode = -1
            probePort = port
            probeError = e.javaClass.simpleName + ": " + (e.message ?: "")
            return false
        } finally {
            try {
                conn?.disconnect()
            } catch (e: Exception) {
            }
        }
    }

    /** بيسجّل راوتر البيت الحالي كبصمة. لازم المستخدم يكون في البيت. */
    fun registerRouter(c: Context): Boolean {
        val ip = gatewayIp(c)
        if (ip.isEmpty()) return false
        if (!probeRouter(ip, 2500)) return false
        prefs(c).edit()
            .putString(KEY_ROUTER_HASH, probeHash)
            .putString(KEY_ROUTER_TITLE, probeTitle)
            .putString(KEY_ROUTER_IP, ip)
            .putString(KEY_ROUTER_MODEL, probeModel)
            .putInt(KEY_ROUTER_PORT, probePort)
            .apply()
        return true
    }

    fun clearRouter(c: Context) {
        prefs(c).edit()
            .remove(KEY_ROUTER_HASH)
            .remove(KEY_ROUTER_TITLE)
            .remove(KEY_ROUTER_IP)
            .remove(KEY_ROUTER_MODEL)
            .remove(KEY_ROUTER_PORT)
            .apply()
    }

    fun routerRegistered(c: Context): Boolean {
        val h = prefs(c).getString(KEY_ROUTER_HASH, "") ?: ""
        return h.isNotEmpty()
    }

    /**
     * مطابقة الراوتر من غير شبكة (فمش بتوقف خيط الواجهة).
     *
     * الفحص بيحصل في الخلفية كل شوية، وبين فحص وفحص بنعتمد على آخر تأكيد في نفس
     * جلسة الواي فاي — عشان العدّ ميقفش لمجرد إن آخر فحص بقاله أكتر من ١٠ دقايق
     * (ده اللي كان بيخلي العدّاد يفضل صفر وهو على شبكة البيت).
     */
    fun routerCachedMatch(c: Context): Boolean {
        val p = prefs(c)
        val saved = p.getString(KEY_ROUTER_HASH, "") ?: ""
        if (saved.isEmpty()) return false
        val fresh = probeAt > 0L && (System.currentTimeMillis() - probeAt) < 600_000L
        if (fresh) {
            if (probeOk && probeHash == saved) {
                if (!p.getBoolean(KEY_HOME_SESSION, false)) {
                    p.edit().putBoolean(KEY_HOME_SESSION, true).apply()
                }
                return true
            }
            // فحص جديد برد ببصمة تانية: مش راوتر البيت.
            p.edit().putBoolean(KEY_HOME_SESSION, false).apply()
            return false
        }
        // مفيش فحص جديد (أو الفحص نفسه فشل): بنكمل على آخر تأكيد في الجلسة دي.
        return p.getBoolean(KEY_HOME_SESSION, false)
    }

    /** مطابقة حقيقية بفحص الراوتر (بتعمل شبكة، تُنادى من خيط الخلفية بس). */
    fun routerIsHome(c: Context, force: Boolean): Boolean {
        val saved = prefs(c).getString(KEY_ROUTER_HASH, "") ?: ""
        if (saved.isEmpty()) return false
        val now = System.currentTimeMillis()
        if (!force && probeAt > 0L && (now - probeAt) < 120_000L) {
            return probeOk && probeHash == saved
        }
        val ip = gatewayIp(c)
        if (ip.isEmpty()) {
            probeOk = false
            probeAt = now
            return false
        }
        probeRouter(ip, 2000)
        return probeOk && probeHash == saved
    }

    /** هل التليفون دلوقتي على شبكة البيت؟ اسم الشبكة الأول، وبعده بصمة الراوتر. */
    fun isHomeNow(c: Context, w: WifiState, allowProbe: Boolean): Boolean {
        if (!w.connected) return false
        if (w.nameKnown && isHome(c, w.ssid, w.bssid)) return true
        if (!routerRegistered(c)) return false
        return if (allowProbe) routerIsHome(c, false) else routerCachedMatch(c)
    }

    /** قراية خام من عدادات أندرويد: rx و tx ورسالة خطأ لو حصلت. */
    data class NetReading(val rx: Long, val tx: Long, val error: String) {
        val ok: Boolean get() = error.isEmpty()
        val total: Long get() = if (ok && rx >= 0 && tx >= 0) rx + tx else -1L
    }

    /**
     * استهلاك الواي فاي للجهاز كله من بداية الدورة لحد دلوقتي.
     * الواي فاي بس (TYPE_WIFI)، ومش بنجمع الموبايل داتا خالص.
     */
    fun wifiReading(c: Context, start: Long): NetReading {
        if (!hasUsageAccess(c)) return NetReading(-1L, -1L, "مفيش إذن الوصول للاستخدام")
        return try {
            val nsm = c.getSystemService(Context.NETWORK_STATS_SERVICE) as? NetworkStatsManager
                ?: return NetReading(-1L, -1L, "NetworkStatsManager مش موجود")
            val end = System.currentTimeMillis()
            if (end <= start) return NetReading(0L, 0L, "")
            // querySummaryForDevice بترجع Bucket فيه rx/tx، مش رقم.
            val bucket = nsm.querySummaryForDevice(ConnectivityManager.TYPE_WIFI, null, start, end)
                ?: return NetReading(-1L, -1L, "العداد رجع null")
            NetReading(bucket.rxBytes, bucket.txBytes, "")
        } catch (e: Exception) {
            NetReading(-1L, -1L, e.javaClass.simpleName + ": " + (e.message ?: ""))
        }
    }

    /** نفس القراية بس للتطبيق نفسه (uid) — للتشخيص بس. */
    fun uidWifiReading(c: Context, start: Long): NetReading {
        if (!hasUsageAccess(c)) return NetReading(-1L, -1L, "مفيش إذن الوصول للاستخدام")
        return try {
            val nsm = c.getSystemService(Context.NETWORK_STATS_SERVICE) as? NetworkStatsManager
                ?: return NetReading(-1L, -1L, "NetworkStatsManager مش موجود")
            val end = System.currentTimeMillis()
            if (end <= start) return NetReading(0L, 0L, "")
            val stats = nsm.queryDetailsForUid(
                ConnectivityManager.TYPE_WIFI,
                null,
                start,
                end,
                Process.myUid()
            ) ?: return NetReading(-1L, -1L, "queryDetailsForUid رجع null")
            var rx = 0L
            var tx = 0L
            val b = NetworkStats.Bucket()
            while (stats.hasNextBucket()) {
                stats.getNextBucket(b)
                rx += b.rxBytes
                tx += b.txBytes
            }
            stats.close()
            NetReading(rx, tx, "")
        } catch (e: Exception) {
            NetReading(-1L, -1L, e.javaClass.simpleName + ": " + (e.message ?: ""))
        }
    }

    fun wifiBytesSince(c: Context, start: Long): Long = wifiReading(c, start).total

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

    // ===== مصادر القراية =====

    /** مفتاح آخر قراية مخزّنة لكل مصدر. */
    private fun lastKey(src: String): String = when (src) {
        "sys" -> KEY_LAST_SYS
        "tr" -> KEY_LAST_TR
        else -> KEY_LAST
    }

    /** المصدر الشغال دلوقتي. الافتراضي عدادات النظام (أدق حاجة: واي فاي بس). */
    fun source(c: Context): String {
        val v = prefs(c).getString(KEY_SRC, "") ?: ""
        return if (v == "sys" || v == "tr") v else "ns"
    }

    private fun nextSource(src: String): String? = when (src) {
        "ns" -> "sys"
        "sys" -> "tr"
        else -> null
    }

    /**
     * عدادات الواي فاي من النظام نفسه (/sys/class/net) — واي فاي بس، من غير أي إذن.
     * بترجع -1 لو مفيش واجهة مقروءة (SELinux بيمنعها على بعض الأجهزة).
     */
    private fun sysfsReading(): Long {
        var total = -1L
        for (n in arrayOf("wlan0", "wlan1", "wlan2", "wifi0")) {
            val rx = readCounter("/sys/class/net/" + n + "/statistics/rx_bytes")
            val tx = readCounter("/sys/class/net/" + n + "/statistics/tx_bytes")
            if (rx >= 0L && tx >= 0L) {
                total = (if (total < 0L) 0L else total) + rx + tx
            }
        }
        return total
    }

    private fun readCounter(path: String): Long {
        return try {
            val f = java.io.File(path)
            if (!f.exists()) return -1L
            f.readText().trim().toLongOrNull() ?: -1L
        } catch (e: Exception) {
            -1L
        }
    }

    /**
     * إجمالي ترافيك الجهاز من عدادات أندرويد (من غير أي إذن). آخر حل: بيشمل
     * الموبايل داتا كمان، فبنستخدمه بس لو عدادات الواي فاي نفسها مش راجعة أرقام.
     */
    private fun trafficReading(): Long {
        return try {
            val rx = TrafficStats.getTotalRxBytes()
            val tx = TrafficStats.getTotalTxBytes()
            if (rx < 0L || tx < 0L) -1L else rx + tx
        } catch (e: Exception) {
            -1L
        }
    }

    /** بيقفل نقطة البداية (مش على شبكة البيت / العدّ متوقف) — مفيش بايت بيتحسب. */
    private fun park(p: SharedPreferences, now: Long, ev: Long) {
        p.edit()
            .putLong(KEY_LAST, -1L)
            .putLong(KEY_LAST_SYS, -1L)
            .putLong(KEY_LAST_TR, -1L)
            .putLong(KEY_LAST_AT, now)
            .putLong(KEY_LAST_EV, ev)
            .putLong(KEY_LAST_DELTA, 0L)
            .apply()
    }

    /** الخدمة بتناديها كل ما شبكة الواي فاي تتغيّر (وصل/فصل/شبكة جديدة). */
    fun noteNetworkEvent(c: Context) {
        val p = prefs(c)
        p.edit()
            .putLong(KEY_NET_EV, p.getLong(KEY_NET_EV, 0L) + 1L)
            .putBoolean(KEY_HOME_SESSION, false)
            .apply()
    }

    /**
     * نبضة العدّ. بترجع true لو التليفون دلوقتي على شبكة البيت.
     *
     * الفكرة: بنقرا عدّاد الواي فاي التراكمي، وبنحسب الفرق بين القراية دي واللي
     * قبلها — بس لو التليفون كان على شبكة البيت في القرايتين ومفيش تغيّر شبكة بينهم.
     * أول ما يفصل (أو يروح شبكة تانية أو داتا) بنرمي نقطة البداية، فأي بايتات على
     * شبكة تانية أو على الموبايل داتا مبتتحسبش أبدا.
     *
     * المصدر الأساسي عدادات أندرويد للواي فاي. لو مصدر مش بيرجّع أي زيادة ٦ دقايق
     * وهو في البيت، بنجرّب اللي بعده (عدادات النظام، وبعدها إجمالي الجهاز) عشان
     * العدّ يتحرك على أي تليفون، مش يفضل صفر.
     */
    @Synchronized
    fun tick(c: Context): Boolean {
        ensureCycle(c)
        val p = prefs(c)
        val now = System.currentTimeMillis()
        p.edit()
            .putLong(KEY_TICKS, p.getLong(KEY_TICKS, 0L) + 1L)
            .putLong(KEY_TICK_AT, now)
            .apply()

        val w = wifiInfo(c)
        val home = isHomeNow(c, w, false)
        val ev = p.getLong(KEY_NET_EV, 0L)

        if (!p.getBoolean(KEY_COUNTING, true) || !home) {
            if (!w.connected) p.edit().putBoolean(KEY_HOME_SESSION, false).apply()
            park(p, now, ev)
            return home
        }

        // بنقرا التلات مصادر كل نبضة (رخيصة)، عشان نقدر نقارنهم ونحوّل
        // على اللي بيرجّع أرقام فعلًا.
        val ns = wifiBytesSince(c, cycleStart(c))
        val sys = sysfsReading()
        val tr = trafficReading()
        val src = source(c)
        val cur = valueOf(src, ns, sys, tr)
        val last = p.getLong(lastKey(src), -1L)
        val lastAt = p.getLong(KEY_LAST_AT, 0L)
        val evThen = p.getLong(KEY_LAST_EV, -1L)
        val sameSession = lastAt > 0L && evThen == ev && (now - lastAt) <= MAX_GAP_MS

        var used = p.getLong(KEY_USED, 0L)
        var delta = 0L
        if (sameSession && cur >= 0L && last >= 0L && cur >= last) delta = cur - last
        if (delta > 0L) {
            used += delta
            addDaily(c, delta, now)
        }

        // المصدر الحالي مش بيرجّع أي زيادة؟ نشوف اللي بعده بيرجّع أرقام ولا لأ.
        var newSrc = src
        val sinceStored = p.getLong(KEY_SRC_SINCE, 0L)
        val srcSince = if (sinceStored > 0L) sinceStored else now
        val lastPos = p.getLong(KEY_LAST_POS, 0L)
        val base = if (lastPos > srcSince) lastPos else srcSince
        val stuck = cur < 0L || (delta <= 0L && (now - base) >= STUCK_MS)
        if (stuck) {
            val alt = nextSource(src)
            if (alt != null) {
                val altCur = valueOf(alt, ns, sys, tr)
                val altLast = p.getLong(lastKey(alt), -1L)
                val grew = altCur >= 0L && altLast >= 0L && altCur > altLast
                if (cur < 0L || grew) newSrc = alt
            }
        }

        val e = p.edit()
            .putLong(KEY_USED, used)
            .putLong(KEY_LAST, ns)
            .putLong(KEY_LAST_SYS, sys)
            .putLong(KEY_LAST_TR, tr)
            .putLong(KEY_LAST_AT, now)
            .putLong(KEY_LAST_EV, ev)
            .putLong(KEY_LAST_DELTA, delta)
            .putLong(KEY_SRC_SINCE, srcSince)
        if (newSrc != src) {
            e.putString(KEY_SRC, newSrc)
                .putLong(KEY_SRC_SINCE, now)
        }
        if (delta > 0L) e.putLong(KEY_LAST_POS, now)
        e.apply()
        return true
    }

    private fun valueOf(src: String, ns: Long, sys: Long, tr: Long): Long = when (src) {
        "sys" -> sys
        "tr" -> tr
        else -> ns
    }

    fun setQuota(c: Context, bytes: Long) {
        prefs(c).edit().putLong(KEY_QUOTA, bytes).apply()
    }

    /**
     * بيحفظ الباقة، ولو المستخدم كتب «باقي منها» بيبدأ العدّ من الرقم ده:
     * المستهلك = الباقة ناقص الباقي، وأول قراية بعد كده بتبقى نقطة الصفر
     * (بنرمي آخر قراية، فمفيش فرق قديم بيتحسب).
     */
    fun setQuotaStart(c: Context, quota: Long, remain: Long) {
        val q = if (quota < 0L) 0L else quota
        val p = prefs(c)
        if (q <= 0L || remain < 0L) {
            p.edit().putLong(KEY_QUOTA, q).apply()
            return
        }
        val r = if (remain > q) q else remain
        p.edit()
            .putLong(KEY_QUOTA, q)
            .putLong(KEY_USED, q - r)
            .putLong(KEY_LAST, -1L)
            .putLong(KEY_LAST_SYS, -1L)
            .putLong(KEY_LAST_TR, -1L)
            .putLong(KEY_LAST_POS, 0L)
            .putLong(KEY_LAST_AT, 0L)
            .putBoolean(KEY_MANUAL, true)
            .putLong(KEY_MANUAL_AT, System.currentTimeMillis())
            .putLong(KEY_MANUAL_REMAIN, r)
            .apply()
    }

    fun setCounting(c: Context, on: Boolean) {
        prefs(c).edit()
            .putBoolean(KEY_COUNTING, on)
            .putLong(KEY_LAST, -1L)
            .putLong(KEY_LAST_SYS, -1L)
            .putLong(KEY_LAST_TR, -1L)
            .apply()
        if (on) startService(c) else stopService(c)
    }

    fun resetMonth(c: Context) {
        val p = prefs(c)
        p.edit()
            .putString(KEY_DAILY, "{}")
            .putLong(KEY_USED, 0L)
            .putLong(KEY_LAST, -1L)
            .putLong(KEY_LAST_SYS, -1L)
            .putLong(KEY_LAST_TR, -1L)
            .putLong(KEY_LAST_POS, 0L)
            .putLong(KEY_SRC_SINCE, 0L)
            .putString(KEY_SRC, "")
            .putLong(KEY_LAST_AT, 0L)
            .putString(KEY_MONTH, monthKey())
            .putString(KEY_CYCLE, dayKey(cycleStart(c)))
            .putBoolean(KEY_MANUAL, false)
            .putLong(KEY_MANUAL_REMAIN, -1L)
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
        ensureCycle(c)
        val p = prefs(c)
        val w = wifiInfo(c)
        val nets = ArrayList<Map<String, String>>()
        val arr = networksArray(c)
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            nets.add(mapOf("ssid" to o.optString("ssid", ""), "bssid" to o.optString("bssid", "")))
        }
        val homeNow = isHomeNow(c, w, false)
        val nowMs = System.currentTimeMillis()
        val daily = dailyJson(c)
        val dailyList = ArrayList<Map<String, Any?>>()
        val rd = renewDay(c)
        val cStart = cycleStart(nowMs, rd)
        val cEnd = cycleEnd(nowMs, rd)
        val cDays = cycleDays(nowMs, rd)
        val dLeft = daysLeft(nowMs, rd)
        val cycleFrom = dayKey(cStart)
        val cycleTo = dayKey(cEnd - 1L)
        val raw = wifiReading(c, cStart)
        val rawUid = uidWifiReading(c, cStart)
        val rawToday = wifiReading(c, startOfToday(nowMs))
        val todayK = dayKey(nowMs)
        val weekStartKey = dayKey(nowMs - 6L * 24L * 60L * 60L * 1000L)
        var todayBytes = 0L
        var weekBytes = 0L
        val dk = daily.keys()
        while (dk.hasNext()) {
            val k = dk.next()
            val v = daily.optLong(k, 0L)
            if (k >= cycleFrom && k <= cycleTo) {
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
            "isHome" to homeNow,
            "homeViaRouter" to (!w.nameKnown && homeNow),
            "routerRegistered" to routerRegistered(c),
            "routerTitle" to (p.getString(KEY_ROUTER_TITLE, "") ?: ""),
            "gateway" to gatewayIp(c),
            "probeOk" to probeOk,
            "probeCode" to probeCode,
            "probeTitle" to probeTitle,
            "probeServer" to probeServer,
            "probeModel" to probeModel,
            "probeRealm" to probeRealm,
            "probeSize" to probeSize,
            "probePort" to probePort,
            "probeError" to probeError,
            "routerModel" to (p.getString(KEY_ROUTER_MODEL, "") ?: ""),
            "ssidTransport" to transportSsid,
            "ssidWifiManager" to wmSsid,
            "ssidCallback" to cbSsid,
            "networks" to nets,
            "renewDay" to rd,
            "cycleStart" to cStart,
            "cycleEnd" to cEnd,
            "cycleDays" to cDays,
            "daysLeft" to dLeft,
            "cycleDay" to (cDays - dLeft + 1),
            "rawRx" to raw.rx,
            "rawTx" to raw.tx,
            "rawError" to raw.error,
            "rawUidRx" to rawUid.rx,
            "rawUidTx" to rawUid.tx,
            "rawUidError" to rawUid.error,
            "todayRx" to rawToday.rx,
            "todayTx" to rawToday.tx,
            "todayError" to rawToday.error,
            "lastCum" to p.getLong(KEY_LAST, -1L),
            "lastDelta" to p.getLong(KEY_LAST_DELTA, -1L),
            "ticks" to p.getLong(KEY_TICKS, 0L),
            "lastTickAt" to p.getLong(KEY_TICK_AT, 0L),
            "elapsedRealtime" to android.os.SystemClock.elapsedRealtime(),
            "manualStart" to p.getBoolean(KEY_MANUAL, false),
            "manualStartAt" to p.getLong(KEY_MANUAL_AT, 0L),
            "manualRemain" to p.getLong(KEY_MANUAL_REMAIN, -1L),
            "src" to source(c),
            "netEvents" to p.getLong(KEY_NET_EV, 0L),
            "homeSession" to p.getBoolean(KEY_HOME_SESSION, false),
            "svcAt" to p.getLong(KEY_SVC_AT, 0L),
            "lastPosAt" to p.getLong(KEY_LAST_POS, 0L),
            "srcSince" to p.getLong(KEY_SRC_SINCE, 0L),
            "uid" to Process.myUid(),
            "packageName" to c.packageName,
            "now" to nowMs
        )
    }
}
