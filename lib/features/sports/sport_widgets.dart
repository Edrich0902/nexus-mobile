import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';
import 'package:nexus_mobile/features/sports/sports_discovery.dart';

bool _isFollowedTeam(List<Json> favs, String sport, String? team) {
  if (team == null || team.trim().isEmpty) return false;
  final nameKey = team.trim().toLowerCase();
  final sportKey = sport.trim().toLowerCase();
  return favs.any(
    (f) =>
        f.text('kind') == 'team' &&
        f.text('name').trim().toLowerCase() == nameKey &&
        (sportKey.isEmpty || f.text('sport_slug').trim().toLowerCase() == sportKey),
  );
}

bool _isFollowedLeague(List<Json> favs, String sport, String? league) {
  if (league == null || league.trim().isEmpty) return false;
  final nameKey = league.trim().toLowerCase();
  final sportKey = sport.trim().toLowerCase();
  return favs.any(
    (f) =>
        f.text('kind') == 'league' &&
        f.text('name').trim().toLowerCase() == nameKey &&
        (sportKey.isEmpty || f.text('sport_slug').trim().toLowerCase() == sportKey),
  );
}

Widget _followedBadge(NexusColors c) => Padding(
      padding: const EdgeInsets.only(left: 4, right: 2),
      child: Text('★', style: TextStyle(fontSize: 11, color: c.acc, height: 1)),
    );

class _LiveBadge extends StatefulWidget {
  const new({required this.accent});

  final Color accent;

  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: widget.accent.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(NxRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (disabled)
            DecoratedBox(
              decoration: BoxDecoration(color: widget.accent, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 6),
            )
          else
            FadeTransition(
              opacity: Tween<double>(begin: 0.35, end: 1).animate(_ctrl),
              child: DecoratedBox(
                decoration: BoxDecoration(color: widget.accent, shape: BoxShape.circle),
                child: const SizedBox.square(dimension: 6),
              ),
            ),
          const SizedBox(width: 5),
          Text(
            'LIVE',
            style: NxText.mono(size: 10, color: widget.accent).copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Club / competition crest with an initials fallback (web NexusTeamBadge).
class TeamBadge extends StatelessWidget {
  const new({required this.url, required this.label, this.size = 26, super.key});

  final String? url;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final src = sizedImage(url, size > 48 ? ImageSize.small : ImageSize.tiny);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: src == null
            ? DecoratedBox(
                decoration: BoxDecoration(color: c.tint2, shape: BoxShape.circle),
                child: Center(
                  child: Text(
                    initials(label),
                    style: NxText.sans(size: size * .36, weight: FontWeight.w700, color: c.ink2),
                  ),
                ),
              )
            : NxImage(url: src, fit: BoxFit.contain, background: Colors.transparent),
      ),
    );
  }
}

/// A fixture or result: when · home score away · competition (web SportsEventRow).
class SportsEventRow extends ConsumerWidget {
  const new({required this.event, this.first = false, super.key});

  final Json event;
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.nx;
    final e = event;
    final sport = e.text('sport_slug');
    final favs = ref.watch(sportsFavoritesProvider).value ?? const <Json>[];
    final homeFollowed = _isFollowedTeam(favs, sport, e.str('home_team'));
    final awayFollowed = _isFollowedTeam(favs, sport, e.str('away_team'));
    final isLive = e.flag('is_live');
    final liveClock = e.str('live_clock');
    final scored = hasScore(e);
    final lines = scored ? const <String>[] : resultLines(e.str('result_text'), max: 4);
    final (h, a) = (e.number('home_score'), e.number('away_score'));
    final winner = h == null || a == null || h == a ? null : (h > a ? 'home' : 'away');
    final where = [?e.str('venue'), ?e.str('country')].join(', ');

    TextStyle side(String which) => NxText.sans(
      weight: winner == which ? FontWeight.w700 : FontWeight.w500,
      color: winner != null && winner != which ? c.ink3 : c.ink,
    );

    final eventId = e.integer('id');
    return GestureDetector(
      onTap: eventId == null ? null : () => context.push('/sports/events/$eventId'),
      child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (isLive) ...[
                _LiveBadge(accent: c.acc),
                if (liveClock != null && liveClock.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(liveClock, style: NxText.mono(size: 12, color: c.ink2)),
                ],
              ] else
                Text(eventWhen(e), style: NxText.mono(size: 12, color: c.ink3)),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: e.flag('is_major')
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.acc.withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(NxRadius.pill),
                          ),
                          child: Text(
                            e.str('series') ?? 'Major',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NxText.sans(size: 11.5, weight: FontWeight.w600, color: c.acc),
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                e.text('league_name'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.sans(size: 12, color: c.ink3),
                              ),
                            ),
                            if (_isFollowedLeague(favs, sport, e.str('league_name'))) _followedBadge(c),
                          ],
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (hasMatchup(e))
            Row(
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (homeFollowed) ...[
                        Text('★', style: TextStyle(fontSize: 11, color: c.acc, height: 1)),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          teamLabel(e.str('home_team'), sport),
                          maxLines: 2,
                          textAlign: TextAlign.right,
                          overflow: TextOverflow.ellipsis,
                          style: side('home'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TeamBadge(url: e.str('home_badge_url'), label: e.str('home_team')),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 72),
                  child: Text(
                    scored ? '${h?.round() ?? '–'}–${a?.round() ?? '–'}' : 'vs',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    style: scored
                        ? NxText.display(size: 20, color: isLive ? c.acc : c.ink)
                        : NxText.sans(size: 13, color: c.ink3),
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      TeamBadge(url: e.str('away_badge_url'), label: e.str('away_team')),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          teamLabel(e.str('away_team'), sport),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: side('away'),
                        ),
                      ),
                      if (awayFollowed) _followedBadge(c),
                    ],
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                TeamBadge(url: e.str('league_badge_url'), label: e.str('league_name') ?? e.str('name')),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        eventName(e),
                        style: NxText.sans(weight: FontWeight.w600, color: c.ink),
                      ),
                      if (where.isNotEmpty) Text(where, style: NxText.sans(size: 12.5, color: c.ink3)),
                    ],
                  ),
                ),
              ],
            ),
          if (lines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(lines.join(' · '), style: NxText.sans(size: 13, color: c.ink2, height: 1.45)),
            ),
        ],
      ),
    ),
    );
  }
}

const _formTone = {'W': NexusColors.ok, 'L': NexusColors.bad};

/// A league table as hairline rows with recent form (web SportsTable).
class SportsTable extends ConsumerWidget {
  const new({required this.block, super.key});

  final Json block;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.nx;
    final rows = tableRows(block);
    final favs = ref.watch(sportsFavoritesProvider).value ?? const <Json>[];
    final tableSport = block.str('sport_slug') ?? '';
    Widget n(String v, {bool strong = false}) => SizedBox(
      width: 32,
      child: Text(
        v,
        textAlign: TextAlign.right,
        style: NxText.sans(
          size: 13,
          weight: strong ? FontWeight.w700 : FontWeight.w400,
          color: strong ? c.ink : c.ink2,
        ),
      ),
    );

    return Semantics(
      label: '${block.str('league') ?? 'League'} table',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    final lid = block.integer('league_id');
                    if (lid != null && lid > 0) context.push('/sports/leagues/$lid');
                  },
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          block.text('league', 'League'),
                          style: NxText.sans(size: 16, weight: FontWeight.w600, color: c.ink),
                        ),
                      ),
                      if (_isFollowedLeague(favs, tableSport, block.str('league'))) _followedBadge(c),
                    ],
                  ),
                ),
              ),
              if (block.str('season') case final season?) Text(season, style: NxText.mono(color: c.ink3)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(width: 26, child: Text('#', style: NxText.label(context))),
              Expanded(child: Text('Club', style: NxText.label(context))),
              SizedBox(width: 62, child: Text('Form', style: NxText.label(context))),
              for (final h in const ['P', 'GD', 'Pts'])
                SizedBox(
                  width: 32,
                  child: Text(h, textAlign: TextAlign.right, style: NxText.label(context)),
                ),
            ],
          ),
          for (final (i, r) in rows.indexed)
            Builder(
              builder: (context) {
                final sport = (block.str('sport_slug') ?? '').toLowerCase();
                final league = (block.str('league') ?? '').toLowerCase();
                final note = r.note.toLowerCase();
                final rank = r.rank;
                final total = rows.length;
                final isTopFlight = RegExp('premier league|la liga|bundesliga|serie a|ligue 1').hasMatch(league);

                Color? railColor;
                if (note.contains('relegation')) {
                  railColor = NexusColors.bad;
                } else if (note.contains('conference')) {
                  railColor = const Color(0xFF3B82F6);
                } else if (note.contains('europa')) {
                  railColor = const Color(0xFFF59E0B);
                } else if (note.contains('champions') || note.contains('promotion') || note.contains('playoff')) {
                  railColor = c.acc;
                } else if ((sport == 'football' || sport == 'soccer' || isTopFlight) && isTopFlight && total >= 16) {
                  if (rank <= 4) {
                    railColor = c.acc;
                  } else if (rank == 5) {
                    railColor = const Color(0xFFF59E0B);
                  } else if (rank == 6) {
                    railColor = const Color(0xFF3B82F6);
                  } else if (rank >= total - 2) {
                    railColor = NexusColors.bad;
                  }
                } else if ((sport == 'football' || sport == 'soccer') && rank <= 4) {
                  railColor = c.acc;
                } else if ((sport == 'football' || sport == 'soccer') && rank == 5) {
                  railColor = const Color(0xFFF59E0B);
                }

                return GestureDetector(
                  onTap: () {
                    final s = block.str('sport_slug');
                    final q = s != null && s.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(s)}' : '';
                    context.push('/sports/teams/${Uri.encodeComponent(r.team)}$q');
                  },
                  child: Tooltip(
                    message: r.note,
                    triggerMode: r.note.isEmpty ? TooltipTriggerMode.manual : TooltipTriggerMode.longPress,
                    child: Container(
                      padding: EdgeInsets.fromLTRB(railColor != null ? 8 : 0, 9, 0, 9),
                      decoration: BoxDecoration(
                        color: i == 0 && (sport == 'football' || sport == 'soccer')
                            ? c.acc.withValues(alpha: 0.06)
                            : null,
                        border: Border(
                          top: BorderSide(color: c.line),
                          left: railColor != null ? BorderSide(color: railColor, width: 3) : BorderSide.none,
                        ),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: railColor != null ? 18 : 26,
                            child: Text(
                              '${r.rank}',
                              style: NxText.mono(
                                color: railColor != null ? c.ink : c.ink3,
                                weight: railColor != null ? FontWeight.w700 : FontWeight.w400,
                              ),
                            ),
                          ),
                          TeamBadge(url: r.badge, label: r.team, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              r.team,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: NxText.sans(size: 13.5, weight: FontWeight.w500, color: c.ink),
                            ),
                          ),
                          if (_isFollowedTeam(favs, tableSport, r.team)) _followedBadge(c),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 62,
                      child: Row(
                        children: [
                          for (final f in r.form)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 3),
                              decoration: BoxDecoration(
                                color: f == 'D' ? c.ink3 : (_formTone[f] ?? c.ink4),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                    n(r.played),
                    n(r.gd),
                    n(r.points, strong: true),
                  ],
                ),
              ),
            ),
            );
              },
            ),
        ],
      ),
    );
  }
}
