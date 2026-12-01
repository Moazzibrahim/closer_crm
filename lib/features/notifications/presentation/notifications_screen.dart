// ignore_for_file: deprecated_member_use, deprecated_member_use_from_same_package
import 'package:flutter/material.dart';
import 'package:flutter_application_1/app/theme/app_colors.dart';
import 'package:flutter_application_1/features/leads/presentation/screens/lead_details_screen_master.dart';
import 'package:flutter_application_1/features/notifications/provider/notifications_provider.dart';
import 'package:provider/provider.dart';

class NotificationsScreen extends StatelessWidget {
  final LeadDetailsConfig detailsConfig;
  final bool allowAssignTeamLeader;
  final String? teamOwnerId;
  final bool teamOwnerIsManager;
  final String? teamOwnerName;
  final bool canResetCreationDate;
  final bool useUserLookup;

  const NotificationsScreen({
    super.key,
    this.detailsConfig = LeadDetailsConfig.admin,
    this.allowAssignTeamLeader = true,
    this.teamOwnerId,
    this.teamOwnerIsManager = false,
    this.teamOwnerName,
    this.canResetCreationDate = true,
    this.useUserLookup = false,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => NotificationsFeedProvider()
        ..load()
        ..markSeen(),
      child: _NotificationsView(
        detailsConfig: detailsConfig,
        allowAssignTeamLeader: allowAssignTeamLeader,
        teamOwnerId: teamOwnerId,
        teamOwnerIsManager: teamOwnerIsManager,
        teamOwnerName: teamOwnerName,
        canResetCreationDate: canResetCreationDate,
        useUserLookup: useUserLookup,
      ),
    );
  }
}

class _NotificationsView extends StatefulWidget {
  final LeadDetailsConfig detailsConfig;
  final bool allowAssignTeamLeader;
  final String? teamOwnerId;
  final bool teamOwnerIsManager;
  final String? teamOwnerName;
  final bool canResetCreationDate;
  final bool useUserLookup;

  const _NotificationsView({
    required this.detailsConfig,
    required this.allowAssignTeamLeader,
    required this.teamOwnerId,
    required this.teamOwnerIsManager,
    required this.teamOwnerName,
    required this.canResetCreationDate,
    required this.useUserLookup,
  });

  @override
  State<_NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<_NotificationsView> {
  final _scroll = ScrollController();
  static const _filters = ['All', 'Unread'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      if (_scroll.position.maxScrollExtent - _scroll.position.pixels < 300) {
        context.read<NotificationsFeedProvider>().loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // ───────────────── Dubai time helpers ─────────────────
  // دبي UTC+4 ثابت (من غير توقيت صيفي)، فنحسبه من الـ UTC
  // عشان الوقت يطلع صح مهما كان توقيت الموبايل.
  DateTime _dubai(DateTime d) => d.toUtc().add(const Duration(hours: 4));

  // 8:31 PM
  String _clock(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  // 28 Nov · 8:31 PM  (السنة بتظهر بس لو مش السنة الحالية)
  String _stamp(DateTime t) {
    final d = _dubai(t);
    final now = _dubai(DateTime.now());
    final date = d.year == now.year
        ? '${d.day} ${_months[d.month - 1]}'
        : '${d.day} ${_months[d.month - 1]} ${d.year}';
    return '$date · ${_clock(d)}';
  }

  // Today / Yesterday / Earlier بتاريخ دبي
  String _group(DateTime t) {
    final d = _dubai(t);
    final n = _dubai(DateTime.now());
    final diff = DateTime.utc(
      n.year,
      n.month,
      n.day,
    ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return 'Earlier';
  }

  String _ago(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(m), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _open(BellNotification n) async {
    final p = context.read<NotificationsFeedProvider>();
    p.markRead(n);
    if (n.leadId == null) return;
    if (!n.canOpen) {
      _toast('You no longer have access to this lead');
      return;
    }
    final r = await p.checkAccess(n);
    if (!mounted) return;
    if (!r.ok || r.leadId == null) {
      _toast(r.reason ?? 'You cannot open this lead');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LeadDetailsScreen(
          leadId: r.leadId!,
          config: widget.detailsConfig,
          allowAssignTeamLeader: widget.allowAssignTeamLeader,
          teamOwnerId: widget.teamOwnerId,
          teamOwnerIsManager: widget.teamOwnerIsManager,
          teamOwnerName: widget.teamOwnerName,
          canResetCreationDate: widget.canResetCreationDate,
          useUserLookup: widget.useUserLookup,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<NotificationsFeedProvider>();

    final groups = <String>[];
    for (final n in p.items) {
      final g = _group(n.createdAt);
      if (!groups.contains(g)) groups.add(g);
    }

    Widget body;
    if (p.loading && p.items.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (p.error != null && p.items.isEmpty) {
      body = _buildError(p);
    } else if (p.items.isEmpty) {
      body = RefreshIndicator(
        onRefresh: p.load,
        child: ListView(
          children: [const SizedBox(height: 80), _buildEmptyState()],
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: p.load,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            for (final g in groups) ...[
              _buildGroupTitle(g),
              for (final n in p.items.where((e) => _group(e.createdAt) == g))
                _buildTile(p, n),
            ],
            if (p.loadingMore)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          _buildHeader(context, p),
          Expanded(child: body),
        ],
      ),
    );
  }

  // ───────────────── Group title ─────────────────
  Widget _buildGroupTitle(String g) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
      child: Row(
        children: [
          Text(
            g.toUpperCase(),
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1, color: AppColors.line)),
        ],
      ),
    );
  }

  // ───────────────── Header ─────────────────
  Widget _buildHeader(BuildContext context, NotificationsFeedProvider p) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.topbar, AppColors.navyLight],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                    color: Colors.white,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.12),
                    ),
                  ),
                  const Spacer(),
                  if (p.mineUnread > 0)
                    TextButton.icon(
                      onPressed: p.markAllRead,
                      icon: const Icon(
                        Icons.done_all_rounded,
                        size: 18,
                        color: AppColors.logoTeal,
                      ),
                      label: const Text(
                        'Mark all as read',
                        style: TextStyle(
                          color: AppColors.logoTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Row(
                  children: [
                    const Text(
                      'Notifications',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (p.mineUnread > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${p.mineUnread} new',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if ((p.scope ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 2),
                  child: Text(
                    p.scope!,
                    style: TextStyle(
                      color: AppColors.logoTeal.withOpacity(0.9),
                      fontSize: 12.5,
                    ),
                  ),
                ),
              // التوقيت المعروض في الكروت
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 12,
                      color: Colors.white.withOpacity(0.55),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Times shown in Dubai time (GST)',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.55),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Row(
                  children: List.generate(_filters.length, (i) {
                    final selected = (i == 1) == p.unreadOnly;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => p.setUnreadOnly(i == 1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primary
                                : Colors.white.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : Colors.white.withOpacity(0.18),
                            ),
                          ),
                          child: Text(
                            _filters[i],
                            style: const TextStyle(
                              color: Colors.white, // واضح على الحالتين
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────── Tile ─────────────────
  Widget _buildTile(NotificationsFeedProvider p, BellNotification n) {
    final style = _typeStyle(n.type);
    final unread = n.mine && !n.read;
    final hasLead = n.leadId != null;

    final tile = Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: unread
            ? Color.alphaBlend(
                AppColors.primary.withOpacity(0.05),
                AppColors.panel,
              )
            : AppColors.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: unread ? AppColors.primary.withOpacity(0.45) : AppColors.line,
          width: unread ? 1.3 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.topbar.withOpacity(unread ? 0.07 : 0.03),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _open(n),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // أيقونة النوع
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: style.color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(style.icon, color: style.color, size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // العنوان + نقطة الغير مقروء
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              n.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.text,
                                fontSize: 15,
                                fontWeight: unread
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (unread)
                            Container(
                              width: 9,
                              height: 9,
                              margin: const EdgeInsets.only(left: 8),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        n.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),

                      // شارات: لمين / مين عمل الحدث / العدد
                      if ((n.forName ?? '').isNotEmpty ||
                          (n.actorName ?? '').isNotEmpty ||
                          n.count > 1) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if ((n.actorName ?? '').isNotEmpty)
                              _chip(Icons.person_rounded, n.actorName!),
                            if ((n.forName ?? '').isNotEmpty)
                              _chip(Icons.arrow_forward_rounded, n.forName!),
                            if (n.count > 1)
                              _chip(
                                Icons.layers_rounded,
                                '×${n.count}',
                                color: style.color,
                              ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 12),
                      const Divider(height: 1, color: AppColors.line),
                      const SizedBox(height: 10),

                      // الفوتر: الوقت بالظبط (دبي) + منذ كام + سهم
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time_rounded,
                            size: 14,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              _stamp(n.createdAt), // 28 Nov · 8:31 PM
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _ago(n.createdAt),
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                          const Spacer(),
                          if (hasLead)
                            Icon(
                              n.canOpen
                                  ? Icons.chevron_right_rounded
                                  : Icons.lock_outline_rounded,
                              size: n.canOpen ? 22 : 16,
                              color: AppColors.textMuted,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // المسح بيشتغل على إشعاراتك إنت بس (الباقي 404)
    if (!n.mine) return tile;

    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => p.remove(n),
      background: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.only(right: 24),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: AppColors.danger,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
      child: tile,
    );
  }

  // كبسولة صغيرة للمعلومات الإضافية
  Widget _chip(IconData icon, String text, {Color? color}) {
    final c = color ?? AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withOpacity(0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(NotificationsFeedProvider p) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 42,
              color: AppColors.danger,
            ),
            const SizedBox(height: 10),
            Text(
              p.error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.dangerText),
            ),
            const SizedBox(height: 6),
            TextButton(onPressed: p.load, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withOpacity(0.08),
              ),
              child: const Icon(
                Icons.notifications_off_outlined,
                size: 52,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              "You're all caught up",
              style: TextStyle(
                color: AppColors.text,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'No notifications to show right now.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _TypeStyle _typeStyle(String type) {
    switch (type) {
      case 'lead_created':
      case 'lead_created_by_me':
        return const _TypeStyle(
          Icons.person_add_alt_1_rounded,
          Color(0xFF2F9E6E),
        );
      case 'lead_assigned':
      case 'lead_assigned_by_me':
        return const _TypeStyle(
          Icons.assignment_ind_rounded,
          Color(0xFF3B82F6),
        );
      case 'lead_comment':
      case 'comment_by_me':
        return const _TypeStyle(Icons.chat_bubble_rounded, AppColors.primary);
      case 'lead_reply':
      case 'reply_by_me':
        return const _TypeStyle(Icons.reply_rounded, Color(0xFF8B5CF6));
      case 'system': // 👈 الاشتراك + رسايل Closer
        return const _TypeStyle(Icons.campaign_rounded, AppColors.accent);
      default:
        return const _TypeStyle(
          Icons.notifications_rounded,
          AppColors.navyLight,
        );
    }
  }
}

class _TypeStyle {
  final IconData icon;
  final Color color;
  const _TypeStyle(this.icon, this.color);
}
