package com.nadeem.baqty

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder

class QuotaService : Service() {
    // العدّ بيقرا عدادات النظام اللي ممكن تاخد ثواني، فبيشتغل على خيط لوحده
    // مش على خيط الواجهة.
    private val thread = HandlerThread("baqty-count")
    private lateinit var worker: Handler
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var lastHome = false
    private var lastNotifText = ""
    private var lastPoke = 0L

    private val ticker = object : Runnable {
        override fun run() {
            try {
                step()
            } catch (e: Exception) {
            }
            worker.postDelayed(this, INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        thread.start()
        worker = Handler(thread.looper)
        try {
            createChannels()
            startForeground(NOTIF_ONGOING, buildOngoing(false))
        } catch (e: Exception) {
            // لو الإشعار الثابت اترفض لأي سبب، مش بنخلي الخدمة تقع وتعيد التشغيل.
        }
        registerNetwork()
    }

    // فحص الراوتر بيحصل مرة عند تشغيل الخدمة ومرة عند تغيّر الشبكة، أو بالزرار اليدوي.
    private val probeOnce = object : Runnable {
        override fun run() {
            try {
                if (QuotaCore.routerRegistered(this@QuotaService)) {
                    val ip = QuotaCore.gatewayIp(this@QuotaService)
                    if (ip.isNotEmpty()) QuotaCore.probeRouter(ip, 1500)
                }
            } catch (e: Exception) {
            }
            step()
            // لازم نرجّع العدّاد الدوري، وإلا العدّ بيقف بعد أول تكة (ده اللي كان بيخلي الرقم صفر).
            startTicker()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        worker.removeCallbacks(ticker)
        worker.removeCallbacks(probeOnce)
        worker.post(probeOnce)
        startTicker()
        return START_STICKY
    }

    private fun startTicker() {
        worker.removeCallbacks(ticker)
        worker.postDelayed(ticker, INTERVAL_MS)
    }

    override fun onDestroy() {
        worker.removeCallbacks(ticker)
        unregisterNetwork()
        thread.quitSafely()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /**
     * فحص الراوتر كل شوية في الخلفية. العدّ نفسه بيمشي على آخر تأكيد، بس الفحص
     * الدوري هو اللي بيكتشف لو بقينا على راوتر تاني.
     */
    private fun maybeProbe() {
        try {
            if (!QuotaCore.routerRegistered(this)) return
            val now = System.currentTimeMillis()
            if (now - QuotaCore.probeAt < 5 * 60 * 1000L) return
            if (!QuotaCore.isWifiTransportActive(this)) return
            val ip = QuotaCore.gatewayIp(this)
            if (ip.isNotEmpty()) QuotaCore.probeRouter(ip, 1500)
        } catch (e: Exception) {
        }
    }

    private fun step() {
        maybeProbe()
        val home = QuotaCore.tick(this)
        try {
            QuotaCore.prefs(this).edit()
                .putLong(QuotaCore.KEY_SVC_AT, System.currentTimeMillis())
                .apply()
        } catch (e: Exception) {
        }
        lastHome = home
        val text = statusText(home)
        if (text != lastNotifText) {
            lastNotifText = text
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(NOTIF_ONGOING, buildOngoing(home))
        }
        val p = QuotaCore.prefs(this)
        val quota = p.getLong(QuotaCore.KEY_QUOTA, 0L)
        val used = p.getLong(QuotaCore.KEY_USED, 0L)
        if (quota > 0 && used >= quota) {
            val mk = QuotaCore.monthKey()
            if (p.getString(QuotaCore.KEY_NOTIFIED, "") != mk) {
                p.edit().putString(QuotaCore.KEY_NOTIFIED, mk).apply()
                notifyExceeded()
            }
        }
    }

    private fun createChannels() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val ongoing = NotificationChannel(
            CH_ONGOING,
            "عدّاد الباقة",
            NotificationManager.IMPORTANCE_LOW
        )
        ongoing.description = "إشعار ثابت بيوضح استهلاكك على شبكة البيت"
        ongoing.setShowBadge(false)
        nm.createNotificationChannel(ongoing)

        val alert = NotificationChannel(
            CH_ALERT,
            "تحذير خلصت الباقة",
            NotificationManager.IMPORTANCE_HIGH
        )
        alert.description = "تحذير لما الباقة الشهرية تخلص"
        alert.enableVibration(true)
        nm.createNotificationChannel(alert)
    }

    private fun openIntent(): PendingIntent {
        val i = Intent(this, MainActivity::class.java)
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            this,
            0,
            i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun statusText(home: Boolean): String {
        val p = QuotaCore.prefs(this)
        val used = p.getLong(QuotaCore.KEY_USED, 0L)
        val quota = p.getLong(QuotaCore.KEY_QUOTA, 0L)
        val canRead = QuotaCore.hasUsageAccess(this)
        return when {
            quota <= 0L -> "اختار باقة الشهر عشان نبدأ نعدّ"
            !canRead -> "مستني إذن الوصول للاستخدام عشان نعدّ"
            used >= quota -> "خلصت الباقة. اضغط عشان تفصل الواي فاي"
            home -> "بيعدّ دلوقتي: ${gb(used)} من ${gb(quota)} جيجا"
            else -> "العدّ واقف لحد ما ترجع شبكة البيت"
        }
    }

    private fun buildOngoing(home: Boolean): Notification {
        val text = statusText(home)
        return Notification.Builder(this, CH_ONGOING)
            .setContentTitle("باقتي")
            .setContentText(text)
            .setSmallIcon(R.drawable.ic_stat)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openIntent())
            .build()
    }

    private fun notifyExceeded() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val n = Notification.Builder(this, CH_ALERT)
            .setContentTitle("خلصت الباقة")
            .setContentText("الباقة الشهرية خلصت. افتح باقتي وافصل الواي فاي.")
            .setSmallIcon(R.drawable.ic_stat)
            .setAutoCancel(true)
            .setContentIntent(openIntent())
            .build()
        nm.notify(NOTIF_ALERT, n)
    }

    private fun makeCallback(): ConnectivityManager.NetworkCallback {
        if (Build.VERSION.SDK_INT >= 31) {
            // الفلاج بيطلب من النظام يحط معلومات حساسة للموقع (SSID/BSSID) في الـ capabilities.
            return object : ConnectivityManager.NetworkCallback(
                ConnectivityManager.NetworkCallback.FLAG_INCLUDE_LOCATION_INFO
            ) {
                override fun onAvailable(network: Network) {
                    QuotaCore.probeAt = 0L
                    poke()
                }

                override fun onLost(network: Network) {
                    QuotaCore.probeAt = 0L
                    poke()
                }

                override fun onCapabilitiesChanged(
                    network: Network,
                    networkCapabilities: NetworkCapabilities
                ) {
                    try {
                        val ti = networkCapabilities.transportInfo
                        if (ti is android.net.wifi.WifiInfo) {
                            QuotaCore.cbSsid = (ti.ssid ?: "").trim('"')
                            QuotaCore.cbBssid = ti.bssid ?: ""
                            QuotaCore.cbAt = System.currentTimeMillis()
                        }
                    } catch (e: Exception) {
                    }
                }
            }
        }
        return object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                QuotaCore.probeAt = 0L
                poke()
            }

            override fun onLost(network: Network) {
                QuotaCore.probeAt = 0L
                poke()
            }
        }
    }

    private fun registerNetwork() {
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val req = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .build()
            val cb = makeCallback()
            callback = cb
            cm.registerNetworkCallback(req, cb)
        } catch (e: Exception) {
        }
    }

    private fun unregisterNetwork() {
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            callback?.let { cm.unregisterNetworkCallback(it) }
        } catch (e: Exception) {
        }
        callback = null
    }

    private fun poke() {
        // أقصى نبضة إضافية كل ٢ ثانية، عشان تغيّر الشبكة السريع ميعملش لوب.
        val now = System.currentTimeMillis()
        if (now - lastPoke < 2000L) return
        lastPoke = now
        // تغيّر شبكة = العدّ بيتقطع هنا، وبنسجّل الحدث عشان النبضة اللي بعده
        // متحسبش فترة مش عارفينها.
        QuotaCore.noteNetworkEvent(this)
        worker.removeCallbacks(ticker)
        worker.removeCallbacks(probeOnce)
        worker.post(probeOnce)
    }

    private fun gb(bytes: Long): String {
        val v = bytes.toDouble() / (1024.0 * 1024.0 * 1024.0)
        return String.format("%.2f", v)
    }

    companion object {
        private const val CH_ONGOING = "baqty_count"
        private const val CH_ALERT = "baqty_alert"
        private const val NOTIF_ONGOING = 4101
        private const val NOTIF_ALERT = 4102
        private const val INTERVAL_MS = 20000L
    }
}
