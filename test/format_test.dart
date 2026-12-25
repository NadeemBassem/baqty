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

  test('daysLeftInMonth', () {
    final DateTime d = DateTime(2026, 12, 25, 10, 0);
    expect(daysLeftInMonth(d.millisecondsSinceEpoch), 7);
    final DateTime last = DateTime(2026, 12, 31, 23, 0);
    expect(daysLeftInMonth(last.millisecondsSinceEpoch), 1);
  });
}
