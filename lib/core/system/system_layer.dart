import 'package:flutter/material.dart';
import 'package:flutter_application_1/app/theme/app_colors.dart';
import 'package:flutter_application_1/core/constants/api_constants.dart';
import 'package:flutter_application_1/features/auth/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'announcements_service.dart';
import 'license_service.dart';
import 'session_guard.dart';
import 'socket_service.dart';

class SystemLayer extends StatefulWidget {
  final Widget child;
  const SystemLayer({super.key, required this.child});
  @override
  State<SystemLayer> createState() => _SystemLayerState();
}

class _SystemLayerState extends State<SystemLayer> with WidgetsBindingObserver {
  late final AuthProvider _auth;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_sync); // login / logout / restore
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    _auth.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // بعد الـ login نشغّل كل حاجة، وبعد الخروج نقفلها
  Future<void> _sync() async {
    final logged = _auth.user != null;
    if (logged == _active) return;
    _active = logged;
    if (logged) {
      final token = (await SharedPreferences.getInstance()).getString(ApiConfig.tokenKey);
      if (!_active || token == null || token.isEmpty) return;
      SocketService.instance.connect(ApiConfig.baseUrl, token);
      LicenseService.instance.start();
      AnnouncementsService.instance.load();
    } else {
      SocketService.instance.disconnect();
      LicenseService.instance.stop();
      AnnouncementsService.instance.clear();
    }
  }

  // رجع من الخلفية → فحص تاني (الـ debounce جوه check)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _active) {
      LicenseService.instance.check();
      AnnouncementsService.instance.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lic = LicenseService.instance;
    final ann = AnnouncementsService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([lic, ann, _auth]),
      builder: (context, _) {
        final logged = _auth.user != null;
        final locked = logged && lic.blocked;
        final notice = logged && !locked ? lic.notice : null;
        final pinned = logged && !locked ? ann.pinned : <Announcement>[];
        final hasBars = notice != null || pinned.isNotEmpty;
        final top = MediaQuery.of(context).padding.top;

        // نبني الشرايط: أول واحدة بتاخد مسافة الـ status bar
        final bars = <Widget>[];
        if (notice != null) {
          bars.add(_Bar(
            tone: toneStyle(notice.tone),
            topPad: top,
            span: TextSpan(text: notice.text),
          ));
        }
        for (final a in pinned) {
          bars.add(_Bar(
            tone: toneStyle(a.tone),
            topPad: bars.isEmpty ? top : 0,
            span: TextSpan(children: [
              TextSpan(text: a.title, style: const TextStyle(fontWeight: FontWeight.w800)),
              if (a.firstLine.isNotEmpty) TextSpan(text: ' — ${a.firstLine}'),
            ]),
            onTap: () => ann.openById(a.id),
          ));
        }

        return Stack(
          children: [
            Column(
              children: [
                // slot ثابت في index 0 عشان الـ Navigator ما يتعملوش له remount
                hasBars
                    ? Material(color: Colors.transparent, child: Column(children: bars))
                    : const SizedBox.shrink(),
                Expanded(
                  key: const ValueKey('app-content'),
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: hasBars, // الشريط واخد مكان الـ status bar
                    child: widget.child,
                  ),
                ),
              ],
            ),

            // رسالة Closer (overlay جوه Overlay خاص بيها عشان الـ Slider/Chewie)
            if (logged && !locked && ann.current != null)
              Positioned.fill(
                child: Overlay(
                  key: ValueKey(ann.current!.id),
                  initialEntries: [
                    OverlayEntry(builder: (_) => AnnouncementOverlay(a: ann.current!)),
                  ],
                ),
              ),

            // شاشة القفل فوق كل حاجة
            if (locked) const Positioned.fill(child: LockScreen()),
          ],
        );
      },
    );
  }
}

class _Bar extends StatelessWidget {
  final ToneStyle tone;
  final double topPad;
  final InlineSpan span;
  final VoidCallback? onTap;
  const _Bar({required this.tone, required this.topPad, required this.span, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        color: tone.bg,
        padding: EdgeInsets.fromLTRB(14, topPad + 8, 14, 8),
        child: Row(
          children: [
            Icon(tone.icon, size: 18, color: tone.fg),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                span,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: tone.fg, height: 1.3),
              ),
            ),
            if (onTap != null)
              Text('View',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: tone.fg)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  شاشة القفل (مفيش خروج تلقائي، اليوزر هو اللي يختار)
// ─────────────────────────────────────────────
class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _busy = false;

  Future<void> _recheck() async {
    setState(() => _busy = true);
    await LicenseService.instance.check(force: true, refresh: true);
    if (!mounted) return;
    setState(() => _busy = false);
    // لو لسه مقفول نقوله، ولو اتفتح SystemLayer هيشيل الشاشة لوحده
    if (LicenseService.instance.blocked) {
      messengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('Still locked. Contact Closer to renew.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = LicenseService.instance.data ?? {};
    final state = l['state'];
    final title = state == 'locked'
        ? 'The CRM is locked'
        : l['plan'] == 'trial'
            ? 'Your trial has ended'
            : 'Your subscription has ended';
    final exp = l['expiresAt'] != null ? DateTime.tryParse('${l['expiresAt']}')?.toLocal() : null;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                        color: AppColors.gold.withOpacity(0.15), shape: BoxShape.circle),
                    child: const Icon(Icons.lock_rounded, size: 40, color: AppColors.gold),
                  ),
                  const SizedBox(height: 20),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  const Text(
                    'Contact Closer to renew. Your leads are still being received and saved, '
                    'and everything will reopen as soon as you renew.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                  ),
                  if (state != 'locked' && exp != null) ...[
                    const SizedBox(height: 10),
                    Text('Ended on ${fmtDate(exp)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.navy),
                      onPressed: _busy ? null : _recheck,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text("I've renewed, check again"),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => SessionGuard.logoutLocally('manual'),
                    child: const Text('Log out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}