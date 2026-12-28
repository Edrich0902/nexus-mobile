import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(leagueDetailProvider(widget.leagueId));

    return async.when(
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
      error: (e, _) => NxErrorState(error: e, onRetry: () => ref.invalidate(leagueDetailProvider(widget.leagueId))),
      data: (data) {
        final league = data.obj('league') ?? const <String, dynamic>{};
        final standings = data.list('standings');
        final upcoming = data.list('upcoming');
        final results = data.list('results');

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
                  if (league.str('badge_url') != null) ...[
                    SizedBox(width: 52, height: 52, child: NxImage(url: league.str('badge_url'), fit: BoxFit.contain)),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(league.text('sport_slug').toUpperCase(), style: NxText.mono(size: 10, weight: FontWeight.w800, color: c.acc)),
                        Text(league.text('name'), style: NxText.serif(size: 26, color: c.ink)),
                        if (league.str('country') != null) Text(league.text('country'), style: NxText.sans(size: 12, color: c.ink3)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final entry in [('standings', 'Table'), ('upcoming', 'Upcoming'), ('results', 'Results')])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = entry.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: _tab == entry.$1 ? c.acc : c.tint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(entry.$2, style: NxText.sans(size: 12, weight: FontWeight.w700, color: _tab == entry.$1 ? c.amb : c.ink2)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_tab == 'standings')
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(NxRadius.lg), border: Border.all(color: c.line)),
                child: Column(
                  children: [
                    if (standings.isEmpty) Text('No standings synced yet.', style: NxText.muted(context)),
                    for (final r in standings)
                      GestureDetector(
                        onTap: () => context.push('/sports/teams/${Uri.encodeComponent(r.text('team'))}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              SizedBox(width: 24, child: Text('${r.integer('rank') ?? '—'}', style: NxText.mono(size: 12, color: c.ink3))),
                              Expanded(child: Text(r.text('team'), style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink))),
                              Text('${r.integer('played') ?? 0}P', style: NxText.mono(size: 11, color: c.ink3)),
                              const SizedBox(width: 10),
                              Text('${r.integer('points') ?? 0} pts', style: NxText.mono(size: 12.5, weight: FontWeight.w800, color: c.acc)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              )
            else
              Column(
                children: [
                  for (final e in (_tab == 'upcoming' ? upcoming : results))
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
                            if (e.integer('home_score') != null && e.integer('away_score') != null)
                              Text('${e.integer('home_score')}–${e.integer('away_score')}', style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: c.acc))
                            else
                              Text(e.str('event_date') ?? '', style: NxText.mono(size: 11, color: c.ink3)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
