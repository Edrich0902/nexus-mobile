import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/photography/photo_badge_emblem.dart';
import 'package:nexus_mobile/features/photography/photography_screen.dart';

class PhotoProgressScreen extends ConsumerStatefulWidget {
  const PhotoProgressScreen({super.key});

  @override
  ConsumerState<PhotoProgressScreen> createState() => _PhotoProgressScreenState();
}

class _PhotoProgressScreenState extends ConsumerState<PhotoProgressScreen> {
  String _tab = 'overview';
  String _achCategory = 'All';
  bool _challengeBusy = false;
  Json? _lastVerdict;

  // Exposure Lab state
  static const _apertures = [1.4, 1.8, 2.0, 2.8, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0];
  static const _shutters = <(String, double)>[
    ('1/4000s', 1 / 4000),
    ('1/2000s', 1 / 2000),
    ('1/1000s', 1 / 1000),
    ('1/500s', 1 / 500),
    ('1/250s', 1 / 250),
    ('1/125s', 1 / 125),
    ('1/60s', 1 / 60),
    ('1/30s', 1 / 30),
    ('1/15s', 1 / 15),
    ('1/4s', 0.25),
    ('1"', 1),
  ];
  static const _isos = [100, 200, 400, 800, 1600, 3200, 6400];
  int _apIdx = 3;
  int _shIdx = 4;
  int _isoIdx = 1;

  static const _achCategories = ['All', 'Volume', 'Collections', 'Darkroom', 'AI Coach', 'Score', 'Craft', 'Challenges'];

  Future<void> _refresh() async {
    ref.invalidate(photoStatsProvider);
    await ref.read(photoStatsProvider.future);
  }

  Future<void> _generateChallenge() async {
    if (_challengeBusy) return;
    setState(() => _challengeBusy = true);
    try {
      await ref.read(apiClientProvider).post('/photos/challenges/generate');
      ref.invalidate(photoStatsProvider);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not generate challenge: $e')));
    } finally {
      if (mounted) setState(() => _challengeBusy = false);
    }
  }

  Future<void> _skipChallenge(int id) async {
    if (_challengeBusy) return;
    setState(() => _challengeBusy = true);
    try {
      await ref.read(apiClientProvider).post('/photos/challenges/$id/skip');
      ref.invalidate(photoStatsProvider);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not skip challenge: $e')));
    } finally {
      if (mounted) setState(() => _challengeBusy = false);
    }
  }

  Future<void> _openTagSheet(int challengeId) async {
    final c = context.nx;
    List<Json> gallery;
    try {
      final res = asJson(await ref.read(apiClientProvider).get('/photos', query: {'sort': 'newest'}));
      gallery = res.list('data');
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load photos: $e')));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: c.lineStrong, borderRadius: BorderRadius.circular(999)),
                ),
              ),
              Text('SUBMIT CHALLENGE', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
              Text('Choose a photo', style: NxText.serif(size: 24, color: c.ink)),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: gallery.length,
                  itemBuilder: (_, i) {
                    final p = gallery[i];
                    final pid = p.integer('id');
                    return GestureDetector(
                      onTap: pid == null
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              _submitChallenge(challengeId, pid);
                            },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: NxImage(url: p.str('thumb_url') ?? p.str('url')),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitChallenge(int challengeId, int photoId) async {
    setState(() => _challengeBusy = true);
    try {
      final res = asJson(await ref.read(apiClientProvider).post('/photos/challenges/$challengeId/submit', data: {'photo_id': photoId}));
      final ch = res.obj('data');
      if (mounted && ch != null) setState(() => _lastVerdict = ch);
      ref.invalidate(photoStatsProvider);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not evaluate submission: $e')));
    } finally {
      if (mounted) setState(() => _challengeBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(photoStatsProvider);
    final stats = async.value;

    return NxPage(
      onRefresh: _refresh,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('LEARNING HUB', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
            Text('Progress', style: NxText.serif(size: 36, color: c.ink, height: 1.05)),
          ],
        ),
        const SizedBox(height: 14),
        NxPillNav<String>(
          expand: true,
          value: _tab,
          items: const [
            ('overview', 'Overview'),
            ('skills', 'Skills'),
            ('badges', 'Badges'),
            ('lab', 'Lab'),
          ],
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 18),
        if (stats == null && async.hasError)
          NxErrorState(error: async.error!, onRetry: _refresh)
        else if (stats == null)
          const NxPageSkeleton()
        else if (_tab == 'overview')
          _overview(c, stats)
        else if (_tab == 'skills')
          _skills(c, stats)
        else if (_tab == 'badges')
          _badges(c, stats)
        else
          _lab(c),
      ],
    );
  }

  Widget _overview(NexusColors c, Json stats) {
    final avg = stats.number('avg_score');
    final history = stats.list('score_history');
    final tips = stats.list('top_improvements');
    final scores = history.map((e) => (e.number('score') ?? 0).toDouble()).toList();
    final best = scores.isEmpty ? null : scores.reduce((a, b) => a > b ? a : b);
    final unlocked = stats.integer('unlocked_count') ?? 0;
    final totalAch = stats.integer('total_count') ?? 60;
    final ch = stats.obj('active_challenge');
    final gc = stats.obj('growth_compare');
    final earliest = gc?.obj('earliest');
    final bestShot = gc?.obj('best');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line), bottom: BorderSide(color: c.line))),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statCell(c, 'PHOTOS', '${stats.integer('total') ?? 0}', c.ink),
              _statCell(c, 'AVG', avg != null ? '$avg/10' : '—', c.acc),
              _statCell(c, 'BEST', best != null ? '${_fmtScore(best)}/10' : '—', c.ink),
              _statCell(c, 'BADGES', '$unlocked/$totalAch', c.acc),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('WEEKLY SHOOT CHALLENGE', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
        const SizedBox(height: 8),
        if (_lastVerdict != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.acc.withValues(alpha: 0.1),
              border: Border(left: BorderSide(color: c.acc, width: 3)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_lastVerdict!.flag('goal_met') ? '✓ Challenge complete!' : 'Submission reviewed', style: NxText.sans(size: 13, weight: FontWeight.w700, color: c.ink)),
                const SizedBox(height: 4),
                Text(_lastVerdict!.text('feedback'), style: NxText.sans(size: 12.5, color: c.ink2)),
              ],
            ),
          ),
        if (ch != null)
          Container(
            padding: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ch.text('title'), style: NxText.serif(size: 24, color: c.ink, height: 1.1)),
                const SizedBox(height: 6),
                Text(ch.text('prompt'), style: NxText.sans(size: 13, color: c.ink2, height: 1.45)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    NxButton(
                      'Tag photo',
                      onPressed: _challengeBusy || ch.integer('id') == null ? null : () => _openTagSheet(ch.integer('id')!),
                    ),
                    TextButton(
                      onPressed: _challengeBusy ? null : _generateChallenge,
                      child: Text('New', style: NxText.sans(size: 12.5, color: c.ink2)),
                    ),
                    TextButton(
                      onPressed: _challengeBusy || ch.integer('id') == null ? null : () => _skipChallenge(ch.integer('id')!),
                      child: Text('Skip', style: NxText.sans(size: 12.5, color: c.ink3)),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No active challenge. Generate 1 weekly mission tailored to your weak skills.', style: NxText.sans(size: 13, color: c.ink3)),
                const SizedBox(height: 10),
                NxButton(_challengeBusy ? 'Generating…' : 'Generate challenge', onPressed: _challengeBusy ? null : _generateChallenge),
              ],
            ),
          ),
        if (earliest != null && bestShot != null && earliest.integer('id') != bestShot.integer('id')) ...[
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('GROWTH COMPARE', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
              if (gc?.number('delta') != null)
                Text('+${gc!.number('delta')} pts', style: NxText.mono(size: 10.5, weight: FontWeight.w700, color: c.acc)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _compareTile(c, 'FIRST', earliest)),
              const SizedBox(width: 10),
              Expanded(child: _compareTile(c, 'BEST', bestShot)),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('SCORE TREND', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
            Text('${history.length} critiques', style: NxText.mono(size: 10, color: c.ink3)),
          ],
        ),
        const SizedBox(height: 10),
        if (scores.length >= 2)
          Container(
            height: 145,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: CustomPaint(painter: _ScoreTrendPainter(scores: scores, color: c.acc, gridColor: c.line, labelColor: c.ink3)),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('Analyze at least two photos to plot your score trend.', style: NxText.sans(size: 13, color: c.ink3)),
          ),
        const SizedBox(height: 22),
        Text('RECURRING FOCUS AREAS', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
        const SizedBox(height: 6),
        for (final t in tips)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
            child: Row(
              children: [
                Expanded(child: Text(t.text('tip'), style: NxText.sans(size: 13, color: c.ink))),
                const SizedBox(width: 10),
                Text('×${t.integer('count') ?? 1}', style: NxText.mono(size: 11.5, weight: FontWeight.w700, color: c.acc)),
              ],
            ),
          ),
        const SizedBox(height: 22),
        Text('SCORED SHOTS', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
        const SizedBox(height: 6),
        for (final item in history.reversed)
          InkWell(
            onTap: item.integer('id') == null ? null : () => context.push('/photography/${item.integer('id')}'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Row(
                children: [
                  Expanded(child: Text(item.str('title') ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, color: c.ink))),
                  Text('${_fmtScore((item.number('score') ?? 0).toDouble())}/10', style: NxText.mono(size: 12, weight: FontWeight.w700, color: c.acc)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _compareTile(NexusColors c, String label, Json shot) {
    final id = shot.integer('id');
    return GestureDetector(
      onTap: id == null ? null : () => context.push('/photography/$id'),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 58, height: 58, child: NxImage(url: shot.str('thumb_url') ?? shot.str('url'))),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: NxText.mono(size: 8.5, color: c.acc)),
                Text(shot.str('title') ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12.5, color: c.ink)),
                Text('${shot.integer('score') ?? '-'}/10', style: NxText.mono(size: 11.5, weight: FontWeight.w700, color: c.ink2)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _skills(NexusColors c, Json stats) {
    final skills = stats.list('skill_breakdown');
    final gear = stats.obj('gear_insights');
    final sections = <(String, List<Json>)>[
      ('BY LENS', gear?.list('by_lens') ?? const []),
      ('BY FOCAL LENGTH', gear?.list('by_focal_length') ?? const []),
      ('BY APERTURE', gear?.list('by_aperture') ?? const []),
      ('BY ISO RANGE', gear?.list('by_iso') ?? const []),
    ].where((s) => s.$2.isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('SKILL BREAKDOWN', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
        const SizedBox(height: 10),
        for (final s in skills) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(s.text('label'), style: NxText.sans(size: 13.5, color: c.ink)),
              Text(s.number('avg') != null ? '${s.number('avg')}/10' : '—', style: NxText.mono(size: 12, weight: FontWeight.w700, color: c.acc)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ((s.number('avg') ?? 0).toDouble() / 10).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: c.tint,
              valueColor: AlwaysStoppedAnimation(c.acc),
            ),
          ),
          const SizedBox(height: 14),
        ],
        const SizedBox(height: 10),
        for (final sec in sections) ...[
          Text(sec.$1, style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
          const SizedBox(height: 4),
          for (final r in sec.$2)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.text('label'), style: NxText.sans(size: 13.5, color: c.ink)),
                        Text('${r.integer('count') ?? 0} shots', style: NxText.mono(size: 10, color: c.ink3)),
                      ],
                    ),
                  ),
                  Text('${r.number('avg_score')}/10', style: NxText.mono(size: 12, weight: FontWeight.w700, color: c.acc)),
                ],
              ),
            ),
          const SizedBox(height: 18),
        ],
      ],
    );
  }

  Widget _badges(NexusColors c, Json stats) {
    final all = stats.list('achievements');
    final unlocked = stats.integer('unlocked_count') ?? 0;
    final total = stats.integer('total_count') ?? all.length;
    final filtered = (_achCategory == 'All' ? all : all.where((a) => a.text('category') == _achCategory).toList())
      ..sort((a, b) => (b.flag('unlocked') ? 1 : 0) - (a.flag('unlocked') ? 1 : 0));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('BADGE PROGRESS', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
            Text('$unlocked / $total', style: NxText.mono(size: 11.5, weight: FontWeight.w700, color: c.acc)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: total > 0 ? unlocked / total : 0,
            minHeight: 7,
            backgroundColor: c.tint,
            valueColor: AlwaysStoppedAnimation(c.acc),
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in _achCategories) ...[
                GestureDetector(
                  onTap: () => setState(() => _achCategory = cat),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _achCategory == cat ? c.acc.withValues(alpha: 0.16) : Colors.transparent,
                      borderRadius: BorderRadius.circular(NxRadius.pill),
                      border: Border.all(color: _achCategory == cat ? c.acc : c.line),
                    ),
                    child: Text(cat, style: NxText.sans(size: 11.5, weight: FontWeight.w600, color: _achCategory == cat ? c.acc : c.ink2)),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final a in filtered)
          Opacity(
            opacity: a.flag('unlocked') ? 1.0 : 0.58,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: PhotoBadgeEmblem(
                      category: a.text('category'),
                      tier: a.text('tier'),
                      unlocked: a.flag('unlocked'),
                      icon: _badgeIcon(a.text('icon')),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text(a.text('title'), style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
                            Text(
                              a.flag('unlocked') ? '✓' : '${a.integer('progress') ?? 0}/${a.integer('target') ?? 1}',
                              style: NxText.mono(size: 11, weight: FontWeight.w700, color: a.flag('unlocked') ? c.acc : c.ink3),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(a.text('description'), style: NxText.sans(size: 12, color: c.ink3)),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: ((a.integer('progress') ?? 0) / math.max(1, a.integer('target') ?? 1)).clamp(0.0, 1.0),
                            minHeight: 4,
                            backgroundColor: c.tint,
                            valueColor: AlwaysStoppedAnimation(_tierColor(c, a.text('tier'))),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _lab(NexusColors c) {
    final apStops = math.log((2.8 * 2.8) / (_apertures[_apIdx] * _apertures[_apIdx])) / math.ln2;
    final shStops = math.log(_shutters[_shIdx].$2 / (1 / 250)) / math.ln2;
    final isoStops = math.log(_isos[_isoIdx] / 200) / math.ln2;
    final ev = apStops + shStops + isoStops;
    final ap = _apertures[_apIdx];
    final sh = _shutters[_shIdx].$2;
    final iso = _isos[_isoIdx];

    final dof = ap <= 2.0
        ? 'Razor-thin background blur — great for portraits.'
        : ap <= 4.0
            ? 'Soft background separation with sharp subject.'
            : ap <= 8.0
                ? 'Balanced sharpness across the frame.'
                : 'Deep focus front to back — ideal for landscapes.';
    final motion = sh <= 1 / 1000
        ? 'Freezes fast motion cleanly.'
        : sh <= 1 / 125
            ? 'Crisp handheld shots.'
            : sh <= 1 / 30
                ? 'Hold steady — moving subjects blur.'
                : 'Tripod recommended — smooth light trails.';
    final noise = iso <= 200
        ? 'Cleanest signal, zero visible grain.'
        : iso <= 800
            ? 'Great indoor balance, subtle texture.'
            : iso <= 1600
                ? 'Noticeable grain in shadows.'
                : 'Heavy grain, max night sensitivity.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('EXPOSURE BALANCE', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
            Text('${ev > 0 ? '+' : ''}${ev.toStringAsFixed(1)} EV', style: NxText.mono(size: 18, weight: FontWeight.w700, color: ev.abs() <= 0.5 ? c.acc : c.ink)),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: ((ev + 4) / 8).clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: c.tint,
            valueColor: AlwaysStoppedAnimation(c.acc),
          ),
        ),
        const SizedBox(height: 22),
        _labSlider(c, 'Aperture', 'f/${ap == ap.roundToDouble() ? ap.toInt() : ap}', _apIdx.toDouble(), (_apertures.length - 1).toDouble(), _apertures.length - 1, (v) => setState(() => _apIdx = v.round()), dof),
        const SizedBox(height: 16),
        _labSlider(c, 'Shutter Speed', _shutters[_shIdx].$1, _shIdx.toDouble(), (_shutters.length - 1).toDouble(), _shutters.length - 1, (v) => setState(() => _shIdx = v.round()), motion),
        const SizedBox(height: 16),
        _labSlider(c, 'ISO', 'ISO $iso', _isoIdx.toDouble(), (_isos.length - 1).toDouble(), _isos.length - 1, (v) => setState(() => _isoIdx = v.round()), noise),
      ],
    );
  }

  Widget _labSlider(NexusColors c, String label, String value, double cur, double max, int div, ValueChanged<double> onChanged, String note) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: NxText.sans(size: 13.5, color: c.ink)),
              Text(value, style: NxText.mono(size: 13, weight: FontWeight.w700, color: c.acc)),
            ],
          ),
          Slider(value: cur, max: max, divisions: div, activeColor: c.acc, onChanged: onChanged),
          Text(note, style: NxText.sans(size: 12.5, color: c.ink2)),
        ],
      );

  IconData _badgeIcon(String name) => switch (name) {
        'camera' => LucideIcons.camera,
        'image' => LucideIcons.image,
        'grid' => LucideIcons.grid3x3,
        'film' => LucideIcons.film,
        'aperture' => LucideIcons.aperture,
        'layers' => LucideIcons.layers,
        'crown' => LucideIcons.crown,
        'gem' => LucideIcons.gem,
        'folder' => LucideIcons.folder,
        'folders' => LucideIcons.folders,
        'library' => LucideIcons.library,
        'landmark' => LucideIcons.landmark,
        'tag' => LucideIcons.tag,
        'tags' => LucideIcons.tags,
        'star' => LucideIcons.star,
        'sparkles' => LucideIcons.sparkles,
        'sliders' => LucideIcons.slidersHorizontal,
        'contrast' => LucideIcons.contrast,
        'palette' => LucideIcons.palette,
        'bookmark' => LucideIcons.bookmark,
        'wand' => LucideIcons.wandSparkles,
        'flask' => LucideIcons.flaskConical,
        'swatch' => LucideIcons.swatchBook,
        'pen' => LucideIcons.penLine,
        'message' => LucideIcons.messageSquare,
        'eye' => LucideIcons.eye,
        'graduation' => LucideIcons.graduationCap,
        'scan' => LucideIcons.scanEye,
        'brain' => LucideIcons.brain,
        'infinity' => LucideIcons.infinity,
        'frame' => LucideIcons.frame,
        'sun' => LucideIcons.sun,
        'rainbow' => LucideIcons.rainbow,
        'flame' => LucideIcons.flame,
        'check' => LucideIcons.circleCheck,
        'target' => LucideIcons.target,
        'award' => LucideIcons.award,
        'medal' => LucideIcons.medal,
        'trophy' => LucideIcons.trophy,
        'diamond' => LucideIcons.diamond,
        'trending' => LucideIcons.trendingUp,
        'shield' => LucideIcons.shieldCheck,
        'circle' => LucideIcons.circle,
        'focus' => LucideIcons.focus,
        'maximize' => LucideIcons.maximize2,
        'mountain' => LucideIcons.mountain,
        'droplet' => LucideIcons.droplet,
        'sunrise' => LucideIcons.sunrise,
        'moon' => LucideIcons.moon,
        'zap' || 'bolt' => LucideIcons.zap,
        'compass' => LucideIcons.compass,
        'telescope' => LucideIcons.telescope,
        'flag' => LucideIcons.flag,
        'calendar' => LucideIcons.calendar,
        'repeat' => LucideIcons.repeat,
        'rocket' => LucideIcons.rocket,
        'refresh' => LucideIcons.refreshCw,
        'activity' => LucideIcons.activity,
        'arrow_up' => LucideIcons.arrowUpRight,
        _ => LucideIcons.award,
      };

  Color _tierColor(NexusColors c, String tier) => switch (tier) {
        'bronze' => const Color(0xFFCD7F32),
        'silver' => const Color(0xFFCBD5E1),
        'gold' => const Color(0xFFFACC15),
        _ => c.acc,
      };

  String _fmtScore(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  Widget _statCell(NexusColors c, String label, String value, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: NxText.mono(size: 8.5, color: c.ink3)),
          const SizedBox(height: 2),
          Text(value, style: NxText.mono(size: 16, weight: FontWeight.w700, color: color)),
        ],
      );
}

class _ScoreTrendPainter extends CustomPainter {
  _ScoreTrendPainter({required this.scores, required this.color, required this.gridColor, required this.labelColor});

  final List<double> scores;
  final Color color;
  final Color gridColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (scores.length < 2) return;
    const padLeft = 24.0;
    const padY = 12.0;
    final w = size.width - padLeft;
    final h = size.height - padY * 2;
    final gridPaint = Paint()..color = gridColor..strokeWidth = 1;

    for (final level in [10.0, 5.5, 1.0]) {
      final y = padY + h - ((level - 1) / 9) * h;
      canvas.drawLine(Offset(padLeft, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(text: level == 5.5 ? '5.5' : level.toInt().toString(), style: TextStyle(color: labelColor, fontSize: 9, fontFamily: 'JetBrainsMono')),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    final line = Path();
    final area = Path();
    final pts = <Offset>[];
    for (var i = 0; i < scores.length; i++) {
      final x = padLeft + (i / (scores.length - 1)) * w;
      final y = padY + h - ((scores[i] - 1) / 9).clamp(0.0, 1.0) * h;
      pts.add(Offset(x, y));
      if (i == 0) {
        line.moveTo(x, y);
        area
          ..moveTo(x, padY + h)
          ..lineTo(x, y);
      } else {
        line.lineTo(x, y);
        area.lineTo(x, y);
      }
    }
    area
      ..lineTo(pts.last.dx, padY + h)
      ..close();

    canvas.drawPath(area, Paint()..color = color.withValues(alpha: 0.12));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final dotPaint = Paint()..color = color;
    for (final p in pts) {
      canvas.drawCircle(p, 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_ScoreTrendPainter old) => old.scores != scores || old.color != color || old.gridColor != gridColor;
}
