/// تحويل البايت لنص مقروء بالمصري.
String fmtBytes(int bytes) {
  if (bytes <= 0) return '0';
  const int gb = 1024 * 1024 * 1024;
  const int mb = 1024 * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} جيجا';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(0)} ميجا';
  return '${(bytes / 1024).toStringAsFixed(0)} كيلو';
}

/// نفس الرقم بالجيجا من غير كلمة جيجا (للعرض جانب الأرقام الكبيرة).
String fmtGbShort(int bytes) {
  const int gb = 1024 * 1024 * 1024;
  final double v = bytes / gb;
  if (v >= 100) return v.toStringAsFixed(0);
  if (v >= 10) return v.toStringAsFixed(1);
  return v.toStringAsFixed(2);
}

/// الأيام الباقية في الشهر الحالي، شامل النهاردة.
int daysLeftInMonth(int nowMillis) {
  final DateTime now = nowMillis > 0
      ? DateTime.fromMillisecondsSinceEpoch(nowMillis)
      : DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day);
  final DateTime lastDay = DateTime(now.year, now.month + 1, 0);
  return lastDay.difference(today).inDays + 1;
}

/// عدد أيام الشهر الحالي.
int daysInMonth(int nowMillis) {
  final DateTime now = nowMillis > 0
      ? DateTime.fromMillisecondsSinceEpoch(nowMillis)
      : DateTime.now();
  return DateTime(now.year, now.month + 1, 0).day;
}

/// اسم الشهر بالعربي.
String monthNameAr(int month) {
  const List<String> names = <String>[
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];
  if (month < 1 || month > 12) return '';
  return names[month - 1];
}
