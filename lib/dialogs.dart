import 'package:flutter/material.dart';
import 'api.dart';
import 'format.dart';
import 'theme.dart';

/// اللي رجع من نافذة الباقة. [remainBytes] = -1 معناها المستخدم مكتبش «باقي منها».
class QuotaInput {
  const QuotaInput({required this.quotaBytes, required this.remainBytes});
  final int quotaBytes;
  final int remainBytes;
}

/// نافذة تحديد الباقة: «الباقة كلها» و«باقي منها» (اختيارية).
Future<QuotaInput?> showQuotaDialog(
  BuildContext context,
  int currentQuota,
  int currentRemain,
) {
  final TextEditingController quotaCtrl = TextEditingController(
    text: currentQuota > 0 ? fmtGbShort(currentQuota) : '',
  );
  final TextEditingController remainCtrl = TextEditingController(
    text: currentRemain > 0 ? fmtGbShort(currentRemain) : '',
  );
  String? quotaError;
  String? remainError;
  return showDialog<QuotaInput>(
    context: context,
    builder: (BuildContext ctx) {
      return StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) {
          return AlertDialog(
            backgroundColor: kSurface,
            title: const Text('الباقة'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text('اكتب باقة النت بتاعتك بالجيجا',
                      style: TextStyle(color: kMuted, fontSize: 14)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: quotaCtrl,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: kText, fontSize: 20),
                    decoration: InputDecoration(
                      labelText: 'الباقة كلها',
                      suffixText: 'جيجا',
                      errorText: quotaError,
                      filled: true,
                      fillColor: kSurface2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: remainCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: kText, fontSize: 20),
                    decoration: InputDecoration(
                      labelText: 'باقي منها (اختياري)',
                      suffixText: 'جيجا',
                      errorText: remainError,
                      filled: true,
                      fillColor: kSurface2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'لو بتستخدم التطبيق في نص الشهر، اكتب باقي منها كام جيجا دلوقتي، '
                    'وإحنا نبدأ العدّ من الرقم ده. لو سيبتها فاضية، بنفترض إن الباقة '
                    'كاملة من أول الدورة.',
                    style: TextStyle(color: kMuted, fontSize: 12, height: 1.6),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(color: kMuted)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: kLime, foregroundColor: Colors.black),
                onPressed: () {
                  final double? gb = double.tryParse(
                      quotaCtrl.text.trim().replaceAll(',', '.'));
                  if (gb == null || gb <= 0) {
                    setLocal(() => quotaError = 'اكتب رقم أكبر من صفر');
                    return;
                  }
                  if (gb > 5000) {
                    setLocal(() => quotaError = 'رقم كبير أوي');
                    return;
                  }
                  final int quotaBytes = (gb * 1024 * 1024 * 1024).round();
                  final String remainRaw =
                      remainCtrl.text.trim().replaceAll(',', '.');
                  int remainBytes = -1;
                  if (remainRaw.isNotEmpty) {
                    final double? rem = double.tryParse(remainRaw);
                    if (rem == null || rem < 0) {
                      setLocal(() => remainError = 'اكتب رقم صح أو سيبها فاضية');
                      return;
                    }
                    if (rem > gb) {
                      setLocal(() => remainError = 'الباقي أكبر من الباقة');
                      return;
                    }
                    remainBytes = (rem * 1024 * 1024 * 1024).round();
                  }
                  Navigator.pop(
                    ctx,
                    QuotaInput(
                        quotaBytes: quotaBytes, remainBytes: remainBytes),
                  );
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// تحديد يوم التجديد في الشهر. بترجّع ١..٣١، أو -1 لمسح التاريخ (شهر ميلادي)،
/// أو null لو المستخدم قفل النافذة.
Future<int?> showRenewDayDialog(BuildContext context, int currentDay) {
  final TextEditingController controller = TextEditingController(
    text: currentDay > 0 ? '$currentDay' : '',
  );
  String? error;
  return showDialog<int>(
    context: context,
    builder: (BuildContext ctx) {
      return StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) {
          return AlertDialog(
            backgroundColor: kSurface,
            title: const Text('تاريخ التجديد'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'اكتب يوم الشهر اللي الباقة بتتجدد فيه (من ١ لـ ٣١). '
                  'من يومها التطبيق بيحسب باقي الأيام والفاضل والهدف اليومي.',
                  style: TextStyle(color: kMuted, fontSize: 13, height: 1.6),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: kText, fontSize: 22),
                  decoration: InputDecoration(
                    suffixText: 'في الشهر',
                    errorText: error,
                    filled: true,
                    fillColor: kSurface2,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'لو الشهر أقصر من اليوم ده (زي ٣١ في شهر ٣٠ يوم)، الدورة بتخلص '
                  'آخر يوم في الشهر.',
                  style: TextStyle(color: kMuted, fontSize: 12, height: 1.5),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(ctx, -1),
                child: const Text('امسح التاريخ', style: TextStyle(color: kMuted)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(color: kMuted)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: kLime, foregroundColor: Colors.black),
                onPressed: () {
                  final int? day = int.tryParse(controller.text.trim());
                  if (day == null || day < 1 || day > 31) {
                    setLocal(() => error = 'اكتب يوم من ١ لـ ٣١');
                    return;
                  }
                  Navigator.pop(ctx, day);
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// إضافة شبكة بإيدك (اسم + MAC) لما تكون بعيد عن البيت.
Future<HomeNetwork?> showManualNetworkDialog(BuildContext context) {
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController macCtrl = TextEditingController();
  String? nameError;
  String? macError;
  return showDialog<HomeNetwork>(
    context: context,
    builder: (BuildContext ctx) {
      return StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) {
          return AlertDialog(
            backgroundColor: kSurface,
            title: const Text('ضيف شبكة بإيدك'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'لو إنت مش في البيت دلوقتي: اكتب اسم الشبكة وعنوان الراوتر (MAC). '
                    'هتلاقي العنوان على استيكر الراوتر أو في صفحة الواي فاي في الموبايل.',
                    style: TextStyle(color: kMuted, fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    style: const TextStyle(color: kText),
                    decoration: InputDecoration(
                      labelText: 'اسم الشبكة',
                      hintText: 'WE_5G',
                      errorText: nameError,
                      filled: true,
                      fillColor: kSurface2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: macCtrl,
                    style: const TextStyle(color: kText),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'عنوان الراوتر (MAC)',
                      hintText: 'A4:2B:8C:11:22:33',
                      errorText: macError,
                      filled: true,
                      fillColor: kSurface2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء', style: TextStyle(color: kMuted)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kLime, foregroundColor: Colors.black),
                onPressed: () {
                  final String name = nameCtrl.text.trim();
                  final String mac = macCtrl.text.trim().toUpperCase();
                  bool bad = false;
                  if (name.isEmpty) {
                    setLocal(() => nameError = 'اكتب اسم الشبكة');
                    bad = true;
                  }
                  if (!isMacAddress(mac)) {
                    setLocal(() => macError = 'العنوان لازم يكون زي A4:2B:8C:11:22:33');
                    bad = true;
                  }
                  if (bad) return;
                  Navigator.pop(ctx, HomeNetwork(ssid: name, bssid: mac));
                },
                child: const Text('ضيف'),
              ),
            ],
          );
        },
      );
    },
  );
}

bool isMacAddress(String value) {
  final RegExp re = RegExp(r'^([0-9A-F]{2}:){5}[0-9A-F]{2}$');
  return re.hasMatch(value.toUpperCase());
}

/// كارت الملاحظات الصريحة عن حدود التطبيق.
class LimitsCard extends StatelessWidget {
  const LimitsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kSurface2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const <Widget>[
          Text('حاجات لازم تعرفها بصراحة',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kText)),
          SizedBox(height: 10),
          _Line('العدّ بيتم على التليفون ده لوحده، من عدادات أندرويد نفسها.'),
          _Line('لو التليفون كان مقفول، أو التطبيق اتقفل بالقوة (Force stop)، الوقت ده مش محسوب.'),
          _Line('لو شغّال VPN الأرقام بتزيد شوية، لأن الترافيك بيتحسب مرتين.'),
          _Line('التطبيق مش بيقفل الواي فاي لوحده، بيديك زرار يوديك على المفتاح على طول.'),
          _Line('حجب الأجهزة من الراوتر نفسه (MAC block) لسه مش في النسخة دي.'),
          _Line('التطبيق بيكلّم صفحة الراوتر على شبكة البيت بس، ومفيش أي بيانات بتطلع بره التليفون.'),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            margin: const EdgeInsets.only(top: 7, left: 8),
            width: 6,
            height: 6,
            decoration: const BoxDecoration(color: kLime, shape: BoxShape.circle),
          ),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: kMuted, fontSize: 13, height: 1.6)),
          ),
        ],
      ),
    );
  }
}
