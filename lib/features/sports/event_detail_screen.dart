import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

final eventDetailProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) async => asJson(await ref.watch(apiClientProvider).get('/sports/events/$id/detail')).obj('data') ?? const <String, dynamic>{},
);

class EventDetailScreen extends ConsumerStatefulWidget {
  const EventDetailScreen({required this.eventId, super.key});

  final int eventId;

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen> {
  String _tab = 'overview';

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(eventDetailProvider(widget.eventId));

    return async.when(
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
      error: (e, _) => NxErrorState(error: e, onRetry: () => ref.invalidate(eventDetailProvider(widget.eventId))),
      data: (data) {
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

        final tabs = <String, String>{
          'overview': 'Overview',
          if (leaderboard.isNotEmpty) 'leaderboard': 'Leaderboard',
          if (stats.isNotEmpty) 'stats': 'Stats',
          if ((lineups?.list('home').isNotEmpty ?? false) || (lineups?.list('away').isNotEmpty ?? false)) 'lineups': 'Lineups',
          if (standings.isNotEmpty) 'table': 'Table',
          if (h2h.isNotEmpty) 'h2h': 'H2H',
        };
        final activeTab = tabs.containsKey(_tab) ? _tab : 'overview';

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 48),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () => context.pop(),
                  child: Row(
                    children: [
                      Icon(LucideIcons.arrowLeft, size: 15, color: c.ink2),
                      const SizedBox(width: 6),
                      Text('Back', style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink2)),
                    ],
                  ),
                ),
                if (leagueId != null && leagueId > 0)
                  GestureDetector(
                    onTap: () => context.push('/sports/leagues/$leagueId'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
                      child: Text(ev.str('league_name') ?? ev.text('sport_slug'), style: NxText.sans(size: 11.5, weight: FontWeight.w600, color: acc)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(NxRadius.xl),
                border: Border.all(color: acc.withValues(alpha: 0.28)),
              ),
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
                  const SizedBox(height: 16),
                  if (isTourney) ...[
                    if (ev.str('league_badge_url') != null) SizedBox(width: 56, height: 56, child: NxImage(url: ev.str('league_badge_url'), fit: BoxFit.contain)),
                    const SizedBox(height: 10),
                    Text(ev.text('name'), textAlign: TextAlign.center, style: NxText.serif(size: 26, color: c.ink)),
                    const SizedBox(height: 4),
                    Text([ev.str('venue'), ev.str('country')].whereType<String>().join(' · '), style: NxText.sans(size: 12.5, color: c.ink3)),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _heroTeam(context, ev.str('home_team'), ev.str('home_badge_url'), homeForm)),
                        Padding(
                          padding: const EdgeInsets.only(top: 12, left: 6, right: 6),
                          child: Text(
                            ev.integer('home_score') != null && ev.integer('away_score') != null ? '${ev.integer('home_score')}–${ev.integer('away_score')}' : 'vs',
                            style: ev.integer('home_score') != null ? NxText.mono(size: 26, weight: FontWeight.w800, color: c.acc) : NxText.serif(size: 26, color: c.acc),
                          ),
                        ),
                        Expanded(child: _heroTeam(context, ev.str('away_team'), ev.str('away_badge_url'), awayForm)),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in tabs.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _tab = entry.key),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color: activeTab == entry.key ? acc : c.tint,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: activeTab == entry.key ? acc : c.line),
                          ),
                          child: Text(entry.value, style: NxText.sans(size: 12, weight: FontWeight.w700, color: activeTab == entry.key ? c.amb : c.ink2)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.lg), border: Border.all(color: c.line)),
              child: switch (activeTab) {
                'leaderboard' => Column(
                    children: [
                      for (final r in leaderboard)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              SizedBox(width: 28, child: Text('${r.integer('rank') ?? '—'}', style: NxText.mono(size: 12, color: c.ink3))),
                              Expanded(child: Text(r.text('name'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
                              Text(r.text('score'), style: NxText.mono(size: 13, weight: FontWeight.w800, color: gold)),
                            ],
                          ),
                        ),
                    ],
                  ),
                'stats' => Column(
                    children: [
                      for (final s in stats)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(s.text('display_home'), style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: c.acc)),
                              Text(s.text('label'), style: NxText.sans(size: 12, color: c.ink3)),
                              Text(s.text('display_away'), style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: c.ink)),
                            ],
                          ),
                        ),
                      if (timeline.isNotEmpty) ...[
                        const Divider(),
                        for (final t in timeline)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                SizedBox(width: 36, child: Text(t.text('time'), style: NxText.mono(size: 11, color: c.acc))),
                                Expanded(child: Text(t.text('text'), style: NxText.sans(size: 12.5, color: c.ink2))),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                'lineups' => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ev.text('home_team'), style: NxText.mono(size: 11, weight: FontWeight.w800, color: c.acc)),
                      const SizedBox(height: 6),
                      for (final p in lineups?.list('home') ?? const <Json>[])
                        GestureDetector(
                          onTap: () => context.push('/sports/teams/${Uri.encodeComponent(p.text('name'))}'),
                          child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Text('${p.text('jersey')}  ${p.text('name')} (${p.text('position')})', style: NxText.sans(size: 12.5, color: c.ink))),
                        ),
                      const SizedBox(height: 12),
                      Text(ev.text('away_team'), style: NxText.mono(size: 11, weight: FontWeight.w800, color: c.ink2)),
                      const SizedBox(height: 6),
                      for (final p in lineups?.list('away') ?? const <Json>[])
                        GestureDetector(
                          onTap: () => context.push('/sports/teams/${Uri.encodeComponent(p.text('name'))}'),
                          child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Text('${p.text('jersey')}  ${p.text('name')} (${p.text('position')})', style: NxText.sans(size: 12.5, color: c.ink))),
                        ),
                    ],
                  ),
                'table' => Column(
                    children: [
                      for (final r in standings)
                        GestureDetector(
                          onTap: () => context.push('/sports/teams/${Uri.encodeComponent(r.text('team'))}'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                            color: r.flag('is_focused') ? c.acc.withValues(alpha: 0.1) : Colors.transparent,
                            child: Row(
                              children: [
                                SizedBox(width: 24, child: Text('${r.integer('rank') ?? '—'}', style: NxText.mono(size: 11.5, color: c.ink3))),
                                Expanded(child: Text(r.text('team'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
                                Text('${r.integer('points') ?? 0} pts', style: NxText.mono(size: 12, weight: FontWeight.w700, color: c.acc)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                'h2h' => Column(
                    children: [
                      for (final m in h2h)
                        GestureDetector(
                          onTap: () {
                            final mid = m.integer('id');
                            if (mid != null && mid > 0) context.push('/sports/events/$mid');
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Row(
                              children: [
                                Expanded(child: Text('${m.text('home_team')} vs ${m.text('away_team')}', style: NxText.sans(size: 12.5, color: c.ink))),
                                Text('${m.integer('home_score') ?? 0}–${m.integer('away_score') ?? 0}', style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: c.acc)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                _ => Column(
                    children: [
                      _infoRow(context, ev.text('sport_slug') == 'golf' ? 'Course' : 'Venue', live.str('venue') ?? ev.str('venue') ?? 'TBC'),
                      _infoRow(context, 'Country', ev.str('country') ?? '—'),
                      if (!isTourney && ev.text('sport_slug') != 'golf')
                        _infoRow(context, 'Referee', live.str('referee') ?? 'Awaiting feed'),
                      _infoRow(context, isTourney ? 'Tour' : 'Competition', ev.str('league_name') ?? ev.text('sport_slug')),
                    ],
                  ),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _heroTeam(BuildContext context, String? name, String? badge, List<Json> form) {
    final c = context.nx;
    return GestureDetector(
      onTap: name == null ? null : () => context.push('/sports/teams/${Uri.encodeComponent(name)}'),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(6),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
            child: badge != null
                ? NxImage(url: badge, fit: BoxFit.contain)
                : Text(
                    (name ?? '').trim().isEmpty ? '—' : name!.trim()[0].toUpperCase(),
                    style: NxText.mono(size: 14, weight: FontWeight.w800, color: c.ink),
                  ),
          ),
          const SizedBox(height: 8),
          Text(name ?? '—', textAlign: TextAlign.center, style: NxText.serif(size: 19, color: c.ink)),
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

  Widget _infoRow(BuildContext context, String label, String value) {
    final c = context.nx;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label.toUpperCase(), style: NxText.mono(size: 10.5, color: c.ink3)),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
        ],
      ),
    );
  }
}
