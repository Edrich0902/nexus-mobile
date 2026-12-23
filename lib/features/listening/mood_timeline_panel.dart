import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

final moodTimelineProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, range) async => asJson(
    await ref.watch(apiClientProvider).get('/spotify/stats/mood-timeline', query: {'range': range}),
  ),
);

class MoodTimelinePanel extends ConsumerStatefulWidget {
  const new({this.range = '1y', super.key});

  final String range;

  @override
  ConsumerState<MoodTimelinePanel> createState() => _MoodTimelinePanelState();
}

class _MoodTimelinePanelState extends ConsumerState<MoodTimelinePanel> {
  String _metric = 'energy';

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(moodTimelineProvider(widget.range == 'all' ? 'all' : '1y'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const NxSectionHeader('Mood timeline'),
        NxPillNav<String>(
          items: const [
            ('energy', 'Energy'),
            ('valence', 'Valence'),
            ('danceability', 'Danceability'),
            ('tempo', 'Tempo'),
          ],
          value: _metric,
          onChanged: (m) => setState(() => _metric = m),
        ),
        const SizedBox(height: 10),
        async.when(
          loading: () => const NxSkeleton(height: 180, radius: NxRadius.md),
          error: (e, _) => NxErrorState(
            error: e,
            compact: true,
            onRetry: () => ref.invalidate(moodTimelineProvider(widget.range == 'all' ? 'all' : '1y')),
          ),
          data: (data) {
            final points = data.list('points');
            final spots = <FlSpot>[];
            for (var i = 0; i < points.length; i++) {
              final v = points[i].number(_metric);
              if (v != null) spots.add(FlSpot(i.toDouble(), v.toDouble()));
            }
            if (spots.length < 2) {
              return Text('Not enough analyzed tracks yet.', style: NxText.muted(context));
            }
            final avg = spots.fold<double>(0, (a, s) => a + s.y) / spots.length;
            final avgLabel = _metric == 'tempo' ? '${avg.round()} BPM' : avg.toStringAsFixed(2);
            final milestones = data.list('milestones');

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.tint,
                borderRadius: BorderRadius.circular(NxRadius.md),
                border: Border.all(color: c.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Average $_metric', style: NxText.sans(size: 12, color: c.ink3)),
                  Text(avgLabel, style: NxText.sans(size: 22, weight: FontWeight.w700, color: c.ink)),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 160,
                    child: LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            color: c.acc,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(show: true, color: c.acc.withValues(alpha: 0.14)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (milestones.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final m in milestones.take(5))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: c.tint2, borderRadius: BorderRadius.circular(999)),
                            child: Text(m.text('label'), style: NxText.sans(size: 11.5, color: c.ink2)),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
