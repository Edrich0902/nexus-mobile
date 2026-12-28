import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/format.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';
import 'package:nexus_mobile/features/sports/sport_widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';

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
  Timer? _liveTimer;
  Json? _liveOverview;
  String _teamQuery = '';
  String _selectedLeague = '';
  final _searchCtrl = TextEditingController();

  String get _label => sportLabels[widget.sport] ?? widget.sport;

  @override
  void didUpdateWidget(covariant SportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sport != widget.sport) {
      _liveOverview = null;
      _liveTimer?.cancel();
      _liveTimer = null;
      _teamQuery = '';
      _selectedLeague = '';
      _searchCtrl.clear();
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _searchCtrl.dispose();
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
    final async = ref.watch(sportOverviewProvider(widget.sport));
    final nav = NxPillNav<String>(
      items: [for (final MapEntry(:key, :value) in sportLabels.entries) (key, value)],
      value: widget.sport,
      onChanged: (s) => context.go('/sports/$s'),
    );

    return NxPage(
      onRefresh: () async {
        _liveOverview = null;
        ref.invalidate(sportOverviewProvider(widget.sport));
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
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _stage(context, o),
                if (!empty) CollectionFields(section: SectionKey.sports, fields: _fields(o)),
                const SizedBox(height: 22),
                nav,
                if (empty)
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: NxEmptyState(
                      icon: LucideIcons.trophy,
                      title: 'No ${_label.toLowerCase()} yet',
                      body: 'Run a sync to pull competitions, fixtures and results from TheSportsDB.',
                      actionLabel: 'Sync now',
                      onAction: _syncing ? null : _sync,
                    ),
                  )
                else
                  ..._blocks(context, o),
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

  List<CollectionField> _fields(Json o) {
    final upcoming = o.list('upcoming');
    final recent = o.list('recent');
    final leagues = o.list('leagues');
    final majors = o.list('majors');
    final table = o.list('standings').where((b) => b.list('rows').isNotEmpty).firstOrNull;
    final top = table == null ? null : tableRows(table, limit: 1).firstOrNull;
    return [
      CollectionField(
        key: 'upcoming',
        label: 'Coming up',
        value: '${upcoming.length}',
        sub: upcoming.isEmpty ? 'Nothing scheduled yet' : eventWhen(upcoming.first),
        span: 2,
      ),
      CollectionField(
        key: 'recent',
        label: 'Results',
        value: '${recent.length}',
        sub: recent.isEmpty ? null : 'Latest: ${eventName(recent.first)}',
        variant: FieldVariant.tint,
      ),
      CollectionField(
        key: 'leagues',
        label: 'Competitions',
        value: '${leagues.length}',
        sub: leagues.isEmpty ? 'Awaiting sync' : null,
        variant: FieldVariant.outline,
      ),
      if (table != null && top != null)
        CollectionField(
          key: 'leader',
          label: 'Top of the ${table.str('league') ?? 'table'}',
          title: top.team,
          sub: '${top.points} pts · ${plural(int.tryParse(top.played) ?? 0, 'game')}',
          variant: FieldVariant.tint,
          span: 2,
        )
      else
        CollectionField(
          key: 'majors',
          label: 'Majors',
          value: '${majors.length}',
          sub: majors.isEmpty ? 'None on the calendar' : (majors.first.str('series') ?? eventName(majors.first)),
          variant: FieldVariant.tint,
          span: 2,
        ),
    ];
  }

  List<Widget> _blocks(BuildContext context, Json o) {
    final c = context.nx;
    bool matches(Json e) {
      if (_selectedLeague.isNotEmpty && e.str('league_name') != _selectedLeague) return false;
      final q = _teamQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      return (e.str('home_team') ?? '').toLowerCase().contains(q) ||
          (e.str('away_team') ?? '').toLowerCase().contains(q) ||
          e.text('name').toLowerCase().contains(q);
    }

    final allUpcoming = o.list('upcoming');
    final allRecent = o.list('recent');
    final seenLive = <Object?>{};
    final live = [
      for (final e in [...allUpcoming, ...allRecent])
        if (e.flag('is_live') && seenLive.add(e['id']) && matches(e)) e,
    ];
    final upcoming = allUpcoming.where((e) => !e.flag('is_live') && matches(e)).toList();
    final recent = allRecent.where((e) => !e.flag('is_live') && matches(e)).toList();
    final majors = o.list('majors').where(matches).toList();
    final tables = o.list('standings').where((b) => b.list('rows').isNotEmpty).toList();
    final leagues = o.list('leagues');

    List<Widget> rows(List<Json> events) => [
      for (final (i, e) in events.indexed) SportsEventRow(event: e, first: i == 0),
    ];

    return [
      const SizedBox(height: 16),
      GestureDetector(
        onTap: () => context.push('/sports/matchday'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(NxRadius.lg),
            border: Border.all(color: c.acc.withValues(alpha: 0.26)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: c.acc.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  live.isNotEmpty ? '${live.length} LIVE' : 'MATCHDAY',
                  style: NxText.mono(size: 9.5, weight: FontWeight.w800, color: c.acc),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Live scores & match center', style: NxText.sans(size: 14, weight: FontWeight.w600, color: c.ink)),
                    Text('Stats, lineups, standings & fixtures', style: NxText.sans(size: 12, color: c.ink3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: c.tint2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.lineStrong),
                ),
                child: Text('Open →', style: NxText.sans(size: 12, weight: FontWeight.w600, color: c.ink)),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _teamQuery = v),
        style: NxText.sans(size: 14, color: c.ink),
        decoration: InputDecoration(
          hintText: 'Search team…',
          hintStyle: NxText.sans(size: 14, color: c.ink3),
          prefixIcon: Icon(LucideIcons.search, size: 16, color: c.ink3),
          suffixIcon: _teamQuery.isEmpty
              ? null
              : IconButton(
                  icon: Icon(LucideIcons.x, size: 16, color: c.ink3),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _teamQuery = '');
                  },
                ),
          filled: true,
          fillColor: c.tint,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(NxRadius.pill),
            borderSide: BorderSide(color: c.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(NxRadius.pill),
            borderSide: BorderSide(color: c.line),
          ),
        ),
      ),
      if (leagues.isNotEmpty) ...[
        const SizedBox(height: 10),
        NxChipRow(
          children: [
            NxChip(
              'All',
              selected: _selectedLeague.isEmpty,
              onTap: () => setState(() => _selectedLeague = ''),
            ),
            for (final lg in leagues)
              NxChip(
                lg.text('name'),
                selected: _selectedLeague == lg.text('name'),
                onTap: () => setState(
                  () => _selectedLeague = _selectedLeague == lg.text('name') ? '' : lg.text('name'),
                ),
              ),
          ],
        ),
      ],
      if (live.isNotEmpty) ...[const NxSectionHeader('Live now'), ...rows(live)],
      if (upcoming.isNotEmpty) ...[const NxSectionHeader('Coming up'), ...rows(upcoming)],
      const NxSectionHeader('Results'),
      if (recent.isEmpty) Text('No results cached yet.', style: NxText.muted(context)) else ...rows(recent),
      if (majors.isNotEmpty) ...[const NxSectionHeader('Majors & signature events'), ...rows(majors)],
      if (tables.isNotEmpty) ...[
        const NxSectionHeader('Tables'),
        for (final (i, b) in tables.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 28),
            child: SportsTable(block: b),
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
}
