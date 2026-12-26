import 'dart:async';
import 'package:flutter/material.dart';
import 'api.dart';
import 'chart_page.dart';
import 'dialogs.dart';
import 'format.dart';
import 'onboarding.dart';
import 'theme.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  QuotaState _s = QuotaState.empty;
  bool _loaded = false;
  bool _refreshing = false;
  String _lastSig = '';
  int _period = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  /// بصمة نصية للحالة: بنعمل rebuild بس لما حاجة بتتغير فعلًا،
  /// عشان الشاشة متبقاش بتترسم كل ٥ ثواني من غير سبب.
  String _sig(QuotaState s) {
    final String nets =
        s.networks.map((HomeNetwork n) => '${n.ssid}|${n.bssid}').join(',');
    final String lastDay = s.daily.isEmpty
        ? ''
        : '${s.daily.last.date}:${s.daily.last.bytes}';
    return <Object>[
      s.usedBytes, s.quotaBytes, s.todayBytes, s.weekBytes, s.counting,
      s.usageAccess, s.locationGranted, s.nearbyGranted, s.sdkInt,
      s.requiredPermission, s.ssid, s.bssid, s.wifiConnected, s.nameKnown,
      s.isHome, s.homeViaRouter, s.routerRegistered, s.routerTitle, s.gateway,
      s.probeOk, s.probeCode, s.probeTitle, s.probeServer, s.probeModel,
      s.probeRealm, s.probeSize, s.probePort, s.routerModel, s.ssidTransport,
      s.ssidWifiManager, s.ssidCallback, nets, s.daily.length, lastDay,
      s.src, s.netEvents, s.homeSession, s.svcAt ~/ 60000,
    ].join('~');
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      await Baqty.tick();
      final QuotaState? s = await Baqty.tryState();
      if (!mounted || s == null) return;
      final String sig = _sig(s);
      if (_loaded && sig == _lastSig) return;
      setState(() {
        _s = s;
        _loaded = true;
        _lastSig = sig;
      });
    } finally {
      _refreshing = false;
    }
  }

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _editQuota() async {
    final QuotaInput? input =
        await showQuotaDialog(context, _s.quotaBytes, _s.remainingBytes);
    if (input == null) return;
    await Baqty.setQuota(input.quotaBytes, remain: input.remainBytes);
    await _refresh();
    _say(input.remainBytes >= 0
        ? 'اتحفظت الباقة — بدأنا من ${fmtGbShort(input.remainBytes)} جيجا باقي'
        : 'اتحفظت الباقة');
  }

  Future<void> _addCurrent() async {
    if (!_s.wifiConnected) {
      _say('اتصل بشبكة البيت الأول');
      return;
    }
    await Baqty.addNetwork(_s.ssid, _s.bssid);
    await _refresh();
    _say('ضفنا ${_s.ssid} كشبكة البيت');
  }

  Future<void> _addManual() async {
    final HomeNetwork? net = await showManualNetworkDialog(context);
    if (net == null) return;
    await Baqty.addNetwork(net.ssid, net.bssid);
    await _refresh();
    _say('ضفنا ${net.ssid}');
  }

  Future<void> _registerRouter() async {
    final bool ok = await Baqty.registerRouter();
    await _refresh();
    if (ok) {
      _say('سجّلنا راوتر البيت');
      return;
    }
    final String err = _s.probeError;
    _say(err.isEmpty
        ? 'مش قادرين نوصل لصفحة الراوتر دلوقتي'
        : 'مش قادرين نوصل لصفحة الراوتر — $err');
  }

  int _periodBytes() {
    if (_period == 0) return _s.todayBytes;
    if (_period == 1) return _s.weekBytes;
    return _s.usedBytes;
  }

  double _periodTarget() {
    if (!_s.hasQuota) return 0;
    final int cd = _s.cycleDays > 0 ? _s.cycleDays : 30;
    if (_period == 0) return _s.quotaBytes / cd;
    if (_period == 1) return _s.quotaBytes * (cd < 7 ? cd : 7) / cd;
    return _s.quotaBytes.toDouble();
  }

  /// سطر التجديد: «التجديد يوم 12 — فاضل 7 أيام (12 يناير)».
  String _renewLine() {
    if (!_s.hasRenewDay) {
      return 'مفيش تاريخ تجديد — بنحسب على الشهر الميلادي';
    }
    final int d = _s.daysLeft;
    final String days = d == 1 ? 'يوم واحد' : '$d أيام';
    return 'التجديد يوم ${_s.renewDay} — فاضل $days '
        '(${fmtDayMonthAr(_s.nextRenewalDate)})';
  }

  String _periodName() {
    if (_period == 0) return 'النهاردة';
    if (_period == 1) return 'آخر 7 أيام';
    return 'الدورة';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        title: const Text('باقتي',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        actions: <Widget>[
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
              );
              _refresh();
            },
            icon: const Icon(Icons.settings_outlined, color: kMuted),
          ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator(color: kLime))
          : RefreshIndicator(
              onRefresh: _refresh,
              color: kLime,
              backgroundColor: kSurface,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: <Widget>[
                  if (!_s.usageAccess) _usageAccessCard(),
                  if (_s.wifiConnected && !_s.nameKnown) _wifiFixCard(),
                  if (_s.exceeded) _exceededCard(),
                  _usageCard(),
                  const SizedBox(height: 12),
                  _statusCard(),
                  const SizedBox(height: 12),
                  _networksCard(),
                  const SizedBox(height: 12),
                  const LimitsCard(),
                ],
              ),
            ),
    );
  }

  Widget _box({required Widget child, Color? color, Color? border}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? kSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border ?? kSurface2),
      ),
      child: child,
    );
  }

  Widget _usageAccessCard() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _box(
        border: kWarn,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('محتاجين إذن «الوصول للاستخدام»',
                style: TextStyle(
                    color: kText, fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text(
              'ده الإذن الوحيد اللي منه بنقرا استهلاك النت من عدادات أندرويد. '
              'من غير كده التطبيق مش هيقدر يعدّ.',
              style: TextStyle(color: kMuted, fontSize: 13, height: 1.6),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: kLime, foregroundColor: Colors.black),
              onPressed: () async {
                await Baqty.openUsageAccess();
              },
              child: const Text('دوس هنا وفعّله'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wifiFixCard() {
    final bool needNearby = _s.requiredPermission == 'nearby';
    final bool needLocation = _s.requiredPermission == 'location';
    final bool needServices = needLocation && !_s.locationEnabled;

    String permHint;
    if (needNearby) {
      permHint = 'لو عايز اسم الشبكة يظهر كمان، اسمح بإذن «الأجهزة القريبة». '
          'مش بنقرا موقعك ولا بنطلب تشغّل الـ GPS. التطبيق شغال من غير الإذن ده.';
    } else if (needLocation) {
      permHint = 'إصدار أندرويد على التليفون أقدم من ١٣، فإذن الموقع هو الطريقة الوحيدة '
          'لقراية اسم الشبكة. إحنا مش بنقرا موقعك. التطبيق شغال من غير الإذن ده.';
    } else if (needServices) {
      permHint = 'خدمات الموقع مقفولة، وعلى أندرويد ١٢ وأقدم ده بيمنع قراية اسم الشبكة.';
    } else {
      permHint = 'الأذونات ممنوحة بس التليفون مش بيدّي الاسم. مفيش مشكلة، العدّ شغال ببصمة الراوتر.';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _box(
        border: kWarn,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('البيت بيتعرف من الراوتر (من غير أي إذن)',
                style: TextStyle(
                    color: kText, fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text(
              'التطبيق بيبعت طلب لصفحة الراوتر المحلية ويسجّل بصمتها مرة واحدة وإنت في البيت. '
              'بعد كده كل ما تكون على واي فاي بيشوف البصمة دي، ولو مطابقة يبقى ده البيت والعدّ شغال. '
              'مفيش أي بيانات بتطلع بره التليفون، ومفيش قراية موقع ولا إذن.',
              style: TextStyle(color: kMuted, fontSize: 13, height: 1.6),
            ),
            const SizedBox(height: 8),
            Text(_diagLine(),
                style: const TextStyle(color: kMuted, fontSize: 11, height: 1.5)),
            const SizedBox(height: 12),
            if (!_s.routerRegistered)
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: kLime, foregroundColor: Colors.black),
                onPressed: _registerRouter,
                child: const Text('سجّل الراوتر ده (إنت في البيت دلوقتي)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              )
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: kMuted,
                          side: const BorderSide(color: kSurface2)),
                      onPressed: () async {
                        await Baqty.clearRouter();
                        await _refresh();
                      },
                      child: const Text('امسح التسجيل'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: kLime,
                          side: const BorderSide(color: kLime)),
                      onPressed: () async {
                        await Baqty.probeNow();
                        await _refresh();
                      },
                      child: const Text('جرّب دلوقتي'),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 14),
            const Divider(height: 1, color: kSurface2),
            const SizedBox(height: 10),
            const Text('اختياري: تظهر اسم الشبكة كمان',
                style: TextStyle(
                    color: kText, fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(permHint,
                style: const TextStyle(color: kMuted, fontSize: 12, height: 1.6)),
            if (needNearby || needLocation) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                    foregroundColor: kLime, side: const BorderSide(color: kLime)),
                onPressed: () async {
                  await Baqty.requestPermissions();
                  await _refresh();
                },
                child: const Text('اسمح بالإذن'),
              ),
            ],
            if (needServices) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                    foregroundColor: kLime, side: const BorderSide(color: kLime)),
                onPressed: () async {
                  await Baqty.openLocationSettings();
                },
                child: const Text('افتح خدمات الموقع'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _diagLine() {
    final String nearby = _s.nearbyGranted ? 'ممنوح' : 'مش ممنوح';
    final String base = 'أندرويد ${_s.sdkInt} · إذن الأجهزة القريبة: $nearby';
    if (_s.sdkInt >= 33) return base;
    return '$base · إذن الموقع: ${_s.locationGranted ? "ممنوح" : "مش ممنوح"}'
        ' · خدمات الموقع: ${_s.locationEnabled ? "مفتوحة" : "مقفولة"}';
  }

  Widget _exceededCard() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _box(
        color: const Color(0xFF2A1512),
        border: kWarn,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: const <Widget>[
                Icon(Icons.warning_amber_rounded, color: kWarn),
                SizedBox(width: 8),
                Text('خلصت الباقة',
                    style: TextStyle(
                        color: kWarn, fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'الباقة الشهرية خلصت. التطبيق مش بيقفل الواي فاي لوحده، '
              'بس بيوديك على المفتاح على طول.',
              style: TextStyle(color: kText, fontSize: 13, height: 1.6),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: kWarn, foregroundColor: Colors.black),
              onPressed: () async {
                await Baqty.openWifiSettings();
              },
              icon: const Icon(Icons.wifi_off),
              label: const Text('افصل الواي فاي',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, int index) {
    final bool on = _period == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _period = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? kLime : kSurface2,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: on ? Colors.black : kMuted,
              fontSize: 12,
              fontWeight: on ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _usageCard() {
    final double target = _periodTarget();
    final int bytes = _periodBytes();
    final double ratio = target > 0 ? bytes / target : 0.0;
    final double shown = ratio < 0 ? 0.0 : (ratio > 1 ? 1.0 : ratio);
    final bool over = target > 0 && bytes >= target;
    final Color main = over ? kWarn : kLime;
    final String pctText = target > 0 ? '${(ratio * 100).toStringAsFixed(0)}%' : '—';

    return _box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _chip('النهاردة', 0),
              const SizedBox(width: 6),
              _chip('الأسبوع', 1),
              const SizedBox(width: 6),
              _chip('الدورة', 2),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 184,
              height: 184,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 184,
                    height: 184,
                    child: CircularProgressIndicator(
                      value: shown,
                      strokeWidth: 14,
                      backgroundColor: kSurface2,
                      valueColor: AlwaysStoppedAnimation<Color>(main),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        pctText,
                        style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            color: main),
                      ),
                      Text(_periodName(),
                          style: const TextStyle(color: kMuted, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            target > 0
                ? '${fmtGbShort(bytes)} من ${fmtGbShort(target.round())} جيجا'
                : 'حدد الباقة الأول',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: kText, fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            target > 0
                ? (over
                    ? 'عدّيت حصة ${_periodName()}'
                    : 'فاضل ${fmtGbShort((target - bytes).round())} جيجا في ${_periodName()}')
                : 'حدد الباقة عشان نعرف نحسب',
            textAlign: TextAlign.center,
            style: TextStyle(color: over ? kWarn : kMuted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: _stat('فاضل في الدورة',
                    _s.hasQuota ? fmtBytes(_s.remainingBytes) : '—', kLime),
              ),
              Container(width: 1, height: 34, color: kSurface2),
              Expanded(
                child: _stat('باقي للتجديد',
                    _s.daysLeft > 0 ? '${_s.daysLeft} يوم' : '—', kText),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _renewLine(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: kMuted, fontSize: 12),
          ),
          if (_s.manualStart) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'بدأت من ${fmtGbShort(_s.manualRemain)} جيجا باقي — من '
              '${fmtDayMonthAr(DateTime.fromMillisecondsSinceEpoch(_s.manualStartAt))}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: kWarn, fontSize: 12),
            ),
          ],
          if (!_s.hasQuota) ...<Widget>[
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: kLime,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _editQuota,
              child: const Text('حدد الباقة',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: kLime,
              side: const BorderSide(color: kLime),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => UsageChartPage(state: _s)),
              );
              _refresh();
            },
            icon: const Icon(Icons.bar_chart, size: 18),
            label: const Text('قارن الاستهلاك',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Column(
      children: <Widget>[
        Text(label, style: const TextStyle(color: kMuted, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: color, fontSize: 14, fontWeight: FontWeight.w700)),
      ],
    );
  }

  String _wifiLine() {
    if (!_s.wifiConnected) return 'مش متصل بأي واي فاي';
    if (_s.isHome) {
      if (_s.nameKnown) return 'على شبكة البيت: ${_s.ssid}';
      return 'على شبكة البيت (متأكدين من الراوتر)';
    }
    if (_s.nameKnown) return 'متصل بـ ${_s.ssid} (مش شبكة البيت)';
    if (_s.routerRegistered) {
      if (_s.probeOk) return 'متصل بالواي فاي — الراوتر ده مش راوتر البيت';
      return 'متصل بالواي فاي — مش قادرين نوصل لصفحة الراوتر';
    }
    if (_s.requiredPermission == 'nearby') {
      return 'متصل بالواي فاي — محتاجين إذن «الأجهزة القريبة» عشان نقرا اسم الشبكة';
    }
    if (_s.requiredPermission == 'location') {
      if (!_s.locationEnabled) {
        return 'متصل بالواي فاي — خدمات الموقع مقفولة (أندرويد ١٢ وأقدم)';
      }
      return 'متصل بالواي فاي — محتاجين إذن الموقع عشان نقرا اسم الشبكة';
    }
    return 'متصل بالواي فاي — مش قادرين نقرا اسم الشبكة';
  }

  String _countLine() {
    if (!_s.counting) return 'العدّ متوقف من الإعدادات';
    if (_s.isHome && !_s.usageAccess) {
      return 'محتاجين إذن «الوصول للاستخدام» عشان نعدّ';
    }
    if (_s.isHome && _s.rawError.isNotEmpty && _s.src == 'ns') {
      return 'قراية العدادات فشلت — التفاصيل في الإعدادات › التشخيص';
    }
    if (_s.isHome) {
      return _s.homeViaRouter ? 'بيعدّ دلوقتي (من الراوتر)' : 'بيعدّ دلوقتي';
    }
    if (_s.wifiConnected && !_s.nameKnown) {
      return 'العدّ واقف لحد ما نعرف اسم الشبكة';
    }
    return 'العدّ واقف لحد ما ترجع شبكة البيت';
  }

  Widget _statusCard() {
    final bool countingNow = _s.isHome && _s.counting && _s.usageAccess;
    final Color wifiColor = _s.isHome ? kLime : (_s.wifiConnected ? kWarn : kMuted);
    return _box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(_s.wifiConnected ? Icons.wifi : Icons.wifi_off,
                  color: wifiColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_wifiLine(),
                    style: const TextStyle(color: kText, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: countingNow ? kLime : kMuted,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_countLine(),
                    style: const TextStyle(color: kMuted, fontSize: 13)),
              ),
            ],
          ),
          if (_s.isHome) ...<Widget>[
            const SizedBox(height: 6),
            Text('عنوان الراوتر: ${_s.bssid}',
                style: const TextStyle(color: kMuted, fontSize: 11)),
          ],
        ],
      ),
    );
  }

  Widget _networksCard() {
    return _box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('شبكات البيت',
              style: TextStyle(
                  color: kText, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text(
            'لو الراوتر بيطلع شبكة 2.4 وشبكة 5، ضيفهم الاتنين وهيتحسبوا كأنهم مكان واحد.',
            style: TextStyle(color: kMuted, fontSize: 12, height: 1.6),
          ),
          const SizedBox(height: 12),
          if (_s.networks.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('لسه مفيش شبكة مضافة',
                  style: TextStyle(color: kWarn, fontSize: 13)),
            )
          else
            ..._s.networks.map((HomeNetwork n) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.wifi, color: kLime, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(n.label,
                                style:
                                    const TextStyle(color: kText, fontSize: 14)),
                            if (n.bssid.isNotEmpty)
                              Text(n.bssid,
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      color: kMuted, fontSize: 11)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'شيل',
                        onPressed: () async {
                          await Baqty.removeNetwork(n.ssid);
                          await _refresh();
                        },
                        icon: const Icon(Icons.delete_outline,
                            color: kMuted, size: 20),
                      ),
                    ],
                  ),
                )),
          const SizedBox(height: 4),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: kLime,
              foregroundColor: Colors.black,
              disabledBackgroundColor: kSurface2,
              disabledForegroundColor: kMuted,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: (_s.wifiConnected && _s.nameKnown) ? _addCurrent : null,
            icon: const Icon(Icons.add),
            label: Text(
              (_s.wifiConnected && _s.nameKnown)
                  ? 'دي شبكة البيت (${_s.ssid})'
                  : (_s.wifiConnected
                      ? 'محتاجين نقرا اسم الشبكة الأول'
                      : 'اتصل بالشبكة الأول'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _addManual,
            icon: const Icon(Icons.edit, size: 16, color: kMuted),
            label: const Text('ضيف شبكة بإيدك (اسم + MAC)',
                style: TextStyle(color: kMuted, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  QuotaState _s = QuotaState.empty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final QuotaState? s = await Baqty.tryState();
    if (mounted && s != null) setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: <Widget>[
          Container(
            decoration: BoxDecoration(
                color: kSurface, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: <Widget>[
                ListTile(
                  title: const Text('تاريخ التجديد'),
                  subtitle: Text(
                    _s.hasRenewDay
                        ? 'يوم ${_s.renewDay} من كل شهر — التجديد الجاي '
                            '${fmtDayMonthAr(_s.nextRenewalDate)}'
                        : 'مش محدد — بنحسب بالشهر الميلادي',
                    style: const TextStyle(color: kMuted),
                  ),
                  trailing: const Icon(Icons.chevron_left, color: kMuted),
                  onTap: () async {
                    final int? day =
                        await showRenewDayDialog(context, _s.renewDay);
                    if (day == null) return;
                    await Baqty.setRenewDay(day < 0 ? 0 : day);
                    await _load();
                  },
                ),
                const Divider(height: 1, color: kSurface2),
                ListTile(
                  title: const Text('الباقة'),
                  subtitle: Text(
                    _s.hasQuota ? fmtGbShort(_s.quotaBytes) + ' جيجا' : 'مش محددة',
                    style: const TextStyle(color: kMuted),
                  ),
                  trailing: const Icon(Icons.chevron_left, color: kMuted),
                  onTap: () async {
                    final QuotaInput? input = await showQuotaDialog(
                        context, _s.quotaBytes, _s.remainingBytes);
                    if (input == null) return;
                    await Baqty.setQuota(input.quotaBytes,
                        remain: input.remainBytes);
                    await _load();
                  },
                ),
                const Divider(height: 1, color: kSurface2),
                SwitchListTile(
                  value: _s.counting,
                  onChanged: (bool v) async {
                    await Baqty.setCounting(v);
                    await _load();
                  },
                  title: const Text('عدّ الاستهلاك'),
                  subtitle: const Text('بيشتغل في الخلفية بإشعار ثابت',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                ),
                const Divider(height: 1, color: kSurface2),
                ListTile(
                  title: const Text('الوصول للاستخدام'),
                  subtitle: Text(
                    _s.usageAccess ? 'مفعّل' : 'مش مفعّل — من غيره مفيش عدّ',
                    style: TextStyle(
                        color: _s.usageAccess ? kMuted : kWarn, fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_left, color: kMuted),
                  onTap: () async {
                    await Baqty.openUsageAccess();
                  },
                ),
                const Divider(height: 1, color: kSurface2),
                ListTile(
                  title: const Text('تحسين البطارية'),
                  subtitle: const Text(
                      'خليه مش خاضع للتحسين عشان يفضل يعدّ والتليفون مقفول',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                  trailing: const Icon(Icons.chevron_left, color: kMuted),
                  onTap: () async {
                    await Baqty.openBatterySettings();
                  },
                ),
                const Divider(height: 1, color: kSurface2),
                ListTile(
                  title: const Text('إعدادات التطبيق في النظام'),
                  subtitle: const Text('إشعارات، بطارية، صلاحيات',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                  trailing: const Icon(Icons.chevron_left, color: kMuted),
                  onTap: () async {
                    await Baqty.openAppSettings();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
                color: kSurface, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: <Widget>[
                ListTile(
                  title: const Text('إزاي التطبيق بيشتغل؟'),
                  subtitle: const Text('نفس الشرح اللي في الأول',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                  trailing: const Icon(Icons.chevron_left, color: kMuted),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => OnboardingPage(
                          onFinish: () async {
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, color: kSurface2),
                ListTile(
                  title: const Text('ابدأ الدورة من جديد'),
                  subtitle: const Text(
                      'بيصفّر المستهلك وسجل الأيام من غير ما تغيّر الباقة',
                      style: TextStyle(color: kMuted, fontSize: 12)),
                  trailing: const Icon(Icons.refresh, color: kMuted),
                  onTap: () async {
                    await Baqty.resetMonth();
                    await _load();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('اتصفّر العدّ')),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _diagCard(),
          const SizedBox(height: 12),
          const LimitsCard(),
        ],
      ),
    );
  }

  Widget _diagCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: kSurface, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('تشخيص الشبكة',
              style: TextStyle(
                  color: kText, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('لو اسم الشبكة مش بيظهر، السطور دي بتورّي السبب بالظبط.',
              style: TextStyle(color: kMuted, fontSize: 12)),
          const SizedBox(height: 10),
          _diagRow('متصل بواي فاي', _s.wifiConnected ? 'أيوه' : 'لأ'),
          _diagRow('اسم الشبكة مقروء', _s.nameKnown ? 'أيوه' : 'لأ'),
          _diagRow('أندرويد', '${_s.sdkInt}'),
          _diagRow('إذن الأجهزة القريبة', _s.nearbyGranted ? 'ممنوح' : 'مش ممنوح'),
          _diagRow('إذن الوصول للاستخدام',
              _s.usageAccess ? 'ممنوح' : 'مش ممنوح — من غيره مفيش عدّ'),
          _diagRow(
              'حالة قراية العدادات',
              _s.rawError.isNotEmpty ? 'فشلت: ${_s.rawError}' : 'تمام'),
          _diagRow('rx الجهاز (الدورة)',
              _s.rawRx < 0 ? 'مش متاحة' : fmtBytes(_s.rawRx)),
          _diagRow('tx الجهاز (الدورة)',
              _s.rawTx < 0 ? 'مش متاحة' : fmtBytes(_s.rawTx)),
          _diagRow(
              'rx الجهاز (النهاردة)',
              _s.todayError.isNotEmpty
                  ? 'فشلت: ${_s.todayError}'
                  : (_s.todayRx < 0 ? 'مش متاحة' : fmtBytes(_s.todayRx))),
          _diagRow('tx الجهاز (النهاردة)',
              _s.todayTx < 0 ? 'مش متاحة' : fmtBytes(_s.todayTx)),
          _diagRow(
              'rx التطبيق (uid)',
              _s.rawUidError.isNotEmpty
                  ? 'فشلت: ${_s.rawUidError}'
                  : (_s.rawUidRx < 0 ? 'مش متاحة' : fmtBytes(_s.rawUidRx))),
          _diagRow('tx التطبيق (uid)',
              _s.rawUidTx < 0 ? 'مش متاحة' : fmtBytes(_s.rawUidTx)),
          _diagRow('الفرق من آخر نبضة',
              _s.lastDelta < 0 ? 'لسه مفيش' : fmtBytes(_s.lastDelta)),
          _diagRow('آخر قراية متخزنة',
              _s.lastCum < 0 ? 'لسه مفيش' : fmtBytes(_s.lastCum)),
          _diagRow('عدد النبضات', '${_s.ticks}'),
          _diagRow('مصدر القراية', _srcLabel()),
          _diagRow('آخر نبضة من الخدمة',
              _s.svcAt == 0 ? 'الخدمة مش شغالة' : fmtClock(_s.svcAt)),
          _diagRow('تغيّرات الشبكة', '${_s.netEvents}'),
          _diagRow('شبكة البيت متأكدة', _s.homeSession ? 'أيوه' : 'لأ'),
          _diagRow('وقت آخر نبضة',
              _s.lastTickAt == 0 ? 'لسه مفيش' : fmtClock(_s.lastTickAt)),
          _diagRow('ساعة التشغيل', fmtDuration(_s.elapsedRealtime)),
          _diagRow('uid التطبيق', '${_s.uid}'),
          _diagRow('اسم الباكدج', _s.packageName.isEmpty ? '—' : _s.packageName),
          _diagRow('يوم التجديد',
              _s.hasRenewDay ? '${_s.renewDay}' : 'مش محدد (شهر ميلادي)'),
          _diagRow('بداية الدورة', fmtDayMonthAr(_s.cycleStartDate)),
          _diagRow('آخر يوم في الدورة', fmtDayMonthAr(_s.cycleLastDate)),
          _diagRow('المسار ١', _s.ssidTransport.isEmpty ? '—' : _s.ssidTransport),
          _diagRow('المسار ٢', _s.ssidWifiManager.isEmpty ? '—' : _s.ssidWifiManager),
          _diagRow('المسار ٣', _s.ssidCallback.isEmpty ? '—' : _s.ssidCallback),
          _diagRow('عنوان الراوتر', _s.gateway.isEmpty ? '—' : _s.gateway),
          _diagRow('رد الصفحة', _s.probeCode == 0 ? '—' : '${_s.probeCode}'),
          _diagRow('اسم الصفحة', _s.probeTitle.isEmpty ? '—' : _s.probeTitle),
          _diagRow('السيرفر', _s.probeServer.isEmpty ? '—' : _s.probeServer),
          _diagRow('البورت', _s.probePort == 0 ? '—' : '${_s.probePort}'),
          _diagRow('رسالة الخطأ',
              _s.probeError.isEmpty ? '—' : _s.probeError),
          _diagRow('الموديل', _s.probeModel.isEmpty ? '—' : _s.probeModel),
          _diagRow('الـ realm', _s.probeRealm.isEmpty ? '—' : _s.probeRealm),
          _diagRow('حجم الرد', _s.probeSize == 0 ? '—' : '${_s.probeSize}'),
          _diagRow('موديل الراوتر المتسجل',
              _s.routerModel.isEmpty ? '—' : _s.routerModel),
          _diagRow('الراوتر متسجل', _s.routerRegistered ? 'أيوه' : 'لأ'),
          _diagRow('مطابقة الراوتر', _s.probeOk ? 'أيوه' : 'لأ'),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
                foregroundColor: kLime, side: const BorderSide(color: kLime)),
            onPressed: () async {
              await Baqty.probeNow();
              await _load();
            },
            child: const Text('جرّب قراية الراوتر دلوقتي'),
          ),
        ],
      ),
    );
  }

  String _srcLabel() {
    switch (_s.src) {
      case 'sys':
        return 'عدادات واي فاي النظام';
      case 'tr':
        return 'إجمالي الجهاز (احتياطي)';
      default:
        return 'عدادات أندرويد للواي فاي';
    }
  }

  Widget _diagRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Text(label, style: const TextStyle(color: kMuted, fontSize: 12)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kText, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
