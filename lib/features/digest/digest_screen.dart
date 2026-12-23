import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';

final digestIndexProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/digest')),
);

final digestWeekProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, weekStart) async => asJson(await ref.watch(apiClientProvider).get('/digest/$weekStart')),
);

String _fmtDuration(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m > 0 ? '${h}h ${m}m' : '${h}h';
}

class DigestScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<DigestScreen> createState() => _DigestScreenState();
}

class _DigestScreenState extends ConsumerState<DigestScreen> {
  String? _selectedWeek;

  Future<void> _refresh() async {
    ref.invalidate(digestIndexProvider);
    if (_selectedWeek case final w?) {
      ref.invalidate(digestWeekProvider(w));
      await ref.read(digestWeekProvider(w).future);
    } else {
      await ref.read(digestIndexProvider.future);
    }
  }

  @override
  Widget build(BuildContext context) {
    final indexAsync = ref.watch(digestIndexProvider);
    final indexData = indexAsync.value;
    final weeks = indexData?.list('weeks') ?? const <Json>[];
    final currentWeek = _selectedWeek ?? indexData?.obj('active')?.str('week_start');

    final digestAsync = _selectedWeek != null
        ? ref.watch(digestWeekProvider(_selectedWeek!))
        : indexAsync.whenData((d) => d.obj('active') ?? const <String, dynamic>{});

    final digest = digestAsync.value;

    return NxPage(
      onRefresh: _refresh,
      children: [
        if (digest == null && digestAsync.hasError)
          NxErrorState(
            error: digestAsync.error!,
            onRetry: () {
              if (_selectedWeek case final w?) {
                ref.invalidate(digestWeekProvider(w));
              } else {
                ref.invalidate(digestIndexProvider);
              }
            },
          )
        else if (digest == null)
          const NxPageSkeleton()
        else
          _body(context, digest, weeks, currentWeek),
      ],
    );
  }

  Widget _body(BuildContext context, Json digest, List<Json> weeks, String? currentWeek) {
    final c = context.nx;
    final s = digest.obj('summary') ?? const <String, dynamic>{};
    final listening = s.obj('listening') ?? const <String, dynamic>{};
    final sports = s.obj('sports') ?? const <String, dynamic>{};
    final f1 = s.obj('f1');
    final cellar = s.obj('cellar') ?? const <String, dynamic>{};
    final library = s.obj('library') ?? const <String, dynamic>{};
    final github = s.obj('github') ?? const <String, dynamic>{};

    final mins = listening.integer('minutes') ?? 0;
    final plays = listening.integer('plays') ?? 0;
    final delta = listening.integer('delta_percent');
    final days = listening.list('days');
    final maxDay = days.fold<int>(1, (m, d) => math.max(m, d.integer('minutes') ?? 0));
    final peak = listening.obj('peak_day');
    final topTrack = listening.obj('top_track');
    final topArtist = listening.obj('top_artist');

    final highlights = sports.list('highlights');
    final cellarItems = cellar.list('items');
    final books = library.list('items');
    final repos = github.list('repos');

    final isoWeek = digest.integer('iso_week');
    final eyebrow = isoWeek != null ? 'Week $isoWeek · ${digest.text('label')}' : 'Weekly recap';

    final ledeParts = ['${_fmtDuration(mins)} listened ($plays plays)'];
    if ((cellar.integer('tastings_count') ?? 0) > 0) {
      ledeParts.add('${cellar.integer('tastings_count')} tastings');
    }
    if ((sports.integer('count') ?? 0) > 0) {
      ledeParts.add('${sports.integer('count')} sports results');
    }
    if ((library.integer('count') ?? 0) > 0) {
      ledeParts.add('${library.integer('count')} books');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NxStage(
          compact: true,
          eyebrow: eyebrow,
          title: digest.str('headline') ?? 'Weekly recap',
          lede: '${ledeParts.join(', ')}.',
        ),
        CollectionFields(
          section: SectionKey.home,
          fields: [
            CollectionField(
              key: 'listening',
              label: 'Listened',
              aside: delta == null ? null : '${delta >= 0 ? '+' : ''}$delta%',
              value: _fmtDuration(mins),
              sub: '$plays plays',
            ),
            CollectionField(
              key: 'cellar',
              label: 'Tastings',
              value: '${cellar.integer('tastings_count') ?? 0}',
              sub: (cellar.integer('meals_count') ?? 0) > 0
                  ? '${cellar.integer('meals_count')} meals cooked'
                  : 'wine · beer · spirits',
              variant: FieldVariant.tint,
            ),
            CollectionField(
              key: 'sports',
              label: 'Sports',
              value: '${sports.integer('count') ?? 0}',
              sub: (sports.integer('starred_count') ?? 0) > 0
                  ? '${sports.integer('starred_count')} starred teams'
                  : 'completed results',
              variant: FieldVariant.tint,
            ),
            CollectionField(
              key: 'code',
              label: 'Active repos',
              value: '${github.integer('active_repos') ?? 0}',
              sub: (library.integer('count') ?? 0) > 0 ? '${library.integer('count')} books touched' : 'GitHub pushes',
              variant: FieldVariant.outline,
            ),
          ],
        ),
        if (weeks.isNotEmpty) ...[
          const SizedBox(height: 18),
          NxPillNav<String>(
            items: [for (final w in weeks) (w.text('week_start'), w.text('label'))],
            value: currentWeek ?? weeks.first.text('week_start'),
            onChanged: (w) => setState(() => _selectedWeek = w),
          ),
        ],
        const NxSectionHeader('Listening'),
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_fmtDuration(mins), style: NxText.sans(size: 24, weight: FontWeight.w700, color: c.ink)),
                      Text('$plays plays', style: NxText.sans(size: 12.5, color: c.ink3)),
                    ],
                  ),
                  if (peak != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Peak day', style: NxText.sans(size: 12, color: c.ink3)),
                        Text(
                          '${peak.text('day_name')} · ${peak.integer('minutes') ?? 0}m',
                          style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: c.ink),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                height: 92,
                padding: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final d in days)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                height: (d.integer('minutes') ?? 0) > 0
                                    ? math.max(6, 56 * ((d.integer('minutes') ?? 0) / maxDay))
                                    : 4,
                                decoration: BoxDecoration(
                                  color: (d.integer('minutes') ?? 0) > 0 ? c.acc : c.line,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(d.text('label'), style: NxText.sans(size: 11.5, color: c.ink3)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _topStat(
                      context,
                      'Top track',
                      topTrack?.str('name'),
                      topTrack == null ? null : '${topTrack.text('artist')} · ${topTrack.integer('plays') ?? 0}×',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _topStat(
                      context,
                      'Top artist',
                      topArtist?.str('name'),
                      topArtist == null
                          ? null
                          : '${topArtist.integer('plays') ?? 0} plays · ${topArtist.integer('minutes') ?? 0}m',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const NxSectionHeader('Sports & F1'),
        if (highlights.isEmpty && f1 == null)
          Text('No completed results recorded this week.', style: NxText.muted(context))
        else
          _panel(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < highlights.length; i++) ...[
                  if (i > 0) Divider(color: c.line, height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (highlights[i].flag('starred')) ...[
                                  Icon(LucideIcons.star, size: 13, color: c.acc),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: Text(
                                    '${highlights[i].text('home_team')} vs ${highlights[i].text('away_team')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              highlights[i].str('league_name') ?? highlights[i].text('sport_slug'),
                              style: NxText.sans(size: 12, color: c.ink3),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${highlights[i].integer('home_score') ?? 0} – ${highlights[i].integer('away_score') ?? 0}',
                        style: NxText.mono(size: 13, weight: FontWeight.w600, color: c.ink),
                      ),
                    ],
                  ),
                ],
                if (f1 != null) ...[
                  if (highlights.isNotEmpty) const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      border: Border.all(color: c.line),
                      borderRadius: BorderRadius.circular(NxRadius.md),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            f1.text('meeting_name'),
                            style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink),
                          ),
                        ),
                        Text(
                          '${f1.integer('sessions_count') ?? 0} sessions${f1.flag('replay_ready') ? ' · Replay' : ''}',
                          style: NxText.sans(size: 12, color: c.ink3),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        const NxSectionHeader('Cellar & Kitchen'),
        if (cellarItems.isEmpty)
          Text('No tastings or new bottles logged this week.', style: NxText.muted(context))
        else
          _panel(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cellarItems.length; i++) ...[
                  if (i > 0) Divider(color: c.line, height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          cellarItems[i].text('name'),
                          style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
                        ),
                      ),
                      Text(cellarItems[i].text('tag').toUpperCase(), style: NxText.sans(size: 11, color: c.ink3)),
                    ],
                  ),
                  Text(cellarItems[i].text('note'), style: NxText.sans(size: 12, color: c.ink3)),
                ],
              ],
            ),
          ),
        const NxSectionHeader('Library & Code'),
        if (books.isEmpty && repos.isEmpty)
          Text('No reading updates or repo pushes this week.', style: NxText.muted(context))
        else
          _panel(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final b in books)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            b.text('title'),
                            style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
                          ),
                        ),
                        Text(b.text('status'), style: NxText.sans(size: 12, color: c.ink3)),
                      ],
                    ),
                  ),
                for (final r in repos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            r.text('full_name'),
                            style: NxText.mono(size: 12.5, weight: FontWeight.w600, color: c.ink),
                          ),
                        ),
                        if (r.str('language') case final lang?) Text(lang, style: NxText.sans(size: 12, color: c.ink3)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _panel(BuildContext context, Widget child) {
    final c = context.nx;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.tint,
        borderRadius: BorderRadius.circular(NxRadius.md),
        border: Border.all(color: c.line),
      ),
      child: child,
    );
  }

  Widget _topStat(BuildContext context, String label, String? title, String? sub) {
    final c = context.nx;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: NxText.sans(size: 11.5, color: c.ink3)),
        const SizedBox(height: 2),
        Text(
          title ?? '—',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
        ),
        if (sub != null)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: NxText.sans(size: 12, color: c.ink3),
          ),
      ],
    );
  }
}
