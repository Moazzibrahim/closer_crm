import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/utils/dio_client.dart';

// ── ألوان الـ tone (مشتركة بين شريط الاشتراك وإشعارات Closer) ──
class ToneStyle {
  final Color bg, fg;
  final IconData icon;
  const ToneStyle(this.bg, this.fg, this.icon);
}

ToneStyle toneStyle(String tone) {
  switch (tone) {
    case 'danger':
      return const ToneStyle(Color(0xFFFDECEC), Color(0xFFB42318), Icons.error_rounded);
    case 'warn':
      return const ToneStyle(Color(0xFFFFF4D6), Color(0xFF93370D), Icons.warning_amber_rounded);
    case 'success':
      return const ToneStyle(Color(0xFFE3F5EA), Color(0xFF067647), Icons.check_circle_rounded);
    default: // info
      return const ToneStyle(Color(0xFFE6F0FF), Color(0xFF1D4ED8), Icons.info_rounded);
  }
}

const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
String fmtDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
String _d(int n) => n == 1 ? 'day' : 'days';

class LicenseNotice {
  final String tone; // danger | warn | info | success
  final String text;
  LicenseNotice(this.tone, this.text);
}

/// قواعد الشريط حسب الجدول (أول قاعدة تنطبق). blocked → null (بتظهر شاشة القفل)
LicenseNotice? licenseNotice(Map<String, dynamic>? l) {
  if (l == null || l['enabled'] != true || l['blocked'] == true) return null;

  final trial = l['plan'] == 'trial';
  final exp = l['expiresAt'] != null ? DateTime.tryParse('${l['expiresAt']}')?.toLocal() : null;
  final days = (l['daysLeft'] as num?)?.toInt();
  final ev = l['lastEvent'] is Map ? (l['lastEvent'] as Map)['action'] : null;
  final state = l['state'];

  // 2) فترة السماح
  if (state == 'grace') {
    final n = (l['graceDaysLeft'] as num?)?.toInt() ?? 0;
    return LicenseNotice('danger',
        'Your subscription has ended. The CRM will lock in $n ${_d(n)}, renew now.');
  }

  // 3 + 4) active
  if (state == 'active' && exp != null && days != null) {
    if (days <= 0) {
      return LicenseNotice('danger',
          trial ? 'Your trial ends today.' : 'Your subscription ends today.');
    }
    if (days <= 30 || trial) {
      return LicenseNotice(
        days <= 7 ? 'warn' : 'info',
        trial
            ? 'Your trial ends in $days ${_d(days)} (${fmtDate(exp)}). Contact Closer to activate.'
            : 'Your subscription ends in $days ${_d(days)} (${fmtDate(exp)}). Contact Closer to renew.',
      );
    }
  }

  // 5) lifetime
  if (state == 'lifetime' && ['lifetime', 'unlock', 'set'].contains(ev)) {
    return LicenseNotice('success', 'Your CRM is activated permanently.');
  }
  // 6) renew
  if (ev == 'renew') {
    return LicenseNotice('success',
        'Your subscription was renewed.${exp != null ? ' Active until ${fmtDate(exp)}.' : ''}');
  }
  // 7) unlock
  if (ev == 'unlock') {
    return LicenseNotice('success',
        'The CRM is active again.${exp != null ? ' Active until ${fmtDate(exp)}.' : ''}');
  }
  // 8) set
  if (ev == 'set' && exp != null) {
    return LicenseNotice('info', 'Subscription active until ${fmtDate(exp)}.');
  }
  return null; // 9)
}

class LicenseService extends ChangeNotifier {
  LicenseService._();
  static final instance = LicenseService._();

  Map<String, dynamic>? data;
  Timer? _timer;
  bool _busy = false;
  DateTime? _last;

  bool get blocked => data?['enabled'] == true && data?['blocked'] == true;
  LicenseNotice? get notice => licenseNotice(data);

  /// بعد الـ login: فحص فوري + كل 5 دقايق
  void start() {
    _timer?.cancel();
    check(force: true);
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => check());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    data = null;
    _last = null;
    notifyListeners();
  }

  /// force: يتخطى الـ debounce (socket / push)
  /// refresh: يضيف ?refresh=1 (زرار "جددت، افحص تاني" بس)
  Future<void> check({bool force = false, bool refresh = false}) async {
    if (_busy) return;
    if (!force && _last != null && DateTime.now().difference(_last!) < const Duration(seconds: 30)) {
      return; // resume متكرر من غير لازمة
    }
    _busy = true;
    try {
      final res = await DioClient.instance.dio.get(
        '/license',
        queryParameters: refresh ? {'refresh': 1} : null,
      );
      final d = res.data is Map ? res.data['data'] : null;
      if (d is Map) {
        data = Map<String, dynamic>.from(d);
        _last = DateTime.now();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('license check failed: $e'); // فشل الفحص مايقفلش التطبيق
    } finally {
      _busy = false;
    }
  }

  /// من الـ interceptor لما أي API يرجّع 402
  void setBlocked(dynamic lic) {
    data = lic is Map
        ? Map<String, dynamic>.from(lic)
        : {...?data, 'enabled': true, 'blocked': true};
    notifyListeners();
  }
}