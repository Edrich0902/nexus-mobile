import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';
import 'package:nexus_mobile/features/sports/sports_backdrop.dart';

final eventDetailProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) async => asJson(await ref.watch(apiClientProvider).get('/sports/events/$id/detail')).obj('data') ?? const <String, dynamic>{},
);

Color _sideColor(String? name, Color fallback) {
  final n = (name ?? '').toLowerCase();
  if (RegExp('lille|arsenal|liverpool|barcelona|bayern|man united|england').hasMatch(n)) return const Color(0xFFE5484D);
  if (RegExp('le havre|chelsea|man city|psg|scotland|france').hasMatch(n)) return const Color(0xFF3B82F6);
  if (RegExp('australia|wallabies|dortmund').hasMatch(n)) return const Color(0xFFF4C542);
  if (RegExp('ireland|springboks|south africa').hasMatch(n)) return const Color(0xFF2EA043);
  return fallback;
}

class EventDetailScreen extends ConsumerStatefulWidget {
  const EventDetailScreen({required this.eventId, super.key});

  final int eventId;

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen> {
  String _tab = 'overview';

  Future<void> _refresh() async {
    ref.invalidate(eventDetailProvider(widget.eventId));
    await ref.read(eventDetailProvider(widget.eventId).future);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(eventDetailProvider(widget.eventId));
    final data = async.value;

    final ev = data?.obj('event');
    final isTourney = data?.text('mode') == 'tournament';
    const gold = Color(0xFFE6B85C);
    final hc = isTourney ? gold : _sideColor(ev?.str('home_team'), c.acc);
    final ac = isTourney ? gold : _sideColor(ev?.str('away_team'), const Color(0xFF7FA6D9));

    return SportsHubBackdrop(
      leftColor: hc,
      rightColor: ac,
      leftBadgeUrl: isTourney ? null : sizedImage(ev?.str('home_badge_url'), ImageSize.medium),
      rightBadgeUrl: isTourney ? null : sizedImage(ev?.str('away_badge_url'), ImageSize.medium),
      centerBadgeUrl: isTourney ? sizedImage(ev?.str('league_badge_url'), ImageSize.medium) : null,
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
    final ev = data.obj('event') ?? const <String, dynamic>{};
    final isTourney = data.text('mode') == 'tournament';
    final live = data.obj('live') ?? const <String, dynamic>{};
    final stats = live.list('stats');
    final timeline = live.list('timeline');
    final lineups = live.obj('lineups');
    final h2h = data.list('h2h');
    final leaderboard = data.list('leaderboard');
    final standings = data.obj('standings')?.list('rows') ?? const <Json>[];
    final form = data.obj('form');
    final homeForm = form?.list('home') ?? const <Json>[];
    final awayForm = form?.list('away') ?? const <Json>[];
    final leagueId = ev.integer('sports_league_id');
    const gold = Color(0xFFE6B85C);
    final acc = isTourney ? gold : c.acc;
    final homeColor = isTourney ? gold : _sideColor(ev.str('home_team'), c.acc);
    final awayColor = isTourney ? gold : _sideColor(ev.str('away_team'), const Color(0xFF7FA6D9));

    final tabs = <String, String>{
      'overview': 'Overview',
      if (leaderboard.isNotEmpty) 'leaderboard': 'Leaderboard',
      if (stats.isNotEmpty) 'stats': 'Stats',
      if ((lineups?.list('home').isNotEmpty ?? false) || (lineups?.list('away').isNotEmpty ?? false)) 'lineups': 'Lineups',
      if (standings.isNotEmpty) 'table': 'Table',
      if (h2h.isNotEmpty) 'h2h': 'H2H',
    };
    final activeTab = tabs.containsKey(_tab) ? _tab : 'overview';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (leagueId != null && leagueId > 0) ...[
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () => context.push('/sports/leagues/$leagueId'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ev.str('league_badge_url') != null) ...[
                      SizedBox(width: 15, height: 15, child: NxImage(url: sizedImage(ev.str('league_badge_url'), ImageSize.tiny), fit: BoxFit.contain)),
                      const SizedBox(width: 6),
                    ],
                    Text(ev.str('league_name') ?? ev.text('sport_slug'), style: NxText.sans(size: 11.5, weight: FontWeight.w600, color: acc)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Open Floating Dual-Color Hero (no card box — blends straight into full-bleed backdrop!)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    ev.flag('is_live') ? (ev.str('live_clock') ?? 'LIVE') : isTourney ? 'TOURNAMENT' : (ev.str('status') ?? 'UPCOMING'),
                    style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: acc),
                  ),
                  Text(ev.str('event_date') ?? 'TBD', style: NxText.mono(size: 11, color: c.ink3)),
                ],
              ),
              const SizedBox(height: 18),
              if (isTourney) ...[
                if (ev.str('league_badge_url') != null)
                  SizedBox(width: 64, height: 64, child: NxImage(url: sizedImage(ev.str('league_badge_url'), ImageSize.small), fit: BoxFit.contain)),
                const SizedBox(height: 10),
                Text(ev.text('name'), textAlign: TextAlign.center, style: NxText.serif(size: 30, color: c.ink, height: 1.05)),
                const SizedBox(height: 4),
                Text([ev.str('venue'), ev.str('country')].whereType<String>().join(' · '), style: NxText.sans(size: 12.5, color: c.ink2)),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _heroTeam(context, ev.str('home_team'), ev.str('home_badge_url'), homeForm, ev.str('sport_slug'))),
                    Padding(
                      padding: const EdgeInsets.only(top: 12, left: 6, right: 6),
                      child: Text(
                        ev.integer('home_score') != null && ev.integer('away_score') != null ? '${ev.integer('home_score')}–${ev.integer('away_score')}' : 'vs',
                        style: ev.integer('home_score') != null ? NxText.mono(size: 32, weight: FontWeight.w800, color: c.ink) : NxText.serif(size: 28, color: c.acc),
                      ),
                    ),
                    Expanded(child: _heroTeam(context, ev.str('away_team'), ev.str('away_badge_url'), awayForm, ev.str('sport_slug'))),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),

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
                          bottom: BorderSide(color: activeTab == entry.key ? acc : Colors.transparent, width: 2),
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
        const SizedBox(height: 12),

        // Smooth animated tab transition (matching web)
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
            child: switch (activeTab) {
              'leaderboard' => Column(
                  children: [
                    for (final r in leaderboard)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                        child: Row(
                          children: [
                            SizedBox(width: 28, child: Text('${r.integer('rank') ?? '—'}', style: NxText.mono(size: 12, color: c.ink3))),
                            Expanded(child: Text(r.text('name'), style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
                            Text(r.text('score'), style: NxText.mono(size: 13.5, weight: FontWeight.w800, color: gold)),
                          ],
                        ),
                      ),
                  ],
                ),
              'stats' => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final s in stats) _statBar(s, homeColor, awayColor, c),
                    if (timeline.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text('TIMELINE', style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: c.acc)),
                      const SizedBox(height: 8),
                      for (final t in timeline)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 40, child: Text(t.text('time'), style: NxText.mono(size: 11.5, weight: FontWeight.w700, color: c.acc))),
                              Expanded(child: Text(t.text('text'), style: NxText.sans(size: 13, color: c.ink2))),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              'lineups' => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(ev.text('home_team').toUpperCase(), style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: homeColor)),
                    const SizedBox(height: 6),
                    for (final p in lineups?.list('home') ?? const <Json>[]) _lineupRow(context, p, homeColor, c),
                    const SizedBox(height: 18),
                    Text(ev.text('away_team').toUpperCase(), style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: awayColor)),
                    const SizedBox(height: 6),
                    for (final p in lineups?.list('away') ?? const <Json>[]) _lineupRow(context, p, awayColor, c),
                  ],
                ),
              'table' => Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                      child: Row(
                        children: [
                          SizedBox(width: 24, child: Text('#', style: NxText.mono(size: 10, color: c.ink3))),
                          Expanded(child: Text('TEAM', style: NxText.mono(size: 10, color: c.ink3))),
                          SizedBox(width: 28, child: Text('P', textAlign: TextAlign.right, style: NxText.mono(size: 10, color: c.ink3))),
                          SizedBox(width: 32, child: Text('GD', textAlign: TextAlign.right, style: NxText.mono(size: 10, color: c.ink3))),
                          SizedBox(width: 36, child: Text('PTS', textAlign: TextAlign.right, style: NxText.mono(size: 10, color: c.ink3))),
                        ],
                      ),
                    ),
                    for (var i = 0; i < standings.length; i++) _standingRow(context, standings[i], i, ev.str('sport_slug'), c),
                  ],
                ),
              'h2h' => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (data.obj('h2h_summary') case final hs? when (hs.integer('played') ?? 0) > 0) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('${hs.integer('home_wins') ?? 0} ${ev.text('home_team')} W', style: NxText.mono(size: 11, weight: FontWeight.w700, color: homeColor)),
                                Text('${hs.integer('draws') ?? 0} D · ${hs['avg_goals'] ?? 0}/g', style: NxText.mono(size: 10.5, color: c.ink3)),
                                Text('${hs.integer('away_wins') ?? 0} ${ev.text('away_team')} W', style: NxText.mono(size: 11, weight: FontWeight.w700, color: awayColor)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: SizedBox(
                                height: 7,
                                child: Row(
                                  children: [
                                    if ((hs.integer('home_wins') ?? 0) > 0)
                                      Expanded(flex: hs.integer('home_wins')!, child: Container(color: homeColor)),
                                    if ((hs.integer('draws') ?? 0) > 0)
                                      Expanded(flex: hs.integer('draws')!, child: Container(color: c.ink3.withValues(alpha: 0.4))),
                                    if ((hs.integer('away_wins') ?? 0) > 0)
                                      Expanded(flex: hs.integer('away_wins')!, child: Container(color: awayColor)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    for (final m in h2h) _h2hRow(context, m, c),
                  ],
                ),
              _ => Column(
                  children: [
                    if (!isTourney && data.obj('splits') != null) ...[
                      Builder(
                        builder: (_) {
                          final sp = data.obj('splits')!;
                          final hs = sp.obj('home');
                          final aw = sp.obj('away');
                          if (hs == null && aw == null) return const SizedBox.shrink();
                          return Column(
                            children: [
                              _infoRow(context, LucideIcons.activity, 'Recent record', '${hs?.integer('wins') ?? 0}-${hs?.integer('draws') ?? 0}-${hs?.integer('losses') ?? 0}  vs  ${aw?.integer('wins') ?? 0}-${aw?.integer('draws') ?? 0}-${aw?.integer('losses') ?? 0}'),
                              _infoRow(context, LucideIcons.flame, 'Streak', '${hs?.str('streak') ?? '—'}  vs  ${aw?.str('streak') ?? '—'}'),
                            ],
                          );
                        },
                      ),
                    ],
                    _infoRow(context, LucideIcons.mapPin, ev.text('sport_slug') == 'golf' ? 'Course' : 'Venue', live.str('venue') ?? ev.str('venue') ?? 'TBC'),
                    _infoRow(context, LucideIcons.globe, 'Country', ev.str('country') ?? '—'),
                    if (!isTourney && ev.text('sport_slug') != 'golf')
                      _infoRow(context, LucideIcons.userCheck, 'Referee', live.str('referee') ?? 'Awaiting feed'),
                    _infoRow(context, LucideIcons.trophy, isTourney ? 'Tour' : 'Competition', ev.str('league_name') ?? ev.text('sport_slug')),
                  ],
                ),
            },
          ),
        ),
      ],
    );
  }

  Widget _statBar(Json s, Color homeColor, Color awayColor, NexusColors c) {
    final hv = (s['home'] as num?)?.toDouble() ?? 0;
    final av = (s['away'] as num?)?.toDouble() ?? 0;
    final total = (hv + av) <= 0 ? 1.0 : (hv + av);
    final homeFlex = ((hv / total) * 100).round().clamp(0, 100);
    final awayFlex = (100 - homeFlex).clamp(0, 100);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(s.text('display_home'), style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: homeColor)),
              Text(s.text('label'), style: NxText.sans(size: 12, color: c.ink2)),
              Text(s.text('display_away'), style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: awayColor)),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  if (homeFlex > 0) Expanded(flex: homeFlex, child: Container(color: homeColor)),
                  if (homeFlex > 0 && awayFlex > 0) Container(width: 2, color: c.amb),
                  if (awayFlex > 0) Expanded(flex: awayFlex, child: Container(color: awayColor.withValues(alpha: 0.55))),
                  if (homeFlex == 0 && awayFlex == 0) Expanded(child: Container(color: c.tint2)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _standingRow(BuildContext context, Json r, int idx, String? sportSlug, NexusColors c) {
    final team = r.text('team');
    final badge = sizedImage(r.str('badge_url'), ImageSize.tiny);
    final gd = r.integer('gd') ?? 0;
    final focused = r.flag('is_focused');
    final q = sportSlug != null && sportSlug.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sportSlug)}' : '';

    return GestureDetector(
      onTap: () => context.push('/sports/teams/${Uri.encodeComponent(team)}$q'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        decoration: BoxDecoration(
          color: focused ? c.acc.withValues(alpha: 0.12) : Colors.transparent,
          border: Border(
            bottom: BorderSide(color: c.line),
            left: BorderSide(color: idx < 4 ? c.acc : Colors.transparent, width: 3),
          ),
        ),
        child: Row(
          children: [
            SizedBox(width: 24, child: Text('${r.integer('rank') ?? (idx + 1)}', textAlign: TextAlign.center, style: NxText.mono(size: 11.5, color: idx < 4 ? c.ink : c.ink3))),
            const SizedBox(width: 4),
            SizedBox(width: 22, height: 22, child: badge != null ? NxImage(url: badge, fit: BoxFit.contain) : _miniFallback(team, c)),
            const SizedBox(width: 8),
            Expanded(child: Text(team, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
            SizedBox(width: 28, child: Text('${r.integer('played') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 12, color: c.ink2))),
            SizedBox(width: 32, child: Text(gd > 0 ? '+$gd' : '$gd', textAlign: TextAlign.right, style: NxText.mono(size: 12, color: c.ink2))),
            SizedBox(width: 36, child: Text('${r.integer('points') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: c.ink))),
          ],
        ),
      ),
    );
  }

  Widget _lineupRow(BuildContext context, Json p, Color accent, NexusColors c) {
    final name = p.text('name');
    final thumb = p.str('thumb_url');
    return GestureDetector(
      onTap: () => context.push('/sports/teams/${Uri.encodeComponent(name)}'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            SizedBox(width: 28, child: Text(p.str('jersey') ?? '—', textAlign: TextAlign.center, style: NxText.mono(size: 12, weight: FontWeight.w800, color: accent))),
            const SizedBox(width: 8),
            ClipOval(
              child: Container(
                width: 32,
                height: 32,
                color: c.tint2,
                alignment: Alignment.center,
                child: thumb != null && thumb.isNotEmpty
                    ? SizedBox.expand(child: NxImage(url: sizedImage(thumb, ImageSize.tiny)))
                    : Text(
                        _initials(name),
                        style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.ink3),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(name, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
            Text(p.text('position').toUpperCase(), style: NxText.mono(size: 10, color: c.ink3)),
          ],
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (parts.isEmpty) return '—';
    if (parts.length == 1) return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _h2hRow(BuildContext context, Json m, NexusColors c) {
    final mid = m.integer('id');
    final home = m.text('home_team');
    final away = m.text('away_team');
    final homeBadge = sizedImage(m.str('home_badge_url'), ImageSize.tiny);
    final awayBadge = sizedImage(m.str('away_badge_url'), ImageSize.tiny);

    return GestureDetector(
      onTap: mid != null && mid > 0 ? () => context.push('/sports/events/$mid') : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            SizedBox(width: 22, height: 22, child: homeBadge != null ? NxImage(url: homeBadge, fit: BoxFit.contain) : _miniFallback(home, c)),
            const SizedBox(width: 8),
            Expanded(child: Text(home, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: c.acc.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
              child: Text('${m.integer('home_score') ?? 0}–${m.integer('away_score') ?? 0}', style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: c.acc)),
            ),
            Expanded(child: Text(away, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
            const SizedBox(width: 8),
            SizedBox(width: 22, height: 22, child: awayBadge != null ? NxImage(url: awayBadge, fit: BoxFit.contain) : _miniFallback(away, c)),
          ],
        ),
      ),
    );
  }

  Widget _heroTeam(BuildContext context, String? name, String? badge, List<Json> form, String? sportSlug) {
    final c = context.nx;
    final url = sizedImage(badge, ImageSize.small);
    final q = sportSlug != null && sportSlug.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sportSlug)}' : '';
    return GestureDetector(
      onTap: name == null ? null : () => context.push('/sports/teams/${Uri.encodeComponent(name)}$q'),
      child: Column(
        children: [
          SizedBox(
            width: 58,
            height: 58,
            child: url != null
                ? NxImage(url: url, fit: BoxFit.contain)
                : Center(
                    child: Text(
                      (name ?? '').trim().isEmpty ? '—' : name!.trim()[0].toUpperCase(),
                      style: NxText.mono(size: 18, weight: FontWeight.w800, color: c.ink),
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Text(name ?? '—', textAlign: TextAlign.center, style: NxText.serif(size: 19, color: c.ink, height: 1.08)),
          if (form.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final f in form)
                  Container(
                    width: 17,
                    height: 17,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: f.text('result') == 'W'
                          ? const Color(0x332EA043)
                          : f.text('result') == 'L'
                              ? const Color(0x33F85149)
                              : c.tint,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      f.text('result'),
                      style: NxText.mono(
                        size: 9,
                        weight: FontWeight.w800,
                        color: f.text('result') == 'W'
                            ? const Color(0xFF56D364)
                            : f.text('result') == 'L'
                                ? const Color(0xFFFF7B72)
                                : c.ink3,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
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

  Widget _infoRow(BuildContext context, IconData icon, String label, String value) {
    final c = context.nx;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
      child: Row(
        children: [
          Icon(icon, size: 15, color: c.ink3),
          const SizedBox(width: 10),
          Text(label.toUpperCase(), style: NxText.mono(size: 10.5, color: c.ink3)),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.right, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink))),
        ],
      ),
    );
  }
}
