// ignore_for_file: use_build_context_synchronously, deprecated_member_use_from_same_package

import 'dart:io'; // 👈 جديد (Platform)

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // 👈 جديد (MethodChannel)
import 'package:flutter_application_1/app/theme/app_colors.dart';
import 'package:flutter_application_1/core/constants/api_constants.dart'; // 👈 جديد (Endpoints)
import 'package:flutter_application_1/core/utils/dio_client.dart';
import 'package:flutter_application_1/features/auth/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart'; // 👈 جديد

// بيفتح شاشة إعدادات إشعارات التطبيق على Android (الكود native في MainActivity)
const _androidIntent = MethodChannel('app/open_notification_settings');

class NotificationsCard extends StatefulWidget {
  const NotificationsCard({super.key});
  @override
  State<NotificationsCard> createState() => _NotificationsCardState();
}

class _NotificationsCardState extends State<NotificationsCard>
    with WidgetsBindingObserver {
  AuthorizationStatus? _status;
  bool _busy = false;

  bool get _on =>
      _status == AuthorizationStatus.authorized ||
      _status == AuthorizationStatus.provisional;
  bool get _denied => _status == AuthorizationStatus.denied;

  bool _enabled = true; // اختيار اليوزر (سويتش التطبيق)
  bool get _active => _on && _enabled; // شغّال فعلاً

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // اليوزر رجع من إعدادات الموبايل → نحدّث الحالة
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await FirebaseMessaging.instance.getNotificationSettings();
    final auth = context.read<AuthProvider>();
    final en = await auth.notificationsEnabled();
    if (!mounted) return;
    setState(() {
      _status = s.authorizationStatus;
      _enabled = en;
    });
    if (_on && en) auth.syncFcmToken(force: true);
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    try {
      if (_denied) {
        // الـ OS مش هيطلع dialog تاني → نفتح إعدادات الإشعارات للتطبيق
        if (Platform.isIOS) {
          await launchUrl(Uri.parse('app-settings:')); // 👈 iOS
        } else {
          await _androidIntent.invokeMethod('open'); // 👈 Android
        }
      } else {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        await _refresh();
      }
    } catch (e) {
      _snack('Could not open settings');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool v) async {
    setState(() {
      _enabled = v; // نحدّث الشكل فوراً
      _busy = true;
    });
    try {
      await context.read<AuthProvider>().setNotificationsEnabled(v);
    } catch (_) {
      if (mounted) setState(() => _enabled = !v); // فشل → نرجّع
      _snack('Could not update notifications');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendTest() async {
    setState(() => _busy = true);
    try {
      // بيوصل لكل أجهزتك
      await DioClient.instance.dio.post(Endpoints.notificationTest);
      _snack('Test sent to all your devices');
    } catch (e) {
      _snack('Could not send test');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = _active ? AppColors.primary : AppColors.neutral;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1E1E1E) : AppColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: dark ? Colors.white10 : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _active
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_off_rounded,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _active
                            ? 'Notifications are on'
                            : 'Notifications are off',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: dark ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _active
                            ? 'You will get alerts for new leads, assignments and comments.'
                            : _on
                            ? 'Paused for this device. Turn the switch on to receive them.'
                            : _denied
                            ? 'Blocked for this app. Open settings to allow them.'
                            : 'Turn on alerts for new leads, assignments and comments.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_on) ...[
              // السويتش: تشغيل / إيقاف الإشعارات على الجهاز ده
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeColor: accent,
                title: const Text(
                  'Receive notifications',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                value: _enabled,
                onChanged: _busy ? null : _toggle,
              ),
              if (_enabled)
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _sendTest,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Send test'),
                  ),
                ),
            ] else
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                  ),
                  onPressed: _busy ? null : _enable,
                  child: Text(
                    _denied ? 'Open settings' : 'Enable notifications',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
