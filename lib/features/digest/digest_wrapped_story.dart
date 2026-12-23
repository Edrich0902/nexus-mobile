import 'dart:async';
import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

String _fmt(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m > 0 ? '${h}h ${m}m' : '${h}h';
}

class DigestWrappedStory extends StatefulWidget {
  const new({required this.digest, required this.mode, super.key});

  final Json digest;
  final String mode;

  static Future<void> open(BuildContext context, Json digest, String mode) => Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, _, _) => DigestWrappedStory(digest: digest, mode: mode),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );

  @override
  State<DigestWrappedStory> createState() => _DigestWrappedStoryState();
}

class _DigestWrappedStoryState extends State<DigestWrappedStory> with SingleTickerProviderStateMixin {
  static const _slideDuration = Duration(milliseconds: 6500);

  final _pageCtrl = PageController();
  late final AnimationController _progress = AnimationController(vsync: this, duration: _slideDuration)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _next();
    });

  int _index = 0;
  bool _paused = false;
  late final List<_SlideSpec> _slides;

  Json get _s => widget.digest.obj('summary') ?? const <String, dynamic>{};
  Json get _listening => _s.obj('listening') ?? const <String, dynamic>{};
  Json get _sports => _s.obj('sports') ?? const <String, dynamic>{};
  Json? get _f1 => _s.obj('f1');
  Json get _cellar => _s.obj('cellar') ?? const <String, dynamic>{};
  Json get _library => _s.obj('library') ?? const <String, dynamic>{};
  Json get _github => _s.obj('github') ?? const <String, dynamic>{};

  String get _periodTitle => switch (widget.mode) {
    'year' => '${widget.digest.text('label')} Wrapped',
    'month' => '${widget.digest.text('label')} Recap',
    _ => widget.digest.integer('iso_week') != null ? 'Week ${widget.digest.integer('iso_week')}' : 'Weekly Recap',
  };

  @override
  void initState() {
    super.initState();
    final topTrack = _listening.obj('top_track');
    final topTracks = _listening.list('top_tracks').isNotEmpty ? _listening.list('top_tracks') : [?topTrack];
    final topArtists = _listening.list('top_artists').isNotEmpty ? _listening.list('top_artists') : [?_listening.obj('top_artist')];

    _slides = [
      _SlideSpec('intro', const Color(0xFF091310), const Color(0xFF3ECF8E), _periodTitle),
      const _SlideSpec('listening', Color(0xFF071612), Color(0xFF1ED760), 'Time in sound'),
      if (topTracks.isNotEmpty) const _SlideSpec('tracks', Color(0xFF130B18), Color(0xFFC084FC), 'Heavy rotation'),
      if (topArtists.isNotEmpty) const _SlideSpec('artists', Color(0xFF171009), Color(0xFFFBBF24), 'On repeat'),
      if (_sports.list('highlights').isNotEmpty || _f1 != null)
        const _SlideSpec('sports', Color(0xFF08131A), Color(0xFF38BDF8), 'Sports & F1'),
      if (_cellar.list('items').isNotEmpty || _library.list('items').isNotEmpty || _github.list('repos').isNotEmpty)
        const _SlideSpec('cellar', Color(0xFF190C10), Color(0xFFFB7185), 'Beyond the speakers'),
      _SlideSpec('finale', const Color(0xFF0A1412), const Color(0xFF3ECF8E), '$_periodTitle · Poster'),
    ];
    unawaited(_progress.forward());
  }

  @override
  void dispose() {
    _progress.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _go(int idx) {
    final target = idx.clamp(0, _slides.length - 1);
    setState(() => _index = target);
    unawaited(_pageCtrl.animateToPage(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic));
    _progress.reset();
    if (!_paused) unawaited(_progress.forward());
  }

  void _next() {
    if (_index >= _slides.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    _go(_index + 1);
  }

  void _prev() {
    if (_index <= 0) {
      _progress.reset();
      if (!_paused) unawaited(_progress.forward());
      return;
    }
    _go(_index - 1);
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _progress.stop();
    } else {
      unawaited(_progress.forward());
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = _slides[_index];
    return Scaffold(
      backgroundColor: spec.bg,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.4, -0.7),
            radius: 1.3,
            colors: [spec.accent.withValues(alpha: 0.34), spec.bg],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (_, _) => Row(
                        children: [
                          for (var i = 0; i < _slides.length; i++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    minHeight: 3.5,
                                    value: i < _index ? 1 : (i == _index ? _progress.value : 0),
                                    backgroundColor: Colors.white24,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 12, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          spec.eyebrow.toUpperCase(),
                          style: NxText.sans(size: 11.5, weight: FontWeight.w700, color: Colors.white70),
                        ),
                        Row(
                          children: [
                            IconButton(
                              onPressed: _togglePause,
                              icon: Icon(_paused ? LucideIcons.play : LucideIcons.pause, color: Colors.white, size: 18),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(LucideIcons.x, color: Colors.white, size: 20),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageCtrl,
                      onPageChanged: (i) {
                        setState(() => _index = i);
                        _progress.reset();
                        if (!_paused) unawaited(_progress.forward());
                      },
                      itemCount: _slides.length,
                      itemBuilder: (_, i) => GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTapUp: (d) {
                          final w = MediaQuery.of(context).size.width;
                          if (d.localPosition.dx < w * 0.32) {
                            _prev();
                          } else {
                            _next();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          child: Center(child: _buildSlide(_slides[i])),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${_index + 1} / ${_slides.length}', style: NxText.sans(size: 12, color: Colors.white60)),
                        Text('Tap sides to skip', style: NxText.sans(size: 12, color: Colors.white60)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlide(_SlideSpec spec) {
    final topTrack = _listening.obj('top_track');
    final topTracks = _listening.list('top_tracks').isNotEmpty ? _listening.list('top_tracks') : [?topTrack];
    final topArtists = _listening.list('top_artists').isNotEmpty ? _listening.list('top_artists') : [?_listening.obj('top_artist')];
    final mins = _listening.integer('minutes') ?? 0;
    final plays = _listening.integer('plays') ?? 0;

    return switch (spec.kind) {
      'intro' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (topTrack?.str('album_image_url') case final art?)
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(width: 200, height: 200, child: NxImage(url: art)),
            )
          else
            Icon(LucideIcons.sparkles, size: 64, color: spec.accent),
          const SizedBox(height: 24),
          Text(_periodTitle.toUpperCase(), style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: spec.accent)),
          const SizedBox(height: 10),
          Text(
            widget.digest.str('headline') ?? 'Your recap',
            textAlign: TextAlign.center,
            style: NxText.serif(size: 40, color: Colors.white, height: 1.05),
          ),
          const SizedBox(height: 14),
          Text('Tap right to unwrap your moments.', style: NxText.sans(size: 14.5, color: Colors.white70)),
        ],
      ),
      'listening' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('YOU SPENT', style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: spec.accent)),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: mins.toDouble()),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Text(
              _fmt(v.round()),
              style: NxText.sans(size: 72, weight: FontWeight.w800, color: spec.accent),
            ),
          ),
          Text('across $plays plays.', style: NxText.sans(size: 16, color: Colors.white70)),
        ],
      ),
      'tracks' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('HEAVY ROTATION', style: NxText.sans(size: 12, weight: FontWeight.w700, color: spec.accent)),
          const SizedBox(height: 6),
          Text('Your top tracks.', style: NxText.serif(size: 36, color: Colors.white)),
          const SizedBox(height: 16),
          for (var i = 0; i < math.min(5, topTracks.length); i++)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  SizedBox(width: 22, child: Text('${i + 1}', style: NxText.mono(size: 14, weight: FontWeight.w700, color: spec.accent))),
                  if (topTracks[i].str('album_image_url') case final art?)
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 44, height: 44, child: NxImage(url: art))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(topTracks[i].text('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 14, weight: FontWeight.w600, color: Colors.white)),
                        Text(topTracks[i].text('artist'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12, color: Colors.white70)),
                      ],
                    ),
                  ),
                  Text('${topTracks[i].integer('plays') ?? 0}×', style: NxText.sans(size: 13, weight: FontWeight.w700, color: Colors.white)),
                ],
              ),
            ),
        ],
      ),
      'artists' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('ON REPEAT', style: NxText.sans(size: 12, weight: FontWeight.w700, color: spec.accent)),
          const SizedBox(height: 16),
          Row(
            children: [
              if (topArtists.first.str('image_url') case final img?)
                ClipOval(child: SizedBox(width: 82, height: 82, child: NxImage(url: img)))
              else
                CircleAvatar(radius: 40, backgroundColor: Colors.white12, child: Text(topArtists.first.text('name')[0].toUpperCase(), style: NxText.sans(size: 28, weight: FontWeight.w700, color: Colors.white))),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('#1 ARTIST', style: NxText.sans(size: 11, weight: FontWeight.w700, color: spec.accent)),
                    Text(topArtists.first.text('name'), style: NxText.serif(size: 32, color: Colors.white, height: 1.05)),
                    Text('${topArtists.first.integer('plays') ?? 0} plays · ${topArtists.first.integer('minutes') ?? 0}m', style: NxText.sans(size: 13, color: Colors.white70)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      'sports' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('MATCHDAY', style: NxText.sans(size: 12, weight: FontWeight.w700, color: spec.accent)),
          const SizedBox(height: 6),
          Text('${_sports.integer('count') ?? 0} results logged.', style: NxText.serif(size: 34, color: Colors.white)),
          const SizedBox(height: 14),
          for (final ev in _sports.list('highlights').take(4))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('${ev.text('home_team')} vs ${ev.text('away_team')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: Colors.white))),
                  Text('${ev.flag('starred') ? '★ ' : ''}${ev.integer('home_score') ?? 0}–${ev.integer('away_score') ?? 0}', style: NxText.mono(size: 13, weight: FontWeight.w700, color: ev.flag('starred') ? spec.accent : Colors.white)),
                ],
              ),
            ),
        ],
      ),
      'cellar' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('BEYOND THE SPEAKERS', style: NxText.sans(size: 12, weight: FontWeight.w700, color: spec.accent)),
          const SizedBox(height: 6),
          Text('Life logged.', style: NxText.serif(size: 36, color: Colors.white)),
          const SizedBox(height: 16),
          for (final item in _cellar.list('items').take(3))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
              child: Text('${item.text('tag').toUpperCase()} · ${item.text('name')}', style: NxText.sans(size: 14, weight: FontWeight.w600, color: Colors.white)),
            ),
          for (final b in _library.list('items').take(2))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
              child: Text('${b.text('status').toUpperCase()} · ${b.text('title')}', style: NxText.sans(size: 14, weight: FontWeight.w600, color: Colors.white)),
            ),
        ],
      ),
      _ => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_periodTitle.toUpperCase(), style: NxText.sans(size: 11.5, weight: FontWeight.w700, color: spec.accent)),
            Text('Nexus Wrapped', style: NxText.serif(size: 36, color: Colors.white)),
            const SizedBox(height: 18),
            Wrap(
              spacing: 24,
              runSpacing: 14,
              children: [
                _posterStat(_fmt(mins), 'LISTENED', spec.accent),
                _posterStat('$plays', 'PLAYS', spec.accent),
                _posterStat('${_cellar.integer('tastings_count') ?? 0}', 'TASTINGS', spec.accent),
                _posterStat('${_sports.integer('count') ?? 0}', 'MATCHES', spec.accent),
              ],
            ),
            const SizedBox(height: 20),
            NxButton('Done', onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    };
  }

  Widget _posterStat(String val, String label, Color accent) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(val, style: NxText.sans(size: 26, weight: FontWeight.w800, color: accent)),
      Text(label, style: NxText.sans(size: 10.5, color: Colors.white60)),
    ],
  );
}

class _SlideSpec {
  const new(this.kind, this.bg, this.accent, this.eyebrow);

  final String kind;
  final Color bg;
  final Color accent;
  final String eyebrow;
}
