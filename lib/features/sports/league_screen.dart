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

final leagueDetailProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) async => asJson(await ref.watch(apiClientProvider).get('/sports/leagues/$id')).obj('data') ?? const <String, dynamic>{},
);

class LeagueScreen extends ConsumerStatefulWidget {
  const LeagueScreen({required this.leagueId, super.key});

  final int leagueId;

  @override
  ConsumerState<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends ConsumerState<LeagueScreen> {
  String _tab = 'standings';
  bool _followBusy = false;

  Future<void> _refresh() async {
    ref.invalidate(leagueDetailProvider(widget.leagueId));
    await ref.read(leagueDetailProvider(widget.leagueId).future);
  }

  Future<void> _toggleFollowLeague(Json league, Json? existing) async {
    if (_followBusy) return;
    setState(() => _followBusy = true);
    try {
      final api = ref.read(apiClientProvider);
      if (existing != null && existing.integer('id') != null) {
        await api.delete('/sports/favorites/${existing.integer('id')}');
      } else {
        await api.post('/sports/favorites', data: {
          'kind': 'league',
          'sport_slug': league.text('sport_slug'),
          'name': league.text('name'),
          'badge_url': league.str('badge_url'),
        });
      }
      ref.invalidate(sportsFavoritesProvider);
      ref.invalidate(sportsFollowingFeedProvider);
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update follow status: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(leagueDetailProvider(widget.leagueId));
    final data = async.value;

    final league = data?.obj('league');

    return SportsHubBackdrop(
      centerBadgeUrl: league?.str('badge_url'),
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
    final league = data.obj('league') ?? const <String, dynamic>{};
    final standings = data.list('standings');
    final upcoming = data.list('upcoming');
    final results = data.list('results');
    final favs = ref.watch(sportsFavoritesProvider).value ?? const <Json>[];
    final leagueKey = league.text('name').trim().toLowerCase();
    final sportKey = league.text('sport_slug').trim().toLowerCase();
    final existingFav = favs.cast<Json?>().firstWhere(
          (f) =>
              f != null &&
              f.text('kind') == 'league' &&
              f.text('sport_slug').trim().toLowerCase() == sportKey &&
              f.text('name').trim().toLowerCase() == leagueKey,
          orElse: () => null,
        );
    final isFollowing = existingFav != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Open Poster Hero
        Row(
          children: [
            Container(
              width: 66,
              height: 66,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: c.acc.withValues(alpha: 0.25)),
              ),
              child: league.str('badge_url') != null
                  ? NxImage(url: sizedImage(league.str('badge_url'), ImageSize.small), fit: BoxFit.contain)
                  : Center(
                      child: Text(
                        league.text('name').trim().isEmpty ? '—' : league.text('name').trim()[0].toUpperCase(),
                        style: NxText.mono(size: 20, weight: FontWeight.w800, color: c.acc),
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [league.str('sport_slug')?.toUpperCase(), league.str('season')].whereType<String>().join(' · '),
                    style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.acc),
                  ),
                  Text(league.text('name'), style: NxText.serif(size: 30, color: c.ink, height: 1.06)),
                  if (league.str('country') != null)
                    Text(league.text('country'), style: NxText.sans(size: 12.5, color: c.ink2)),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: _followBusy ? null : () => _toggleFollowLeague(league, existingFav),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: isFollowing ? c.acc.withValues(alpha: 0.18) : c.surface.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(NxRadius.pill),
                        border: Border.all(color: isFollowing ? c.acc.withValues(alpha: 0.55) : c.lineStrong),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isFollowing ? '★' : '☆',
                            style: TextStyle(fontSize: 12, color: isFollowing ? c.acc : c.ink2, height: 1),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isFollowing ? 'Following' : 'Follow',
                            style: NxText.sans(size: 12, weight: FontWeight.w600, color: isFollowing ? c.acc : c.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (league.str('description') != null && league.text('description').isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            league.text('description'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: NxText.sans(size: 13, color: c.ink2),
          ),
        ],
        const SizedBox(height: 20),

        // Clean Underline Tabs (matching web)
        Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
          child: Row(
            children: [
              for (final entry in [('standings', 'Standings'), ('upcoming', 'Upcoming'), ('results', 'Results')])
                GestureDetector(
                  onTap: () => setState(() => _tab = entry.$1),
                  child: Container(
                    margin: const EdgeInsets.only(right: 24),
                    padding: const EdgeInsets.only(bottom: 11),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _tab == entry.$1 ? c.acc : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      entry.$2,
                      style: NxText.sans(
                        size: 13.5,
                        weight: FontWeight.w600,
                        color: _tab == entry.$1 ? c.ink : c.ink3,
                      ),
                    ),
                  ),
                ),
            ],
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
            key: ValueKey(_tab),
            child: _tab == 'standings'
                ? _buildTable(context, standings, league.str('sport_slug'), c)
                : _buildMatches(context, _tab == 'upcoming' ? upcoming : results, _tab == 'results', c),
          ),
        ),
      ],
    );
  }

  Widget _buildTable(BuildContext context, List<Json> standings, String? sportSlug, NexusColors c) {
    if (standings.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text('No standings synced for this league yet.', style: NxText.sans(size: 13, color: c.ink3)),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: [
              SizedBox(width: 24, child: Text('#', style: NxText.mono(size: 10, color: c.ink3))),
              Expanded(child: Text('TEAM', style: NxText.mono(size: 10, color: c.ink3))),
              for (final h in const ['P', 'W', 'GD', 'PTS'])
                SizedBox(
                  width: h == 'PTS' ? 36 : 28,
                  child: Text(h, textAlign: TextAlign.right, style: NxText.mono(size: 10, color: c.ink3)),
                ),
            ],
          ),
        ),
        for (var i = 0; i < standings.length; i++)
          _standingRow(context, standings[i], i, standings.length, sportSlug, c),
      ],
    );
  }

  Widget _standingRow(BuildContext context, Json r, int idx, int total, String? sportSlug, NexusColors c) {
    final team = r.text('team');
    final badge = sizedImage(r.str('badge_url'), ImageSize.tiny);
    final gd = r.integer('gd') ?? 0;
    final rank = r.integer('rank') ?? (idx + 1);
    final isLeader = idx == 0;
    final isLive = r.flag('is_live');
    final note = (r.str('description') ?? r.str('note') ?? '').toLowerCase();
    final isFootball = (sportSlug ?? '').toLowerCase() == 'football' || (sportSlug ?? '').toLowerCase() == 'soccer';
    final favs = ref.watch(sportsFavoritesProvider).value ?? const <Json>[];
    final teamKey = team.trim().toLowerCase();
    final sportKey = (sportSlug ?? '').trim().toLowerCase();
    final isFollowed = favs.any(
      (f) =>
          f.text('kind') == 'team' &&
          f.text('name').trim().toLowerCase() == teamKey &&
          (sportKey.isEmpty || f.text('sport_slug').trim().toLowerCase() == sportKey),
    );

    Color? railColor;
    if (note.contains('relegation')) {
      railColor = NexusColors.bad;
    } else if (note.contains('conference')) {
      railColor = const Color(0xFF3B82F6);
    } else if (note.contains('europa')) {
      railColor = const Color(0xFFF59E0B);
    } else if (note.contains('champions') || note.contains('promotion') || note.contains('playoff')) {
      railColor = c.acc;
    } else if (isFootball && total >= 16) {
      if (rank <= 4) {
        railColor = c.acc;
      } else if (rank == 5) {
        railColor = const Color(0xFFF59E0B);
      } else if (rank == 6) {
        railColor = const Color(0xFF3B82F6);
      } else if (rank >= total - 2) {
        railColor = NexusColors.bad;
      }
    } else if (isFootball) {
      if (rank <= 4) {
        railColor = c.acc;
      } else if (rank == 5) {
        railColor = const Color(0xFFF59E0B);
      }
    }

    final q = sportSlug != null && sportSlug.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sportSlug)}' : '';

    return GestureDetector(
      onTap: () => context.push('/sports/teams/${Uri.encodeComponent(team)}$q'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        decoration: BoxDecoration(
          color: isLive
              ? c.acc.withValues(alpha: 0.12)
              : isLeader
                  ? c.acc.withValues(alpha: 0.07)
                  : Colors.transparent,
          border: Border(
            bottom: BorderSide(color: c.line),
            left: BorderSide(color: railColor ?? Colors.transparent, width: 3),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                '${r.integer('rank') ?? (idx + 1)}',
                textAlign: TextAlign.center,
                style: NxText.mono(size: 11.5, weight: railColor != null ? FontWeight.w800 : FontWeight.w500, color: railColor != null ? c.ink : c.ink3),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 22,
              height: 22,
              child: badge != null
                  ? NxImage(url: badge, fit: BoxFit.contain)
                  : _miniFallback(team, c),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(team, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink)),
                      ),
                      if (isFollowed) ...[
                        const SizedBox(width: 4),
                        Text('★', style: TextStyle(fontSize: 11, color: c.acc, height: 1)),
                      ],
                    ],
                  ),
                  if (isLive)
                    Text('● ${r.str('live_score') ?? r.str('live_clock') ?? 'LIVE'}', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
                ],
              ),
            ),
            SizedBox(width: 28, child: Text('${r.integer('played') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 12, color: c.ink2))),
            SizedBox(width: 28, child: Text('${r.integer('won') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 12, color: c.ink2))),
            SizedBox(width: 28, child: Text(gd > 0 ? '+$gd' : '$gd', textAlign: TextAlign.right, style: NxText.mono(size: 12, color: c.ink2))),
            SizedBox(width: 36, child: Text('${r.integer('points') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: c.ink))),
          ],
        ),
      ),
    );
  }

  Widget _buildMatches(BuildContext context, List<Json> items, bool isResults, NexusColors c) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(isResults ? 'No recent results available.' : 'No upcoming fixtures scheduled.', style: NxText.sans(size: 13, color: c.ink3)),
      );
    }

    return Column(
      children: [
        for (final e in items)
          _matchRow(context, e, c),
      ],
    );
  }

  Widget _matchRow(BuildContext context, Json e, NexusColors c) {
    final eventId = e.integer('id');
    final home = e.str('home_team') ?? e.text('name');
    final away = e.str('away_team');
    final homeBadge = sizedImage(e.str('home_badge_url'), ImageSize.tiny);
    final awayBadge = sizedImage(e.str('away_badge_url'), ImageSize.tiny);
    final scored = e.integer('home_score') != null && e.integer('away_score') != null;

    return GestureDetector(
      onTap: eventId != null && eventId > 0 ? () => context.push('/sports/events/$eventId') : null,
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
                                  decoration: BoxDecoration(color: c.acc.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                                  child: Text('${e.integer('home_score')}–${e.integer('away_score')}', style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: c.acc)),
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
                  Text(e.str('event_date') ?? 'TBD', style: NxText.mono(size: 10.5, color: c.ink3)),
                ],
              ),
            ),
            if (eventId != null && eventId > 0)
              Icon(LucideIcons.chevronRight, size: 15, color: c.ink3),
          ],
        ),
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
}
