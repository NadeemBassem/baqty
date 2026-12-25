import 'package:flutter/material.dart';
import 'api.dart';
import 'format.dart';
import 'theme.dart';

class UsageChartPage extends StatelessWidget {
  const UsageChartPage({super.key, required this.state});

  final QuotaState state;

  @override
  Widget build(BuildContext context) {
    final DateTime now = state.nowMillis > 0
        ? DateTime.fromMillisecondsSinceEpoch(state.nowMillis)
        : DateTime.now();
    final int total = daysInMonth(state.nowMillis);

    final Map<int, int> byDay = <int, int>{};
    for (final DayUsage d in state.daily) {
      final DateTime? dt = DateTime.tryParse(d.date);
      if (dt == null) continue;
      if (dt.year != now.year || dt.month != now.month) continue;
      byDay[dt.day] = (byDay[dt.day] ?? 0) + d.bytes;
    }

    int maxBytes = 0;
    int maxDay = 0;
    int monthTotal = 0;
    int countedDays = 0;
    for (int i = 1; i <= total; i++) {
      final int v = byDay[i] ?? 0;
      monthTotal += v;
      if (v > 0) countedDays++;
      if (v > maxBytes) {
        maxBytes = v;
        maxDay = i;
      }
    }
    final int avg = countedDays > 0 ? (monthTotal / countedDays).round() : 0;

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
                Text(
                  'استهلاكك اليومي في ${monthNameAr(now.month)}',
                  style: const TextStyle(
                      color: kText, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text('كل عمود يوم. العمود الفاتح هو أكتر يوم استهلكت فيه.',
                    style: TextStyle(color: kMuted, fontSize: 12)),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: _chart(total, byDay, maxBytes, maxDay),
                ),
                const SizedBox(height: 10),
                if (maxBytes > 0)
                  Text(
                    'أكتر يوم: $maxDay ${monthNameAr(now.month)} — ${fmtBytes(maxBytes)}',
                    style: const TextStyle(
                        color: kLime, fontSize: 13, fontWeight: FontWeight.w700),
                  )
                else
                  const Text('لسه مفيش استهلاك متسجل الشهر ده',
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
                _row('إجمالي الشهر', fmtBytes(monthTotal)),
                const Divider(height: 1, color: kSurface2),
                _row('متوسط اليوم', countedDays > 0 ? fmtBytes(avg) : '—'),
                const Divider(height: 1, color: kSurface2),
                _row('أيام فيها استهلاك', '$countedDays يوم'),
                const Divider(height: 1, color: kSurface2),
                _row('الباقة الشهرية',
                    state.hasQuota ? fmtBytes(state.quotaBytes) : 'مش محددة'),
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

  Widget _chart(int total, Map<int, int> byDay, int maxBytes, int maxDay) {
    const double barArea = 162;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List<Widget>.generate(total, (int i) {
        final int day = i + 1;
        final int v = byDay[day] ?? 0;
        final bool isMax = day == maxDay && v > 0;
        final double frac = maxBytes > 0 ? v / maxBytes : 0.0;
        double h = v > 0 ? barArea * frac : 2;
        if (v > 0 && h < 3) h = 3;
        final bool showLabel = day == 1 || day % 5 == 0 || day == total || isMax;
        return Expanded(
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
                  showLabel ? '$day' : '',
                  style: TextStyle(
                      color: isMax ? kLime : kMuted,
                      fontSize: 9,
                      fontWeight: isMax ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
