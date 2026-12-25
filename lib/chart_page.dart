import 'package:flutter/material.dart';
import 'api.dart';
import 'format.dart';
import 'theme.dart';

/// «قارن الاستهلاك» — أعمدة لكل يوم في الدورة الحالية (من تاريخ التجديد لتاريخ
/// التجديد اللي بعده)، مش أيام الشهر الميلادي.
class UsageChartPage extends StatelessWidget {
  const UsageChartPage({super.key, required this.state});

  final QuotaState state;

  String _key(DateTime d) {
    final String m = d.month < 10 ? '0${d.month}' : '${d.month}';
    final String day = d.day < 10 ? '0${d.day}' : '${d.day}';
    return '${d.year}-$m-$day';
  }

  @override
  Widget build(BuildContext context) {
    final DateTime start = state.cycleStart > 0
        ? state.cycleStartDate
        : DateTime.now();
    final DateTime last = state.cycleEnd > 0
        ? state.cycleLastDate
        : DateTime.now();
    final int total = state.cycleDays > 0
        ? state.cycleDays
        : last.difference(start).inDays + 1;

    final List<DateTime> days = List<DateTime>.generate(
      total < 1 ? 1 : total,
      (int i) => DateTime(start.year, start.month, start.day + i),
    );

    final Map<String, int> byKey = <String, int>{};
    for (final DayUsage d in state.daily) {
      byKey[d.date] = (byKey[d.date] ?? 0) + d.bytes;
    }

    int maxBytes = 0;
    int maxIndex = -1;
    int cycleTotal = 0;
    int countedDays = 0;
    for (int i = 0; i < days.length; i++) {
      final int v = byKey[_key(days[i])] ?? 0;
      cycleTotal += v;
      if (v > 0) countedDays++;
      if (v > maxBytes) {
        maxBytes = v;
        maxIndex = i;
      }
    }
    final int avg = countedDays > 0 ? (cycleTotal / countedDays).round() : 0;
    final DateTime next = state.cycleEnd > 0
        ? state.nextRenewalDate
        : DateTime(start.year, start.month + 1, start.day);

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('مقارنة الاستهلاك')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kSurface2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text(
                  'استهلاكك اليومي في الدورة',
                  style: TextStyle(
                      color: kText, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'من ${fmtDayMonthAr(start)} لـ ${fmtDayMonthAr(last)} — '
                  'يوم ${state.hasRenewDay ? state.renewDay : start.day} من كل شهر',
                  style: const TextStyle(color: kMuted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: _chart(days, byKey, maxBytes, maxIndex),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Container(width: 2, height: 14, color: kLime),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'الخط الأخضر = التجديد الجاي ${fmtDayMonthAr(next)}',
                        style: const TextStyle(color: kMuted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (maxBytes > 0)
                  Text(
                    'أكتر يوم: ${fmtDayMonthAr(days[maxIndex])} — ${fmtBytes(maxBytes)}',
                    style: const TextStyle(
                        color: kLime, fontSize: 13, fontWeight: FontWeight.w700),
                  )
                else
                  const Text('لسه مفيش استهلاك متسجل في الدورة دي',
                      style: TextStyle(color: kMuted, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: kSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kSurface2),
            ),
            child: Column(
              children: <Widget>[
                _row('إجمالي الدورة', fmtBytes(cycleTotal)),
                const Divider(height: 1, color: kSurface2),
                _row('متوسط اليوم', countedDays > 0 ? fmtBytes(avg) : '—'),
                const Divider(height: 1, color: kSurface2),
                _row('أيام فيها استهلاك', '$countedDays يوم'),
                const Divider(height: 1, color: kSurface2),
                _row('أيام الدورة', '$total يوم — فاضل ${state.daysLeft}'),
                const Divider(height: 1, color: kSurface2),
                _row('الباقة',
                    state.hasQuota ? fmtBytes(state.quotaBytes) : 'مش محددة'),
                const Divider(height: 1, color: kSurface2),
                _row('فاضل في الدورة',
                    state.hasQuota ? fmtBytes(state.remainingBytes) : '—'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'الاستهلاك بيتحسب على التليفون ده لوحده. الأيام اللي التليفون كان مقفول فيها '
            'أو التطبيق متوقف بالقوة مش محسوبة.',
            style: TextStyle(color: kMuted, fontSize: 12, height: 1.7),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
          Text(label, style: const TextStyle(color: kMuted, fontSize: 13)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  color: kText, fontSize: 13, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _chart(
      List<DateTime> days, Map<String, int> byKey, int maxBytes, int maxIndex) {
    const double barArea = 162;
    final int total = days.length;
    final List<Widget> bars = <Widget>[];
    for (int i = 0; i < total; i++) {
      final DateTime d = days[i];
      final int v = byKey[_key(d)] ?? 0;
      final bool isMax = i == maxIndex && v > 0;
      final double frac = maxBytes > 0 ? v / maxBytes : 0.0;
      double h = v > 0 ? barArea * frac : 2;
      if (v > 0 && h < 3) h = 3;
      final bool showLabel =
          i == 0 || i == total - 1 || d.day == 1 || d.day % 5 == 0 || isMax;
      bars.add(Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            SizedBox(
              height: 15,
              child: isMax
                  ? FittedBox(
                      child: Text(
                        fmtGbShort(v),
                        style: const TextStyle(
                            color: kLime,
                            fontSize: 10,
                            fontWeight: FontWeight.w700),
                      ),
                    )
                  : null,
            ),
            Container(
              height: h,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: isMax
                    ? kLime
                    : (v > 0 ? const Color(0xA6B6FF3B) : kSurface2),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(3)),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 12,
              child: Text(
                showLabel ? '${d.day}' : '',
                style: TextStyle(
                    color: isMax ? kLime : kMuted,
                    fontSize: 9,
                    fontWeight: isMax ? FontWeight.w700 : FontWeight.w400),
              ),
            ),
          ],
        ),
      ));
    }
    // خط التجديد في آخر الدورة (العربي بيمشي من اليمين للشمال، فآخر عمود على الشمال).
    bars.add(Container(width: 2, height: barArea + 31, color: kLime));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: bars,
    );
  }
}
