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

/// الساعة والدقيقة من وقت بالمللي ثانية: «14:35».
String fmtClock(int millis) {
  if (millis <= 0) return '—';
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(millis);
  final String h = d.hour < 10 ? '0${d.hour}' : '${d.hour}';
  final String m = d.minute < 10 ? '0${d.minute}' : '${d.minute}';
  return '$h:$m';
}

/// مدة بالمللي ثانية بشكل مفهوم: «3 ساعة 12 دقيقة».
String fmtDuration(int millis) {
  if (millis <= 0) return '—';
  final int totalMinutes = millis ~/ 60000;
  final int days = totalMinutes ~/ (60 * 24);
  final int hours = (totalMinutes ~/ 60) % 24;
  final int minutes = totalMinutes % 60;
  if (days > 0) return '$days يوم $hours ساعة';
  if (hours > 0) return '$hours ساعة $minutes دقيقة';
  return '$minutes دقيقة';
}

/// تاريخ مختصر بالعربي: «12 ديسمبر».
String fmtDayMonthAr(DateTime d) => '${d.day} ${monthNameAr(d.month)}';

/// اسم الشهر بالعربي.
String monthNameAr(int month) {
  const List<String> names = <String>[
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];
  if (month < 1 || month > 12) return '';
  return names[month - 1];
}
