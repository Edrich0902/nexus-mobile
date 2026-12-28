import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

final teamDetailProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, slug) async => asJson(await ref.watch(apiClientProvider).get('/sports/teams/${Uri.encodeComponent(slug)}')).obj('data') ?? const <String, dynamic>{},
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
  const TeamScreen({required this.slug, super.key});

  final String slug;

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen> {
  String _tab = 'fixtures';

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(teamDetailProvider(widget.slug));

    return async.when(
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
      error: (e, _) => NxErrorState(error: e, onRetry: () => ref.invalidate(teamDetailProvider(widget.slug))),
      data: (data) {
        final profile = data.obj('profile') ?? const <String, dynamic>{};
        final vitals = profile.obj('vitals');
        final playerStats = data.list('player_stats');
        final standings = data.list('standings');
        final primary = standings.firstOrNull;
        final form = data.list('form');
        final upcoming = data.list('upcoming');
        final results = data.list('results');
        final roster = data.list('roster');
        final accent = _clubAccent(profile.text('name'), c.acc);

        final tabs = <String, String>{
          if (playerStats.isNotEmpty) 'stats': 'Stats',
          'fixtures': 'Fixtures',
          'results': 'Results',
          if (roster.isNotEmpty) 'roster': 'Squad',
          'about': 'About',
        };
        final activeTab = tabs.containsKey(_tab)
            ? _tab
            : (playerStats.isNotEmpty ? 'stats' : 'fixtures');

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 52),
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
            const SizedBox(height: 12),

            // Atmospheric Club Poster Hero
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(NxRadius.xl),
                border: Border.all(color: accent.withValues(alpha: 0.28)),
                gradient: RadialGradient(
                  center: const Alignment(-0.75, -1.1),
                  radius: 1.5,
                  colors: [accent.withValues(alpha: 0.26), c.surface],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.amb.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: accent.withValues(alpha: 0.3)),
                          ),
                          child: profile.str('badge_url') != null
                              ? NxImage(url: profile.str('badge_url'), fit: BoxFit.contain)
                              : Center(
                                  child: Text(
                                    profile.text('name').trim().isEmpty ? '—' : profile.text('name').trim()[0].toUpperCase(),
                                    style: NxText.mono(size: 20, weight: FontWeight.w800, color: accent),
                                  ),
                                ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${profile.text('kind').toUpperCase()} · ${profile.text('sport_slug').toUpperCase()}', style: NxText.mono(size: 10, weight: FontWeight.w800, color: accent)),
                              Text(profile.text('name'), style: NxText.serif(size: 32, color: c.ink, height: 1.05)),
                              Text(
                                [profile.str('stadium'), profile.str('country'), profile.str('formed_year')].whereType<String>().join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.sans(size: 12, color: c.ink2),
                              ),
                            ],
                          ),
                        ),
                        if (profile.str('jersey_url') != null) ...[
                          const SizedBox(width: 8),
                          SizedBox(width: 48, height: 48, child: NxImage(url: profile.str('jersey_url'), fit: BoxFit.contain)),
                        ],
                      ],
                    ),
                  ),

                  // Integrated Editorial Standing Ribbon (no awkward chip!)
                  if (primary != null)
                    GestureDetector(
                      onTap: () {
                        final lid = primary.integer('league_id');
                        if (lid != null && lid > 0) context.push('/sports/leagues/$lid');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                        decoration: BoxDecoration(
                          color: c.amb.withValues(alpha: 0.55),
                          border: Border(top: BorderSide(color: accent.withValues(alpha: 0.2))),
                        ),
                        child: Row(
                          children: [
                            Text('POS', style: NxText.mono(size: 9, color: c.ink3)),
                            const SizedBox(width: 6),
                            Text('${primary.integer('rank') ?? '—'}', style: NxText.serif(size: 28, color: accent, height: 0.95)),
                            Container(width: 1, height: 24, margin: const EdgeInsets.symmetric(horizontal: 12), color: c.line),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(primary.text('league_name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: c.ink)),
                                  Text(
                                    '${primary.integer('played') ?? 0}P · ${primary.integer('won') ?? 0}W · ${primary.integer('drawn') ?? 0}D · ${primary.integer('lost') ?? 0}L · ${primary.integer('points') ?? 0} PTS',
                                    style: NxText.mono(size: 10.5, color: c.ink3),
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
            ),

            const SizedBox(height: 18),

            // Clean Underline Tabs (no bracketed counts!)
            Container(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
              child: Row(
                children: [
                  for (final entry in tabs.entries)
                    GestureDetector(
                      onTap: () => setState(() => _tab = entry.key),
                      child: Container(
                        margin: const EdgeInsets.only(right: 22),
                        padding: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: activeTab == entry.key ? accent : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Text(
                          entry.value,
                          style: NxText.sans(
                            size: 13.5,
                            weight: FontWeight.w600,
                            color: activeTab == entry.key ? c.ink : c.ink3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // Seamless Open Hairline Rows (ZERO card-in-card!)
            if (activeTab == 'stats')
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final cat in playerStats) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 6),
                      child: Text(cat.text('title').toUpperCase(), style: NxText.mono(size: 10.5, weight: FontWeight.w800, color: accent)),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columnSpacing: 18,
                        headingRowHeight: 34,
                        dataRowMinHeight: 38,
                        dataRowMaxHeight: 42,
                        columns: [
                          DataColumn(label: Text('SEASON', style: NxText.mono(size: 10, color: c.ink3))),
                          for (final lbl in (cat['labels'] as List?) ?? const [])
                            DataColumn(label: Text('$lbl', style: NxText.mono(size: 10, color: c.ink3))),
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
              )
            else if (activeTab == 'fixtures' || activeTab == 'results')
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if ((activeTab == 'fixtures' ? upcoming : results).isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(activeTab == 'fixtures' ? 'No upcoming fixtures scheduled yet.' : 'No recent results recorded yet.', style: NxText.sans(size: 13, color: c.ink3)),
                    ),
                  for (final e in (activeTab == 'fixtures' ? upcoming : results))
                    GestureDetector(
                      onTap: () {
                        final eid = e.integer('id');
                        if (eid != null && eid > 0) context.push('/sports/events/$eid');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.str('home_team') != null && e.str('away_team') != null
                                        ? '${e.text('home_team')} vs ${e.text('away_team')}'
                                        : e.text('name'),
                                    style: NxText.sans(size: 14, weight: FontWeight.w600, color: c.ink),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [e.str('event_date'), e.str('league_name')].whereType<String>().join(' · '),
                                    style: NxText.mono(size: 11, color: c.ink3),
                                  ),
                                ],
                              ),
                            ),
                            if (e.integer('home_score') != null && e.integer('away_score') != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                                child: Text('${e.integer('home_score')}–${e.integer('away_score')}', style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: accent)),
                              )
                            else
                              Icon(LucideIcons.chevronRight, size: 16, color: c.ink3),
                          ],
                        ),
                      ),
                    ),
                ],
              )
            else if (activeTab == 'roster')
              Column(
                children: [
                  for (final p in roster)
                    GestureDetector(
                      onTap: () {
                        final pid = p.integer('id');
                        final target = pid != null && pid > 0 ? '$pid' : p.text('name');
                        context.push('/sports/teams/${Uri.encodeComponent(target)}');
                      },
                      child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
                      child: Row(
                        children: [
                          SizedBox(width: 28, child: Text(p.str('jersey') ?? '—', textAlign: TextAlign.center, style: NxText.mono(size: 12, weight: FontWeight.w800, color: accent))),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.text('name'), style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink)),
                                if (p.str('nationality') != null && p.text('nationality').isNotEmpty)
                                  Text(p.text('nationality'), style: NxText.sans(size: 11, color: c.ink3)),
                              ],
                            ),
                          ),
                          Text(p.text('position').toUpperCase(), style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.ink3)),
                        ],
                      ),
                    ),
                    ),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(profile.str('description') ?? 'No biography available yet.', style: NxText.sans(size: 13.5, color: c.ink2)),
              ),
          ],
        );
      },
    );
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
