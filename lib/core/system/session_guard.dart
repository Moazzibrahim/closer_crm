import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/constants/api_constants.dart';
import 'package:flutter_application_1/features/auth/presentation/screens/login_screen.dart';
import 'package:flutter_application_1/features/auth/providers/auth_provider.dart';
import 'package:flutter_application_1/features/auth/providers/crm_settings.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'license_service.dart';

// مفاتيح global عشان نقدر نخرّج اليوزر ونعرض رسالة من غير BuildContext
final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class SessionGuard {
  SessionGuard._();
  static bool _busy = false; // يمنع تنفيذ الخروج مرتين (socket + http مع بعض)

  /// نادها مرة واحدة في main() بعد Firebase.initializeApp
  static void attach(Dio dio) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (e, handler) {
          final res = e.response;
          final body = res?.data;
          final code = body is Map ? body['code']?.toString() : null;
          final msg = body is Map
              ? (body['message'] ?? '').toString().toLowerCase()
              : '';

          // 👈 مؤقت: يوريك الباك بيرجّع إيه بالظبط
          debugPrint(
            'SessionGuard: ${e.requestOptions.path} '
            '→ ${res?.statusCode} code=$code msg=$msg',
          );

          final isLogin = e.requestOptions.path.contains(Endpoints.login);

          if (res?.statusCode == 401 && !isLogin) {
            // الحساب متوقف: بالـ code أو بالرسالة
            if (code == 'ACCOUNT_DISABLED' || msg.contains('disabled')) {
              logoutLocally('deactivated');
            }
            // الأدمن عمل له logout: بالـ code أو بالرسالة
            else if (code == 'SESSION_REVOKED' ||
                msg.contains('logged out') ||
                msg.contains('revoked')) {
              logoutLocally('revoked');
            }
          } else if (res?.statusCode == 402 && code == 'LICENSE_BLOCKED') {
            LicenseService.instance.setBlocked(
              body is Map ? body['license'] : null,
            );
          }
          handler.next(e);
        },
      ),
    );
  }

  static const _messages = {
    'revoked': 'The admin logged you out.',
    'deactivated': 'Your account is disabled. Contact the admin.',
  };

  /// reason: revoked | deactivated | manual
  static Future<void> logoutLocally(String reason) async {
    if (_busy) return;
    _busy = true;
    try {
      final ctx = navigatorKey.currentContext;
      if (ctx == null) return;
      final auth = ctx.read<AuthProvider>();
      final crm = ctx.read<CrmSettingsProvider>();
      final prefs = await SharedPreferences.getInstance();
      if ((prefs.getString(ApiConfig.tokenKey) ?? '').isEmpty) {
        return; // خارج أصلاً
      }
      // الـ socket بيتقفل لوحده من SystemLayer لما user يبقى null
      // 👈 نطلّع اليوزر الأول، وبعدين ننضّف
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );

      await auth.logout();
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
      WidgetsBinding.instance.addPostFrameCallback((_) => crm.clear());

      final msg = _messages[reason];
      if (msg != null) {
        messengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 6)),
        );
      }
    } finally {
      _busy = false;
    }
  }
}
