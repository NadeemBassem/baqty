import 'package:flutter/services.dart';

int _asInt(dynamic v) => v is num ? v.toInt() : 0;
bool _asBool(dynamic v) => v == true;
String _asStr(dynamic v) => v is String ? v : '';

class HomeNetwork {
  const HomeNetwork({required this.ssid, required this.bssid});
  final String ssid;
  final String bssid;
  String get label => ssid.isNotEmpty ? ssid : bssid;
}

class DayUsage {
  const DayUsage({required this.date, required this.bytes});
  final String date;
  final int bytes;
}

class QuotaState {
  const QuotaState({
    required this.usedBytes,
    required this.quotaBytes,
    required this.counting,
    required this.usageAccess,
    required this.locationGranted,
    required this.onboarded,
    required this.ssid,
    required this.bssid,
    required this.wifiConnected,
    required this.nameKnown,
    required this.locationEnabled,
    required this.nearbyGranted,
    required this.sdkInt,
    required this.requiredPermission,
    required this.isHome,
    required this.networks,
    required this.daily,
    required this.todayBytes,
    required this.weekBytes,
    required this.nowMillis,
  });

  final int usedBytes;
  final int quotaBytes;
  final bool counting;
  final bool usageAccess;
  final bool locationGranted;
  final bool onboarded;
  final String ssid;
  final String bssid;
  final bool wifiConnected;
  final bool nameKnown;
  final bool locationEnabled;
  final bool nearbyGranted;
  final int sdkInt;
  final String requiredPermission;
  final bool isHome;
  final List<HomeNetwork> networks;
  final List<DayUsage> daily;
  final int todayBytes;
  final int weekBytes;
  final int nowMillis;

  bool get hasQuota => quotaBytes > 0;
  bool get exceeded => hasQuota && usedBytes >= quotaBytes;

  int get remainingBytes {
    final int r = quotaBytes - usedBytes;
    return r < 0 ? 0 : r;
  }

  double get ratio {
    if (!hasQuota) return 0;
    final double r = usedBytes / quotaBytes;
    if (r < 0) return 0.0;
    if (r > 1) return 1.0;
    return r;
  }

  static const QuotaState empty = QuotaState(
    usedBytes: 0,
    quotaBytes: 0,
    counting: true,
    usageAccess: false,
    locationGranted: false,
    onboarded: false,
    ssid: '',
    bssid: '',
    wifiConnected: false,
    nameKnown: false,
    locationEnabled: false,
    nearbyGranted: false,
    sdkInt: 0,
    requiredPermission: 'none',
    isHome: false,
    networks: <HomeNetwork>[],
    daily: <DayUsage>[],
    todayBytes: 0,
    weekBytes: 0,
    nowMillis: 0,
  );

  factory QuotaState.fromMap(Map<dynamic, dynamic> m) {
    final List<HomeNetwork> nets = <HomeNetwork>[];
    final dynamic raw = m['networks'];
    if (raw is List) {
      for (final dynamic item in raw) {
        if (item is Map) {
          nets.add(HomeNetwork(ssid: _asStr(item['ssid']), bssid: _asStr(item['bssid'])));
        }
      }
    }
    final List<DayUsage> days = <DayUsage>[];
    final dynamic rawDays = m['daily'];
    if (rawDays is List) {
      for (final dynamic item in rawDays) {
        if (item is Map) {
          days.add(DayUsage(
            date: _asStr(item['date']),
            bytes: _asInt(item['bytes']),
          ));
        }
      }
    }
    days.sort((DayUsage a, DayUsage b) => a.date.compareTo(b.date));
    return QuotaState(
      usedBytes: _asInt(m['usedBytes']),
      todayBytes: _asInt(m['todayBytes']),
      weekBytes: _asInt(m['weekBytes']),
      daily: days,
      quotaBytes: _asInt(m['quotaBytes']),
      counting: _asBool(m['counting']),
      usageAccess: _asBool(m['usageAccess']),
      locationGranted: _asBool(m['locationGranted']),
      onboarded: _asBool(m['onboarded']),
      ssid: _asStr(m['ssid']),
      bssid: _asStr(m['bssid']),
      wifiConnected: _asBool(m['wifiConnected']),
      nameKnown: _asBool(m['nameKnown']),
      locationEnabled: _asBool(m['locationEnabled']),
      nearbyGranted: _asBool(m['nearbyGranted']),
      sdkInt: _asInt(m['sdkInt']),
      requiredPermission: _asStr(m['requiredPermission']),
      isHome: _asBool(m['isHome']),
      networks: nets,
      nowMillis: _asInt(m['now']),
    );
  }
}

class Baqty {
  static const MethodChannel _ch = MethodChannel('baqty/native');

  static Future<QuotaState> state() async {
    try {
      final dynamic res = await _ch.invokeMethod<dynamic>('state');
      if (res is Map) return QuotaState.fromMap(res);
    } catch (_) {}
    return QuotaState.empty;
  }

  static Future<void> setQuota(int bytes) => _call('setQuota', <String, dynamic>{'bytes': bytes});
  static Future<void> addNetwork(String ssid, String bssid) =>
      _call('addNetwork', <String, dynamic>{'ssid': ssid, 'bssid': bssid});
  static Future<void> removeNetwork(String ssid) =>
      _call('removeNetwork', <String, dynamic>{'ssid': ssid});
  static Future<void> setCounting(bool on) =>
      _call('setCounting', <String, dynamic>{'on': on});
  static Future<void> resetMonth() => _call('resetMonth', <String, dynamic>{});
  static Future<void> openUsageAccess() => _call('openUsageAccess', <String, dynamic>{});
  static Future<void> openWifiSettings() => _call('openWifi', <String, dynamic>{});
  static Future<void> setOnboarded() => _call('setOnboarded', <String, dynamic>{});
  static Future<void> openAppSettings() => _call('openAppSettings', <String, dynamic>{});
  static Future<void> openBatterySettings() => _call('openBattery', <String, dynamic>{});
  static Future<void> openLocationSettings() =>
      _call('openLocationSettings', <String, dynamic>{});

  /// بيطلب إذن الموقع (لازم عشان نعرف اسم الشبكة) وإذن الإشعارات.
  static Future<bool> requestPermissions() async {
    try {
      final dynamic r = await _ch.invokeMethod<dynamic>('requestPermissions');
      return r == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _call(String method, Map<String, dynamic> args) async {
    try {
      await _ch.invokeMethod<dynamic>(method, args);
    } catch (_) {}
  }
}
