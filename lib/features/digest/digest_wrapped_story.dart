import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/digest/wrapped_visuals.dart';

String _fmt(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m > 0 ? '${h}h ${m}m' : '${h}h';
}

class DigestWrappedStory extends StatefulWidget {
  const DigestWrappedStory({required this.digest, required this.mode, super.key});

  final Json digest;
  final String mode;

  static Future<void> open(BuildContext context, Json digest, String mode) =>
      Navigator.of(context, rootNavigator: true).push(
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
  final _pageCtrl = PageController();
  late final AnimationController _progress = AnimationController(vsync: this, duration: const Duration(milliseconds: 8000))
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _advance();
    });

  int _index = 0;
  int _beat = 0;
  bool _paused = false;
  late final List<_SlideSpec> _slides;

  Json get _s => widget.digest.obj('summary') ?? const <String, dynamic>{};
  Json get _listening => _s.obj('listening') ?? const <String, dynamic>{};
  Json get _insights => _s.obj('insights') ?? const <String, dynamic>{};
  Json get _iListen => _insights.obj('listening') ?? const <String, dynamic>{};
  Json get _iGithub => _insights.obj('github') ?? const <String, dynamic>{};
  Json get _iF1 => _insights.obj('f1') ?? const <String, dynamic>{};
  Json get _iSports => _insights.obj('sports') ?? const <String, dynamic>{};
  Json get _iLife => _insights.obj('life') ?? const <String, dynamic>{};
  Json get _sports => _s.obj('sports') ?? const <String, dynamic>{};
  Json? get _f1 => _s.obj('f1');
  Json get _cellar => _s.obj('cellar') ?? const <String, dynamic>{};
  Json get _library => _s.obj('library') ?? const <String, dynamic>{};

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
    final topArtist = _listening.obj('top_artist');
    final topArtists = _listening.list('top_artists').isNotEmpty ? _listening.list('top_artists') : [?topArtist];
    final hoursRaw = (_listening['hours'] as List?) ?? const [];
    final hasHours = hoursRaw.any((e) => (e is num ? e.toInt() : 0) > 0);
    final hasDays = _listening.list('days').any((d) => (d.integer('minutes') ?? 0) > 0);

    _slides = [
      _SlideSpec('intro', const Color(0xFF0B0D0C), const Color(0xFFB8FF3D), _periodTitle, backdrop: topTrack?.str('album_image_url')),
      const _SlideSpec('listening', Color(0xFFC6FF4F), Color(0xFF0B140D), 'Time in sound', light: true, beats: 3, texture: WrappedTexture.halftone, durationMs: 11400),
      if ((_iListen.integer('longest_streak_days') ?? 0) > 0)
        const _SlideSpec('streak', Color(0xFF065F46), Color(0xFF6EE7B7), 'Streak'),
      if (_iListen.obj('binge_day') != null || _iListen.obj('most_replayed_in_day') != null)
        const _SlideSpec('binge', Color(0xFF0A1B16), Color(0xFFFF6B35), 'Binge record', beats: 2, texture: WrappedTexture.stripes, durationMs: 9200),
      if (hasHours)
        const _SlideSpec('clock', Color(0xFF051126), Color(0xFF38BDF8), 'Your clock', texture: WrappedTexture.blueprint, durationMs: 8500),
      if (hasHours)
        const _SlideSpec('afterdark', Color(0xFF1E1B4B), Color(0xFFFDE047), 'Night vs day'),
      if (hasDays)
        const _SlideSpec('rhythm', Color(0xFFF6F0E2), Color(0xFFE63946), 'Weekly rhythm', light: true, texture: WrappedTexture.halftone),
      if (_listening.obj('vibe') != null)
        const _SlideSpec('vibe', Color(0xFFB5179E), Color(0xFFFFE066), 'Audio DNA', beats: 2, durationMs: 9000),
      if ((_listening.str('top_genre') ?? '').isNotEmpty)
        const _SlideSpec('genre', Color(0xFF1C0B33), Color(0xFFF0ABFC), 'Sound universe'),
      if (_listening.obj('archetype') != null)
        _SlideSpec('archetype', const Color(0xFF1B1305), const Color(0xFFFBBF24), 'Your archetype', beats: 2, backdrop: topArtist?.str('image_url'), durationMs: 8500),
      if ((_listening.integer('repeat_rate') ?? 0) > 0 || (_listening.integer('loyalty_percent') ?? 0) > 0)
        const _SlideSpec('loyalty', Color(0xFF4C1D95), Color(0xFFC084FC), 'Obsession meter'),
      if (topTracks.isNotEmpty)
        _SlideSpec('tracks', const Color(0xFF2B0B3D), const Color(0xFFD8B4FE), 'Heavy rotation', beats: 2, backdrop: topTrack?.str('album_image_url'), durationMs: 9800),
      if (topArtists.isNotEmpty)
        const _SlideSpec('artists', Color(0xFFC92A2A), Color(0xFFFFF3B0), 'On repeat', beats: 2, durationMs: 9800),
      if ((_listening.integer('unique_tracks') ?? 0) > 0)
        const _SlideSpec('facts', Color(0xFF101214), Color(0xFF2DD4BF), 'By the numbers'),
      if ((_iGithub.integer('contributions') ?? 0) > 0 || (_iGithub.integer('merged_pr_count') ?? 0) > 0)
        const _SlideSpec('code', Color(0xFF060913), Color(0xFF60A5FA), 'Code & ship', beats: 2, texture: WrappedTexture.blueprint, durationMs: 9200),
      if (_iGithub.list('top_languages').isNotEmpty)
        const _SlideSpec('languages', Color(0xFF0E172A), Color(0xFF38BDF8), 'Tech stack'),
      if ((_iF1.integer('laps_synced') ?? 0) > 0)
        const _SlideSpec('telemetry', Color(0xFF7F1D1D), Color(0xFFFCA5A5), 'F1 Telemetry', beats: 2, texture: WrappedTexture.stripes, durationMs: 9000),
      if (_f1 != null)
        const _SlideSpec('f1_gp', Color(0xFF18181B), Color(0xFFF87171), 'Featured GP'),
      if ((_sports.integer('count') ?? 0) > 0 || _iSports.obj('highest_scoring') != null)
        const _SlideSpec('sports', Color(0xFF04151F), Color(0xFF34D399), 'Matchday desk', texture: WrappedTexture.spotlight),
      if (_cellar.list('items').isNotEmpty || _library.list('items').isNotEmpty)
        const _SlideSpec('cellar', Color(0xFF271510), Color(0xFFFB923C), 'Beyond the speakers'),
      if (_iLife.isNotEmpty)
        const _SlideSpec('nexus', Color(0xFFF2EFE9), Color(0xFF0F766E), 'Inside your Nexus', light: true, texture: WrappedTexture.halftone),
      _SlideSpec('finale', const Color(0xFF061812), const Color(0xFFB8FF3D), '$_periodTitle · Card', backdrop: topTrack?.str('album_image_url'), durationMs: 14000),
    ];

    _progress.addListener(_syncBeat);
    _startProgress();
  }

  void _syncBeat() {
    final spec = _slides[_index];
    if (spec.beats <= 1) return;
    final nextBeat = math.min(spec.beats - 1, (_progress.value * spec.beats).floor());
    if (nextBeat != _beat) setState(() => _beat = nextBeat);
  }

  void _startProgress() {
    _progress.duration = Duration(milliseconds: _slides[_index].durationMs);
    if (!_paused) _progress.forward();
  }

  @override
  void dispose() {
    _progress
      ..removeListener(_syncBeat)
      ..dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _go(int idx) {
    final target = idx.clamp(0, _slides.length - 1);
    setState(() {
      _index = target;
      _beat = 0;
    });
    _pageCtrl.animateToPage(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    _progress.reset();
    _startProgress();
  }

  void _advance() {
    final spec = _slides[_index];
    if (_beat < spec.beats - 1) {
      setState(() => _beat++);
      _progress.value = _beat / spec.beats;
      if (!_paused) _progress.forward();
      return;
    }
    if (_index >= _slides.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    _go(_index + 1);
  }

  void _prev() {
    if (_beat > 0) {
      setState(() => _beat--);
      _progress.value = _beat / _slides[_index].beats;
      if (!_paused) _progress.forward();
      return;
    }
    if (_index <= 0) {
      _progress.reset();
      _startProgress();
      return;
    }
    _go(_index - 1);
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (_paused) {
      _progress.stop();
    } else {
      _progress.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = _slides[_index];
    final fg = spec.light ? const Color(0xFF121210) : Colors.white;
    final muted = spec.light ? const Color(0x99121210) : Colors.white70;

    return Scaffold(
      backgroundColor: spec.bg,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 520),
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.35, -0.65),
            radius: 1.35,
            colors: [spec.accent.withValues(alpha: spec.light ? 0.14 : 0.28), spec.bg],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (spec.backdrop case final art?)
              Opacity(
                opacity: 0.26,
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 46, sigmaY: 46),
                  child: NxImage(url: art),
                ),
              ),
            WrappedTextureLayer(texture: spec.texture),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (_, _) => Row(
                        children: [
                          for (var i = 0; i < _slides.length; i++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    minHeight: 3,
                                    value: i < _index ? 1 : (i == _index ? _progress.value : 0),
                                    backgroundColor: spec.light ? Colors.black12 : Colors.white24,
                                    color: fg,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 10, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(spec.eyebrow.toUpperCase(), style: NxText.sans(size: 11, weight: FontWeight.w800, color: muted)),
                        Row(
                          children: [
                            IconButton(
                              onPressed: _togglePause,
                              icon: Icon(_paused ? LucideIcons.play : LucideIcons.pause, color: fg, size: 18),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: Icon(LucideIcons.x, color: fg, size: 20),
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
                        setState(() {
                          _index = i;
                          _beat = 0;
                        });
                        _progress.reset();
                        _startProgress();
                      },
                      itemCount: _slides.length,
                      itemBuilder: (_, i) => GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onLongPressStart: (_) => _progress.stop(),
                        onLongPressEnd: (_) {
                          if (!_paused) _progress.forward();
                        },
                        onTapUp: (d) {
                          final w = MediaQuery.of(context).size.width;
                          if (d.localPosition.dx < w * 0.32) {
                            _prev();
                          } else {
                            _advance();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                          child: Center(
                            child: SingleChildScrollView(
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                transitionBuilder: (child, anim) => FadeTransition(
                                  opacity: anim,
                                  child: SlideTransition(
                                    position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                                    child: child,
                                  ),
                                ),
                                child: KeyedSubtree(
                                  key: ValueKey('${_slides[i].kind}-${i == _index ? _beat : 0}'),
                                  child: _buildSlide(_slides[i], i == _index ? _beat : 0),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Row(
                      children: [
                        Expanded(child: Text('${_index + 1} / ${_slides.length}', style: NxText.sans(size: 12, color: muted))),
                        if (spec.beats > 1)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var b = 0; b < spec.beats; b++)
                                GestureDetector(
                                  onTap: () {
                                    setState(() => _beat = b);
                                    _progress.value = b / spec.beats;
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    width: _beat == b ? 22 : 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: _beat == b ? spec.accent : (spec.light ? Colors.black26 : Colors.white30),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        Expanded(
                          child: Text(
                            'Hold pause',
                            textAlign: TextAlign.right,
                            style: NxText.sans(size: 11.5, color: muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlide(_SlideSpec spec, int beat) {
    final topTrack = _listening.obj('top_track');
    final topTracks = _listening.list('top_tracks').isNotEmpty ? _listening.list('top_tracks') : [?topTrack];
    final topArtist = _listening.obj('top_artist');
    final topArtists = _listening.list('top_artists').isNotEmpty ? _listening.list('top_artists') : [?topArtist];
    final mins = _listening.integer('minutes') ?? 0;
    final plays = _listening.integer('plays') ?? 0;
    final fg = spec.light ? const Color(0xFF121210) : Colors.white;
    final muted = spec.light ? const Color(0xB3121210) : Colors.white70;

    return switch (spec.kind) {
      'intro' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (topTrack?.str('album_image_url') case final art?)
            StaggerIn(
              child: Transform.rotate(
                angle: 0.05,
                child: Container(
                  width: 210,
                  height: 210,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [BoxShadow(color: spec.accent, offset: const Offset(12, 14))],
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(17), child: NxImage(url: art)),
                ),
              ),
            )
          else
            Icon(LucideIcons.sparkles, size: 64, color: spec.accent),
          const SizedBox(height: 26),
          StaggerIn(delayMs: 100, child: Text(_periodTitle.toUpperCase(), style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent))),
          const SizedBox(height: 10),
          StaggerIn(delayMs: 180, child: Text(widget.digest.str('headline') ?? 'Your Wrapped', textAlign: TextAlign.center, style: NxText.serif(size: 40, color: fg, height: 1.0))),
          const SizedBox(height: 12),
          StaggerIn(delayMs: 260, child: Text('${_slides.length} slides · ${_fmt(mins)} listened', style: NxText.sans(size: 14, color: muted))),
        ],
      ),
      'listening' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: const Color(0x1F0B140D), borderRadius: BorderRadius.circular(999)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(color: beat == i ? const Color(0xFF0B140D) : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                    child: Text(const ['HOURS', 'MINUTES', 'DAYS'][i], style: NxText.sans(size: 10, weight: FontWeight.w900, color: beat == i ? const Color(0xFFC6FF4F) : const Color(0x990B140D))),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (beat == 0) ...[
            Text('YOU LIVED INSIDE SOUND FOR', style: NxText.sans(size: 11.5, weight: FontWeight.w800, color: muted)),
            _countUp(mins / 60, (v) => '${v.round()}h', 78, fg),
            Text('across $plays plays.', style: NxText.sans(size: 16, weight: FontWeight.w600, color: muted)),
          ] else if (beat == 1) ...[
            Text('PUT ANOTHER WAY', style: NxText.sans(size: 11.5, weight: FontWeight.w800, color: muted)),
            _countUp(mins.toDouble(), (v) => '${v.round()}', 74, fg),
            Text('pure minutes of music.', style: NxText.sans(size: 16, weight: FontWeight.w600, color: muted)),
          ] else ...[
            Text('NON-STOP AUDIO FOR', style: NxText.sans(size: 11.5, weight: FontWeight.w800, color: muted)),
            Text('${_iListen['nonstop_days'] ?? 0}d', style: NxText.sans(size: 76, weight: FontWeight.w900, color: fg)),
            Text('roughly ${math.max(1, (mins / 60 / 2.2).round())} flights JNB → CPT.', style: NxText.sans(size: 15.5, weight: FontWeight.w600, color: muted)),
          ],
        ],
      ),
      'streak' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('UNSTOPPABLE RUN', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
          _countUp((_iListen.integer('longest_streak_days') ?? 0).toDouble(), (v) => '${v.round()} days', 62, spec.accent),
          Text('straight without missing a play.', style: NxText.sans(size: 15, color: muted)),
          const SizedBox(height: 18),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < math.min(28, _iListen.integer('longest_streak_days') ?? 0); i++)
                StaggerIn(
                  delayMs: i * 24,
                  offsetY: 12,
                  child: Container(width: 22, height: 22, decoration: BoxDecoration(color: spec.accent, borderRadius: BorderRadius.circular(5))),
                ),
            ],
          ),
        ],
      ),
      'binge' => beat == 0 && _iListen.obj('binge_day') != null
          ? _brutalBox('PEAK BINGE DAY', '${_iListen.obj('binge_day')?.integer('plays') ?? 0}×', 'tracks queued on ${_iListen.obj('binge_day')?.text('date') ?? ''}', const Color(0xFFFBBF24), 0.025)
          : _brutalBox('SINGLE-DAY OBSESSION', '${_iListen.obj('most_replayed_in_day')?.integer('plays') ?? 0}×', _iListen.obj('most_replayed_in_day')?.text('track') ?? '', spec.accent, -0.025),
      'clock' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('PEAK HOUR', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
          Text('${(_listening.integer('peak_hour') ?? 0).toString().padLeft(2, '0')}:00', style: NxText.mono(size: 62, weight: FontWeight.w900, color: spec.accent)),
          const SizedBox(height: 18),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var h = 0; h < ((_listening['hours'] as List?)?.length ?? 0); h++)
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      height: math.max(4, 110 * (((_listening['hours'] as List)[h] as num).toDouble() / math.max(1, _maxNum(_listening['hours'] as List)))),
                      decoration: BoxDecoration(
                        color: h == (_listening.integer('peak_hour') ?? -1) ? spec.accent : Colors.white24,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      'afterdark' => Row(
        children: [
          Expanded(child: _duelBox('AFTER DARK', '${_listening.integer('night_share') ?? 0}%', const Color(0xFFA5B4FC))),
          const SizedBox(width: 12),
          Expanded(child: _duelBox('DAYLIGHT', '${100 - (_listening.integer('night_share') ?? 0)}%', const Color(0xFFFDE047))),
        ],
      ),
      'rhythm' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('WEEKLY RHYTHM', style: NxText.sans(size: 12, weight: FontWeight.w900, color: spec.accent)),
          const SizedBox(height: 6),
          Text('${_listening.obj('peak_day')?.text('day_name') ?? 'Every day'} hit hardest.', style: NxText.serif(size: 36, color: fg)),
          const SizedBox(height: 18),
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in _listening.list('days'))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height: math.max(6, 110 * ((d.integer('minutes') ?? 0) / math.max(1, _listening.list('days').fold<int>(1, (m, x) => math.max(m, x.integer('minutes') ?? 0))))),
                            color: d.text('day_name') == _listening.obj('peak_day')?.text('day_name') ? spec.accent : fg,
                          ),
                          const SizedBox(height: 6),
                          Text(d.text('label'), style: NxText.sans(size: 11, weight: FontWeight.w800, color: fg)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      'vibe' => beat == 0
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PulsingBpmRing(bpm: _listening.obj('vibe')?.integer('tempo'), accent: spec.accent),
                const SizedBox(height: 20),
                Text('Your Audio DNA', style: NxText.serif(size: 36, color: Colors.white)),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('AUDIO DNA', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
                const SizedBox(height: 14),
                for (final entry in const [('Energy', 'energy'), ('Valence', 'valence'), ('Dance', 'danceability'), ('Acoustic', 'acousticness')])
                  _dnaBar(entry.$1, ((_listening.obj('vibe')?[entry.$2] as num?)?.toDouble() ?? 0).clamp(0, 1), spec.accent),
              ],
            ),
      'genre' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OrbitRings(
            color: spec.accent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: spec.accent, width: 2.5),
                color: const Color(0xCC0F081C),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('#1 GENRE', style: NxText.sans(size: 10, weight: FontWeight.w800, color: spec.accent)),
                  Text(_listening.text('top_genre'), textAlign: TextAlign.center, style: NxText.serif(size: 30, color: Colors.white)),
                ],
              ),
            ),
          ),
        ],
      ),
      'archetype' => beat == 0
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('DECODING YOUR HABITS', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
                const SizedBox(height: 10),
                Text('Your listening persona is ready.', textAlign: TextAlign.center, style: NxText.serif(size: 38, color: Colors.white)),
              ],
            )
          : Transform.rotate(
              angle: -0.025,
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: spec.accent, width: 2.5),
                  color: const Color(0xFF14110B),
                  boxShadow: [BoxShadow(color: spec.accent.withValues(alpha: 0.25), blurRadius: 42)],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('NEXUS · EDITION #01', style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: spec.accent)),
                    const SizedBox(height: 14),
                    if (topArtist?.str('image_url') case final img?)
                      ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 148, height: 148, child: NxImage(url: img))),
                    const SizedBox(height: 14),
                    Text(_listening.obj('archetype')?.text('name') ?? '', textAlign: TextAlign.center, style: NxText.serif(size: 36, color: Colors.white)),
                    const SizedBox(height: 6),
                    Text(_listening.obj('archetype')?.text('tagline') ?? '', textAlign: TextAlign.center, style: NxText.sans(size: 13.5, color: Colors.white70)),
                  ],
                ),
              ),
            ),
      'loyalty' => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          ConicDial(percent: _listening.integer('repeat_rate') ?? 0, label: 'REPEAT RATE', accent: spec.accent),
          ConicDial(percent: _listening.integer('loyalty_percent') ?? 0, label: '#1 ARTIST', accent: spec.accent),
        ],
      ),
      'tracks' => beat == 0
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (topTracks.first.str('album_image_url') case final art?)
                  Container(
                    width: 210,
                    height: 210,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [BoxShadow(color: spec.accent, offset: const Offset(-10, 12))],
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(18), child: NxImage(url: art)),
                  ),
                const SizedBox(height: 20),
                Text('#1 ANTHEM · ${topTracks.first.integer('plays') ?? 0}×', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
                Text(topTracks.first.text('name'), textAlign: TextAlign.center, style: NxText.serif(size: 36, color: Colors.white)),
                Text(topTracks.first.text('artist'), style: NxText.sans(size: 15, color: Colors.white70)),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('HEAVY ROTATION · TOP 5', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
                const SizedBox(height: 12),
                for (var i = 0; i < math.min(5, topTracks.length); i++)
                  StaggerIn(
                    delayMs: i * 60,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 9),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == 0 ? 0.16 : 0.08), borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        children: [
                          SizedBox(width: 24, child: Text('${i + 1}'.padLeft(2, '0'), style: NxText.mono(size: 14, weight: FontWeight.w800, color: spec.accent))),
                          if (topTracks[i].str('album_image_url') case final art?)
                            ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 44, height: 44, child: NxImage(url: art))),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(topTracks[i].text('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 14, weight: FontWeight.w700, color: Colors.white)),
                                Text(topTracks[i].text('artist'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12, color: Colors.white70)),
                              ],
                            ),
                          ),
                          Text('${topTracks[i].integer('plays') ?? 0}×', style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: Colors.white)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
      'artists' => beat == 0
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (topArtists.first.str('image_url') case final img?)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: spec.accent.withValues(alpha: 0.6), width: 3)),
                    child: ClipOval(child: SizedBox(width: 164, height: 164, child: NxImage(url: img))),
                  ),
                const SizedBox(height: 16),
                Text('#1 ARTIST', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
                Text(topArtists.first.text('name'), textAlign: TextAlign.center, style: NxText.serif(size: 40, color: Colors.white)),
                Text('${topArtists.first.integer('plays') ?? 0} plays · ${topArtists.first.integer('minutes') ?? 0} min', style: NxText.sans(size: 14, color: Colors.white70)),
              ],
            )
          : GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.9,
              children: [
                for (var i = 0; i < math.min(4, topArtists.length); i++)
                  Transform.rotate(
                    angle: i.isEven ? -0.04 : 0.04,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFFFFFAF2), borderRadius: BorderRadius.circular(6)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: topArtists[i].str('image_url') != null
                                ? NxImage(url: topArtists[i].str('image_url')!)
                                : const ColoredBox(color: Color(0xFF261610)),
                          ),
                          const SizedBox(height: 6),
                          Text('#${i + 1} ${topArtists[i].text('name')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12, weight: FontWeight.w800, color: const Color(0xFF16100C))),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
      'facts' => GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        children: [
          _swissTile('${_listening.integer('unique_tracks') ?? 0}', 'UNIQUE TRACKS', const Color(0xFF2DD4BF), const Color(0xFF05201C)),
          _swissTile('${_listening.integer('unique_artists') ?? 0}', 'UNIQUE ARTISTS', const Color(0xFFFBBF24), const Color(0xFF1C1303)),
          _swissTile('${_listening.integer('repeat_rate') ?? 0}%', 'REPEAT RATE', const Color(0xFFFF5A5F), Colors.white),
          _swissTile('${_listening.integer('loyalty_percent') ?? 0}%', 'ARTIST SHARE', const Color(0xFFF8FAFC), const Color(0xFF0F172A)),
        ],
      ),
      'code' => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: const Color(0xFF0D1B3D), borderRadius: BorderRadius.circular(18), border: Border.all(color: spec.accent.withValues(alpha: 0.4))),
        child: beat == 0
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r'$ git shortlog --count', style: NxText.mono(size: 12, color: spec.accent)),
                  _countUp((_iGithub.integer('contributions') ?? 0).toDouble(), (v) => '${v.round()}', 62, spec.accent),
                  const SizedBox(height: 12),
                  ContributionDotMatrix(seed: _iGithub.integer('contributions') ?? 0, accent: spec.accent),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r'$ gh pr list --state merged', style: NxText.mono(size: 12, color: spec.accent)),
                  const SizedBox(height: 8),
                  Text('${_iGithub.integer('merged_pr_count') ?? 0} PRs merged · ${_iGithub.integer('longest_streak') ?? 0}d streak', style: NxText.serif(size: 30, color: Colors.white)),
                ],
              ),
      ),
      'languages' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('CODE DNA', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
          const SizedBox(height: 12),
          for (final l in _iGithub.list('top_languages').take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(l.text('language'), style: NxText.mono(size: 16, weight: FontWeight.w800, color: Colors.white)),
                  Text('${l.integer('count') ?? 0}', style: NxText.mono(size: 17, weight: FontWeight.w900, color: spec.accent)),
                ],
              ),
            ),
        ],
      ),
      'telemetry' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StartLights(lightsOut: beat == 1),
          const SizedBox(height: 20),
          if (beat == 0) ...[
            Text('RACE CONTROL · F1', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
            _countUp((_iF1.integer('laps_synced') ?? 0).toDouble(), (v) => '${v.round()}', 66, Colors.white, italic: true),
            Text('laps crunched across every session.', style: NxText.sans(size: 15, color: Colors.white70)),
          ] else ...[
            Text('LIGHTS OUT · DISTANCE', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
            Text('${math.max(1, ((_iF1.integer('laps_synced') ?? 0) / 58).round())}× GP', style: NxText.sans(size: 64, weight: FontWeight.w900, color: spec.accent).copyWith(fontStyle: FontStyle.italic)),
            Text('across ${_iF1.integer('sessions_synced') ?? 0} sessions.', style: NxText.sans(size: 15, color: Colors.white70)),
          ],
        ],
      ),
      'f1_gp' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CheckeredBar(height: 16),
          const SizedBox(height: 20),
          Text('FEATURED GRAND PRIX', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
          const SizedBox(height: 10),
          Text(_f1?.text('meeting_name') ?? '', textAlign: TextAlign.center, style: NxText.serif(size: 38, color: Colors.white)),
          const SizedBox(height: 6),
          Text('${_f1?.text('circuit_short_name') ?? ''} · ${_f1?.text('country_name') ?? ''}', style: NxText.sans(size: 14, color: Colors.white70)),
        ],
      ),
      'sports' => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('MATCHDAY CHAOS', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
          _countUp((_iSports.integer('total_points') ?? 0).toDouble(), (v) => '${v.round()}', 64, spec.accent),
          Text('points across ${_sports.integer('count') ?? 0} tracked fixtures.', style: NxText.sans(size: 14.5, color: Colors.white70)),
          if (_iSports.obj('highest_scoring') case final sh?) ...[
            const SizedBox(height: 20),
            NotchedTicket(
              notchColor: const Color(0xFF06211D),
              child: Column(
                children: [
                  Text('BIGGEST SHOOTOUT', style: NxText.sans(size: 10, weight: FontWeight.w900, color: const Color(0xFF047857))),
                  Text(sh.text('score'), style: NxText.mono(size: 38, weight: FontWeight.w900, color: const Color(0xFF091A14))),
                  Text(sh.text('match'), textAlign: TextAlign.center, style: NxText.serif(size: 24, color: const Color(0xFF091A14))),
                ],
              ),
            ),
          ],
        ],
      ),
      'cellar' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('BEYOND THE SPEAKERS', style: NxText.sans(size: 12, weight: FontWeight.w800, color: spec.accent)),
          const SizedBox(height: 12),
          for (var i = 0; i < math.min(3, _cellar.list('items').length); i++)
            Transform.rotate(
              angle: i.isEven ? -0.025 : 0.025,
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFFBF7F2), borderRadius: BorderRadius.circular(6)),
                child: Text('${_cellar.list('items')[i].text('tag').toUpperCase()} · ${_cellar.list('items')[i].text('name')}', style: NxText.sans(size: 13.5, weight: FontWeight.w700, color: const Color(0xFF1A1410))),
              ),
            ),
          for (final b in _library.list('items').take(2))
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFFBF7F2), borderRadius: BorderRadius.circular(6)),
              child: Text('${b.text('status').toUpperCase()} · ${b.text('title')}', style: NxText.sans(size: 13.5, weight: FontWeight.w700, color: const Color(0xFF1A1410))),
            ),
        ],
      ),
      'nexus' => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('INSIDE YOUR NEXUS', style: NxText.sans(size: 11.5, weight: FontWeight.w900, color: spec.accent)),
          Text('The full ledger.', style: NxText.serif(size: 38, color: fg)),
          const SizedBox(height: 12),
          _ledgerRow('Life events', '${_iLife.integer('activity_events') ?? 0}', fg, spec.accent),
          _ledgerRow('Cellar wines', '${_iLife.integer('total_cellar') ?? 0}', fg, spec.accent),
          _ledgerRow('Library books', '${_iLife.integer('total_books') ?? 0}', fg, spec.accent),
          _ledgerRow('Data points', '${(_iF1.integer('laps_synced') ?? 0) + plays}', fg, spec.accent),
        ],
      ),
      // COLLECTIBLE FINALE CARD WITH CONFETTI, SHIMMER, OVERLAPPING AVATAR & BARCODE
      _ => Stack(
        alignment: Alignment.center,
        children: [
          const ConfettiBurst(),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: spec.accent, width: 2),
                        color: const Color(0xFF0D171A),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            color: spec.accent,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(_periodTitle.toUpperCase(), style: NxText.sans(size: 10.5, weight: FontWeight.w900, color: const Color(0xFF071206))),
                                Text('NEXUS WRAPPED', style: NxText.sans(size: 10.5, weight: FontWeight.w900, color: const Color(0xFF071206))),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 78,
                                      height: 78,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          if (topTrack?.str('album_image_url') case final art?)
                                            ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 70, height: 70, child: NxImage(url: art))),
                                          if (topArtist?.str('image_url') case final img?)
                                            Positioned(
                                              right: 0,
                                              bottom: 0,
                                              child: Container(
                                                padding: const EdgeInsets.all(2),
                                                decoration: BoxDecoration(color: spec.accent, shape: BoxShape.circle),
                                                child: ClipOval(child: SizedBox(width: 34, height: 34, child: NxImage(url: img))),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('PERSONA', style: NxText.sans(size: 9.5, weight: FontWeight.w800, color: spec.accent)),
                                          Text(_listening.obj('archetype')?.text('name') ?? 'The Explorer', style: NxText.serif(size: 26, color: Colors.white, height: 1.05)),
                                          if (topArtist != null)
                                            Text('#1 ${topArtist.text('name')}', style: NxText.sans(size: 12, color: Colors.white70)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (topTracks.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  for (var i = 0; i < math.min(3, topTracks.length); i++)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 5),
                                      child: Row(
                                        children: [
                                          Text('${i + 1} ', style: NxText.mono(size: 12, weight: FontWeight.w900, color: spec.accent)),
                                          Expanded(child: Text(topTracks[i].text('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13, weight: FontWeight.w700, color: Colors.white))),
                                          Text('${topTracks[i].integer('plays') ?? 0}×', style: NxText.mono(size: 11.5, color: Colors.white70)),
                                        ],
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            color: Colors.black38,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _posterStat(_fmt(mins), 'TIME', spec.accent),
                                _posterStat('$plays', 'PLAYS', spec.accent),
                                _posterStat('${_iF1.integer('laps_synced') ?? 0}', 'LAPS', spec.accent),
                                _posterStat('${_iGithub.integer('contributions') ?? 0}', 'PUSH', spec.accent),
                                _posterStat('${_iSports.integer('total_points') ?? 0}', 'PTS', spec.accent),
                              ],
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                BarcodeStrip(),
                                Text('PERSONAL EDITION', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white54, letterSpacing: 1.2)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Positioned.fill(child: ShimmerOverlay()),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              NxButton('Done', onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ],
      ),
    };
  }

  Widget _countUp(double target, String Function(double) format, double size, Color color, {bool italic = false}) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: target),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text(
      format(v),
      style: NxText.sans(size: size, weight: FontWeight.w900, color: color).copyWith(fontStyle: italic ? FontStyle.italic : null),
    ),
  );

  Widget _dnaBar(String label, double value, Color accent) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        SizedBox(width: 78, child: Text(label, style: NxText.sans(size: 13.5, weight: FontWeight.w700, color: Colors.white))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 12,
              color: Colors.black26,
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => FractionallySizedBox(
                  widthFactor: v,
                  child: Container(color: accent),
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: 44, child: Text(value.toStringAsFixed(2), textAlign: TextAlign.right, style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: Colors.white))),
      ],
    ),
  );

  double _maxNum(List<dynamic> list) => list.fold<double>(1, (m, e) => math.max(m, e is num ? e.toDouble() : 0));

  Widget _brutalBox(String tag, String value, String sub, Color accent, double angle) => Transform.rotate(
    angle: angle,
    child: Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0xFF122720),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent, width: 3),
        boxShadow: [BoxShadow(color: accent, offset: const Offset(10, 10))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: accent,
            child: Text(tag, style: NxText.sans(size: 10.5, weight: FontWeight.w900, color: const Color(0xFF120804))),
          ),
          const SizedBox(height: 10),
          Text(value, style: NxText.sans(size: 62, weight: FontWeight.w900, color: accent)),
          Text(sub, textAlign: TextAlign.center, style: NxText.sans(size: 14.5, color: Colors.white70)),
        ],
      ),
    ),
  );

  Widget _duelBox(String tag, String value, Color color) => Container(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 14),
    decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white24)),
    child: Column(
      children: [
        Text(tag, style: NxText.sans(size: 10, weight: FontWeight.w900, color: Colors.white70)),
        const SizedBox(height: 6),
        Text(value, style: NxText.sans(size: 46, weight: FontWeight.w900, color: color)),
      ],
    ),
  );

  Widget _swissTile(String value, String label, Color bg, Color fg) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(value, style: NxText.sans(size: 34, weight: FontWeight.w900, color: fg)),
        Text(label, style: NxText.sans(size: 10.5, weight: FontWeight.w900, color: fg)),
      ],
    ),
  );

  Widget _ledgerRow(String label, String value, Color fg, Color accent) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x33121210)))),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: NxText.serif(size: 24, color: fg)),
        Text(value, style: NxText.mono(size: 24, weight: FontWeight.w900, color: accent)),
      ],
    ),
  );

  Widget _posterStat(String val, String label, Color accent) => Column(
    children: [
      Text(val, style: NxText.mono(size: 14, weight: FontWeight.w900, color: accent)),
      Text(label, style: NxText.sans(size: 8.5, weight: FontWeight.w800, color: Colors.white60)),
    ],
  );
}

class _SlideSpec {
  const _SlideSpec(
    this.kind,
    this.bg,
    this.accent,
    this.eyebrow, {
    this.light = false,
    this.beats = 1,
    this.durationMs = 8000,
    this.texture = WrappedTexture.none,
    this.backdrop,
  });

  final String kind;
  final Color bg;
  final Color accent;
  final String eyebrow;
  final bool light;
  final int beats;
  final int durationMs;
  final WrappedTexture texture;
  final String? backdrop;
}
