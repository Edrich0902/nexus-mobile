import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/format.dart';
import 'package:nexus_mobile/design/profile.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';
import 'package:nexus_mobile/features/listening/listening.dart';
import 'package:nexus_mobile/features/listening/player.dart';

const _ranges = [
  ('7d', '7d'),
  ('30d', '30d'),
  ('6m', '6m'),
  ('year', 'Year'),
  ('all', 'All'),
];

/// Web SpotifyStatsView: how you listen — minutes played, decades, 24h clock,
/// streaks, contexts, top artists/tracks, on repeat, genres and sound profile.
class SpotifyStatsScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SpotifyStatsScreen> createState() => _SpotifyStatsScreenState();
}

class _SpotifyStatsScreenState extends ConsumerState<SpotifyStatsScreen> {
  String _range = '30d';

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
        ref.invalidate(spotifyStatsProvider(_range));
        await ref.read(spotifyStatsProvider(_range).future);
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
    final onRepeat = stats.list('on_repeat').take(8).toList();
    final clock = stats.obj('clock');
    final hours = clock?.list('hours') ?? const [];
    final hourCounts = [for (final h in hours) h.integer('plays') ?? 0];
    final hasHours = hourCounts.any((c) => c > 0);
    final peakHour = clock?.integer('peak_hour');
    final weekdays = clock?.list('weekdays') ?? const [];
    final decades = stats.list('decades');
    final maxDecade = decades.fold<int>(1, (m, d) => math.max(m, d.integer('plays') ?? 0));
    final contexts = stats.list('contexts');
    final maxContext = contexts.fold<int>(1, (m, c) => math.max(m, c.integer('plays') ?? 0));
    final genres = stats.list('genres').take(8).toList();
    final maxGenre = genres.fold<int>(1, (m, g) => math.max(m, g.integer('count') ?? 0));
    final audioAvg = stats.obj('audio')?.obj('averages');
    final dna = audioMeters(audioAvg);
    final tempo = audioAvg?.number('tempo');
    final oldest = s?.obj('oldest_track');

    final habitFacts = <(String, String)>[
      if (tempo != null) ('Avg tempo', '${tempo.round()} BPM'),
      if (s?.number('discovery_rate') case final d?) ('Discovery', '${(d * 100).round()}% new'),
      if (s?.number('explicit_pct') case final e?) ('Explicit', '${(e * 100).round()}%'),
      if (s?.number('completion_rate') case final c?) ('Full listens', '${(c * 100).round()}%'),
      if (s?.integer('avg_release_year') case final y?) ('Avg release year', '$y'),
    ];

    Widget empty(String text) => Text(text, style: NxText.muted(context, size: 14));

    return [
      CollectionFields(
        section: SectionKey.listening,
        fields: [
          CollectionField(
            key: 'minutes',
            label: 'Minutes played',
            value: '${s?.integer('minutes_played') ?? '—'}',
            sub: s == null ? null : '${s.number('hours_played') ?? 0} hr · ${s.number('daily_avg_minutes') ?? 0} min/day',
            span: 2,
          ),
          CollectionField(
            key: 'plays',
            label: 'Plays',
            value: '${s?.integer('plays') ?? '—'}',
            sub: s == null ? null : '${s.integer('unique_tracks') ?? 0} tracks · ${s.integer('unique_artists') ?? 0} artists',
            variant: FieldVariant.tint,
          ),
          CollectionField(
            key: 'streak',
            label: 'Active days',
            value: '${s?.integer('active_days') ?? '—'}',
            sub: s == null ? null : '${s.integer('current_streak_days') ?? 0}d streak · ${s.integer('longest_streak_days') ?? 0}d best',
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
                      if (capitalise(a.strings('genres').firstOrNull).isNotEmpty)
                        capitalise(a.strings('genres').first),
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
            ? NxHourBars(
                [for (final d in weekdays) d.integer('plays') ?? 0],
                height: 120,
                ticks: [for (final d in weekdays) d.text('day').padRight(3).substring(0, 3)],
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
                  NxMeters(
                    [
                      for (final d in decades)
                        ProfileAxis(
                          d.text('label'),
                          (d.integer('plays') ?? 0) / maxDecade,
                          '${d.integer('plays') ?? 0}× · ${d.integer('minutes') ?? 0}m',
                        ),
                    ],
                    labelWidth: 64,
                    showWords: true,
                  ),
                  if (oldest != null) ...[
                    const SizedBox(height: 16),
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
            else
              NxMeters(
                [
                  for (final c in contexts)
                    ProfileAxis(
                      c.text('label'),
                      (c.integer('plays') ?? 0) / maxContext,
                      '${((c.number('share') ?? 0) * 100).round()}%',
                    ),
                ],
                labelWidth: 80,
                showWords: true,
              ),
            if (habitFacts.isNotEmpty) ...[
              const SizedBox(height: 16),
              NxFacts(habitFacts),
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
      const NxSectionHeader('On repeat'),
      if (onRepeat.isEmpty)
        empty('Play the same track twice in this period to see it here.')
      else
        TrackList(
          tracks: [for (final r in onRepeat) r.obj('track') ?? const {}],
          meta: (i, _) =>
              '${onRepeat[i].integer('play_count') ?? 0}× · ${onRepeat[i].integer('minutes') ?? 0}m',
        ),
      const NxSectionHeader('Genres'),
      NxPanel(
        child: genres.isEmpty
            ? empty('Genres appear once your top artists sync.')
            : NxMeters(
                [
                  for (final g in genres)
                    ProfileAxis(
                      capitalise(g.str('genre')),
                      (g.integer('count') ?? 0) / maxGenre,
                      '${g.integer('count') ?? 0}',
                    ),
                ],
                labelWidth: 110,
                showWords: true,
              ),
      ),
      const NxSectionHeader('Sound profile'),
      NxPanel(
        child: dna.isEmpty
            ? empty('An acoustic profile builds as you listen to full tracks.')
            : NxMeters(dna, labelWidth: 90, showWords: true),
      ),
    ];
  }
}

extension<T> on T {
  R let<R>(R Function(T) fn) => fn(this);
}
