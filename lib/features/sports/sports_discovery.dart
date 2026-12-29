import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/native/open_external.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/sports/sport_widgets.dart';
import 'package:nexus_mobile/features/sports/sports.dart';
import 'package:nexus_mobile/features/sports/sports_reminders.dart';

final sportsFavoritesProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final raw = await ref.watch(apiClientProvider).get('/sports/favorites');
  if (raw is Map) {
    final j = asJson(raw);
    return j.list('data');
  }
  return asJsonList(raw);
});

final sportsSearchProvider = FutureProvider.autoDispose.family<Json, String>((ref, q) async {
  final clean = q.trim();
  if (clean.length < 2) return const <String, dynamic>{};
  final raw = asJson(await ref.watch(apiClientProvider).get('/sports/search', query: {'q': clean}));
  return raw.obj('data') ?? const <String, dynamic>{};
});

class SportsFilterState {
  const SportsFilterState({
    this.league = '',
    this.window = 'all',
    this.status = 'all',
    this.favoritesOnly = false,
    this.groupByLeague = false,
  });

  final String league;
  final String window; // all | today | week | month
  final String status; // all | upcoming | results
  final bool favoritesOnly;
  final bool groupByLeague;

  int get activeCount =>
      (league.isNotEmpty ? 1 : 0) +
      (window != 'all' ? 1 : 0) +
      (status != 'all' ? 1 : 0) +
      (favoritesOnly ? 1 : 0) +
      (groupByLeague ? 1 : 0);

  SportsFilterState copyWith({
    String? league,
    String? window,
    String? status,
    bool? favoritesOnly,
    bool? groupByLeague,
  }) =>
      SportsFilterState(
        league: league ?? this.league,
        window: window ?? this.window,
        status: status ?? this.status,
        favoritesOnly: favoritesOnly ?? this.favoritesOnly,
        groupByLeague: groupByLeague ?? this.groupByLeague,
      );
}

/// Sleek single-bar global search wired to GET /sports/search?q=.
class SportsGlobalSearchBar extends ConsumerStatefulWidget {
  const SportsGlobalSearchBar({super.key});

  @override
  ConsumerState<SportsGlobalSearchBar> createState() => _SportsGlobalSearchBarState();
}

class _SportsGlobalSearchBarState extends ConsumerState<SportsGlobalSearchBar> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 240), () {
      if (mounted) setState(() => _query = v.trim());
    });
  }

  void _clear() {
    _debounce?.cancel();
    _ctrl.clear();
    setState(() => _query = '');
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final searching = _query.length >= 2;
    final results = searching ? ref.watch(sportsSearchProvider(_query)) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _ctrl,
          builder: (context, value, _) => TextField(
            controller: _ctrl,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            style: NxText.sans(size: 14, color: c.ink),
            decoration: InputDecoration(
              hintText: 'Search teams, leagues or matches…',
              hintStyle: NxText.sans(size: 14, color: c.ink3),
              prefixIcon: Icon(LucideIcons.search, size: 17, color: c.ink3),
              suffixIcon: value.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(LucideIcons.x, size: 16, color: c.ink3),
                      onPressed: _clear,
                    )
                  : null,
              filled: true,
              fillColor: c.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(NxRadius.pill),
                borderSide: BorderSide(color: c.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(NxRadius.pill),
                borderSide: BorderSide(color: c.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(NxRadius.pill),
                borderSide: BorderSide(color: c.acc.withValues(alpha: 0.55)),
              ),
            ),
          ),
        ),
        if (searching && results != null)
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(NxRadius.lg),
                border: Border.all(color: c.line),
              ),
              child: results.when(
                loading: () => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text('Searching…', style: NxText.sans(size: 12.5, color: c.ink3)),
                  ),
                ),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text('Search unavailable right now.', style: NxText.sans(size: 12.5, color: c.ink3)),
                ),
                data: (data) {
                  final leagues = data.list('leagues');
                  final teams = data.list('teams');
                  final events = data.list('events');
                  if (leagues.isEmpty && teams.isEmpty && events.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text('No matches for "$_query".', style: NxText.sans(size: 13, color: c.ink3)),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (teams.isNotEmpty) ...[
                        _groupLabel('TEAMS', c),
                        for (final t in teams.take(5))
                          _searchRow(
                            badge: t.str('badge_url'),
                            title: t.text('name'),
                            subtitle: [t.str('league_name'), t.str('sport_slug')].whereType<String>().join(' · '),
                            c: c,
                            onTap: () {
                              final sport = t.str('sport_slug');
                              final q = sport != null && sport.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sport)}' : '';
                              _clear();
                              context.push('/sports/teams/${Uri.encodeComponent(t.text('name'))}$q');
                            },
                          ),
                      ],
                      if (leagues.isNotEmpty) ...[
                        if (teams.isNotEmpty) const SizedBox(height: 8),
                        _groupLabel('COMPETITIONS', c),
                        for (final l in leagues.take(5))
                          _searchRow(
                            badge: l.str('badge_url'),
                            title: l.text('name'),
                            subtitle: l.text('sport_slug'),
                            c: c,
                            onTap: () {
                              final id = l.integer('id');
                              _clear();
                              if (id != null && id > 0) context.push('/sports/leagues/$id');
                            },
                          ),
                      ],
                      if (events.isNotEmpty) ...[
                        if (teams.isNotEmpty || leagues.isNotEmpty) const SizedBox(height: 8),
                        _groupLabel('MATCHES', c),
                        for (final e in events.take(5))
                          _searchRow(
                            badge: e.str('home_badge_url') ?? e.str('league_badge_url'),
                            title: e.str('home_team') != null && e.str('away_team') != null
                                ? '${e.text('home_team')} vs ${e.text('away_team')}'
                                : e.text('name'),
                            subtitle: [e.str('event_date'), e.str('league_name')].whereType<String>().join(' · '),
                            c: c,
                            onTap: () {
                              final id = e.integer('id');
                              _clear();
                              if (id != null && id > 0) context.push('/sports/events/$id');
                            },
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _groupLabel(String text, NexusColors c) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Text(text, style: NxText.mono(size: 9.5, weight: FontWeight.w800, color: c.acc)),
      );

  Widget _searchRow({
    required String? badge,
    required String title,
    required String subtitle,
    required NexusColors c,
    required VoidCallback onTap,
  }) {
    final url = sizedImage(badge, ImageSize.tiny);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: url != null
                  ? NxImage(url: url, fit: BoxFit.contain)
                  : Icon(LucideIcons.shield, size: 15, color: c.ink3),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink)),
                  if (subtitle.isNotEmpty)
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 11, color: c.ink3)),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 15, color: c.ink3),
          ],
        ),
      ),
    );
  }
}

final sportsFollowingFeedProvider = FutureProvider.autoDispose<({List<Json> upcoming, List<Json> recent, List<Json> news})>((ref) async {
  final raw = asJson(await ref.watch(apiClientProvider).get('/sports/following/feed'));
  final data = raw.obj('data') ?? raw;
  final live = data.list('live');
  final upcoming = data.list('upcoming');
  final recent = data.list('recent');
  final news = data.list('news');

  // Keep local kickoff reminders synced with followed fixtures.
  unawaited(ref.read(sportsRemindersProvider).sync(upcomingOverride: upcoming));

  return (
    upcoming: [...live, ...upcoming].take(25).toList(),
    recent: recent.take(25).toList(),
    news: news.take(12).toList(),
  );
});

class _KickoffRemindersCard extends ConsumerWidget {
  const _KickoffRemindersCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.nx;
    final prefs = ref.watch(sportsReminderPrefsProvider).value ?? const SportsReminderPrefs();
    final leadLabel = prefs.leadMinutes == 60 ? '1h' : '${prefs.leadMinutes}m';

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: c.line),
          bottom: BorderSide(color: c.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                prefs.enabled ? LucideIcons.bellRing : LucideIcons.bell,
                size: 15,
                color: prefs.enabled ? c.acc : c.ink3,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kickoff reminders',
                      style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
                    ),
                    Text(
                      prefs.enabled
                          ? 'Alerting $leadLabel before followed kickoffs'
                          : 'On-device alerts for followed matches',
                      style: NxText.sans(size: 11.5, color: c.ink3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ref.read(sportsReminderPrefsProvider.notifier).setEnabled(!prefs.enabled),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: 38,
                  height: 22,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: prefs.enabled ? c.acc : c.tint2,
                    border: Border.all(color: prefs.enabled ? c.acc : c.line),
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    alignment: prefs.enabled ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: prefs.enabled ? c.amb : c.ink2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: prefs.enabled
                ? Padding(
                    padding: const EdgeInsets.only(top: 10, left: 25),
                    child: Row(
                      children: [
                        for (final m in const [15, 30, 60]) ...[
                          GestureDetector(
                            onTap: () => ref.read(sportsReminderPrefsProvider.notifier).setLeadMinutes(m),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: prefs.leadMinutes == m
                                    ? c.acc.withValues(alpha: 0.16)
                                    : Colors.transparent,
                                border: Border.all(
                                  color: prefs.leadMinutes == m ? c.acc : c.line,
                                ),
                              ),
                              child: Text(
                                m == 60 ? '1h before' : '${m}m before',
                                style: NxText.mono(
                                  size: 11,
                                  weight: FontWeight.w600,
                                  color: prefs.leadMinutes == m ? c.acc : c.ink3,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Minimalist "Following" panel listing starred teams, competitions & merged fixture feed.
class SportsFollowingSection extends ConsumerWidget {
  const SportsFollowingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.nx;
    final favs = ref.watch(sportsFavoritesProvider);
    final feed = ref.watch(sportsFollowingFeedProvider);

    return favs.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('Could not load favourites.', style: NxText.sans(size: 13, color: c.ink3)),
      ),
      data: (list) {
        final teams = list.where((f) => f.text('kind') == 'team').toList();
        final leagues = list.where((f) => f.text('kind') == 'league').toList();

        if (teams.isEmpty && leagues.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: 12),
            child: NxEmptyState(
              icon: LucideIcons.star,
              title: 'Nothing followed yet',
              body: 'Star teams or competitions across any sport to pin them here for quick access.',
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _KickoffRemindersCard(),
            const SizedBox(height: 16),
            if (teams.isNotEmpty) ...[
              const NxSectionHeader('Followed teams', top: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in teams)
                    GestureDetector(
                      onTap: () {
                        final sport = t.str('sport_slug');
                        final name = t.text('name');
                        final q = sport != null && sport.isNotEmpty ? '?sport=${Uri.encodeQueryComponent(sport)}' : '';
                        context.push('/sports/teams/${Uri.encodeComponent(name)}$q');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(NxRadius.pill),
                          border: Border.all(color: c.line),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (t.str('badge_url') != null)
                              SizedBox(width: 18, height: 18, child: NxImage(url: sizedImage(t.str('badge_url'), ImageSize.tiny), fit: BoxFit.contain))
                            else
                              Icon(LucideIcons.star, size: 13, color: c.acc),
                            const SizedBox(width: 7),
                            Text(t.text('name'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (leagues.isNotEmpty) ...[
              const NxSectionHeader('Followed competitions', top: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in leagues)
                    GestureDetector(
                      onTap: () {
                        final sport = l.str('sport_slug');
                        if (sport != null && sport.isNotEmpty) context.go('/sports/$sport');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(NxRadius.pill),
                          border: Border.all(color: c.line),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (l.str('badge_url') != null)
                              SizedBox(width: 18, height: 18, child: NxImage(url: sizedImage(l.str('badge_url'), ImageSize.tiny), fit: BoxFit.contain))
                            else
                              Icon(LucideIcons.trophy, size: 13, color: c.acc),
                            const SizedBox(width: 7),
                            Text(l.text('name'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            feed.when(
              loading: () => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const NxSectionHeader('Latest news', top: 20),
                  for (var i = 0; i < 4; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                NxSkeleton(width: 44, height: 9),
                                SizedBox(height: 8),
                                NxSkeleton(height: 13),
                                SizedBox(height: 6),
                                NxSkeleton(width: 190, height: 13),
                                SizedBox(height: 8),
                                NxSkeleton(width: 150, height: 10),
                              ],
                            ),
                          ),
                          SizedBox(width: 12),
                          NxSkeleton(width: 92, height: 70, radius: 10),
                        ],
                      ),
                    ),
                ],
              ),
              error: (_, _) => const SizedBox.shrink(),
              data: (f) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (f.upcoming.isNotEmpty) ...[
                    const NxSectionHeader('Your upcoming', top: 20),
                    for (final (i, e) in f.upcoming.indexed) SportsEventRow(event: e, first: i == 0),
                  ],
                  if (f.recent.isNotEmpty) ...[
                    const NxSectionHeader('Your recent results', top: 20),
                    for (final (i, e) in f.recent.indexed) SportsEventRow(event: e, first: i == 0),
                  ],
                  if (f.news.isNotEmpty) ...[
                    const NxSectionHeader('Latest news', top: 20),
                    for (final n in f.news) SportsNewsRow(article: n),
                  ],
                  if (f.upcoming.isEmpty && f.recent.isEmpty && f.news.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text('No upcoming fixtures or recent results for your followed teams yet.', style: NxText.sans(size: 13, color: c.ink3)),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Shared editorial news row with optional thumbnail (shown only when available).
class SportsNewsRow extends StatelessWidget {
  const SportsNewsRow({required this.article, super.key});

  final Json article;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final img = article.str('image_url');
    final hasImg = img != null && img.isNotEmpty;
    final url = article.str('url');
    final desc = article.str('description');
    final source = article.str('source') ?? 'ESPN';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: (url != null && url.isNotEmpty) ? () => openInAppBrowser(url) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.toUpperCase(),
                    style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    article.text('headline'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: NxText.sans(size: 14, weight: FontWeight.w600, color: c.ink, height: 1.25),
                  ),
                  if (desc != null && desc.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: NxText.sans(size: 12, color: c.ink3, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
            if (hasImg) ...[
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 92,
                  height: 70,
                  child: NxImage(url: img, fit: BoxFit.cover),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens a minimalist bottom sheet for competition, date window, status, favourites, and grouping.
Future<SportsFilterState?> showSportsFilterSheet(
  BuildContext context, {
  required SportsFilterState current,
  required List<String> leagueNames,
  Map<String, String?> leagueBadges = const {},
}) {
  return showModalBottomSheet<SportsFilterState>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nx.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _FilterSheetBody(
      initial: current,
      leagueNames: leagueNames,
      leagueBadges: leagueBadges,
    ),
  );
}

class _FilterSheetBody extends StatefulWidget {
  const _FilterSheetBody({
    required this.initial,
    required this.leagueNames,
    this.leagueBadges = const {},
  });

  final SportsFilterState initial;
  final List<String> leagueNames;
  final Map<String, String?> leagueBadges;

  @override
  State<_FilterSheetBody> createState() => _FilterSheetBodyState();
}

class _FilterSheetBodyState extends State<_FilterSheetBody> {
  late SportsFilterState _state = widget.initial;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;

    Widget chip(String label, bool active, VoidCallback onTap, {String? badgeUrl}) => GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.fromLTRB(badgeUrl != null ? 7 : 12, badgeUrl != null ? 5 : 7, 12, badgeUrl != null ? 5 : 7),
            decoration: BoxDecoration(
              color: active ? c.acc.withValues(alpha: 0.16) : c.tint,
              borderRadius: BorderRadius.circular(NxRadius.pill),
              border: Border.all(color: active ? c.acc : c.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badgeUrl != null) ...[
                  TeamBadge(url: badgeUrl, label: label, size: 16),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: active ? c.acc : c.ink2),
                ),
              ],
            ),
          ),
        );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: c.lineStrong, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Filters & sort', style: NxText.serif(size: 24, color: c.ink)),
                TextButton(
                  onPressed: () => setState(() => _state = const SportsFilterState()),
                  child: Text('Reset', style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink3)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('DATE WINDOW', style: NxText.mono(size: 10, color: c.ink3)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, l) in [('all', 'All'), ('today', 'Today'), ('week', '7 days'), ('month', '30 days')])
                  chip(l, _state.window == k, () => setState(() => _state = _state.copyWith(window: k))),
              ],
            ),
            const SizedBox(height: 16),
            Text('SHOW', style: NxText.mono(size: 10, color: c.ink3)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, l) in [('all', 'All'), ('upcoming', 'Upcoming'), ('results', 'Results')])
                  chip(l, _state.status == k, () => setState(() => _state = _state.copyWith(status: k))),
              ],
            ),
            if (widget.leagueNames.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('COMPETITION', style: NxText.mono(size: 10, color: c.ink3)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  chip('All', _state.league.isEmpty, () => setState(() => _state = _state.copyWith(league: ''))),
                  for (final name in widget.leagueNames)
                    chip(
                      name,
                      _state.league == name,
                      () => setState(() => _state = _state.copyWith(league: name)),
                      badgeUrl: widget.leagueBadges[name],
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                chip(
                  'Favourites only',
                  _state.favoritesOnly,
                  () => setState(() => _state = _state.copyWith(favoritesOnly: !_state.favoritesOnly)),
                ),
                chip(
                  'Group by competition',
                  _state.groupByLeague,
                  () => setState(() => _state = _state.copyWith(groupByLeague: !_state.groupByLeague)),
                ),
              ],
            ),
            const SizedBox(height: 22),
            NxButton('Apply', onPressed: () => Navigator.of(context).pop(_state)),
          ],
        ),
      ),
    );
  }
}
