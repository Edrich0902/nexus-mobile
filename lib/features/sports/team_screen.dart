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
        final standings = data.list('standings');
        final form = data.list('form');
        final upcoming = data.list('upcoming');
        final results = data.list('results');
        final roster = data.list('roster');

        final tabs = <String, String>{
          'fixtures': 'Fixtures',
          'results': 'Results',
          if (roster.isNotEmpty) 'roster': 'Squad',
          'about': 'About',
        };
        final activeTab = tabs.containsKey(_tab) ? _tab : 'fixtures';

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 48),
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
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.xl), border: Border.all(color: c.line)),
              child: Row(
                children: [
                  if (profile.str('badge_url') != null) ...[
                    SizedBox(width: 58, height: 58, child: NxImage(url: profile.str('badge_url'), fit: BoxFit.contain)),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(profile.text('kind').toUpperCase(), style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.acc)),
                        Text(profile.text('name'), style: NxText.serif(size: 26, color: c.ink)),
                        Text([profile.str('stadium'), profile.str('country')].whereType<String>().join(' · '), style: NxText.sans(size: 12, color: c.ink3)),
                        if (form.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final f in form)
                                Container(
                                  width: 19,
                                  height: 19,
                                  margin: const EdgeInsets.only(right: 4),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: f.text('result') == 'W'
                                        ? const Color(0x332EA043)
                                        : f.text('result') == 'L'
                                            ? const Color(0x33F85149)
                                            : c.tint,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(f.text('result'), style: NxText.mono(size: 9.5, weight: FontWeight.w800, color: c.ink)),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (standings.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in standings)
                    GestureDetector(
                      onTap: () => context.push('/sports/leagues/${s.integer('league_id')}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(999), border: Border.all(color: c.line)),
                        child: Text('#${s.integer('rank')} · ${s.text('league_name')} · ${s.integer('points')} pts', style: NxText.mono(size: 11, weight: FontWeight.w700, color: c.acc)),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                for (final entry in tabs.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = entry.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(color: activeTab == entry.key ? c.acc : c.tint, borderRadius: BorderRadius.circular(999)),
                        child: Text(entry.value, style: NxText.sans(size: 12, weight: FontWeight.w700, color: activeTab == entry.key ? c.amb : c.ink2)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (activeTab == 'fixtures' || activeTab == 'results')
              Column(
                children: [
                  for (final e in (activeTab == 'fixtures' ? upcoming : results))
                    GestureDetector(
                      onTap: () => context.push('/sports/events/${e.integer('id')}'),
                      child: Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.md), border: Border.all(color: c.line)),
                        child: Row(
                          children: [
                            Expanded(child: Text(e.str('home_team') != null && e.str('away_team') != null ? '${e.text('home_team')} vs ${e.text('away_team')}' : e.text('name'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
                            Text(
                              e.integer('home_score') != null && e.integer('away_score') != null ? '${e.integer('home_score')}–${e.integer('away_score')}' : (e.str('event_date') ?? ''),
                              style: NxText.mono(size: 12, weight: FontWeight.w700, color: c.acc),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              )
            else if (activeTab == 'roster')
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.lg), border: Border.all(color: c.line)),
                child: Column(
                  children: [
                    for (final p in roster)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            SizedBox(width: 28, child: Text(p.text('jersey'), style: NxText.mono(size: 11.5, color: c.acc))),
                            Expanded(child: Text(p.text('name'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
                            Text(p.text('position'), style: NxText.sans(size: 11, color: c.ink3)),
                          ],
                        ),
                      ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.lg), border: Border.all(color: c.line)),
                child: Text(profile.str('description') ?? 'No biography available yet.', style: NxText.sans(size: 13, color: c.ink2)),
              ),
          ],
        );
      },
    );
  }
}
