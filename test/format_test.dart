import 'package:flutter_test/flutter_test.dart';
import 'package:baqty/format.dart';

void main() {
  test('fmtBytes بيحوّل صح', () {
    expect(fmtBytes(0), '0');
    expect(fmtBytes(1024 * 1024), '1 ميجا');
    expect(fmtBytes(1024 * 1024 * 1024), '1.00 جيجا');
    expect(fmtBytes(2 * 1024 * 1024 * 1024), '2.00 جيجا');
  });

  test('fmtGbShort بيقصّر الرقم', () {
    expect(fmtGbShort(1024 * 1024 * 1024), '1.00');
    expect(fmtGbShort(20 * 1024 * 1024 * 1024), '20.0');
    expect(fmtGbShort(200 * 1024 * 1024 * 1024), '200');
  });

  test('fmtDayMonthAr بيكتب اليوم والشهر بالعربي', () {
    expect(fmtDayMonthAr(DateTime(2026, 12, 25)), '25 ديسمبر');
    expect(fmtDayMonthAr(DateTime(2026, 1, 1)), '1 يناير');
  });

  test('fmtClock وfmtDuration', () {
    expect(fmtClock(0), '—');
    final DateTime d = DateTime(2026, 12, 25, 14, 35);
    expect(fmtClock(d.millisecondsSinceEpoch), '14:35');
    expect(fmtDuration(0), '—');
    expect(fmtDuration(3 * 60 * 60 * 1000 + 12 * 60 * 1000), '3 ساعة 12 دقيقة');
    expect(fmtDuration(5 * 60 * 1000), '5 دقيقة');
  });

  test('monthNameAr', () {
    expect(monthNameAr(1), 'يناير');
    expect(monthNameAr(12), 'ديسمبر');
    expect(monthNameAr(13), '');
  });
}
