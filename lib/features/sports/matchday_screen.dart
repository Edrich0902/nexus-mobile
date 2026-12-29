import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';
import 'package:nexus_mobile/features/sports/sports_backdrop.dart';

final matchdayProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/sports/matchday')),
);

final matchdayStatsProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) async => asJson(await ref.watch(apiClientProvider).get('/sports/matchday/$id/stats')),
);

Color _teamColor(String? name, {required bool home}) {
  final n = (name ?? '').toLowerCase();
  if (RegExp('australia|wallabies').hasMatch(n)) return const Color(0xFFF4C542);
  if (RegExp('south africa|springboks').hasMatch(n)) return const Color(0xFF2EA043);
  if (RegExp('new zealand|all blacks').hasMatch(n)) return const Color(0xFFD4DCE3);
  if (n.contains('ireland')) return const Color(0xFF2FB36D);
  if (n.contains('england')) return const Color(0xFFF2F4F7);
  if (n.contains('scotland')) return const Color(0xFF3B82F6);
  if (n.contains('france')) return const Color(0xFF4F7CFF);
  if (RegExp('wales|lions|hong kong|arsenal|liverpool|bayern').hasMatch(n)) return const Color(0xFFE11D48);
  if (RegExp('bulls|stormers|chelsea|man city|argentina').hasMatch(n)) return const Color(0xFF38BDF8);
  if (n.contains('sharks')) return const Color(0xFFD1D5DB);
  return home ? const Color(0xFF4FC3B4) : const Color(0xFFCBD5E1);
}

const _tourneyGold = Color(0xFFE6B85C);

bool _hasTeams(Json e) {
  final h = e.str('home_team')?.trim() ?? '';
  final a = e.str('away_team')?.trim() ?? '';
  return h.isNotEmpty && a.isNotEmpty;
}

String _leagueAbbr(String? name) {
  final clean = (name ?? '').trim();
  if (clean.isEmpty) return 'SP';
  if (RegExp('premier league', caseSensitive: false).hasMatch(clean)) return 'PL';
  if (RegExp('champions league', caseSensitive: false).hasMatch(clean)) return 'UCL';
  if (RegExp('la liga', caseSensitive: false).hasMatch(clean)) return 'LL';
  if (RegExp('bundesliga', caseSensitive: false).hasMatch(clean)) return 'BUN';
  if (RegExp('top 14', caseSensitive: false).hasMatch(clean)) return 'T14';
  if (RegExp('six nations', caseSensitive: false).hasMatch(clean)) return '6N';
  if (RegExp('united rugby', caseSensitive: false).hasMatch(clean)) return 'URC';
  if (RegExp('pga', caseSensitive: false).hasMatch(clean)) return 'PGA';
  if (RegExp('european tour|dp world', caseSensitive: false).hasMatch(clean)) return 'ET';
  final words = clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length >= 2) return words.take(3).map((w) => w[0]).join().toUpperCase();
  return clean.substring(0, math.min(3, clean.length)).toUpperCase();
}

String _eventSubtitle(Json e) {
  final parts = [e.str('venue')?.trim(), e.str('country')?.trim()].whereType<String>().where((p) => p.isNotEmpty).toList();
  if (parts.isNotEmpty) return parts.join(' · ');
  return e.str('league_name') ?? e.text('sport_slug');
}

String _kickoffLabel(String? iso) {
  if (iso == null || iso.isEmpty) return 'TBD';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return 'TBD';
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '${days[dt.weekday - 1]}, ${dt.day} ${months[dt.month - 1]} · $h:$m';
}

Widget _leagueBadge({required String? url, required String? label, required bool gold, double size = 18, required dynamic c}) {
  final tint = gold ? _tourneyGold : (c.acc as Color);
  return Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(url != null ? size * 0.1 : 0),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tint.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(size >= 36 ? 12 : 5),
      border: Border.all(color: tint.withValues(alpha: 0.34)),
    ),
    child: url != null
        ? NxImage(url: url, fit: BoxFit.contain)
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                _leagueAbbr(label),
                style: NxText.mono(size: size >= 36 ? 12 : 8.5, weight: FontWeight.w800, color: tint),
              ),
            ),
          ),
  );
}

double _progressPct(Json e) {
  final raw = e.str('live_clock') ?? '';
  final m = RegExp(r'(\d+)').firstMatch(raw);
  if (m == null) return 0.5;
  final min = int.tryParse(m.group(1)!) ?? 45;
  if (RegExp('ht|half', caseSensitive: false).hasMatch(raw)) return 0.5;
  if (RegExp('ft|final', caseSensitive: false).hasMatch(raw)) return 1;
  final total = e.text('sport_slug') == 'rugby' ? 80 : 90;
  return (min / total).clamp(0.05, 0.99);
}

String _countdown(String? iso) {
  if (iso == null || iso.isEmpty) return 'Scheduled';
  final dt = DateTime.tryParse(iso);
  if (dt == null) return 'Scheduled';
  final diff = dt.difference(DateTime.now());
  if (diff.isNegative) return 'Soon';
  if (diff.inDays > 0) return 'In ${diff.inDays}d ${diff.inHours % 24}h';
  if (diff.inHours > 0) return 'In ${diff.inHours}h ${diff.inMinutes % 60}m';
  return 'In ${diff.inMinutes}m';
}

String _score(Json e) {
  final h = e.integer('home_score');
  final a = e.integer('away_score');
  if (h == null || a == null) return 'vs';
  return '$h–$a';
}

class MatchdayScreen extends ConsumerStatefulWidget {
  const MatchdayScreen({super.key});

  @override
  ConsumerState<MatchdayScreen> createState() => _MatchdayScreenState();
}

class _MatchdayScreenState extends ConsumerState<MatchdayScreen> with WidgetsBindingObserver {
  int? _focusedId;
  String _tab = 'stats';
  Timer? _poll;
  bool _isResumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!_isResumed) return;
      ref.invalidate(matchdayProvider);
      if (_focusedId case final id?) {
        ref.invalidate(matchdayStatsProvider(id));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isResumed = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(matchdayProvider);
    if (_focusedId case final id?) {
      ref.invalidate(matchdayStatsProvider(id));
    }
    await ref.read(matchdayProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(matchdayProvider);
    final data = async.value;
    final live = data?.list('live') ?? const <Json>[];
    final focused = _focusedId == null
        ? null
        : live.where((e) => e.integer('id') == _focusedId).firstOrNull;
    final hc = focused != null ? _teamColor(focused.str('home_team'), home: true) : null;
    final ac = focused != null ? _teamColor(focused.str('away_team'), home: false) : null;

    return SportsHubBackdrop(
      leftColor: hc,
      rightColor: ac,
      leftBadgeUrl: focused != null ? sizedImage(focused.str('home_badge_url'), ImageSize.medium) : null,
      rightBadgeUrl: focused != null ? sizedImage(focused.str('away_badge_url'), ImageSize.medium) : null,
      child: NxPage(
        transparent: true,
        onRefresh: _refresh,
        children: [
          if (data == null && async.hasError)
            NxErrorState(error: async.error!, onRetry: _refresh)
          else if (data == null)
            const NxPageSkeleton()
          else
            _body(context, data),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, Json data) {
    final c = context.nx;
    final live = data.list('live');
    final upcoming = data.list('upcoming');
    final focused = _focusedId == null ? null : live.where((e) => e.integer('id') == _focusedId).firstOrNull;
    final others = focused == null ? const <Json>[] : live.where((e) => e.integer('id') != focused.integer('id')).toList();
    final nextUp = upcoming.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. ON AIR BROADCAST TICKER
        if (live.isNotEmpty || upcoming.isNotEmpty) ...[
          _TickerRail(
            live: live,
            upcoming: upcoming.take(6).toList(),
            onSelectLive: (id) => setState(() {
              _focusedId = id;
              _tab = 'stats';
            }),
          ),
          const SizedBox(height: 16),
        ],

        // 2. HEADER
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (live.isNotEmpty) ...[
                        _PulseDot(color: c.acc),
                        const SizedBox(width: 7),
                      ],
                      Text(
                        focused != null
                            ? 'FOCUSED · ${focused.str('live_clock') ?? 'LIVE'}'
                            : live.isNotEmpty
                                ? 'LIVE NOW · ${live.length} ${live.length == 1 ? 'MATCH' : 'MATCHES'}'
                                : 'NEXT KICKOFF',
                        style: NxText.sans(size: 10.5, weight: FontWeight.w800, color: c.acc),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    focused != null
                        ? '${focused.text('home_team')} vs ${focused.text('away_team')}'
                        : live.isNotEmpty
                            ? 'Matchday live'
                            : 'Coming up',
                    style: NxText.serif(size: 36, color: c.ink, height: 1.08),
                  ),
                ],
              ),
            ),
            if (focused != null)
              GestureDetector(
                onTap: () => setState(() => _focusedId = null),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: c.acc, borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.arrowLeft, size: 13, color: c.amb),
                      const SizedBox(width: 5),
                      Text('All live', style: NxText.sans(size: 12, weight: FontWeight.w800, color: c.amb)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        // 3. ANIMATED STAGE SWITCH (Grid ↔ Focus ↔ Upcoming)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
              child: child,
            ),
          ),
          child: live.isEmpty
              ? KeyedSubtree(key: const ValueKey('up'), child: _upcomingView(context, upcoming))
              : focused == null
                  ? KeyedSubtree(
                      key: const ValueKey('grid'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final ev in live) _liveTile(context, ev),
                          if (upcoming.isNotEmpty) ...[
                            const NxSectionHeader('Coming up'),
                            for (final u in upcoming) _upcomingPosterCard(context, u),
                          ],
                        ],
                      ),
                    )
                  : KeyedSubtree(
                      key: ValueKey('focus-${focused.integer('id')}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _focusTheater(context, focused),
                          const NxSectionHeader('Also live'),
                          if (others.isNotEmpty)
                            SizedBox(
                              height: 92,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: others.length,
                                separatorBuilder: (_, _) => const SizedBox(width: 10),
                                itemBuilder: (_, i) => _alsoLiveCard(context, others[i]),
                              ),
                            )
                          else
                            _railEmpty(context, nextUp),
                        ],
                      ),
                    ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _liveTile(BuildContext context, Json ev) {
    final c = context.nx;
    final hc = _teamColor(ev.str('home_team'), home: true);
    final ac = _teamColor(ev.str('away_team'), home: false);
    return GestureDetector(
      onTap: () => setState(() {
        _focusedId = ev.integer('id');
        _tab = 'stats';
      }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(NxRadius.xl),
          border: Border.all(color: c.line),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [hc.withValues(alpha: 0.14), c.surface, ac.withValues(alpha: 0.1)],
          ),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(ev.str('league_name') ?? ev.text('sport_slug'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 11.5, color: c.ink3)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: c.acc.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _PulseDot(color: c.acc, size: 5),
                            const SizedBox(width: 5),
                            Text(ev.str('live_clock') ?? 'LIVE', style: NxText.mono(size: 11, weight: FontWeight.w700, color: c.acc)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: _tileSide(ev.str('home_badge_url'), ev.text('home_team'), c.ink)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(_score(ev), style: NxText.mono(size: 26, weight: FontWeight.w800, color: c.acc)),
                      ),
                      Expanded(child: _tileSide(ev.str('away_badge_url'), ev.text('away_team'), c.ink)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('KO', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.ink3)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: _progressPct(ev),
                                minHeight: 4,
                                backgroundColor: c.tint,
                                color: c.acc,
                              ),
                            ),
                            Container(width: 1, height: 8, color: c.lineStrong),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(ev.text('sport_slug') == 'rugby' ? "80'" : "90'", style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.ink3)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text(ev.str('venue') ?? ev.text('sport_slug'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 11.5, color: c.ink3))),
                      Text('Open live →', style: NxText.sans(size: 12, weight: FontWeight.w700, color: c.acc)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tileSide(String? badge, String name, Color ink) => Column(
    children: [
      if (badge != null) SizedBox(width: 36, height: 36, child: NxImage(url: badge, fit: BoxFit.contain)),
      const SizedBox(height: 6),
      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: NxText.sans(size: 13, weight: FontWeight.w700, color: ink)),
    ],
  );

  Widget _focusTheater(BuildContext context, Json ev) {
    final c = context.nx;
    final id = ev.integer('id') ?? 0;
    final statsAsync = ref.watch(matchdayStatsProvider(id));
    final statsData = statsAsync.value;
    final stats = statsData?.list('stats') ?? const <Json>[];
    final timeline = statsData?.list('timeline') ?? const <Json>[];
    final lineups = statsData?.obj('lineups');
    final table = statsData?.obj('table');

    final hc = _teamColor(ev.str('home_team'), home: true);
    final ac = _teamColor(ev.str('away_team'), home: false);
    final spot = stats.where((s) => s.text('label').toLowerCase().contains('possession')).firstOrNull ?? stats.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: id > 0 ? () => context.push('/sports/events/$id') : null,
          child: Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _PitchWatermarkPainter())),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(child: Text(ev.str('league_name') ?? ev.text('sport_slug'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 11.5, color: c.ink3))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: c.acc.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _PulseDot(color: c.acc, size: 5),
                                const SizedBox(width: 6),
                                Text(ev.str('live_clock') ?? 'LIVE', style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: c.acc)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              SizedBox(
                                width: 64,
                                height: 64,
                                child: ev.str('home_badge_url') != null
                                    ? NxImage(url: sizedImage(ev.str('home_badge_url'), ImageSize.small), fit: BoxFit.contain)
                                    : Center(child: Text(ev.text('home_team').substring(0, math.min(3, ev.text('home_team').length)).toUpperCase(), style: NxText.sans(size: 13, weight: FontWeight.w800, color: c.ink))),
                              ),
                              const SizedBox(height: 8),
                              Text(ev.text('home_team'), textAlign: TextAlign.center, maxLines: 2, style: NxText.serif(size: 21, color: c.ink, height: 1.15)),
                            ],
                          ),
                        ),
                        Column(
                          children: [
                            Text(_score(ev), style: NxText.mono(size: 36, weight: FontWeight.w900, color: c.acc)),
                            if ((statsData?.str('venue') ?? ev.str('venue')) case final v?)
                              Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 10.5, color: c.ink3)),
                          ],
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              SizedBox(
                                width: 64,
                                height: 64,
                                child: ev.str('away_badge_url') != null
                                    ? NxImage(url: sizedImage(ev.str('away_badge_url'), ImageSize.small), fit: BoxFit.contain)
                                    : Center(child: Text(ev.text('away_team').substring(0, math.min(3, ev.text('away_team').length)).toUpperCase(), style: NxText.sans(size: 13, weight: FontWeight.w800, color: c.ink))),
                              ),
                              const SizedBox(height: 8),
                              Text(ev.text('away_team'), textAlign: TextAlign.center, maxLines: 2, style: NxText.serif(size: 21, color: c.ink, height: 1.15)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (spot != null) ...[
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(spot.text('display_home'), style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: hc)),
                          Text(spot.text('label').toUpperCase(), style: NxText.sans(size: 9.5, weight: FontWeight.w800, color: c.ink3)),
                          Text(spot.text('display_away'), style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: ac)),
                        ],
                      ),
                      const SizedBox(height: 5),
                      _dualBar((spot['home'] as num?)?.toDouble() ?? 50, (spot['away'] as num?)?.toDouble() ?? 50, hc, ac),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text('KO', style: NxText.mono(size: 9.5, color: c.ink3)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(value: _progressPct(ev), minHeight: 4, backgroundColor: c.tint2, color: c.acc),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(ev.text('sport_slug') == 'rugby' ? "80'" : "90'", style: NxText.mono(size: 9.5, color: c.ink3)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          ),

          // OPEN LOWER DECK (no card border, blends over full-bleed backdrop)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(color: c.line, height: 1),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                child: NxPillNav<String>(
                  items: const [
                    ('stats', 'Stats'),
                    ('timeline', 'Timeline'),
                    ('lineups', 'Lineups'),
                    ('table', 'Table'),
                    ('info', 'Info'),
                  ],
                  value: _tab,
                  onChanged: (t) => setState(() => _tab = t),
                ),
              ),
              Divider(color: c.line, height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: statsAsync.isLoading && statsData == null
                        ? Text('Syncing realtime feed…', key: const ValueKey('load'), style: NxText.muted(context))
                        : KeyedSubtree(
                            key: ValueKey(_tab),
                            child: switch (_tab) {
                              'stats' => _statsDeck(context, stats, hc, ac, statsData?.str('note')),
                              'timeline' => _timelineDeck(context, timeline, ev, hc, ac, statsData?.str('note')),
                              'lineups' => _lineupsDeck(context, lineups, ev, hc, ac),
                              'table' => _tableDeck(context, table, hc, ev.str('sport_slug')),
                              _ => _matchSheet(context, ev, statsData),
                            },
                          ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _statsDeck(BuildContext context, List<Json> stats, Color hc, Color ac, String? note) {
    final c = context.nx;
    if (stats.isEmpty) return Text(note ?? 'No live team stats reported yet.', style: NxText.muted(context));
    final rings = stats.take(2).toList();
    final bars = stats.skip(2).toList();
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final r in rings)
              _TugRing(
                label: r.text('label'),
                homePct: _pct((r['home'] as num?)?.toDouble() ?? 50, (r['away'] as num?)?.toDouble() ?? 50),
                homeVal: r.text('display_home'),
                awayVal: r.text('display_away'),
                homeColor: hc,
                awayColor: ac,
              ),
          ],
        ),
        if (bars.isNotEmpty) ...[
          const SizedBox(height: 16),
          Divider(color: c.line, height: 1),
          const SizedBox(height: 14),
          for (final b in bars)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(b.text('display_home'), style: NxText.mono(size: 13.5, weight: FontWeight.w800, color: ((b['home'] as num?) ?? 0) > ((b['away'] as num?) ?? 0) ? hc : c.ink2)),
                      Text(b.text('label'), style: NxText.sans(size: 11.5, color: c.ink3)),
                      Text(b.text('display_away'), style: NxText.mono(size: 13.5, weight: FontWeight.w800, color: ((b['away'] as num?) ?? 0) > ((b['home'] as num?) ?? 0) ? ac : c.ink2)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _dualBar((b['home'] as num?)?.toDouble() ?? 0, (b['away'] as num?)?.toDouble() ?? 0, hc, ac),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _timelineDeck(BuildContext context, List<Json> timeline, Json ev, Color hc, Color ac, String? note) {
    final c = context.nx;
    if (timeline.isEmpty) return Text(note ?? 'No key events logged yet.', style: NxText.muted(context));
    return Column(
      children: [
        for (var i = 0; i < timeline.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 34,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(timeline[i].text('time'), textAlign: TextAlign.right, style: NxText.mono(size: 11, weight: FontWeight.w700, color: c.ink2)),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 5),
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: timeline[i].text('side') == 'home' ? hc : (timeline[i].text('side') == 'away' ? ac : c.ink3),
                      ),
                    ),
                    if (i < timeline.length - 1) Expanded(child: Container(width: 1.5, color: c.line)),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _eventBadge(timeline[i].text('kind'), timeline[i].text('side'), hc, ac, c),
                            const SizedBox(width: 6),
                            if (timeline[i].text('side') == 'home' || timeline[i].text('side') == 'away')
                              Text(
                                timeline[i].text('side') == 'home' ? ev.text('home_team') : ev.text('away_team'),
                                style: NxText.sans(size: 10.5, weight: FontWeight.w700, color: timeline[i].text('side') == 'home' ? hc : ac),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(timeline[i].text('text'), style: NxText.sans(size: 12.5, color: c.ink2)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _eventBadge(String kind, String side, Color hc, Color ac, dynamic c) {
    if (RegExp('^(yc|yellow)', caseSensitive: false).hasMatch(kind)) {
      return Transform.rotate(
        angle: -0.12,
        child: Container(
          width: 11,
          height: 15,
          decoration: BoxDecoration(color: const Color(0xFFFDE047), borderRadius: BorderRadius.circular(2.5), border: Border.all(color: const Color(0xFFFEF08A))),
        ),
      );
    }
    if (RegExp('^(rc|red)', caseSensitive: false).hasMatch(kind)) {
      return Transform.rotate(
        angle: -0.12,
        child: Container(
          width: 11,
          height: 15,
          decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(2.5), border: Border.all(color: const Color(0xFFFCA5A5))),
        ),
      );
    }
    final fg = side == 'home' ? hc : (side == 'away' ? ac : Colors.white);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: fg.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(5)),
      child: Text(kind, style: NxText.sans(size: 9.5, weight: FontWeight.w800, color: fg)),
    );
  }

  Widget _lineupsDeck(BuildContext context, Json? lineups, Json ev, Color hc, Color ac) {
    final c = context.nx;
    final home = lineups?.list('home') ?? const <Json>[];
    final away = lineups?.list('away') ?? const <Json>[];
    if (home.isEmpty && away.isEmpty) return Text('Lineups will appear here once announced.', style: NxText.muted(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (home.isNotEmpty) _squadList(ev.text('home_team'), home, hc, c),
        if (away.isNotEmpty) ...[
          const SizedBox(height: 16),
          _squadList(ev.text('away_team'), away, ac, c),
        ],
      ],
    );
  }

  Widget _squadList(String team, List<Json> players, Color accent, dynamic c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(team.toUpperCase(), style: NxText.sans(size: 10.5, weight: FontWeight.w800, color: accent)),
      const SizedBox(height: 6),
      for (final p in players)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line as Color))),
          child: Row(
            children: [
              SizedBox(width: 24, child: Text(p.str('jersey') ?? '—', style: NxText.mono(size: 11.5, weight: FontWeight.w800, color: accent))),
              Expanded(child: Text(p.text('name'), style: NxText.sans(size: 13, color: c.ink as Color))),
              if ((p.str('position') ?? '').isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: c.tint2 as Color, borderRadius: BorderRadius.circular(5)),
                  child: Text(p.text('position'), style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.ink3 as Color)),
                ),
            ],
          ),
        ),
    ],
  );

  Widget _tableDeck(BuildContext context, Json? table, Color hc, String? sportSlug) {
    final c = context.nx;
    final rows = table?.list('rows') ?? const <Json>[];
    if (rows.isEmpty) return Text('No league standings available for this competition yet.', style: NxText.muted(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${table?.text('league_name') ?? 'Table'} · As it stands'.toUpperCase(), style: NxText.sans(size: 10, weight: FontWeight.w800, color: c.acc)),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              SizedBox(width: 24, child: Text('#', textAlign: TextAlign.center, style: NxText.mono(size: 9.5, color: c.ink3))),
              const SizedBox(width: 30),
              Expanded(child: Text('TEAM', style: NxText.mono(size: 9.5, color: c.ink3))),
              SizedBox(width: 28, child: Text('P', textAlign: TextAlign.right, style: NxText.mono(size: 9.5, color: c.ink3))),
              SizedBox(width: 34, child: Text('PTS', textAlign: TextAlign.right, style: NxText.mono(size: 9.5, color: c.ink3))),
            ],
          ),
        ),
        for (var i = 0; i < rows.length; i++)
          _tableDeckRow(context, rows[i], i, hc, sportSlug, c),
      ],
    );
  }

  Widget _tableDeckRow(BuildContext context, Json r, int idx, Color hc, String? sportSlug, NexusColors c) {
    final delta = r.integer('rank_delta') ?? 0;
    final isTop4 = idx < 4;
    final focused = r.flag('is_focused');
    final badge = r.str('badge_url');
    final team = r.text('team');
    final q = sportSlug != null && sportSlug.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sportSlug)}' : '';

    return GestureDetector(
      onTap: () => context.push('/sports/teams/${Uri.encodeComponent(team)}$q'),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
      decoration: BoxDecoration(
        color: focused ? hc.withValues(alpha: 0.14) : Colors.transparent,
        border: Border(
          bottom: BorderSide(color: c.line),
          left: BorderSide(color: isTop4 ? c.acc : Colors.transparent, width: 3),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '${r.integer('rank') ?? (idx + 1)}',
              textAlign: TextAlign.center,
              style: NxText.mono(size: 12, weight: isTop4 || focused ? FontWeight.w800 : FontWeight.w500, color: isTop4 || focused ? c.ink : c.ink2),
            ),
          ),
          SizedBox(
            width: 26,
            child: delta > 0
                ? Text('▲$delta', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF6FD39A)))
                : delta < 0
                    ? Text('▼${delta.abs()}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFF08A7E)))
                    : const SizedBox.shrink(),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 22,
            height: 22,
            child: badge != null
                ? NxImage(url: sizedImage(badge, ImageSize.tiny), fit: BoxFit.contain)
                : Center(
                    child: Text(
                      team.trim().isEmpty ? '—' : team.trim()[0].toUpperCase(),
                      style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.ink3),
                    ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              team,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NxText.sans(size: 13.5, weight: focused ? FontWeight.w700 : FontWeight.w500, color: c.ink),
            ),
          ),
          if (r.flag('is_live'))
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: c.acc.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
              child: Text(r.text('live_score'), style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            ),
          SizedBox(width: 28, child: Text('${r.integer('played') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 12, color: c.ink2))),
          SizedBox(width: 34, child: Text('${r.integer('points') ?? 0}', textAlign: TextAlign.right, style: NxText.mono(size: 13, weight: FontWeight.w800, color: c.ink))),
        ],
      ),
    ),
    );
  }

  Widget _matchSheet(BuildContext context, Json ev, Json? statsData) {
    final c = context.nx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('VENUE', style: NxText.sans(size: 9.5, weight: FontWeight.w800, color: c.acc)),
        Text(statsData?.str('venue') ?? ev.str('venue') ?? 'Venue TBC', style: NxText.serif(size: 30, color: c.ink)),
        const SizedBox(height: 12),
        _sheetRow('Referee', statsData?.str('referee') ?? 'Awaiting feed', statsData?.str('referee') == null, c),
        _sheetRow('Attendance', statsData?.integer('attendance')?.toString() ?? 'Awaiting feed', statsData?.integer('attendance') == null, c),
        _sheetRow('Competition', ev.str('league_name') ?? ev.text('sport_slug'), false, c),
      ],
    );
  }

  Widget _sheetRow(String label, String val, bool muted, dynamic c) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line as Color))),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label.toUpperCase(), style: NxText.sans(size: 10.5, color: c.ink3 as Color)),
        Text(val, style: NxText.sans(size: 13, weight: muted ? FontWeight.w400 : FontWeight.w600, color: (muted ? c.ink4 : c.ink) as Color)),
      ],
    ),
  );

  Widget _alsoLiveCard(BuildContext context, Json o) {
    final c = context.nx;
    return GestureDetector(
      onTap: () => setState(() {
        _focusedId = o.integer('id');
        _tab = 'stats';
      }),
      child: Container(
        width: 220,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.md), border: Border.all(color: c.line)),
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(o.str('league_name') ?? o.text('sport_slug'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 10.5, color: c.ink3))),
                        Text(o.str('live_clock') ?? 'LIVE', style: NxText.mono(size: 10.5, weight: FontWeight.w700, color: c.acc)),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text('${o.text('home_team')} vs ${o.text('away_team')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: c.ink))),
                        Text(_score(o), style: NxText.mono(size: 13, weight: FontWeight.w800, color: c.acc)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            LinearProgressIndicator(value: _progressPct(o), minHeight: 2.5, backgroundColor: c.tint, color: c.acc),
          ],
        ),
      ),
    );
  }

  Widget _railEmpty(BuildContext context, Json? nextUp) {
    final c = context.nx;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: c.surface.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(NxRadius.lg), border: Border.all(color: c.lineStrong)),
      child: Column(
        children: [
          _PulseDot(color: c.acc, size: 10),
          const SizedBox(height: 8),
          Text('No other live matches', style: NxText.sans(size: 13.5, weight: FontWeight.w700, color: c.ink)),
          Text("You're watching the only fixture in play right now.", textAlign: TextAlign.center, style: NxText.sans(size: 12, color: c.ink3)),
          if (nextUp != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(NxRadius.sm), border: Border.all(color: c.line)),
              child: Text(
                'NEXT · ${_countdown(nextUp.str('starts_at'))} · ${_hasTeams(nextUp) ? "${nextUp.text('home_team')} vs ${nextUp.text('away_team')}" : nextUp.text('name')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NxText.mono(size: 10.5, weight: FontWeight.w700, color: c.acc),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _upcomingView(BuildContext context, List<Json> upcoming) {
    final c = context.nx;
    if (upcoming.isEmpty) return Text('Upcoming fixtures will appear here after the next sync.', style: NxText.muted(context));
    final first = upcoming.first;
    final rest = upcoming.skip(1).toList();
    final firstIsTourney = !_hasTeams(first);
    final firstId = first.integer('id');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: firstId != null && firstId > 0 ? () => context.push('/sports/events/$firstId') : null,
          child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.surface,
            gradient: firstIsTourney
                ? RadialGradient(
                    center: const Alignment(0, -1.2),
                    radius: 1.3,
                    colors: [_tourneyGold.withValues(alpha: 0.16), Colors.transparent],
                  )
                : null,
            borderRadius: BorderRadius.circular(NxRadius.xl),
            border: Border.all(color: (firstIsTourney ? _tourneyGold : c.acc).withValues(alpha: 0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        _leagueBadge(
                          url: first.str('league_badge_url'),
                          label: first.str('league_name') ?? first.text('sport_slug'),
                          gold: firstIsTourney,
                          c: c,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            first.str('league_name') ?? first.text('sport_slug'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: NxText.sans(size: 11.5, color: c.ink3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (firstIsTourney)
                    _typeTag('TOURNAMENT')
                  else
                    Text(_countdown(first.str('starts_at')), style: NxText.mono(size: 11, weight: FontWeight.w700, color: c.acc)),
                ],
              ),
              const SizedBox(height: 16),
              if (firstIsTourney)
                Row(
                  children: [
                    _leagueBadge(
                      url: first.str('league_badge_url'),
                      label: first.str('league_name') ?? first.text('sport_slug'),
                      gold: true,
                      size: 56,
                      c: c,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(first.text('name'), style: NxText.serif(size: 26, color: c.ink)),
                          const SizedBox(height: 3),
                          Text(_eventSubtitle(first), style: NxText.sans(size: 12.5, color: c.ink2)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(_countdown(first.str('starts_at')), style: NxText.mono(size: 13, weight: FontWeight.w700, color: _tourneyGold)),
                              const SizedBox(width: 10),
                              Text(_kickoffLabel(first.str('starts_at')), style: NxText.mono(size: 11, color: c.ink3)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _posterSide(first.str('home_badge_url'), first.text('home_team'), c, size: 46)),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, left: 6, right: 6),
                      child: Text('vs', style: NxText.serif(size: 28, color: c.acc)),
                    ),
                    Expanded(child: _posterSide(first.str('away_badge_url'), first.text('away_team'), c, size: 46)),
                  ],
                ),
                const SizedBox(height: 12),
                Center(child: Text(_kickoffLabel(first.str('starts_at')), style: NxText.mono(size: 11, color: c.ink3))),
              ],
            ],
          ),
        ),
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final u in rest) _upcomingPosterCard(context, u),
        ],
      ],
    );
  }

  Widget _upcomingPosterCard(BuildContext context, Json u) {
    final c = context.nx;
    final isTourney = !_hasTeams(u);
    final hc = isTourney ? _tourneyGold : _teamColor(u.str('home_team'), home: true);
    final ac = isTourney ? _tourneyGold : _teamColor(u.str('away_team'), home: false);
    final accent = isTourney ? _tourneyGold : c.acc;
    final leagueLabel = u.str('league_name') ?? u.text('sport_slug');
    final eventId = u.integer('id');
    return GestureDetector(
      onTap: eventId == null ? null : () => context.push('/sports/events/$eventId'),
      child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
      decoration: BoxDecoration(
        color: c.surface,
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [hc.withValues(alpha: 0.16), c.surface, ac.withValues(alpha: 0.16)],
        ),
        borderRadius: BorderRadius.circular(NxRadius.lg),
        border: Border.all(color: (isTourney ? _tourneyGold : hc).withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    _leagueBadge(url: u.str('league_badge_url'), label: leagueLabel, gold: isTourney, c: c),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        leagueLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: NxText.sans(size: 10.5, weight: FontWeight.w600, color: c.ink3),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(_countdown(u.str('starts_at')), style: NxText.mono(size: 11, weight: FontWeight.w700, color: accent)),
            ],
          ),
          const SizedBox(height: 14),
          if (isTourney)
            Column(
              children: [
                _leagueBadge(url: u.str('league_badge_url'), label: leagueLabel, gold: true, size: 42, c: c),
                const SizedBox(height: 8),
                Text(
                  u.text('name'),
                  textAlign: TextAlign.center,
                  style: NxText.serif(size: 21, color: c.ink),
                ),
                const SizedBox(height: 3),
                Text(
                  _eventSubtitle(u),
                  textAlign: TextAlign.center,
                  style: NxText.sans(size: 12, color: c.ink3),
                ),
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _posterSide(u.str('home_badge_url'), u.text('home_team'), c)),
                Padding(
                  padding: const EdgeInsets.only(top: 7, left: 6, right: 6),
                  child: Text('vs', style: NxText.serif(size: 22, color: c.acc)),
                ),
                Expanded(child: _posterSide(u.str('away_badge_url'), u.text('away_team'), c)),
              ],
            ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_kickoffLabel(u.str('starts_at')), style: NxText.mono(size: 11, color: c.ink3)),
                if (isTourney) _typeTag('TOURNAMENT'),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _posterSide(String? img, String name, dynamic c, {double size = 38}) {
    final abbr = name.trim().isEmpty ? '—' : name.trim().substring(0, math.min(3, name.trim().length)).toUpperCase();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: Center(
            child: img != null
                ? NxImage(url: img, fit: BoxFit.contain)
                : Text(abbr, style: NxText.mono(size: 13, weight: FontWeight.w800, color: _teamColor(name, home: true))),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          name,
          textAlign: TextAlign.center,
          style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink as Color),
        ),
      ],
    );
  }

  Widget _typeTag(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: _tourneyGold.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: _tourneyGold.withValues(alpha: 0.3)),
    ),
    child: Text(label, style: NxText.mono(size: 9, weight: FontWeight.w700, color: _tourneyGold)),
  );

  double _pct(double h, double a) {
    final tot = h + a;
    if (tot <= 0) return 0.5;
    return (h / tot).clamp(0.06, 0.94);
  }

  Widget _dualBar(double h, double a, Color hc, Color ac) {
    final pct = _pct(h, a);
    return SizedBox(
      height: 7,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Row(
          children: [
            Flexible(flex: (pct * 100).round(), child: Container(color: hc)),
            const SizedBox(width: 2),
            Flexible(flex: ((1 - pct) * 100).round(), child: Container(color: ac)),
          ],
        ),
      ),
    );
  }
}

class _TickerRail extends StatelessWidget {
  const _TickerRail({required this.live, required this.upcoming, required this.onSelectLive});

  final List<Json> live;
  final List<Json> upcoming;
  final ValueChanged<int> onSelectLive;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
      child: SizedBox(
        height: 28,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(color: c.acc.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
              child: Row(
                children: [
                  _PulseDot(color: c.acc, size: 5),
                  const SizedBox(width: 5),
                  Text('ON AIR', style: NxText.mono(size: 9.5, weight: FontWeight.w800, color: c.acc)),
                ],
              ),
            ),
            for (final e in live)
              GestureDetector(
                onTap: () => onSelectLive(e.integer('id') ?? 0),
                child: _chip(
                  badge: 'LIVE',
                  badgeColor: c.acc,
                  badgeInk: c.amb,
                  home: e.text('home_team'),
                  away: e.text('away_team'),
                  homeImg: e.str('home_badge_url'),
                  awayImg: e.str('away_badge_url'),
                  mid: _score(e),
                  tail: e.str('live_clock') ?? 'LIVE',
                  c: c,
                  live: true,
                ),
              ),
            for (final u in upcoming)
              _hasTeams(u)
                  ? _chip(
                      badge: 'NEXT',
                      badgeColor: const Color(0x33F2C46B),
                      badgeInk: const Color(0xFFF2C46B),
                      home: u.text('home_team'),
                      away: u.text('away_team'),
                      homeImg: u.str('home_badge_url'),
                      awayImg: u.str('away_badge_url'),
                      mid: 'vs',
                      tail: _countdown(u.str('starts_at')),
                      c: c,
                      live: false,
                    )
                  : _tourneyChip(
                      title: u.text('name'),
                      img: u.str('league_badge_url'),
                      leagueLabel: u.str('league_name') ?? u.text('sport_slug'),
                      tail: _countdown(u.str('starts_at')),
                      c: c,
                    ),
          ],
        ),
      ),
    );
  }

  Widget _tourneyChip({
    required String title,
    required String? img,
    required String leagueLabel,
    required String tail,
    required dynamic c,
  }) => Container(
    margin: const EdgeInsets.only(right: 8),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: _tourneyGold.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: _tourneyGold.withValues(alpha: 0.34)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(color: _tourneyGold.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
          child: Text('EVENT', style: NxText.mono(size: 8.5, weight: FontWeight.w800, color: _tourneyGold)),
        ),
        const SizedBox(width: 6),
        _leagueBadge(url: img, label: leagueLabel, gold: true, size: 16, c: c),
        const SizedBox(width: 5),
        Text(title, style: NxText.sans(size: 11, weight: FontWeight.w700, color: c.ink as Color)),
        const SizedBox(width: 6),
        Text(tail, style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: _tourneyGold)),
      ],
    ),
  );

  Widget _chip({
    required String badge,
    required Color badgeColor,
    required Color badgeInk,
    required String home,
    required String away,
    required String? homeImg,
    required String? awayImg,
    required String mid,
    required String tail,
    required dynamic c,
    required bool live,
  }) => Container(
    margin: const EdgeInsets.only(right: 8),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: live ? (c.acc as Color).withValues(alpha: 0.1) : c.surface as Color,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: live ? (c.acc as Color).withValues(alpha: 0.36) : c.line as Color),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(999)),
          child: Text(badge, style: NxText.mono(size: 8.5, weight: FontWeight.w800, color: badgeInk)),
        ),
        const SizedBox(width: 6),
        if (homeImg != null) Padding(padding: const EdgeInsets.only(right: 4), child: SizedBox(width: 15, height: 15, child: NxImage(url: homeImg, fit: BoxFit.contain))),
        Text(home, style: NxText.sans(size: 11, weight: FontWeight.w700, color: c.ink as Color)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: Text(mid, style: NxText.mono(size: 10.5, weight: FontWeight.w700, color: live ? c.acc as Color : c.ink3 as Color))),
        Text(away, style: NxText.sans(size: 11, weight: FontWeight.w700, color: c.ink as Color)),
        if (awayImg != null) Padding(padding: const EdgeInsets.only(left: 4), child: SizedBox(width: 15, height: 15, child: NxImage(url: awayImg, fit: BoxFit.contain))),
        const SizedBox(width: 6),
        Text(tail, style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: live ? c.acc as Color : const Color(0xFFF2C46B))),
      ],
    ),
  );
}

class _TugRing extends StatelessWidget {
  const _TugRing({
    required this.label,
    required this.homePct,
    required this.homeVal,
    required this.awayVal,
    required this.homeColor,
    required this.awayColor,
  });

  final String label;
  final double homePct;
  final String homeVal;
  final String awayVal;
  final Color homeColor;
  final Color awayColor;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 112,
        height: 112,
        child: CustomPaint(
          painter: _RingPainter(homePct, homeColor, awayColor),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                label.toUpperCase(),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: NxText.sans(size: 9, weight: FontWeight.w800, color: context.nx.ink2),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(homeVal, style: NxText.mono(size: 13, weight: FontWeight.w800, color: homeColor)),
          Text(' · ', style: NxText.sans(size: 12, color: context.nx.ink3)),
          Text(awayVal, style: NxText.mono(size: 13, weight: FontWeight.w800, color: awayColor)),
        ],
      ),
    ],
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.pct, this.homeColor, this.awayColor);

  final double pct;
  final Color homeColor;
  final Color awayColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 7;
    final bg = Paint()
      ..color = awayColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    final fg = Paint()
      ..color = homeColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7;
    canvas.drawCircle(center, radius, bg);
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, math.pi * 2 * pct, false, fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.pct != pct;
}

class _PitchWatermarkPainter extends CustomPainter {
  const _PitchWatermarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x14E9FBF8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final cx = size.width / 2;
    canvas
      ..drawLine(Offset(cx, 0), Offset(cx, size.height), p)
      ..drawCircle(Offset(cx, size.height * 0.42), 54, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color, this.size = 7});

  final Color color;
  final double size;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ctrl,
    builder: (_, _) => Opacity(
      opacity: 0.4 + _ctrl.value * 0.6,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    ),
  );
}
