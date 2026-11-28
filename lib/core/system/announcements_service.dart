// ignore_for_file: deprecated_member_use_from_same_package

import 'package:cached_network_image/cached_network_image.dart';
import 'package:chewie/chewie.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/app/theme/app_colors.dart';
import 'package:flutter_application_1/core/constants/api_constants.dart';
import 'package:flutter_application_1/core/utils/dio_client.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import 'license_service.dart';

class Announcement {
  final String id, title, text, tone;
  final bool pinned;
  final String? mediaKind, mediaUrl, mediaName; // image | audio | video | file

  Announcement.fromJson(Map j)
    : id = '${j['id']}',
      title = '${j['title'] ?? ''}',
      text = '${j['text'] ?? ''}',
      tone = '${j['tone'] ?? 'info'}',
      pinned = j['pinned'] == true,
      mediaKind = j['media'] is Map
          ? (j['media'] as Map)['kind']?.toString()
          : null,
      mediaUrl = j['media'] is Map
          ? (j['media'] as Map)['url']?.toString()
          : null,
      mediaName = j['media'] is Map
          ? (j['media'] as Map)['name']?.toString()
          : null;

  String get firstLine => text.trim().split('\n').first;
}

class AnnouncementsService extends ChangeNotifier {
  AnnouncementsService._();
  static final instance = AnnouncementsService._();
  static const _seenKey = 'closer.announcementsSeen';

  List<Announcement> items = [];
  Announcement? current; // الرسالة المعروضة حالياً (الـ overlay بيرسمها)
  String? pendingOpenId; // push وصل والرسايل لسه ما اتحمّلتش
  final List<Announcement> _queue = [];
  Set<String> _seen = {};

  List<Announcement> get pinned => items.where((a) => a.pinned).toList();

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tok = prefs.getString(ApiConfig.tokenKey);
      if (tok == null || tok.isEmpty) return; // مش عامل login
      _seen = (prefs.getStringList(_seenKey) ?? const []).toSet();

      final res = await DioClient.instance.dio.get('/announcements');
      final list = res.data is Map ? res.data['data'] : null;
      items = list is List
          ? [
              for (final e in list)
                if (e is Map) Announcement.fromJson(e),
            ]
          : [];
      notifyListeners();

      _consumePending();
      // أي رسالة id بتاعها مش متسجل تتعرض مرة واحدة
      for (final a in items) {
        if (!_seen.contains(a.id)) _enqueue(a);
      }
    } catch (e) {
      debugPrint('announcements load failed: $e');
    }
  }

  void clear() {
    items = [];
    current = null;
    _queue.clear();
    pendingOpenId = null;
    notifyListeners();
  }

  /// من الشريط الثابت أو من الضغط على الـ push
  Future<void> openById(String id) async {
    pendingOpenId = id;
    if (!_consumePending()) await load();
  }

  bool _consumePending() {
    final id = pendingOpenId;
    if (id == null) return false;
    final a = items.where((x) => x.id == id).firstOrNull;
    if (a == null) return false;
    pendingOpenId = null;
    _enqueue(a);
    return true;
  }

  void _enqueue(Announcement a) {
    if (current?.id == a.id || _queue.any((q) => q.id == a.id)) return;
    if (current == null) {
      current = a;
    } else {
      _queue.add(a);
    }
    notifyListeners();
  }

  /// زرار "تمام": نسجّل الـ id ونعرض اللي بعده
  Future<void> dismissCurrent() async {
    final a = current;
    if (a != null) {
      _seen.add(a.id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_seenKey, _seen.toList());
    }
    current = _queue.isEmpty ? null : _queue.removeAt(0);
    notifyListeners();
  }
}

// ─────────────────────────────────────────────
//  شكل الرسالة (بيتعرض كـ overlay من SystemLayer مش كـ route)
//  عشان ما يتعارضش مع Navigator بتاع الـ Splash
// ─────────────────────────────────────────────
class AnnouncementOverlay extends StatelessWidget {
  final Announcement a;
  const AnnouncementOverlay({super.key, required this.a});

  @override
  Widget build(BuildContext context) {
    final t = toneStyle(a.tone);
    final h = MediaQuery.of(context).size.height;
    return Material(
      color: Colors.black54,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 440, maxHeight: h * 0.8),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      color: t.bg,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(t.icon, color: t.fg),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              a.title.isEmpty ? 'Message from Closer' : a.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: t.fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (a.text.isNotEmpty)
                              Text(
                                a.text,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  height: 1.4,
                                ),
                              ),
                            if (a.mediaUrl != null) ...[
                              const SizedBox(height: 12),
                              AnnouncementMedia(a: a),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.navy,
                        ),
                        onPressed: AnnouncementsService.instance.dismissCurrent,
                        child: const Text('Got it'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AnnouncementMedia extends StatelessWidget {
  final Announcement a;
  const AnnouncementMedia({super.key, required this.a});

  bool get _isYoutube {
    final h = Uri.tryParse(a.mediaUrl ?? '')?.host ?? '';
    return h.contains('youtube.com') || h.contains('youtu.be');
  }

  @override
  Widget build(BuildContext context) {
    final url = a.mediaUrl!;
    switch (a.mediaKind) {
      case 'image':
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, __) => const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            errorWidget: (_, __, ___) => const Icon(Icons.broken_image_rounded),
          ),
        );
      case 'audio':
        return _AudioBox(url: url);
      case 'video':
        // يوتيوب بيتفتح بره التطبيق
        return _isYoutube
            ? _OpenButton(
                label: 'Watch on YouTube',
                icon: Icons.play_circle_rounded,
                url: url,
              )
            : _VideoBox(url: url);
      default: // file
        return _OpenButton(
          label: a.mediaName ?? 'Open file',
          icon: Icons.attach_file_rounded,
          url: url,
        );
    }
  }
}

class _OpenButton extends StatelessWidget {
  final String label, url;
  final IconData icon;
  const _OpenButton({
    required this.label,
    required this.icon,
    required this.url,
  });

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: Icon(icon),
    label: Text(label, overflow: TextOverflow.ellipsis),
    onPressed: () =>
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
  );
}

class _AudioBox extends StatefulWidget {
  final String url;
  const _AudioBox({required this.url});
  @override
  State<_AudioBox> createState() => _AudioBoxState();
}

class _AudioBoxState extends State<_AudioBox> {
  final _p = AudioPlayer();
  String? _err;

  @override
  void initState() {
    super.initState();
    _p.setUrl(widget.url).catchError((_) {
      if (mounted) setState(() => _err = 'Could not load audio');
      return null;
    });
  }

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_err != null) return Text(_err!);
    return Row(
      children: [
        StreamBuilder<PlayerState>(
          stream: _p.playerStateStream,
          builder: (_, s) {
            final playing = s.data?.playing ?? false;
            final done = s.data?.processingState == ProcessingState.completed;
            return IconButton(
              icon: Icon(
                playing && !done
                    ? Icons.pause_circle_rounded
                    : Icons.play_circle_rounded,
                size: 36,
              ),
              onPressed: () {
                if (done) {
                  _p.seek(Duration.zero);
                  _p.play();
                } else if (playing) {
                  _p.pause();
                } else {
                  _p.play();
                }
              },
            );
          },
        ),
        Expanded(
          child: StreamBuilder<Duration>(
            stream: _p.positionStream,
            builder: (_, pos) {
              final total = (_p.duration ?? Duration.zero).inMilliseconds;
              final v = (pos.data ?? Duration.zero).inMilliseconds;
              return Slider(
                value: v.clamp(0, total).toDouble(),
                max: total > 0 ? total.toDouble() : 1,
                onChanged: (x) => _p.seek(Duration(milliseconds: x.toInt())),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _VideoBox extends StatefulWidget {
  final String url;
  const _VideoBox({required this.url});
  @override
  State<_VideoBox> createState() => _VideoBoxState();
}

class _VideoBoxState extends State<_VideoBox> {
  late final VideoPlayerController _v;
  ChewieController? _c;
  bool _err = false;

  @override
  void initState() {
    super.initState();
    _v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _v
        .initialize()
        .then((_) {
          if (!mounted) return;
          setState(
            () => _c = ChewieController(
              videoPlayerController: _v,
              aspectRatio: _v.value.aspectRatio,
              allowFullScreen:
                  false, // الـ overlay فوق الـ Navigator، فمفيش route للـ fullscreen
            ),
          );
        })
        .catchError((_) {
          if (mounted) setState(() => _err = true);
        });
  }

  @override
  void dispose() {
    _c?.dispose();
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_err) {
      return _OpenButton(
        label: 'Open video',
        icon: Icons.play_circle_rounded,
        url: widget.url,
      );
    }
    if (_c == null) {
      return const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return AspectRatio(
      aspectRatio: _v.value.aspectRatio,
      child: Chewie(controller: _c!),
    );
  }
}
