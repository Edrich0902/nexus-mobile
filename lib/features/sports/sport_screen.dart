import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/sports/sport_widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';
import 'package:nexus_mobile/features/sports/sports_discovery.dart';

/// Web SportView: the next fixture (or latest result) as the headline, then
/// fixtures, results, majors, league tables and followed competitions.
class SportScreen extends ConsumerStatefulWidget {
  const new({required this.sport, super.key});

  final String sport;

  @override
  ConsumerState<SportScreen> createState() => _SportScreenState();
}

class _SportScreenState extends ConsumerState<SportScreen> {
  bool _syncing = false;
  bool _showFollowing = false;
  bool _showAllUpcoming = false;
  bool _showAllRecent = false;
  int _selectedTableIdx = 0;
  Timer? _liveTimer;
  Json? _liveOverview;
  SportsFilterState _filters = const SportsFilterState();

  String get _label => sportLabels[widget.sport] ?? widget.sport;

  @override
  void didUpdateWidget(covariant SportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sport != widget.sport) {
      _liveOverview = null;
      _liveTimer?.cancel();
      _liveTimer = null;
      _showFollowing = false;
      _showAllUpcoming = false;
      _showAllRecent = false;
      _selectedTableIdx = 0;
      _filters = const SportsFilterState();
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  Future<void> _silentRefresh() async {
    try {
      final next = asJson(await ref.read(apiClientProvider).get('/sports/${widget.sport}'));
      if (mounted) setState(() => _liveOverview = next);
    } on Object {
      // Keep last good overview intact on transient polling failures.
    }
  }

  void _syncLiveTimer(bool hasLive) {
    if (hasLive && _liveTimer == null) {
      _liveTimer = Timer.periodic(const Duration(seconds: 60), (_) {
        if (mounted) unawaited(_silentRefresh());
      });
    } else if (!hasLive && _liveTimer != null) {
      _liveTimer?.cancel();
      _liveTimer = null;
    }
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    await syncSports(context, ref, widget.sport);
    if (mounted) setState(() => _syncing = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(sportOverviewProvider(widget.sport));
    final navItems = <(String, String)>[
      ('following', 'Following'),
      for (final MapEntry(:key, :value) in sportLabels.entries) (key, value),
    ];
    final nav = NxPillNav<String>(
      items: navItems,
      value: _showFollowing ? 'following' : widget.sport,
      onChanged: (s) {
        if (s == 'following') {
          setState(() => _showFollowing = true);
        } else {
          setState(() => _showFollowing = false);
          if (s != widget.sport) context.go('/sports/$s');
        }
      },
    );

    return NxPage(
      onRefresh: () async {
        _liveOverview = null;
        ref.invalidate(sportOverviewProvider(widget.sport));
        ref.invalidate(sportsFavoritesProvider);
        ref.invalidate(sportsFollowingFeedProvider);
        await ref.read(sportOverviewProvider(widget.sport).future);
      },
      children: [
        NxAsync(
          value: async,
          onRetry: () => ref.invalidate(sportOverviewProvider(widget.sport)),
          data: (fetched) {
            final o = _liveOverview ?? fetched;
            final hasLive = [...o.list('upcoming'), ...o.list('recent')].any((e) => e.flag('is_live'));
            _syncLiveTimer(hasLive);
            final empty = o.list('leagues').isEmpty && o.list('upcoming').isEmpty && o.list('recent').isEmpty;
            final leagueNames = [for (final l in o.list('leagues')) l.text('name')];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Unified Global Search + compact Filter Sheet trigger (pinned at top — never jumps!)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(child: SportsGlobalSearchBar()),
                    if (!_showFollowing) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () async {
                          final leagueBadges = <String, String?>{
                            for (final l in o.list('leagues')) l.text('name'): l.str('badge_url'),
                          };
                          final next = await showSportsFilterSheet(
                            context,
                            current: _filters,
                            leagueNames: leagueNames,
                            leagueBadges: leagueBadges,
                          );
                          if (next != null && mounted) setState(() => _filters = next);
                        },
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: _filters.activeCount > 0 ? c.acc.withValues(alpha: 0.16) : c.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: _filters.activeCount > 0 ? c.acc : c.line),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(LucideIcons.slidersHorizontal, size: 17, color: _filters.activeCount > 0 ? c.acc : c.ink2),
                              if (_filters.activeCount > 0)
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(color: c.acc, shape: BoxShape.circle),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                nav,
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      ...previousChildren,
                      ?currentChild,
                    ],
                  ),
                  child: _showFollowing
                      ? const KeyedSubtree(key: ValueKey('following'), child: SportsFollowingSection())
                      : KeyedSubtree(
                          key: ValueKey(widget.sport),
                          child: empty
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: NxEmptyState(
                                    icon: LucideIcons.trophy,
                                    title: 'No ${_label.toLowerCase()} yet',
                                    body: 'Run a sync to pull competitions, fixtures and results from TheSportsDB.',
                                    actionLabel: 'Sync now',
                                    onAction: _syncing ? null : _sync,
                                  ),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    _stage(context, o),
                                    _summaryStrip(o, c),
                                    ..._blocks(context, o),
                                  ],
                                ),
                        ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _stage(BuildContext context, Json o) {
    final c = context.nx;
    final upcoming = o.list('upcoming');
    final recent = o.list('recent');
    final (Json? event, String? kind) = upcoming.isNotEmpty
        ? (upcoming.first, 'Next up')
        : (recent.isNotEmpty ? (recent.first, 'Latest') : (null, null));

    final (String title, String? accent) = switch (event) {
      null => (_label, 'on hold'),
      final e when !hasMatchup(e) => (eventName(e), null),
      final e when hasScore(e) => (
        '${teamLabel(e.str('home_team'), widget.sport)} ${e.number('home_score')?.round() ?? 0}–${e.number('away_score')?.round() ?? 0}',
        teamLabel(e.str('away_team'), widget.sport),
      ),
      final e => (teamLabel(e.str('home_team'), widget.sport), 'vs ${teamLabel(e.str('away_team'), widget.sport)}'),
    };

    final lede = event == null
        ? 'Nothing synced for this sport yet. Run a sync to pull fixtures and results from TheSportsDB.'
        : [
            eventWhen(event),
            [?event.str('venue'), ?event.str('country')].join(', '),
          ].where((s) => s.isNotEmpty).join(' · ');

    final thumb = sizedImage(event?.str('thumb_url'), ImageSize.medium);
    final visual = thumb != null
        ? NxImage(url: thumb)
        : ColoredBox(
            color: const Color(0xFFF4F1EC),
            child: Center(
              child: event?.str('league_badge_url') != null
                  ? TeamBadge(url: event!.str('league_badge_url'), label: event.str('league_name'), size: 96)
                  : Icon(LucideIcons.trophy, size: 56, color: c.ink3),
            ),
          );

    return NxStage(
      eyebrow: [_label, ?kind, ?(event?.str('series') ?? event?.str('league_name'))].join(' · '),
      title: title,
      accent: accent,
      lede: lede,
      visual: visual,
      actions: [
        NxButton(
          'Sync',
          icon: LucideIcons.refreshCw,
          variant: NxButtonVariant.secondary,
          loading: _syncing,
          onPressed: _sync,
        ),
      ],
    );
  }

  Widget _summaryStrip(Json o, NexusColors c) {
    final allUpcoming = o.list('upcoming');
    final allRecent = o.list('recent');
    final seenLive = <Object?>{};
    final liveCount = [
      for (final e in [...allUpcoming, ...allRecent])
        if (e.flag('is_live') && seenLive.add(e['id'])) e,
    ].length;
    final upcoming = allUpcoming.where((e) => !e.flag('is_live')).length;
    final recent = allRecent.where((e) => !e.flag('is_live')).length;
    final leagues = o.list('leagues').length;

    Widget cell(String label, String value, {Color? color}) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: NxText.mono(size: 9, color: c.ink3)),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NxText.sans(size: 14.5, weight: FontWeight.w700, color: color ?? c.ink),
              ),
            ],
          ),
        );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: c.line),
          bottom: BorderSide(color: c.line),
        ),
      ),
      child: Row(
        children: [
          cell('LIVE', '$liveCount', color: liveCount > 0 ? c.acc : c.ink),
          cell('UPCOMING', '$upcoming'),
          cell('RESULTS', '$recent'),
          cell('LEAGUES', '$leagues'),
        ],
      ),
    );
  }

  List<Widget> _blocks(BuildContext context, Json o) {
    final c = context.nx;
    final favs = ref.watch(sportsFavoritesProvider).value ?? const <Json>[];
    final favNames = {
      for (final f in favs) f.text('name').toLowerCase(),
    };
    final now = DateTime.now();

    bool matches(Json e) {
      if (_filters.league.isNotEmpty && e.str('league_name') != _filters.league) return false;
      if (_filters.favoritesOnly) {
        final ok = favNames.contains((e.str('league_name') ?? '').toLowerCase()) ||
            favNames.contains((e.str('home_team') ?? '').toLowerCase()) ||
            favNames.contains((e.str('away_team') ?? '').toLowerCase());
        if (!ok) return false;
      }
      if (_filters.window != 'all') {
        final dt = DateTime.tryParse(e.str('starts_at') ?? '');
        if (dt != null) {
          final days = dt.difference(now).inDays.abs();
          if (_filters.window == 'today' && days > 1) return false;
          if (_filters.window == 'week' && days > 7) return false;
          if (_filters.window == 'month' && days > 30) return false;
        }
      }
      return true;
    }

    final allUpcoming = o.list('upcoming');
    final allRecent = o.list('recent');
    final seenLive = <Object?>{};
    final live = [
      for (final e in [...allUpcoming, ...allRecent])
        if (e.flag('is_live') && seenLive.add(e['id']) && matches(e)) e,
    ];
    final upcoming = _filters.status == 'results'
        ? <Json>[]
        : allUpcoming.where((e) => !e.flag('is_live') && matches(e)).toList();
    final recent = _filters.status == 'upcoming'
        ? <Json>[]
        : allRecent.where((e) => !e.flag('is_live') && matches(e)).toList();
    final majors = o.list('majors').where(matches).toList();
    final tables = o.list('standings').where((b) => b.list('rows').isNotEmpty).toList();
    final leagues = o.list('leagues');

    List<Widget> rows(List<Json> events) {
      if (!_filters.groupByLeague) {
        return [for (final (i, e) in events.indexed) SportsEventRow(event: e, first: i == 0)];
      }
      final byLeague = <String, List<Json>>{};
      for (final e in events) {
        final k = e.str('league_name') ?? _label;
        byLeague.putIfAbsent(k, () => []).add(e);
      }
      return [
        for (final entry in byLeague.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Row(
              children: [
                TeamBadge(
                  url: leagues.where((l) => l.text('name') == entry.key).firstOrNull?.str('badge_url') ??
                      entry.value.firstOrNull?.str('league_badge_url'),
                  label: entry.key,
                  size: 16,
                ),
                const SizedBox(width: 7),
                Text(entry.key.toUpperCase(), style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.acc)),
              ],
            ),
          ),
          for (final (i, e) in entry.value.indexed) SportsEventRow(event: e, first: i == 0),
        ],
      ];
    }

    return [
      const SizedBox(height: 10),
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/sports/matchday'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 0, 14),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: c.acc, width: 2.5),
              bottom: BorderSide(color: c.line),
            ),
            gradient: LinearGradient(
              colors: [
                c.acc.withValues(alpha: live.isNotEmpty ? 0.14 : 0.08),
                Colors.transparent,
              ],
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.acc,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          live.isNotEmpty ? '${live.length} LIVE NOW' : 'MATCHDAY',
                          style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.acc),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      live.isNotEmpty ? eventName(live.first) : 'Live scores & match center',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NxText.serif(size: 21, color: c.ink, height: 1.15),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.acc.withValues(alpha: 0.14),
                ),
                child: Icon(LucideIcons.arrowUpRight, size: 17, color: c.acc),
              ),
            ],
          ),
        ),
      ),
      if (live.isNotEmpty) ...[const NxSectionHeader('Live now'), ...rows(live)],
      if (upcoming.isNotEmpty) ...[
        const NxSectionHeader('Coming up'),
        ...rows(_showAllUpcoming ? upcoming : upcoming.take(5).toList()),
        if (upcoming.length > 5)
          _ledgerActionRow(
            label: _showAllUpcoming ? 'Show less' : 'Show all ${upcoming.length} upcoming',
            icon: _showAllUpcoming ? LucideIcons.chevronUp : LucideIcons.chevronDown,
            c: c,
            onTap: () => setState(() => _showAllUpcoming = !_showAllUpcoming),
          ),
      ],
      if (_filters.status != 'upcoming') const NxSectionHeader('Results'),
      if (_filters.status != 'upcoming')
        if (recent.isEmpty)
          Text('No results cached yet.', style: NxText.muted(context))
        else ...[
          ...rows(_showAllRecent ? recent : recent.take(5).toList()),
          if (recent.length > 5)
            _ledgerActionRow(
              label: _showAllRecent ? 'Show less' : 'Show all ${recent.length} results',
              icon: _showAllRecent ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              c: c,
              onTap: () => setState(() => _showAllRecent = !_showAllRecent),
            ),
        ],
      if (majors.isNotEmpty) ...[const NxSectionHeader('Majors & signature events'), ...rows(majors)],
      if (tables.isNotEmpty) ...[
        const NxSectionHeader('Tables'),
        Builder(
          builder: (context) {
            final safeIdx = _selectedTableIdx.clamp(0, tables.length - 1);
            final active = tables[safeIdx];
            final topRows = active.list('rows').take(5).toList();
            final trimmed = <String, dynamic>{...active, 'sport_slug': widget.sport, 'rows': topRows};
            final lid = active.integer('league_id');
            String? badgeFor(Json b) {
              final direct = b.str('league_badge_url');
              if (direct != null && direct.isNotEmpty) return direct;
              final bid = b.integer('league_id');
              for (final lg in leagues) {
                if (bid != null && lg.integer('id') == bid) return lg.str('badge_url');
              }
              return null;
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tables.length > 1)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < tables.length; i++)
                          GestureDetector(
                            onTap: () => setState(() => _selectedTableIdx = i),
                            child: Container(
                              margin: const EdgeInsets.only(right: 8, bottom: 12),
                              padding: const EdgeInsets.fromLTRB(7, 5, 12, 5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: i == safeIdx ? c.acc.withValues(alpha: 0.16) : c.tint,
                                border: Border.all(color: i == safeIdx ? c.acc : c.line),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TeamBadge(
                                    url: badgeFor(tables[i]),
                                    label: tables[i].str('league'),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    tables[i].str('league') ?? 'League ${i + 1}',
                                    style: NxText.sans(
                                      size: 12,
                                      weight: FontWeight.w600,
                                      color: i == safeIdx ? c.acc : c.ink2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                SportsTable(block: trimmed),
                if (lid != null && lid > 0 && active.list('rows').length > 5)
                  _ledgerActionRow(
                    label: 'View full table (${active.list('rows').length} teams)',
                    icon: LucideIcons.arrowRight,
                    c: c,
                    onTap: () => context.push('/sports/leagues/$lid'),
                  ),
              ],
            );
          },
        ),
      ],
      if (leagues.isNotEmpty) ...[
        const NxSectionHeader('Competitions we follow'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final l in leagues)
              GestureDetector(
                onTap: () {
                  final lid = l.integer('id');
                  if (lid != null && lid > 0) context.push('/sports/leagues/$lid');
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                  decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(NxRadius.pill)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TeamBadge(url: l.str('badge_url'), label: l.str('name'), size: 22),
                      const SizedBox(width: 8),
                      Text(l.text('name'), style: NxText.sans(size: 13, color: c.ink)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    ];
  }

  Widget _ledgerActionRow({
    required String label,
    required IconData icon,
    required NexusColors c,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: c.line),
            bottom: BorderSide(color: c.line),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: c.ink2),
            ),
            const SizedBox(width: 6),
            Icon(icon, size: 14, color: c.acc),
          ],
        ),
      ),
    );
  }
}
