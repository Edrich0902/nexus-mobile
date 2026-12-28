import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/digest/digest_wrapped_story.dart';
import 'package:nexus_mobile/features/digest/wrapped_visuals.dart';

final digestIndexProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/digest')),
);

final digestPeriodsProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/digest/periods')),
);

final digestWeekProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, weekStart) async => asJson(await ref.watch(apiClientProvider).get('/digest/$weekStart')),
);

final digestPeriodProvider = FutureProvider.autoDispose.family<Json, ({String type, String key})>(
  (ref, arg) async => asJson(await ref.watch(apiClientProvider).get('/digest/period/${arg.type}/${arg.key}')),
);

String _fmtDuration(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m > 0 ? '${h}h ${m}m' : '${h}h';
}

class DigestScreen extends ConsumerStatefulWidget {
  const DigestScreen({super.key});

  @override
  ConsumerState<DigestScreen> createState() => _DigestScreenState();
}

class _DigestScreenState extends ConsumerState<DigestScreen> {
  String _mode = 'week';
  String? _selectedKey;

  Future<void> _refresh() async {
    ref
      ..invalidate(digestIndexProvider)
      ..invalidate(digestPeriodsProvider);
    if (_mode == 'week') {
      if (_selectedKey case final k?) {
        ref.invalidate(digestWeekProvider(k));
        await ref.read(digestWeekProvider(k).future);
      } else {
        await ref.read(digestIndexProvider.future);
      }
    } else if (_selectedKey case final k?) {
      final arg = (type: _mode, key: k);
      ref.invalidate(digestPeriodProvider(arg));
      await ref.read(digestPeriodProvider(arg).future);
    }
  }

  void _switchMode(String next, List<Json> weeks, List<Json> months, List<Json> years) {
    setState(() {
      _mode = next;
      _selectedKey = switch (next) {
        'week' => weeks.firstOrNull?.str('week_start'),
        'month' => months.firstOrNull?.str('key'),
        _ => years.firstOrNull?.str('key'),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final indexAsync = ref.watch(digestIndexProvider);
    final periodsAsync = ref.watch(digestPeriodsProvider);
    final weeks = indexAsync.value?.list('weeks') ?? const <Json>[];
    final months = periodsAsync.value?.list('months') ?? const <Json>[];
    final years = periodsAsync.value?.list('years') ?? const <Json>[];

    final activeAsync = switch ((_mode, _selectedKey)) {
      ('week', final k?) => ref.watch(digestWeekProvider(k)),
      ('month' || 'year', final k?) => ref.watch(digestPeriodProvider((type: _mode, key: k))),
      _ => indexAsync.whenData((d) => d.obj('active') ?? const <String, dynamic>{}),
    };

    final digest = activeAsync.value;
    final currentKey = _selectedKey ??
        switch (_mode) {
          'week' => weeks.firstOrNull?.str('week_start'),
          'month' => months.firstOrNull?.str('key'),
          _ => years.firstOrNull?.str('key'),
        };

    final pills = switch (_mode) {
      'week' => [for (final w in weeks) (w.text('week_start'), w.text('label'))],
      'month' => [for (final m in months) (m.text('key'), m.text('label'))],
      _ => [for (final y in years) (y.text('key'), y.text('label'))],
    };

    return NxPage(
      onRefresh: _refresh,
      children: [
        if (digest == null && activeAsync.hasError)
          NxErrorState(error: activeAsync.error!, onRetry: _refresh)
        else if (digest == null)
          const NxPageSkeleton()
        else
          _body(context, digest, pills, currentKey, weeks, months, years),
      ],
    );
  }

  Widget _body(
    BuildContext context,
    Json digest,
    List<(String, String)> pills,
    String? currentKey,
    List<Json> weeks,
    List<Json> months,
    List<Json> years,
  ) {
    final s = digest.obj('summary') ?? const <String, dynamic>{};
    final listening = s.obj('listening') ?? const <String, dynamic>{};
    final insights = s.obj('insights') ?? const <String, dynamic>{};
    final iListen = insights.obj('listening') ?? const <String, dynamic>{};
    final iGithub = insights.obj('github') ?? const <String, dynamic>{};
    final iF1 = insights.obj('f1') ?? const <String, dynamic>{};
    final iSports = insights.obj('sports') ?? const <String, dynamic>{};
    final iLife = insights.obj('life') ?? const <String, dynamic>{};

    final sports = s.obj('sports') ?? const <String, dynamic>{};
    final f1 = s.obj('f1');
    final cellar = s.obj('cellar') ?? const <String, dynamic>{};
    final library = s.obj('library') ?? const <String, dynamic>{};

    final mins = listening.integer('minutes') ?? 0;
    final plays = listening.integer('plays') ?? 0;
    final topTrack = listening.obj('top_track');
    final topTracks = listening.list('top_tracks').isNotEmpty ? listening.list('top_tracks') : [?topTrack];
    final topArtist = listening.obj('top_artist');
    final archetype = listening.obj('archetype');
    final heroArt = topTrack?.str('album_image_url');
    final shootout = iSports.obj('highest_scoring');
    final langs = iGithub.list('top_languages');
    final cellarItems = cellar.list('items');
    final books = library.list('items');

    final editionLabel = switch (_mode) {
      'month' => '${digest.text('label')} Edition',
      'year' => '${digest.text('label')} Wrapped',
      _ => digest.integer('iso_week') != null ? 'Issue W${digest.integer('iso_week')} · ${digest.text('label')}' : 'Weekly Recap',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NxPillNav<String>(
          items: const [('week', 'Week'), ('month', 'Month'), ('year', 'Year')],
          value: _mode,
          onChanged: (m) => _switchMode(m, weeks, months, years),
        ),
        if (pills.isNotEmpty) ...[
          const SizedBox(height: 8),
          NxPillNav<String>(
            items: pills,
            value: currentKey ?? pills.first.$1,
            onChanged: (k) => setState(() => _selectedKey = k),
          ),
        ],
        const SizedBox(height: 14),

        // 1. HERO POSTER WITH TEXTURE + STICKER
        StaggerIn(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF06281C), Color(0xFF180C2F), Color(0xFF30120B)],
                ),
              ),
              child: Stack(
                children: [
                  const Positioned.fill(child: WrappedTextureLayer(texture: WrappedTexture.halftone)),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      editionLabel.toUpperCase(),
                                      style: NxText.sans(size: 10, weight: FontWeight.w800, color: Colors.white),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    digest.str('headline') ?? 'Your Wrapped',
                                    style: NxText.serif(size: 36, color: Colors.white, height: 0.96),
                                  ),
                                ],
                              ),
                            ),
                            if (heroArt != null) ...[
                              const SizedBox(width: 12),
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Transform.rotate(
                                    angle: 0.06,
                                    child: Container(
                                      width: 96,
                                      height: 96,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: Colors.white, width: 2.5),
                                        boxShadow: const [BoxShadow(color: Color(0xFFB8FF3D), offset: Offset(7, 8))],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(11),
                                        child: NxImage(url: heroArt),
                                      ),
                                    ),
                                  ),
                                  if (topTrack != null)
                                    Positioned(
                                      left: -14,
                                      bottom: -8,
                                      child: Transform.rotate(
                                        angle: -0.07,
                                        child: Container(
                                          constraints: const BoxConstraints(maxWidth: 112),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFB8FF3D),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '#1 ${topTrack.text('name')}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: NxText.sans(size: 9.5, weight: FontWeight.w900, color: const Color(0xFF091206)),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                        if (archetype != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            'You were ${archetype.text('name')} — ${archetype.text('tagline')}',
                            style: NxText.sans(size: 13.5, color: Colors.white.withValues(alpha: 0.84)),
                          ),
                        ],
                        const SizedBox(height: 16),
                        NxButton(
                          'Play Wrapped',
                          icon: LucideIcons.play,
                          onPressed: () => DigestWrappedStory.open(context, digest, _mode),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. ACID LIME — BINGE RECORD WITH HALFTONE DOTS
        StaggerIn(
          delayMs: 80,
          child: _TexturedTile(
            texture: WrappedTexture.halftone,
            gradient: const LinearGradient(colors: [Color(0xFFC6FF4F), Color(0xFF2AE8A4)]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('THE BINGE RECORD', style: NxText.sans(size: 10.5, weight: FontWeight.w900, color: const Color(0xB80B140D))),
                const SizedBox(height: 6),
                Text(_fmtDuration(mins), style: NxText.sans(size: 46, weight: FontWeight.w900, color: const Color(0xFF0B140D))),
                Text(
                  '${iListen['nonstop_days'] ?? 0} straight days across $plays plays.',
                  style: NxText.sans(size: 13.5, color: const Color(0xD60B140D)),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _MiniStat('${iListen.integer('longest_streak_days') ?? 0}d', 'STREAK', dark: true),
                    if (iListen.obj('binge_day') case final b?) ...[
                      const SizedBox(width: 8),
                      _MiniStat('${b.integer('plays') ?? 0}×', 'PEAK DAY', dark: true),
                    ],
                    if (iListen.obj('most_replayed_in_day') case final r?) ...[
                      const SizedBox(width: 8),
                      _MiniStat('${r.integer('plays') ?? 0}×', 'REPLAYED', dark: true),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 3. TERMINAL BLUEPRINT — CODE & SHIP
        StaggerIn(
          delayMs: 140,
          child: _TexturedTile(
            texture: WrappedTexture.blueprint,
            color: const Color(0xFF09142B),
            border: Border.all(color: const Color(0xFF60A5FA).withValues(alpha: 0.35)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (final col in const [Color(0xFFFF5F56), Color(0xFFFFBD2E), Color(0xFF27C93F)])
                      Container(margin: const EdgeInsets.only(right: 5), width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
                    const SizedBox(width: 4),
                    Text('nexus://github/recap', style: NxText.mono(size: 10.5, color: const Color(0xFF60A5FA))),
                  ],
                ),
                const SizedBox(height: 10),
                Text('${iGithub.integer('contributions') ?? 0} pushes', style: NxText.sans(size: 38, weight: FontWeight.w900, color: Colors.white)),
                Text(
                  '${iGithub.integer('merged_pr_count') ?? 0} PRs merged · ${iGithub.integer('longest_streak') ?? 0}d streak',
                  style: NxText.sans(size: 13.5, color: Colors.white70),
                ),
                if (langs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final l in langs.take(4)) _Chip('${l.text('language')} · ${l.integer('count') ?? 0}')],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 4. PIT WALL CRIMSON — F1 TELEMETRY + CHECKERED BAR
        StaggerIn(
          delayMs: 200,
          child: _TexturedTile(
            texture: WrappedTexture.stripes,
            gradient: const LinearGradient(colors: [Color(0xFF450A0A), Color(0xFFB91C1C)]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CheckeredBar(height: 10),
                const SizedBox(height: 10),
                Text('RACE CONTROL · F1', style: NxText.sans(size: 10.5, weight: FontWeight.w800, color: Colors.white70)),
                const SizedBox(height: 6),
                Text(
                  '${iF1.integer('laps_synced') ?? 0} laps',
                  style: NxText.sans(size: 40, weight: FontWeight.w900, color: Colors.white).copyWith(fontStyle: FontStyle.italic),
                ),
                Text('across ${iF1.integer('sessions_synced') ?? 0} synced sessions.', style: NxText.sans(size: 13.5, color: Colors.white70)),
                if (f1 != null) ...[
                  const SizedBox(height: 8),
                  _Chip(f1.text('meeting_name')),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 5. STADIUM EMERALD — NOTCHED SHOOTOUT TICKET
        StaggerIn(
          delayMs: 260,
          child: _TexturedTile(
            texture: WrappedTexture.spotlight,
            gradient: const LinearGradient(colors: [Color(0xFF04151F), Color(0xFF083024)]),
            border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.3)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MATCHDAY CHAOS · ${sports.integer('count') ?? 0} MATCHES', style: NxText.sans(size: 10.5, weight: FontWeight.w800, color: const Color(0xFF34D399))),
                const SizedBox(height: 6),
                Text('${iSports.integer('total_points') ?? 0} pts', style: NxText.sans(size: 40, weight: FontWeight.w900, color: Colors.white)),
                if (shootout != null) ...[
                  const SizedBox(height: 14),
                  NotchedTicket(
                    notchColor: const Color(0xFF06211D),
                    child: Column(
                      children: [
                        Text('BIGGEST SHOOTOUT', style: NxText.sans(size: 9.5, weight: FontWeight.w900, color: const Color(0xFF047857))),
                        const SizedBox(height: 4),
                        Text(shootout.text('score'), style: NxText.mono(size: 32, weight: FontWeight.w900, color: const Color(0xFF091A14))),
                        Text(shootout.text('match'), textAlign: TextAlign.center, style: NxText.serif(size: 21, color: const Color(0xFF091A14))),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 6. PLUM — HEAVY ROTATION
        StaggerIn(
          delayMs: 320,
          child: _TexturedTile(
            gradient: const LinearGradient(colors: [Color(0xFF2E074F), Color(0xFF7E22CE)]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('HEAVY ROTATION · ${listening.integer('repeat_rate') ?? 0}% REPEAT', style: NxText.sans(size: 10.5, weight: FontWeight.w800, color: Colors.white70)),
                const SizedBox(height: 10),
                if (topTracks.isEmpty)
                  Text('No tracks played.', style: NxText.sans(size: 13.5, color: Colors.white70))
                else
                  for (var i = 0; i < math.min(5, topTracks.length); i++)
                    Container(
                      margin: EdgeInsets.only(bottom: i == 4 ? 0 : 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: i == 0 ? 0.16 : 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          SizedBox(width: 22, child: Text('${i + 1}'.padLeft(2, '0'), style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: Colors.white))),
                          if (topTracks[i].str('album_image_url') case final art?)
                            ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 40, height: 40, child: NxImage(url: art))),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(topTracks[i].text('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w700, color: Colors.white)),
                                Text(topTracks[i].text('artist'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 11.5, color: Colors.white70)),
                              ],
                            ),
                          ),
                          Text('${topTracks[i].integer('plays') ?? 0}×', style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: Colors.white)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 7. SUNSET — #1 ARTIST
        if (topArtist != null) ...[
          StaggerIn(
            delayMs: 360,
            child: _TexturedTile(
              gradient: const LinearGradient(colors: [Color(0xFFBE123C), Color(0xFFF97316)]),
              child: Row(
                children: [
                  if (topArtist.str('image_url') case final img?)
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: ClipOval(child: SizedBox(width: 68, height: 68, child: NxImage(url: img))),
                    )
                  else
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: Colors.white24,
                      child: Text(
                        topArtist.text('name').isNotEmpty ? topArtist.text('name')[0].toUpperCase() : '?',
                        style: NxText.sans(size: 26, weight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ARTIST OBSESSION', style: NxText.sans(size: 10, weight: FontWeight.w800, color: Colors.white70)),
                        Text(topArtist.text('name'), style: NxText.serif(size: 30, color: Colors.white, height: 1.05)),
                        Text('${listening.integer('loyalty_percent') ?? 0}% share · ${topArtist.integer('plays') ?? 0}×', style: NxText.sans(size: 12.5, color: Colors.white.withValues(alpha: 0.88))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // 8. WARM PAPER — LIFE LOGGED
        StaggerIn(
          delayMs: 400,
          child: _TexturedTile(
            texture: WrappedTexture.halftone,
            color: const Color(0xFFF6F0E2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('LIFE LOGGED · ${iLife.integer('activity_events') ?? 0} EVENTS', style: NxText.sans(size: 10.5, weight: FontWeight.w900, color: const Color(0xFFC2410C))),
                const SizedBox(height: 4),
                Text(
                  '${iLife.integer('total_cellar') ?? 0} cellar wines · ${iLife.integer('total_books') ?? 0} library books',
                  style: NxText.sans(size: 13, color: const Color(0xB3161411)),
                ),
                if (cellarItems.isNotEmpty || books.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final item in cellarItems.take(3))
                    _paperRow(item.str('image_url'), item.text('tag'), item.text('name')),
                  for (final b in books.take(2))
                    _paperRow(b.str('image_url'), b.text('status'), b.text('title')),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _paperRow(String? img, String tag, String name) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: const Color(0xFFFFFDF8),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0x1F161411)),
    ),
    child: Row(
      children: [
        if (img != null) ...[
          ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 40, height: 48, child: NxImage(url: img, fit: BoxFit.contain))),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tag.toUpperCase(), style: NxText.sans(size: 9.5, weight: FontWeight.w900, color: const Color(0xFFC2410C))),
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13, weight: FontWeight.w700, color: const Color(0xFF161411))),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TexturedTile extends StatelessWidget {
  const _TexturedTile({
    this.color,
    this.gradient,
    this.border,
    this.texture = WrappedTexture.none,
    required this.child,
  });

  final Color? color;
  final Gradient? gradient;
  final BoxBorder? border;
  final WrappedTexture texture;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        gradient: gradient,
        border: border,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          if (texture != WrappedTexture.none)
            Positioned.fill(child: WrappedTextureLayer(texture: texture)),
          Padding(padding: const EdgeInsets.all(20), child: child),
        ],
      ),
    ),
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.value, this.label, {this.dark = false});

  final String value;
  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: dark ? const Color(0x1F0B140D) : Colors.black26,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: NxText.sans(size: 18, weight: FontWeight.w900, color: dark ? const Color(0xFF0B140D) : Colors.white)),
          Text(label, style: NxText.sans(size: 9.5, weight: FontWeight.w700, color: dark ? const Color(0xB30B140D) : Colors.white70)),
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
    child: Text(label, style: NxText.sans(size: 11.5, weight: FontWeight.w700, color: Colors.white)),
  );
}
