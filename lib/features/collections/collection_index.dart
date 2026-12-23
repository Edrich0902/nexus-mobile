import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/api/paged.dart';
import 'package:nexus_mobile/design/debounced_search.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/analysis_panel.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';
import 'package:nexus_mobile/features/collections/drink_forms.dart';
import 'package:nexus_mobile/features/collections/drink_kind.dart';
import 'package:nexus_mobile/features/collections/drinks_api.dart';
import 'package:nexus_mobile/features/collections/prints.dart';

/// The print list, its empty / no-match states and "Show more" paging for a
/// [PageQuery] (web CollectionPrints inside IndexTemplate).
class PagedPrints extends ConsumerWidget {
  const new({
    required this.query,
    required this.toPrint,
    required this.empty,
    required this.noMatch,
    this.filterLabel = 'Notes',
    super.key,
  });

  final PageQuery query;
  final PrintModel Function(Json item) toPrint;
  final Widget empty;
  final Widget noMatch;
  final String filterLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NxSwitcher(child: _state(context, ref));

  Widget _state(BuildContext context, WidgetRef ref) {
    final list = ref.watch(pagedProvider(query));
    final s = list.value;
    if (s == null) {
      return list.hasError
          ? NxErrorState(
              key: const ValueKey('error'),
              error: list.error!,
              onRetry: () => ref.invalidate(pagedProvider(query)),
            )
          : const _PrintsSkeleton(key: ValueKey('loading'));
    }
    if (s.items.isEmpty) {
      return KeyedSubtree(key: ValueKey('empty:${query.params}'), child: query.params.isEmpty ? empty : noMatch);
    }
    return AnimatedOpacity(
      key: const ValueKey('data'),
      opacity: list.isLoading ? .55 : 1,
      duration: const Duration(milliseconds: 200),
      child: Column(
        children: [
          NxPrintCollection(
            prints: s.items.map(toPrint).toList(),
            filterLabel: filterLabel,
            onOpen: (p) => context.push(p.route),
          ),
          if (s.hasMore)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: NxButton(
                'Show more · ${s.remaining} left',
                variant: NxButtonVariant.secondary,
                loading: s.loadingMore,
                onPressed: () => ref.read(pagedProvider(query).notifier).loadMore().catchError((Object e) {
                  if (context.mounted) showApiError(context, e);
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _PrintsSkeleton extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 22),
    child: Column(
      children: [
        NxSkeleton(height: 220, radius: NxRadius.xxl),
        SizedBox(height: 12),
        NxSkeleton(height: 220, radius: NxRadius.xxl),
      ],
    ),
  );
}

/// Wine / beer / spirits index (web CellarView, BeerView, SpiritsView).
class DrinkIndexScreen extends ConsumerStatefulWidget {
  const new({required this.kind, super.key});

  final DrinkKind kind;

  @override
  ConsumerState<DrinkIndexScreen> createState() => _DrinkIndexScreenState();
}

class _DrinkIndexScreenState extends ConsumerState<DrinkIndexScreen> with DebouncedSearch {
  String _windowFilter = '';
  String _sortBy = '';

  static ({int s, int p, int e, String status})? _drinkingWindow(Json item) {
    final dw = item.obj('ai_analysis')?.obj('narrative')?.obj('drinking_window');
    if (dw == null) return null;
    final start = dw.integer('start_year');
    final peak = dw.integer('peak_year');
    final end = dw.integer('end_year');
    if (start == null && peak == null && end == null) return null;
    final s = start ?? (peak != null ? peak - 2 : end! - 4);
    final e = end ?? (peak != null ? peak + 3 : s + 5);
    final p = peak ?? ((s + e) / 2).round();
    final now = DateTime.now().year;
    final status = now < s
        ? 'hold'
        : now > e
            ? 'past'
            : (now - p).abs() <= 1
                ? 'peak'
                : now < p
                    ? 'approaching'
                    : 'soon';
    return (s: s, p: p, e: e, status: status);
  }

  Future<void> _create() async {
    final created = await showDrinkCreateSheet(context, widget.kind);
    final id = created?.integer('id');
    if (id != null && mounted) unawaited(context.push(widget.kind.pathFor(id)));
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final copy = kind.copy;
    final base = drinkQuery(kind, '');
    final query = drinkQuery(kind, searched);
    final all = ref.watch(pagedProvider(base)).value;

    return NxPage(
      onRefresh: () async {
        ref
          ..invalidate(pagedProvider(query))
          ..invalidate(analysisQuotaProvider);
        await ref.read(pagedProvider(query).future);
      },
      children: [
        NxStage(
          compact: true,
          eyebrow: copy.eyebrow,
          title: copy.title,
          accent: copy.accent,
          lede: copy.lede,
          actions: [NxButton(copy.add, icon: LucideIcons.plus, onPressed: _create)],
        ),
        if (all == null || all.items.isNotEmpty)
          NxSwitcher(
            child: all == null
                ? const Padding(
                    key: ValueKey('loading'),
                    padding: EdgeInsets.only(top: 22),
                    child: NxSkeleton(height: 240, radius: NxRadius.xl),
                  )
                : CollectionFields(
                    key: const ValueKey('fields'),
                    section: kind.section,
                    fields: drinkFields(
                      items: all.items,
                      total: all.total,
                      countLabel: kind.countLabel,
                      noun: kind.noun,
                      to: (i) => kind.pathFor(i.integer('id') ?? 0),
                    ),
                  ),
          ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: NxSearchField(
                controller: searchController,
                hint: copy.search,
                onChanged: onSearchChanged,
                onSubmitted: submitSearch,
              ),
            ),
            if (kind != DrinkKind.beer) ...[const SizedBox(width: 10), const QuotaBadge()],
          ],
        ),
        if (kind == DrinkKind.wine) ...[
          const SizedBox(height: 10),
          NxChipRow(
            children: [
              for (final (key, lbl) in const [
                ('', 'All'),
                ('peak', 'At peak'),
                ('soon', 'Drink soon'),
                ('approaching', 'Approaching'),
                ('hold', 'Hold'),
                ('past', 'Past peak'),
              ])
                NxChip(
                  lbl,
                  selected: _windowFilter == key,
                  onTap: () => setState(() => _windowFilter = _windowFilter == key ? '' : key),
                ),
              NxChip(
                'Peak ↑',
                selected: _sortBy == 'peak_asc',
                onTap: () => setState(() => _sortBy = _sortBy == 'peak_asc' ? '' : 'peak_asc'),
              ),
              NxChip(
                'End ↑',
                selected: _sortBy == 'end_asc',
                onTap: () => setState(() => _sortBy = _sortBy == 'end_asc' ? '' : 'end_asc'),
              ),
            ],
          ),
        ],
        if (kind == DrinkKind.wine && (_windowFilter.isNotEmpty || _sortBy.isNotEmpty))
          Builder(
            builder: (context) {
              final asyncAll = ref.watch(pagedProvider(base));
              if (asyncAll.isLoading && !asyncAll.hasValue) {
                return const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: NxSkeleton(height: 160, radius: NxRadius.lg),
                );
              }
              if (asyncAll.hasError && !asyncAll.hasValue) {
                return Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: NxEmptyState(
                    title: 'Could not load wines',
                    body: 'Check your connection and try again.',
                    icon: LucideIcons.wine,
                    actionLabel: 'Retry',
                    onAction: () => ref.invalidate(pagedProvider(base)),
                  ),
                );
              }
              var items = [...(asyncAll.value?.items ?? const <Json>[])];
              if (_windowFilter.isNotEmpty) {
                items = items.where((w) => _drinkingWindow(w)?.status == _windowFilter).toList();
              }
              if (_sortBy == 'peak_asc') {
                items.sort((a, b) => (_drinkingWindow(a)?.p ?? 9999).compareTo(_drinkingWindow(b)?.p ?? 9999));
              } else if (_sortBy == 'end_asc') {
                items.sort((a, b) => (_drinkingWindow(a)?.e ?? 9999).compareTo(_drinkingWindow(b)?.e ?? 9999));
              }
              if (items.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.only(top: 18),
                  child: NxEmptyState(
                    title: 'No wines match that window',
                    body: 'Try another drinking window filter.',
                    icon: LucideIcons.wine,
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(
                  children: [
                    for (final i in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: NxPrintCard(
                          print: drinkPrint(kind, i),
                          onTap: () => context.push(kind.pathFor(i.integer('id') ?? 0)),
                        ),
                      ),
                  ],
                ),
              );
            },
          )
        else
          PagedPrints(
            query: query,
            toPrint: (i) => drinkPrint(kind, i),
            empty: NxEmptyState(
              title: kind.empty.title,
              body: kind.empty.body,
              icon: kind.icon,
              actionLabel: kind.empty.action,
              onAction: _create,
            ),
            noMatch: NxEmptyState(
              title: 'Nothing matches “$searched”',
              body: kind.empty.noMatch,
              icon: LucideIcons.search,
            ),
          ),
      ],
    );
  }
}
