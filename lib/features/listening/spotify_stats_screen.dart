import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/format.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';
import 'package:nexus_mobile/features/listening/listening.dart';
import 'package:nexus_mobile/features/listening/mood_timeline_panel.dart';
import 'package:nexus_mobile/features/listening/player.dart';

final _onThisDayProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final res = asJson(await ref.watch(apiClientProvider).get('/spotify/on-this-day'));
  return res.list('years');
});

final _yearlyRecapProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final res = asJson(await ref.watch(apiClientProvider).get('/spotify/yearly-recap'));
  return res.list('years');
});

const _ranges = [('7d', '7d'), ('30d', '30d'), ('6m', '6m'), ('year', 'Year'), ('all', 'All')];

/// Web SpotifyStatsView: how you listen — minutes played, decades, 24h clock,
/// streaks, contexts, top artists/tracks, on repeat, genres and sound profile.
class SpotifyStatsScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SpotifyStatsScreen> createState() => _SpotifyStatsScreenState();
}

class _SpotifyStatsScreenState extends ConsumerState<SpotifyStatsScreen> {
  String _range = '30d';
  String? _selectedHeatDay;

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(spotifyStatusProvider);
    final statsAsync = ref.watch(spotifyStatsProvider(_range));
    final stats = statsAsync.value;
    final connected = status.value?.flag('connected') ?? false;
    final s = stats?.obj('summary');
    final loading = status.isLoading || (connected && statsAsync.isLoading && stats == null);
    final ready = connected && stats != null && stats.isNotEmpty;

    final lede = s == null
        ? 'What you play, when you play it and what keeps coming back.'
        : [
            '${s.integer('minutes_played') ?? 0} min across ${plural(s.integer('plays') ?? 0, 'play')} (${plural(s.integer('unique_tracks') ?? 0, 'track')}).',
            if (s.str('top_genre') case final g?)
              'Mostly $g${s.str('peak_bucket') == null ? '' : ', mostly in the ${s.str('peak_bucket')}'}.',
          ].join(' ');

    return NxPage(
      onRefresh: () async {
        ref
          ..invalidate(spotifyStatsProvider(_range))
          ..invalidate(_onThisDayProvider)
          ..invalidate(_yearlyRecapProvider);
        await Future.wait([
          ref.read(spotifyStatsProvider(_range).future),
          ref.read(_onThisDayProvider.future).catchError((_) => const <Json>[]),
          ref.read(_yearlyRecapProvider.future).catchError((_) => const <Json>[]),
        ]);
      },
      children: [
        NxStage(compact: true, eyebrow: 'Listening', title: 'How you', accent: 'listen', lede: lede),
        const SizedBox(height: 22),
        const ListeningNav(value: '/spotify/stats'),
        const SizedBox(height: 16),
        if (loading)
          const NxSkeleton(height: 320, radius: NxRadius.lg)
        else if (!connected)
          const ConnectSpotifyState(body: 'Stats build up from what you play once Spotify is linked.')
        else if (!ready)
          NxEmptyState(
            icon: LucideIcons.headphones,
            title: 'Not enough listening yet',
            body: 'Play some music, sync, and check back.',
            actionLabel: 'Sync now',
            onAction: () => syncSpotify(context, ref),
          )
        else
          ..._ready(context, stats, s),
      ],
    );
  }

  List<Widget> _ready(BuildContext context, Json stats, Json? s) {
    final topArtists = stats.list('top_artists').take(10).toList();
    final topTracks = stats.list('top_tracks').take(10).toList();
    final topAlbums = stats.list('top_albums').take(10).toList();
    final heatmap = stats.list('heatmap');
    final timeline = stats.list('timeline');
    final loyalty = stats.obj('loyalty');
    final milestones = stats.obj('milestones');
    final onRepeat = stats.list('on_repeat').take(8).toList();
    final clock = stats.obj('clock');
    final hours = clock?.list('hours') ?? const [];
    final hourCounts = [for (final h in hours) h.integer('plays') ?? 0];
    final hourDetails = [
      for (final h in hours)
        '${(h.integer('hour') ?? 0).toString().padLeft(2, '0')}:00 · ${plural(h.integer('plays') ?? 0, 'play')} · ${h.integer('minutes') ?? 0} min',
    ];
    final hasHours = hours.any((h) => (h.integer('plays') ?? 0) > 0);
    final peakHour = clock?.integer('peak_hour');
    final weekdays = clock?.list('weekdays') ?? const [];
    final weekdayCounts = [for (final d in weekdays) d.integer('plays') ?? 0];
    final weekdayDetails = [
      for (final d in weekdays)
        '${d.text('day')} · ${plural(d.integer('plays') ?? 0, 'play')} · ${d.integer('minutes') ?? 0} min',
    ];
    Json? peakWeekday;
    for (final d in weekdays) {
      if ((d.integer('plays') ?? 0) <= 0) continue;
      if (peakWeekday == null || (d.integer('plays') ?? 0) > (peakWeekday.integer('plays') ?? 0)) {
        peakWeekday = d;
      }
    }
    final decades = stats.list('decades');
    final contexts = stats.list('contexts');
    final genres = stats.list('genres').take(6).toList();
    final totalGenres = math.max(1, genres.fold<int>(0, (sum, g) => sum + (g.integer('count') ?? 0)));
    final audioAvg = stats.obj('audio')?.obj('averages');
    final dna = audioMeters(audioAvg);
    final energyPct = audioAvg?.number('energy') != null ? (audioAvg!.number('energy')! * 100).round() : null;
    final moodPct = audioAvg?.number('valence') != null ? (audioAvg!.number('valence')! * 100).round() : null;
    final vibeTone = (energyPct == null || moodPct == null)
        ? null
        : (energyPct >= 65 && moodPct >= 55)
        ? 'High-energy & upbeat'
        : energyPct >= 65
        ? 'High-energy & intense'
        : moodPct >= 55
        ? 'Easygoing & bright'
        : 'Chill & atmospheric';
    final tempo = audioAvg?.number('tempo');
    final oldest = s?.obj('oldest_track');
    final avgYear = s?.integer('avg_release_year');
    final c = context.nx;
    final segColors = [c.acc, Color.lerp(c.acc, c.surface, .38)!, c.ink3, c.tint2, c.lineStrong];

    final habitFacts = <(String, String)>[
      if (tempo != null) ('Avg tempo', '${tempo.round()} BPM'),
      if (s?.number('completion_rate') case final cr?) ('Full listens', '${(cr * 100).round()}%'),
      if (s?.number('discovery_rate') case final d?) ('Discovery', '${(d * 100).round()}% new'),
      if (s?.number('explicit_pct') case final e?) ('Explicit', '${(e * 100).round()}%'),
    ];

    final top5Share = loyalty?.number('top5_share');
    final totalArtists = loyalty?.integer('total_artists') ?? 0;
    final latestObsession = timeline.isEmpty ? null : timeline.last;
    final earlierObsessions = timeline.length > 1
        ? timeline.sublist(0, timeline.length - 1).reversed.toList()
        : const <Json>[];
    final peakDay = milestones?.obj('peak_day');
    final obsessedDay = milestones?.obj('obsessed_day');
    final firstPlay = milestones?.obj('first_play');
    String shortDate(String iso) {
      final parts = iso.split('-');
      if (parts.length != 3) return iso;
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final m = int.tryParse(parts[1]) ?? 0;
      final d = int.tryParse(parts[2]) ?? 0;
      return (m >= 1 && m <= 12 && d > 0) ? '${months[m - 1]} $d' : iso;
    }

    final milestoneRows = <(String, String, String?, String)>[
      if (milestones?.integer('all_time_plays') case final at?) ('★', 'All-time plays', null, '$at'),
      if (peakDay != null)
        (
          '⚡',
          'Peak day',
          shortDate(peakDay.text('date')),
          '${peakDay.integer('plays') ?? 0}× · ${peakDay.integer('minutes') ?? 0}m',
        ),
      if (obsessedDay != null)
        (
          '↻',
          'Single-day repeat',
          shortDate(obsessedDay.text('date')),
          '${obsessedDay.text('track_name')} · ${obsessedDay.integer('plays') ?? 0}×',
        ),
      if (firstPlay != null) ('♪', 'First logged', shortDate(firstPlay.text('date')), firstPlay.text('track_name')),
    ];

    final heatMapByDate = {for (final d in heatmap) d.text('date'): d};
    final maxHeat = heatmap.fold<int>(1, (m, d) => math.max(m, d.integer('plays') ?? 0));
    final today = DateTime.now();
    final endDay = DateTime(today.year, today.month, today.day);
    final rawStart = endDay.subtract(const Duration(days: 181));
    final startDay = rawStart.subtract(Duration(days: (rawStart.weekday + 6) % 7));
    final heatWeeks = <List<(String, int, int, int)>>[];
    var curDay = startDay;
    while (!curDay.isAfter(endDay)) {
      final col = <(String, int, int, int)>[];
      for (var r = 0; r < 7; r++) {
        final iso =
            '${curDay.year}-${curDay.month.toString().padLeft(2, '0')}-${curDay.day.toString().padLeft(2, '0')}';
        final hit = curDay.isAfter(endDay) ? null : heatMapByDate[iso];
        final plays = hit?.integer('plays') ?? 0;
        final mins = hit?.integer('minutes') ?? 0;
        final ratio = plays / maxHeat;
        final lvl = plays == 0
            ? 0
            : ratio >= 0.75
            ? 4
            : ratio >= 0.45
            ? 3
            : ratio >= 0.2
            ? 2
            : 1;
        col.add((iso, plays, mins, lvl));
        curDay = curDay.add(const Duration(days: 1));
      }
      heatWeeks.add(col);
    }

    Widget empty(String text) => Text(text, style: NxText.muted(context, size: 14));

    return [
      _StatsReveal(
        delayMs: 40,
        child: CollectionFields(
          section: SectionKey.listening,
          fields: [
            CollectionField(
              key: 'minutes',
              label: 'Minutes played',
              value: '${s?.integer('minutes_played') ?? '—'}',
              sub: s == null
                  ? null
                  : '${s.number('hours_played') ?? 0} hr · ${s.number('daily_avg_minutes') ?? 0} min/day',
              span: 2,
            ),
            CollectionField(
              key: 'plays',
              label: 'Plays',
              value: '${s?.integer('plays') ?? '—'}',
              sub: s == null
                  ? null
                  : '${s.integer('unique_tracks') ?? 0} tracks · ${s.integer('unique_artists') ?? 0} artists',
              variant: FieldVariant.tint,
            ),
            CollectionField(
              key: 'streak',
              label: 'Active days',
              value: '${s?.integer('active_days') ?? '—'}',
              sub: s == null
                  ? null
                  : '${s.integer('current_streak_days') ?? 0}d streak · ${s.integer('longest_streak_days') ?? 0}d best',
              variant: FieldVariant.tint,
            ),
            CollectionField(
              key: 'genre',
              label: 'Top genre',
              title: s?.str('top_genre') == null ? '—' : capitalise(s!.str('top_genre')),
              variant: FieldVariant.outline,
              span: 2,
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      NxPillNav<String>(expand: true, items: _ranges, value: _range, onChanged: (v) => setState(() => _range = v)),
      const NxSectionHeader('Top artists', top: 22),
      if (topArtists.isEmpty)
        empty('No top artists for this range yet.')
      else
        NxPanel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < topArtists.length; i++)
                if (topArtists[i].obj('artist') case final a?)
                  NxRankRow(
                    rank: i + 1,
                    title: a.text('name'),
                    subtitle: [
                      if (capitalise(a.strings('genres').firstOrNull).isNotEmpty) capitalise(a.strings('genres').first),
                      if (topArtists[i].integer('plays') case final p?)
                        '$p× · ${topArtists[i].integer('minutes') ?? 0} min',
                    ].join(' · ').let((s) => s.isEmpty ? null : s),
                    imageUrl: largestImage(a),
                    circle: true,
                    onTap: () => context.push('/spotify/artists/${a.text('id')}'),
                  ),
            ],
          ),
        ),
      const NxSectionHeader('Listening clock'),
      NxPanel(
        child: !hasHours
            ? empty('Not enough plays to see an hourly pattern yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NxHourBars(
                    hourCounts,
                    height: 120,
                    details: hourDetails,
                    ticks: [
                      for (final h in hours)
                        if ((h.integer('hour') ?? 0) % 6 == 0)
                          (h.integer('hour') ?? 0).toString().padLeft(2, '0')
                        else
                          '',
                    ],
                  ),
                  if (peakHour != null)
                    NxSerifSummary([
                      ('Peak listening hour: ', false),
                      ('${peakHour.toString().padLeft(2, '0')}:00', true),
                      ('.', false),
                    ]),
                ],
              ),
      ),
      const NxSectionHeader('By weekday'),
      NxPanel(
        child: weekdays.any((d) => (d.integer('plays') ?? 0) > 0)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NxHourBars(
                    weekdayCounts,
                    height: 120,
                    details: weekdayDetails,
                    showValues: true,
                    ticks: [for (final d in weekdays) d.text('day').padRight(3).substring(0, 3)],
                  ),
                  if (peakWeekday != null) ...[
                    const SizedBox(height: 12),
                    NxSerifSummary([
                      (peakWeekday.text('day'), true),
                      (' leads with ', false),
                      (plural(peakWeekday.integer('plays') ?? 0, 'play'), true),
                      (' (${peakWeekday.integer('minutes') ?? 0} min).', false),
                    ]),
                  ],
                ],
              )
            : empty('Not enough plays to see a pattern yet.'),
      ),
      const NxSectionHeader('Decades'),
      NxPanel(
        child: decades.isEmpty
            ? empty('Run a sync or backfill to populate album release years.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (avgYear != null) ...[
                    Text('Avg year $avgYear', style: NxText.mono(size: 11, color: c.ink3)),
                    const SizedBox(height: 10),
                  ],
                  _SegmentedBar([
                    for (var i = 0; i < decades.length; i++)
                      (math.max(2, ((decades[i].number('share') ?? 0) * 100).round()), segColors[i % segColors.length]),
                  ]),
                  const SizedBox(height: 14),
                  for (var i = 0; i < decades.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        border: i == decades.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: segColors[i % segColors.length], shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(decades[i].text('label'), style: NxText.sans(size: 13, color: c.ink)),
                          ),
                          Text(
                            '${decades[i].integer('plays') ?? 0}× · ${decades[i].integer('minutes') ?? 0}m',
                            style: NxText.mono(size: 12, color: c.ink3),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '${((decades[i].number('share') ?? 0) * 100).round()}%',
                              textAlign: TextAlign.right,
                              style: NxText.mono(size: 12, color: c.ink2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (oldest != null) ...[
                    const SizedBox(height: 14),
                    NxSerifSummary([
                      ('Oldest track: ', false),
                      (oldest.text('name'), true),
                      (' (${oldest.integer('release_year') ?? ''}).', false),
                    ]),
                  ],
                ],
              ),
      ),
      const NxSectionHeader('How you listen'),
      NxPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (contexts.isEmpty)
              empty('Context breakdown appears as plays sync.')
            else ...[
              _SegmentedBar([
                for (var i = 0; i < contexts.length; i++)
                  (math.max(2, ((contexts[i].number('share') ?? 0) * 100).round()), segColors[i % segColors.length]),
              ]),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < contexts.length; i++)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: segColors[i % segColors.length], shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(contexts[i].text('label'), style: NxText.sans(size: 12, color: c.ink2)),
                        const SizedBox(width: 4),
                        Text(
                          '${((contexts[i].number('share') ?? 0) * 100).round()}%',
                          style: NxText.mono(size: 11, color: c.ink3),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            if (habitFacts.isNotEmpty) ...[
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 2.3,
                children: [
                  for (final (label, value) in habitFacts)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: c.tint,
                        border: Border.all(color: c.line),
                        borderRadius: BorderRadius.circular(NxRadius.sm),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(label.toUpperCase(), style: NxText.mono(size: 10, color: c.ink3)),
                          const SizedBox(height: 4),
                          Text(value, style: NxText.sans(size: 14, color: c.ink)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      const NxSectionHeader('Top tracks'),
      if (topTracks.isEmpty)
        empty('No top tracks for this range yet.')
      else
        NxPanel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < topTracks.length; i++)
                if (topTracks[i].obj('track') case final t?)
                  NxRankRow(
                    rank: i + 1,
                    title: t.text('name'),
                    subtitle: [
                      artistNames(t),
                      if (topTracks[i].integer('plays') case final p?)
                        '$p× · ${topTracks[i].integer('minutes') ?? 0} min',
                    ].join(' · '),
                    imageUrl: t.str('album_image_url'),
                    onTap: t.str('album_id') == null
                        ? null
                        : () => context.push('/spotify/albums/${t.str('album_id')}'),
                  ),
            ],
          ),
        ),
      const NxSectionHeader('Top albums'),
      if (topAlbums.isEmpty)
        empty('No top albums for this range yet.')
      else
        NxPanel(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              for (var i = 0; i < topAlbums.length; i++)
                NxRankRow(
                  rank: i + 1,
                  title: topAlbums[i].text('name'),
                  subtitle:
                      '${topAlbums[i].text('artist')} · ${topAlbums[i].integer('plays') ?? 0}× · ${topAlbums[i].integer('minutes') ?? 0} min',
                  imageUrl: topAlbums[i].str('image_url'),
                ),
            ],
          ),
        ),
      const NxSectionHeader('Listening calendar'),
      NxPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_selectedHeatDay ?? 'Last 6 months (tap a day)', style: NxText.mono(size: 11, color: c.ink3)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final week in heatWeeks)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: Column(
                        children: [
                          for (final (iso, plays, mins, lvl) in week)
                            GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedHeatDay = '$iso · ${plural(plays, 'play')} · $mins min'),
                              child: Container(
                                width: 11,
                                height: 11,
                                margin: const EdgeInsets.only(bottom: 3),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(2),
                                  color: switch (lvl) {
                                    4 => c.acc,
                                    3 => Color.lerp(c.surface, c.acc, .75),
                                    2 => Color.lerp(c.surface, c.acc, .5),
                                    1 => Color.lerp(c.surface, c.acc, .25),
                                    _ => c.tint,
                                  },
                                ),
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
      const NxSectionHeader('Obsessions'),
      NxPanel(
        child: latestObsession == null
            ? empty('Not enough history for an obsession timeline yet.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.tint,
                      border: Border.all(color: c.line),
                      borderRadius: BorderRadius.circular(NxRadius.md),
                    ),
                    child: Row(
                      children: [
                        if (latestObsession.str('top_artist_image') case final img?)
                          ClipOval(
                            child: SizedBox(width: 52, height: 52, child: NxImage(url: img)),
                          )
                        else
                          Container(
                            width: 52,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: c.acc, shape: BoxShape.circle),
                            child: Text(
                              latestObsession.text('top_artist').isEmpty ? '?' : latestObsession.text('top_artist')[0],
                              style: NxText.serif(size: 22, color: c.amb),
                            ),
                          ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'LATEST · ${latestObsession.text('label').toUpperCase()}',
                                style: NxText.mono(size: 10, color: c.acc),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                latestObsession.text('top_artist'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.serif(size: 22, color: c.ink),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${latestObsession.integer('artist_plays') ?? 0} of ${latestObsession.integer('total_plays') ?? 0} plays (${((latestObsession.number('share') ?? 0) * 100).round()}%) · ${latestObsession.integer('minutes') ?? 0} min',
                                style: NxText.sans(size: 12, color: c.ink3),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (earlierObsessions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (var i = 0; i < earlierObsessions.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          border: i == earlierObsessions.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                        ),
                        child: Row(
                          children: [
                            if (earlierObsessions[i].str('top_artist_image') case final img?)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: ClipOval(
                                  child: SizedBox(width: 22, height: 22, child: NxImage(url: img)),
                                ),
                              ),
                            Text(earlierObsessions[i].text('label'), style: NxText.sans(size: 13, color: c.ink)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                earlierObsessions[i].text('top_artist'),
                                overflow: TextOverflow.ellipsis,
                                style: NxText.sans(size: 13, color: c.ink2),
                              ),
                            ),
                            Text(
                              '${earlierObsessions[i].integer('artist_plays') ?? 0}/${earlierObsessions[i].integer('total_plays') ?? 0}×',
                              style: NxText.mono(size: 12, color: c.ink3),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${((earlierObsessions[i].number('share') ?? 0) * 100).round()}%',
                              style: NxText.mono(size: 12, color: c.ink2),
                            ),
                          ],
                        ),
                      ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Text(
                      'Earlier periods appear here as listening history grows.',
                      style: NxText.muted(context, size: 12),
                    ),
                  ],
                ],
              ),
      ),
      const NxSectionHeader('Loyalty & milestones'),
      NxPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (top5Share != null) ...[
              _SegmentedBar([
                (math.max(2, (top5Share * 100).round()), c.acc),
                if (top5Share < 1) (math.max(2, ((1 - top5Share) * 100).round()), c.tint2),
              ]),
              const SizedBox(height: 12),
              NxSerifSummary([
                ('You spread ', false),
                ('${((1 - top5Share) * 100).round()}%', true),
                (' of plays across ${plural(math.max(0, totalArtists - 5), 'other artist')}.', false),
              ]),
            ],
            if (milestoneRows.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < milestoneRows.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    border: i == milestoneRows.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.tint,
                          border: Border.all(color: c.line),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(milestoneRows[i].$1, style: NxText.sans(size: 12, color: c.acc)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: milestoneRows[i].$2,
                                style: NxText.sans(size: 13, color: c.ink),
                              ),
                              if (milestoneRows[i].$3 case final sub?)
                                TextSpan(
                                  text: ' · $sub',
                                  style: NxText.sans(size: 12, color: c.ink3),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          milestoneRows[i].$4,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: NxText.mono(size: 12, color: c.ink2),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
      const NxSectionHeader('On repeat'),
      if (onRepeat.isEmpty)
        empty('Play the same track twice in this period to see it here.')
      else
        TrackList(
          tracks: [for (final r in onRepeat) r.obj('track') ?? const {}],
          meta: (i, _) => '${onRepeat[i].integer('play_count') ?? 0}× · ${onRepeat[i].integer('minutes') ?? 0}m',
        ),
      const NxSectionHeader('Genres'),
      NxPanel(
        child: genres.isEmpty
            ? empty('Genres appear once your top artists sync.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SegmentedBar([
                    for (var i = 0; i < genres.length; i++)
                      (
                        math.max(2, (((genres[i].integer('count') ?? 0) / totalGenres) * 100).round()),
                        segColors[i % segColors.length],
                      ),
                  ]),
                  const SizedBox(height: 14),
                  for (var i = 0; i < genres.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        border: i == genres.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: segColors[i % segColors.length], shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(capitalise(genres[i].str('genre')), style: NxText.sans(size: 13, color: c.ink)),
                          ),
                          Text('${genres[i].integer('count') ?? 0}×', style: NxText.mono(size: 12, color: c.ink3)),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '${(((genres[i].integer('count') ?? 0) / totalGenres) * 100).round()}%',
                              textAlign: TextAlign.right,
                              style: NxText.mono(size: 12, color: c.ink2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  NxSerifSummary([
                    ('Mostly ', false),
                    (capitalise(genres.first.str('genre')), true),
                    (' across ${plural(genres.length, 'tagged genre')}.', false),
                  ]),
                ],
              ),
      ),
      const NxSectionHeader('Sound profile'),
      NxPanel(
        child: dna.isEmpty
            ? empty('An acoustic profile builds as you listen to full tracks.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: SizedBox(
                      width: 256,
                      height: 236,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.25, end: 1),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (context, progress, _) => CustomPaint(
                          painter: _RadarPainter(
                            values: [for (final t in dna) t.value * progress],
                            labels: [
                              for (final t in dna)
                                switch (t.label) {
                                  'Energy' => 'ENG',
                                  'Dance' => 'DNC',
                                  'Mood' => 'MOOD',
                                  'Acoustic' => 'ACOU',
                                  'Instrumental' => 'INST',
                                  'Spoken' => 'SPK',
                                  _ => t.label.substring(0, math.min(4, t.label.length)).toUpperCase(),
                                },
                            ],
                            accent: c.acc,
                            lineColor: c.lineStrong,
                            labelColor: c.ink3,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 3.1,
                    children: [
                      for (final t in dna)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          decoration: BoxDecoration(
                            color: c.tint,
                            border: Border.all(color: c.line),
                            borderRadius: BorderRadius.circular(NxRadius.sm),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(t.label, style: NxText.sans(size: 12, color: c.ink2)),
                              Text('${(t.value * 100).round()}%', style: NxText.mono(size: 12, color: c.acc)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (vibeTone != null) ...[
                    const SizedBox(height: 14),
                    NxSerifSummary([
                      ('$vibeTone — ', false),
                      ('$energyPct% energy', true),
                      (', ', false),
                      ('$moodPct% mood', true),
                      ('.', false),
                    ]),
                  ],
                ],
              ),
      ),
      ...switch (ref.watch(_onThisDayProvider)) {
        AsyncError() when ref.watch(_onThisDayProvider).value == null => [
          const NxSectionHeader('On this day'),
          NxPanel(
            child: Row(
              children: [
                Expanded(child: Text('Could not load history.', style: NxText.muted(context, size: 13))),
                NxButton('Retry', compact: true, onPressed: () => ref.invalidate(_onThisDayProvider)),
              ],
            ),
          ),
        ],
        AsyncData(value: final otd) when otd.isNotEmpty => [
          const NxSectionHeader('On this day'),
          NxPanel(
            child: Column(
              children: [
                for (final (i, yr) in otd.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      border: i == otd.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                    ),
                    child: Row(
                      children: [
                        Text('${yr.integer('year') ?? ''}', style: NxText.mono(size: 13, color: c.ink)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            yr.list('tracks').isNotEmpty ? yr.list('tracks').first.text('name') : '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NxText.sans(size: 13, color: c.ink2),
                          ),
                        ),
                        Text(
                          '${yr.integer('plays') ?? 0}× · ${yr.integer('minutes') ?? 0}m',
                          style: NxText.mono(size: 12, color: c.ink3),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        _ => const <Widget>[],
      },
      ...switch (ref.watch(_yearlyRecapProvider)) {
        AsyncError() when ref.watch(_yearlyRecapProvider).value == null => [
          const NxSectionHeader('Year by year'),
          NxPanel(
            child: Row(
              children: [
                Expanded(child: Text('Could not load yearly recap.', style: NxText.muted(context, size: 13))),
                NxButton('Retry', compact: true, onPressed: () => ref.invalidate(_yearlyRecapProvider)),
              ],
            ),
          ),
        ],
        AsyncData(value: final recap) when recap.isNotEmpty => [
          const NxSectionHeader('Year by year'),
          NxPanel(
            child: Column(
              children: [
                for (final (i, yr) in recap.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: BoxDecoration(
                      border: i == recap.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                    ),
                    child: Row(
                      children: [
                        Text('${yr.integer('year') ?? ''}', style: NxText.mono(size: 13, color: c.ink)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            yr.obj('top_artist')?.text('name') ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NxText.sans(size: 13, color: c.ink2),
                          ),
                        ),
                        Text(
                          '${yr.integer('plays') ?? 0}× · ${yr.integer('minutes') ?? 0}m',
                          style: NxText.mono(size: 12, color: c.ink3),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        _ => const <Widget>[],
      },
      MoodTimelinePanel(range: _range),
    ];
  }
}

class _StatsReveal extends StatefulWidget {
  const new({required this.child, this.delayMs = 0});

  final Widget child;
  final int delayMs;

  @override
  State<_StatsReveal> createState() => _StatsRevealState();
}

class _StatsRevealState extends State<_StatsReveal> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.05),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _SegmentedBar extends StatelessWidget {
  const new(this.segments);

  final List<(int, Color)> segments;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 12,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (context, progress, child) => Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(widthFactor: progress, child: child),
          ),
          child: Row(
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: segments[i].$1,
                  child: ColoredBox(color: segments[i].$2, child: const SizedBox.expand()),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const new({
    required this.values,
    required this.labels,
    required this.accent,
    required this.lineColor,
    required this.labelColor,
  });

  final List<double> values;
  final List<String> labels;
  final Color accent;
  final Color lineColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n < 3) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 24;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = lineColor.withValues(alpha: .55);

    for (final scale in [1.0, 0.66, 0.33]) {
      final path = Path();
      for (var i = 0; i < n; i++) {
        final a = -math.pi / 2 + (2 * math.pi * i) / n;
        final p = Offset(center.dx + math.cos(a) * radius * scale, center.dy + math.sin(a) * radius * scale);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      canvas.drawPath(path, ringPaint);
    }

    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + (2 * math.pi * i) / n;
      final end = Offset(center.dx + math.cos(a) * radius, center.dy + math.sin(a) * radius);
      canvas.drawLine(center, end, ringPaint);

      final lp = Offset(center.dx + math.cos(a) * (radius + 14), center.dy + math.sin(a) * (radius + 14));
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: NxText.mono(size: 10.5, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      tp.paint(canvas, Offset(lp.dx - tp.width / 2, lp.dy - tp.height / 2));
    }

    final dataPath = Path();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + (2 * math.pi * i) / n;
      final v = math.max(0.06, values[i]) * radius;
      final p = Offset(center.dx + math.cos(a) * v, center.dy + math.sin(a) * v);
      if (i == 0) {
        dataPath.moveTo(p.dx, p.dy);
      } else {
        dataPath.lineTo(p.dx, p.dy);
      }
    }
    dataPath.close();

    canvas.drawPath(
      dataPath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = accent.withValues(alpha: .22),
    );
    canvas.drawPath(
      dataPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => old.values != values || old.accent != accent;
}

extension<T> on T {
  R let<R>(R Function(T) fn) => fn(this);
}
