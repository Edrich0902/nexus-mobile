import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';
import 'package:nexus_mobile/features/sports/sports_backdrop.dart';
import 'package:nexus_mobile/features/sports/sports_discovery.dart';

final teamDetailProvider = FutureProvider.autoDispose.family<Json, (String, String?)>(
  (ref, arg) async {
    final (slug, sport) = arg;
    final query = sport != null && sport.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sport)}' : '';
    return asJson(await ref.watch(apiClientProvider).get('/sports/teams/${Uri.encodeComponent(slug)}$query')).obj('data') ?? const <String, dynamic>{};
  },
);

Color _clubAccent(String name, Color fallback) {
  final n = name.toLowerCase();
  if (n.contains('barcelona')) return const Color(0xFFE04F5F);
  if (n.contains('real madrid')) return const Color(0xFFE6C56F);
  if (RegExp('arsenal|liverpool|manchester united|bayern').hasMatch(n)) return const Color(0xFFE5484D);
  if (RegExp('chelsea|man city|manchester city|psg').hasMatch(n)) return const Color(0xFF3B82F6);
  if (RegExp('australia|wallabies|dortmund').hasMatch(n)) return const Color(0xFFF4C542);
  if (RegExp('springboks|south africa|ireland|celtic').hasMatch(n)) return const Color(0xFF2EA043);
  return fallback;
}

class TeamScreen extends ConsumerStatefulWidget {
  const TeamScreen({required this.slug, this.sport, super.key});

  final String slug;
  final String? sport;

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen> {
  String _tab = 'fixtures';
  bool _followBusy = false;

  Future<void> _refresh() async {
    ref.invalidate(teamDetailProvider((widget.slug, widget.sport)));
    await ref.read(teamDetailProvider((widget.slug, widget.sport)).future);
  }

  Future<void> _toggleFollow(Json profile, Json? existing) async {
    if (_followBusy) return;
    setState(() => _followBusy = true);
    try {
      final api = ref.read(apiClientProvider);
      if (existing != null && existing.integer('id') != null) {
        await api.delete('/sports/favorites/${existing.integer('id')}');
      } else {
        await api.post('/sports/favorites', data: {
          'kind': 'team',
          'sport_slug': profile.text('sport_slug'),
          'name': profile.text('name'),
          'badge_url': profile.str('badge_url'),
        });
      }
      ref.invalidate(sportsFavoritesProvider);
      ref.invalidate(sportsFollowingFeedProvider);
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(teamDetailProvider((widget.slug, widget.sport)));
    final data = async.value;

    final profile = data?.obj('profile');
    final accent = profile != null ? _clubAccent(profile.text('name'), c.acc) : c.acc;

    return SportsHubBackdrop(
      leftColor: accent,
      rightColor: accent.withValues(alpha: 0.7),
      bannerUrl: profile?.str('banner_url'),
      child: NxPage(
        transparent: true,
        onRefresh: _refresh,
        children: [
          if (data == null && async.hasError)
            NxErrorState(error: async.error!, onRetry: _refresh)
          else if (data == null)
            const NxPageSkeleton()
          else
            _body(context, data, c),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, Json data, NexusColors c) {
    final profile = data.obj('profile') ?? const <String, dynamic>{};
    final vitals = profile.obj('vitals');
    final playerStats = data.list('player_stats');
    final standings = data.list('standings');
    final primary = standings.firstOrNull;
    final form = data.list('form');
    final upcoming = data.list('upcoming');
    final results = data.list('results');
    final roster = data.list('roster');
    final news = data.list('news');
    final accent = _clubAccent(profile.text('name'), c.acc);
    final favs = ref.watch(sportsFavoritesProvider).value ?? const <Json>[];
    final teamKey = profile.text('name').trim().toLowerCase();
    final sportKey = profile.text('sport_slug').trim().toLowerCase();
    final existingFav = profile.text('kind') == 'player'
        ? null
        : favs.cast<Json?>().firstWhere(
              (f) =>
                  f != null &&
                  f.text('kind') == 'team' &&
                  f.text('sport_slug').trim().toLowerCase() == sportKey &&
                  f.text('name').trim().toLowerCase() == teamKey,
              orElse: () => null,
            );
    final isFollowing = existingFav != null;

    final tabs = <String, String>{
      if (playerStats.isNotEmpty) 'stats': 'Stats',
      'fixtures': 'Fixtures',
      'results': 'Results',
      if (roster.isNotEmpty) 'roster': 'Squad',
      if (news.isNotEmpty) 'news': 'News',
      'about': 'About',
    };
    final activeTab = tabs.containsKey(_tab)
        ? _tab
        : (playerStats.isNotEmpty ? 'stats' : 'fixtures');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Open Floating Club/Player Hero (no card box — blends straight into full-bleed backdrop!)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 18),
              child: Row(
                children: [
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: profile.str('badge_url') != null
                        ? NxImage(url: sizedImage(profile.str('badge_url'), ImageSize.small), fit: BoxFit.contain)
                        : Center(
                            child: Text(
                              profile.text('name').trim().isEmpty ? '—' : profile.text('name').trim()[0].toUpperCase(),
                              style: NxText.mono(size: 24, weight: FontWeight.w800, color: accent),
                            ),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${profile.text('kind').toUpperCase()} · ${profile.text('sport_slug').toUpperCase()}', style: NxText.mono(size: 10, weight: FontWeight.w800, color: accent)),
                        Text(profile.text('name'), style: NxText.serif(size: 32, color: c.ink, height: 1.04)),
                        Text(
                          [profile.str('stadium'), profile.str('country'), profile.str('formed_year')].whereType<String>().join(' · '),
                          maxLines: 2,
                          style: NxText.sans(size: 12, color: c.ink2, height: 1.3),
                        ),
                        if (profile.text('kind') != 'player') ...[
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: _followBusy ? null : () => _toggleFollow(profile, existingFav),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: isFollowing ? accent.withValues(alpha: 0.18) : c.surface.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(NxRadius.pill),
                                border: Border.all(color: isFollowing ? accent.withValues(alpha: 0.55) : c.lineStrong),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isFollowing ? '★' : '☆',
                                    style: TextStyle(fontSize: 12, color: isFollowing ? accent : c.ink2, height: 1),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isFollowing ? 'Following' : 'Follow',
                                    style: NxText.sans(size: 12, weight: FontWeight.w600, color: isFollowing ? accent : c.ink),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (profile.str('jersey_url') != null) ...[
                    const SizedBox(width: 8),
                    SizedBox(width: 50, height: 50, child: NxImage(url: profile.str('jersey_url'), fit: BoxFit.contain)),
                  ],
                ],
              ),
            ),

            if (data.obj('season_splits') case final sp?)
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _splitCell('W-D-L', '${sp.integer('wins') ?? 0}-${sp.integer('draws') ?? 0}-${sp.integer('losses') ?? 0}', c.ink, c),
                    _splitCell('HOME', '${sp.obj('home')?.integer('wins') ?? 0}-${sp.obj('home')?.integer('draws') ?? 0}-${sp.obj('home')?.integer('losses') ?? 0}', c.ink, c),
                    _splitCell('AWAY', '${sp.obj('away')?.integer('wins') ?? 0}-${sp.obj('away')?.integer('draws') ?? 0}-${sp.obj('away')?.integer('losses') ?? 0}', c.ink, c),
                    _splitCell('CS', '${sp.integer('clean_sheets') ?? 0}', c.ink, c),
                    if (sp.str('streak') != null) _splitCell('STREAK', sp.str('streak')!, accent, c),
                  ],
                ),
              ),

            // Editorial Standing Ledger Ribbon (open hairlines, no outer card box)
            if (primary != null)
              GestureDetector(
                onTap: () {
                  final lid = primary.integer('league_id');
                  if (lid != null && lid > 0) context.push('/sports/leagues/$lid');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: accent.withValues(alpha: 0.28)),
                      bottom: BorderSide(color: c.line),
                    ),
                  ),
                    child: Row(
                      children: [
                        Text('POS', style: NxText.mono(size: 9, color: c.ink3)),
                        const SizedBox(width: 6),
                        Text('${primary.integer('rank') ?? '—'}', style: NxText.serif(size: 28, color: accent, height: 0.95)),
                        Container(width: 1, height: 24, margin: const EdgeInsets.symmetric(horizontal: 12), color: c.line),
                        if (primary.str('league_badge_url') != null) ...[
                          SizedBox(width: 22, height: 22, child: NxImage(url: sizedImage(primary.str('league_badge_url'), ImageSize.tiny), fit: BoxFit.contain)),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(primary.text('league_name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: c.ink)),
                              Text(
                                '${primary.integer('played') ?? 0}P · ${primary.integer('won') ?? 0}W · ${primary.integer('drawn') ?? 0}D · ${primary.integer('lost') ?? 0}L · ${primary.integer('points') ?? 0} PTS',
                                style: NxText.mono(size: 10, color: c.ink3),
                              ),
                            ],
                          ),
                        ),
                        if (form.isNotEmpty)
                          Row(
                            children: [
                              for (final f in form.take(3))
                                Container(
                                  width: 16,
                                  height: 16,
                                  margin: const EdgeInsets.only(left: 3),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: f.text('result') == 'W'
                                        ? const Color(0x332EA043)
                                        : f.text('result') == 'L'
                                            ? const Color(0x33F85149)
                                            : c.tint,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(f.text('result'), style: NxText.mono(size: 8.5, weight: FontWeight.w800, color: c.ink)),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                )
              else if (profile.text('kind') == 'player' && vitals != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                  decoration: BoxDecoration(
                    color: c.amb.withValues(alpha: 0.55),
                    border: Border(top: BorderSide(color: accent.withValues(alpha: 0.2))),
                  ),
                  child: Wrap(
                    spacing: 18,
                    runSpacing: 10,
                    children: [
                      if (vitals.str('number') != null && vitals.text('number').isNotEmpty) _vital('NO.', vitals.text('number'), accent, c.ink3),
                      if (vitals.str('position') != null && vitals.text('position').isNotEmpty) _vital('POS', vitals.text('position'), c.ink, c.ink3),
                      if (vitals.str('height') != null && vitals.text('height').isNotEmpty) _vital('HEIGHT', vitals.text('height'), c.ink, c.ink3),
                      if (vitals.str('weight') != null && vitals.text('weight').isNotEmpty) _vital('WEIGHT', vitals.text('weight'), c.ink, c.ink3),
                      if (vitals.str('foot') != null && vitals.text('foot').isNotEmpty) _vital('FOOT', vitals.text('foot'), c.ink, c.ink3),
                      if (vitals.str('value') != null && vitals.text('value').isNotEmpty) _vital('VALUE', vitals.text('value'), accent, c.ink3),
                    ],
                  ),
                ),
            ],
          ),
        const SizedBox(height: 20),

        // Clean Underline Tabs
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in tabs.entries)
                  GestureDetector(
                    onTap: () => setState(() => _tab = entry.key),
                    child: Container(
                      margin: const EdgeInsets.only(right: 22),
                      padding: const EdgeInsets.only(bottom: 11),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: activeTab == entry.key ? accent : Colors.transparent, width: 2),
                        ),
                      ),
                      child: Text(
                        entry.value,
                        style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: activeTab == entry.key ? c.ink : c.ink3),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(anim),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(activeTab),
            child: activeTab == 'stats'
                ? _buildStats(playerStats, accent, c)
                : (activeTab == 'fixtures' || activeTab == 'results')
                    ? _buildMatches(context, activeTab == 'fixtures' ? upcoming : results, activeTab == 'results', accent, c)
                    : activeTab == 'roster'
                        ? _buildRoster(context, roster, accent, c)
                        : activeTab == 'news'
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final n in news) SportsNewsRow(article: n),
                                ],
                              )
                            : Padding(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                child: Text(profile.str('description') ?? 'No biography available yet.', style: NxText.sans(size: 13.5, color: c.ink2)),
                              ),
          ),
        ),
      ],
    );
  }

  Widget _splitCell(String label, String value, Color valueColor, NexusColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: NxText.mono(size: 9, color: c.ink3)),
        const SizedBox(height: 2),
        Text(value, style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: valueColor)),
      ],
    );
  }

  Widget _buildStats(List<Json> playerStats, Color accent, NexusColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final cat in playerStats) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 6),
            child: Text(cat.text('title').toUpperCase(), style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: accent)),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 18,
              headingRowHeight: 38,
              dataRowMinHeight: 38,
              dataRowMaxHeight: 42,
              columns: [
                DataColumn(label: Text('Season', style: NxText.sans(size: 11.5, weight: FontWeight.w700, color: c.ink2))),
                for (final lbl in (cat['labels'] as List?) ?? const [])
                  DataColumn(label: Text('$lbl', style: NxText.sans(size: 11.5, weight: FontWeight.w600, color: c.ink2))),
              ],
              rows: [
                for (final row in cat.list('rows'))
                  DataRow(
                    cells: [
                      DataCell(Text(row.text('season'), style: NxText.mono(size: 12, weight: FontWeight.w700, color: c.ink))),
                      for (final val in (row['stats'] as List?) ?? const [])
                        DataCell(Text('$val', style: NxText.mono(size: 12, color: c.ink2))),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMatches(BuildContext context, List<Json> items, bool isResults, Color accent, NexusColors c) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(isResults ? 'No recent results recorded yet.' : 'No upcoming fixtures scheduled yet.', style: NxText.sans(size: 13, color: c.ink3)),
      );
    }

    return Column(
      children: [
        for (final e in items) _matchRow(context, e, accent, c),
      ],
    );
  }

  Widget _matchRow(BuildContext context, Json e, Color accent, NexusColors c) {
    final eid = e.integer('id');
    final clickable = eid != null && eid > 0;
    final home = e.str('home_team') ?? e.text('name');
    final away = e.str('away_team');
    final homeBadge = sizedImage(e.str('home_badge_url'), ImageSize.tiny);
    final awayBadge = sizedImage(e.str('away_badge_url'), ImageSize.tiny);
    final scored = e.integer('home_score') != null && e.integer('away_score') != null;

    return GestureDetector(
      onTap: clickable ? () => context.push('/sports/events/$eid') : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(width: 22, height: 22, child: homeBadge != null ? NxImage(url: homeBadge, fit: BoxFit.contain) : _miniFallback(home, c)),
                      const SizedBox(width: 8),
                      Flexible(child: Text(home, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
                      if (away != null) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: scored
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                                  child: Text('${e.integer('home_score')}–${e.integer('away_score')}', style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: accent)),
                                )
                              : Text('vs', style: NxText.serif(size: 13, color: c.ink3)),
                        ),
                        Flexible(child: Text(away, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
                        const SizedBox(width: 8),
                        SizedBox(width: 22, height: 22, child: awayBadge != null ? NxImage(url: awayBadge, fit: BoxFit.contain) : _miniFallback(away, c)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    [e.str('event_date'), e.str('league_name')].whereType<String>().join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: NxText.mono(size: 10.5, color: c.ink3),
                  ),
                ],
              ),
            ),
            if (clickable) Icon(LucideIcons.chevronRight, size: 15, color: c.ink3),
          ],
        ),
      ),
    );
  }

  Widget _buildRoster(BuildContext context, List<Json> roster, Color accent, NexusColors c) {
    final hasJerseys = roster.any((p) => (p.str('jersey')?.trim() ?? '').isNotEmpty);
    return Column(
      children: [
        for (final p in roster)
          GestureDetector(
            onTap: () {
              final pid = p.integer('id');
              final target = pid != null && pid > 0 ? '$pid' : p.text('name');
              context.push('/sports/teams/${Uri.encodeComponent(target)}');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Row(
                children: [
                  if (hasJerseys) ...[
                    SizedBox(
                      width: 26,
                      child: Text(
                        p.str('jersey')?.isNotEmpty == true ? p.text('jersey') : '·',
                        textAlign: TextAlign.center,
                        style: NxText.mono(size: 12, weight: FontWeight.w800, color: accent),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  ClipOval(
                    child: Container(
                      width: 40,
                      height: 40,
                      color: c.tint2,
                      alignment: Alignment.center,
                      child: p.str('thumb_url') != null
                          ? SizedBox.expand(child: NxImage(url: sizedImage(p.str('thumb_url'), ImageSize.tiny)))
                          : Text(
                              _initials(p.text('name')),
                              style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: c.ink3),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.text('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 14, weight: FontWeight.w600, color: c.ink)),
                        if (p.str('nationality') != null && p.text('nationality').isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            '${_countryFlag(p.text('nationality'))} ${p.text('nationality')}'.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NxText.sans(size: 11.5, color: c.ink3),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (p.text('position').isNotEmpty) ...[
                    const SizedBox(width: 8),
                    _positionChip(p.text('position')),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _positionChip(String position) {
    final p = position.toLowerCase();
    final Color tone;
    if (RegExp('forward|striker|wing|attack|fly|outside').hasMatch(p)) {
      tone = const Color(0xFFF59E0B); // amber
    } else if (RegExp('midfield|center|centre|scrum|half|inside').hasMatch(p)) {
      tone = const Color(0xFF4FC3B4); // teal
    } else if (RegExp('goalkeeper|goalie|keeper|fullback').hasMatch(p)) {
      tone = const Color(0xFF34D399); // emerald
    } else {
      tone = const Color(0xFF60A5FA); // blue (defenders, props, locks, hookers, flankers)
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Text(
        position.toUpperCase(),
        style: NxText.mono(size: 9.5, weight: FontWeight.w800, color: tone),
      ),
    );
  }

  String _countryFlag(String country) {
    final c = country.trim().toLowerCase();
    const map = <String, String>{
      'australia': '🇦🇺',
      'new zealand': '🇳🇿',
      'south africa': '🇿🇦',
      'england': '🏴󠁧󠁢󠁥󠁮󠁧󠁿',
      'scotland': '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
      'wales': '🏴󠁧󠁢󠁷󠁬󠁳󠁿',
      'ireland': '🇮🇪',
      'france': '🇫🇷',
      'italy': '🇮🇹',
      'argentina': '🇦🇷',
      'japan': '🇯🇵',
      'fiji': '🇫🇯',
      'samoa': '🇼🇸',
      'tonga': '🇹🇴',
      'spain': '🇪🇸',
      'germany': '🇩🇪',
      'portugal': '🇵🇹',
      'brazil': '🇧🇷',
      'netherlands': '🇳🇱',
      'belgium': '🇧🇪',
      'croatia': '🇭🇷',
      'norway': '🇳🇴',
      'sweden': '🇸🇪',
      'denmark': '🇩🇰',
      'poland': '🇵🇱',
      'switzerland': '🇨🇭',
      'austria': '🇦🇹',
      'united states': '🇺🇸',
      'usa': '🇺🇸',
      'canada': '🇨🇦',
      'uruguay': '🇺🇾',
      'colombia': '🇨🇴',
      'georgia': '🇬🇪',
      'romania': '🇷🇴',
      'chile': '🇨🇱',
      'namibia': '🇳🇦',
      'hong kong': '🇭🇰',
      'senegal': '🇸🇳',
      'nigeria': '🇳🇬',
      'ghana': '🇬🇭',
      'morocco': '🇲🇦',
      'egypt': '🇪🇬',
      'ivory coast': '🇨🇮',
      'cameroon': '🇨🇲',
      'south korea': '🇰🇷',
      'korea': '🇰🇷',
      'mexico': '🇲🇽',
      'ukraine': '🇺🇦',
      'serbia': '🇷🇸',
      'czech republic': '🇨🇿',
      'czechia': '🇨🇿',
      'hungary': '🇭🇺',
      'greece': '🇬🇷',
      'turkey': '🇹🇷',
      'scotland uk': '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
      'united kingdom': '🇬🇧',
    };
    return map[c] ?? '';
  }

  Widget _miniFallback(String name, NexusColors c) {
    final t = name.trim();
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.tint2,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.line),
      ),
      child: Text(
        t.isEmpty ? '—' : t.substring(0, t.length >= 2 ? 2 : 1).toUpperCase(),
        style: NxText.mono(size: 8.5, weight: FontWeight.w800, color: c.ink2),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (parts.isEmpty) return '—';
    if (parts.length == 1) return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _vital(String label, String value, Color valColor, Color lblColor) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: NxText.mono(size: 9, color: lblColor)),
          Text(value, style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: valColor)),
        ],
      );
}
