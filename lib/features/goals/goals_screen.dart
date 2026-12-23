import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

final goalsProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/goals')),
);

const _metricLabels = <String, String>{
  'books_finished': 'Books finished',
  'wines_tasted': 'Wines tasted',
  'beers_logged': 'Beers logged',
  'spirits_logged': 'Spirits logged',
  'recipes_cooked': 'Recipes cooked',
  'listening_hours': 'Listening hours',
  'active_repos': 'Active repos',
};

class GoalsScreen extends ConsumerWidget {
  const new({super.key});

  Future<void> _openCreate(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '12');
    var metric = 'books_finished';
    var period = 'year';

    await showNxSheet<void>(
      context,
      title: 'New goal',
      builder: (sheet) => StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Title', hintText: 'Read 12 books in 2026'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: metric,
              decoration: const InputDecoration(labelText: 'Metric'),
              items: [
                for (final e in _metricLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => metric = v);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: period,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: const [
                      DropdownMenuItem(value: 'year', child: Text('This year')),
                      DropdownMenuItem(value: 'month', child: Text('This month')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => period = v);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: targetCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Target'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            NxButton(
              'Save goal',
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final target = int.tryParse(targetCtrl.text) ?? 0;
                if (title.isEmpty || target < 1) return;
                final now = DateTime.now();
                try {
                  await ref.read(apiClientProvider).post(
                    '/goals',
                    data: {
                      'title': title,
                      'metric': metric,
                      'period': period,
                      'target': target,
                      'year': now.year,
                      'month': period == 'month' ? now.month : null,
                    },
                  );
                  ref.invalidate(goalsProvider);
                  if (sheet.mounted) Navigator.of(sheet).pop();
                } on Object catch (e) {
                  if (sheet.mounted) showApiError(sheet, e);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, int id) async {
    if (!await showNxConfirm(context, message: 'Delete this goal?', confirmLabel: 'Delete')) return;
    try {
      await ref.read(apiClientProvider).delete('/goals/$id');
      ref.invalidate(goalsProvider);
    } on Object catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(goalsProvider);
    final data = async.value;

    return NxPage(
      onRefresh: () async {
        ref.invalidate(goalsProvider);
        await ref.read(goalsProvider.future);
      },
      children: [
        if (data == null && async.hasError)
          NxErrorState(error: async.error!, onRetry: () => ref.invalidate(goalsProvider))
        else if (data == null)
          const NxPageSkeleton()
        else
          _body(context, ref, data),
      ],
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Json data) {
    final c = context.nx;
    final goals = data.list('goals');
    final streak = data.integer('listening_streak_days') ?? 0;
    final done = goals.where((g) => g.flag('completed')).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NxStage(
          compact: true,
          eyebrow: 'Personal targets',
          title: '$done of ${goals.length}',
          accent: 'achieved',
          lede: streak > 0
              ? 'Active $streak-day listening streak. Progress updates automatically.'
              : 'Targets tracked automatically from your Nexus logs.',
          actions: [
            NxButton('New goal', icon: LucideIcons.plus, onPressed: () => _openCreate(context, ref)),
          ],
        ),
        if (goals.isEmpty)
          NxEmptyState(
            icon: LucideIcons.target,
            title: 'No goals yet',
            body: 'Set a yearly or monthly target — Nexus tracks it automatically.',
            actionLabel: 'Create goal',
            onAction: () => _openCreate(context, ref),
          )
        else
          for (final g in goals)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.tint,
                  borderRadius: BorderRadius.circular(NxRadius.md),
                  border: Border.all(color: c.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          (_metricLabels[g.text('metric')] ?? g.text('metric')).toUpperCase(),
                          style: NxText.sans(size: 11, weight: FontWeight.w700, color: c.acc),
                        ),
                        Row(
                          children: [
                            Text('${g.integer('percent') ?? 0}%', style: NxText.sans(size: 13, weight: FontWeight.w700, color: c.ink)),
                            NxIconButton(
                              LucideIcons.trash2,
                              tooltip: 'Delete goal',
                              size: 30,
                              onPressed: () => _delete(context, ref, g.integer('id') ?? 0),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Text(g.text('title'), style: NxText.sans(size: 16, weight: FontWeight.w600, color: c.ink)),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ((g.integer('percent') ?? 0) / 100).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: c.line,
                        color: c.acc,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${g.integer('current') ?? 0} / ${g.integer('target') ?? 0}', style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: c.ink)),
                        Text(
                          g.str('period') == 'month' ? '${g.integer('year')}-${'${g.integer('month') ?? 1}'.padLeft(2, '0')}' : '${g.integer('year')}',
                          style: NxText.sans(size: 12, color: c.ink3),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
