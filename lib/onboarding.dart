import 'package:flutter/material.dart';
import 'api.dart';
import 'dialogs.dart';
import 'theme.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onFinish});
  final Future<void> Function() onFinish;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pc = PageController();
  int _page = 0;
  QuotaState _s = QuotaState.empty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final QuotaState s = await Baqty.state();
    if (mounted) setState(() => _s = s);
  }

  Future<void> _addCurrent() async {
    if (!_s.wifiConnected) return;
    await Baqty.addNetwork(_s.ssid, _s.bssid);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('ضفنا ${_s.ssid} كشبكة البيت')),
    );
  }

  Future<void> _addManual() async {
    final HomeNetwork? net = await showManualNetworkDialog(context);
    if (net == null) return;
    await Baqty.addNetwork(net.ssid, net.bssid);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('ضفنا ${net.ssid}')),
    );
  }

  Future<void> _registerRouter() async {
    final bool ok = await Baqty.registerRouter();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'سجّلنا راوتر البيت' : 'مش قادرين نوصل لصفحة الراوتر')),
    );
  }

  Future<void> _askPermissions() async {
    await Baqty.requestPermissions();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = <Widget>[
      _infoPage(
        icon: Icons.data_usage,
        title: 'باقتي بيعمل إيه؟',
        body:
            'باقة النت في البيت بقت بتخلص بسرعة ومش عارف مين بياكلها. '
            'الراوتر بتاع WE مش بيقول كل جهاز استهلك كام، فباقتي بيعمل حاجة واحدة: '
            'بيعدّ النت اللي تليفونك بياخده وهو على شبكة البيت، ويقارنه بالباقة الشهرية اللي إنت حددتها.',
      ),
      _infoPage(
        icon: Icons.router,
        title: 'بنعرف شبكة البيت إزاي؟',
        body:
            'التطبيق بيقرا من الواي فاي اللي إنت متصل بيه دلوقتي: اسم الشبكة، وعنوان الراوتر '
            '(الـ MAC بتاعه، واسمه الفني BSSID). مفيش حاجة هتكتبها بإيدك، هو بيقراها لوحده '
            'ويعتبرها «شبكة البيت». الراوتر بيطلع شبكتين (2.4 و 5)، فتقدر تضيف التانية كمان '
            'وتتحسب معاها كأنهم مكان واحد.',
      ),
      _infoPage(
        icon: Icons.info_outline,
        title: 'حاجتين مهمين من الأول',
        body:
            '١) العدّ بيتم على التليفون ده لوحده. كل تليفون في البيت بيحسب لنفسه.\n\n'
            '٢) الوقت اللي التليفون فيه مقفول، أو التطبيق متوقف بالقوة (Force stop)، '
            'مش محسوب. عشان كده بنشغّل إشعار ثابت يفضل شغال ويعدّ في الخلفية.',
      ),
      _setupPage(),
    ];

    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                children: <Widget>[
                  TextButton(
                    onPressed: () => widget.onFinish(),
                    child: const Text('تخطي', style: TextStyle(color: kMuted)),
                  ),
                  const Spacer(),
                  Text('${_page + 1} / ${pages.length}',
                      style: const TextStyle(color: kMuted, fontSize: 13)),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pc,
                onPageChanged: (int i) {
                  setState(() => _page = i);
                  _load();
                },
                children: pages,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kLime,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: () async {
                    if (_page < pages.length - 1) {
                      await _pc.nextPage(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                      );
                    } else {
                      await widget.onFinish();
                    }
                  },
                  child: Text(
                    _page < pages.length - 1 ? 'التالي' : 'يلا نبدأ',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoPage({
    required IconData icon,
    required String title,
    required String body,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kSurface2),
            ),
            child: Icon(icon, color: kLime, size: 30),
          ),
          const SizedBox(height: 22),
          Text(title,
              style: const TextStyle(
                  fontSize: 24, fontWeight: FontWeight.w800, color: kText, height: 1.3)),
          const SizedBox(height: 14),
          Text(body,
              style: const TextStyle(fontSize: 15, color: kMuted, height: 1.9)),
        ],
      ),
    );
  }

  Widget _setupPage() {
    final bool haveNet = _s.networks.isNotEmpty;
    final bool canAdd = _s.wifiConnected && _s.nameKnown;

    String status;
    if (!_s.wifiConnected) {
      status = 'مش متصل بأي واي فاي دلوقتي';
    } else if (_s.nameKnown) {
      status = _s.ssid;
    } else if (_s.requiredPermission == 'nearby') {
      status = 'متصل بالواي فاي — محتاجين إذن «الأجهزة القريبة»';
    } else if (_s.requiredPermission == 'location') {
      status = _s.locationEnabled
          ? 'متصل بالواي فاي — محتاجين إذن الموقع (أندرويد ١٢ وأقدم)'
          : 'متصل بالواي فاي — خدمات الموقع مقفولة';
    } else {
      status = 'متصل بالواي فاي — مش قادرين نقرا اسم الشبكة';
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('انت متصل بالشبكة دلوقتي؟',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: kText)),
          const SizedBox(height: 8),
          const Text('دوس هنا وخلاص. التطبيق هيعرف الشبكة اللي إنت عليها ويحسبها شبكة البيت.',
              style: TextStyle(fontSize: 14, color: kMuted, height: 1.7)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kSurface2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      _s.wifiConnected ? Icons.wifi : Icons.wifi_off,
                      color: _s.wifiConnected ? kLime : kMuted,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status,
                        style: const TextStyle(
                            color: kText, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                if (canAdd) ...<Widget>[
                  const SizedBox(height: 6),
                  Text('عنوان الراوتر: ${_s.bssid}',
                      style: const TextStyle(color: kMuted, fontSize: 12)),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: kLime,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _addCurrent,
                    child: const Text('دي شبكة البيت',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
                if (_s.wifiConnected && !_s.nameKnown) ...<Widget>[
                  const SizedBox(height: 10),
                  const Text(
                    'أندرويد مش بيدّي اسم شبكة الواي فاي غير بإذن. مش بنقرا موقعك، '
                    'ومش بنطلب منك تشغّل الـ GPS — الإذن بس عشان نعرف اسم الشبكة.',
                    style: TextStyle(color: kMuted, fontSize: 12, height: 1.6),
                  ),
                  const SizedBox(height: 10),
                  if (_s.requiredPermission != 'none')
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: kLime, foregroundColor: Colors.black),
                      onPressed: _askPermissions,
                      child: const Text('اسمح بالإذن'),
                    ),
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: kSurface2, foregroundColor: kLime),
                    onPressed: _registerRouter,
                    child: Text(_s.routerRegistered
                        ? 'الراوتر متسجل'
                        : 'أو سجّل الراوتر ده (من غير إذن)'),
                  ),
                  if (_s.requiredPermission == 'location' && !_s.locationEnabled) ...<Widget>[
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
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (haveNet)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'شبكات البيت عندك: ${_s.networks.map((HomeNetwork n) => n.label).join('، ')}',
                style: const TextStyle(color: kLime, fontSize: 13),
              ),
            ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _addManual,
            icon: const Icon(Icons.edit, size: 18, color: kMuted),
            label: const Text('أو ضيفها بإيدك (اسم الشبكة والـ MAC)',
                style: TextStyle(color: kMuted, fontSize: 13)),
          ),
          const SizedBox(height: 18),
          const LimitsCard(),
        ],
      ),
    );
  }
}
