import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';
import 'package:nexus_mobile/features/digest/digest_wrapped_story.dart';

final digestIndexProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/digest')),
);

final digestPeriodsProvider = FutureProvider.autoDispose<Json>(
  (ref) async => asJson(await ref.watch(apiClientProvider).get('/digest/periods')),
);

final digestWeekProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, weekStart) async => asJson(await ref.watch(apiClientProvider).get('/digest/$weekStart')),
);

final digestPeriodProvider = FutureProvider.autoDispose.family<Json, ({String type, String key})>(
  (ref, arg) async => asJson(await ref.watch(apiClientProvider).get('/digest/period/${arg.type}/${arg.key}')),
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
  String _mode = 'week';
  String? _selectedKey;

  Future<void> _refresh() async {
    ref
      ..invalidate(digestIndexProvider)
      ..invalidate(digestPeriodsProvider);
    if (_mode == 'week') {
      if (_selectedKey case final k?) {
        ref.invalidate(digestWeekProvider(k));
        await ref.read(digestWeekProvider(k).future);
      } else {
        await ref.read(digestIndexProvider.future);
      }
    } else if (_selectedKey case final k?) {
      final arg = (type: _mode, key: k);
      ref.invalidate(digestPeriodProvider(arg));
      await ref.read(digestPeriodProvider(arg).future);
    }
  }

  void _switchMode(String next, List<Json> weeks, List<Json> months, List<Json> years) {
    setState(() {
      _mode = next;
      _selectedKey = switch (next) {
        'week' => weeks.firstOrNull?.str('week_start'),
        'month' => months.firstOrNull?.str('key'),
        _ => years.firstOrNull?.str('key'),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final indexAsync = ref.watch(digestIndexProvider);
    final periodsAsync = ref.watch(digestPeriodsProvider);
    final weeks = indexAsync.value?.list('weeks') ?? const <Json>[];
    final months = periodsAsync.value?.list('months') ?? const <Json>[];
    final years = periodsAsync.value?.list('years') ?? const <Json>[];

    final activeAsync = switch ((_mode, _selectedKey)) {
      ('week', final k?) => ref.watch(digestWeekProvider(k)),
      ('month' || 'year', final k?) => ref.watch(digestPeriodProvider((type: _mode, key: k))),
      _ => indexAsync.whenData((d) => d.obj('active') ?? const <String, dynamic>{}),
    };

    final digest = activeAsync.value;
    final currentKey = _selectedKey ??
        switch (_mode) {
          'week' => weeks.firstOrNull?.str('week_start'),
          'month' => months.firstOrNull?.str('key'),
          _ => years.firstOrNull?.str('key'),
        };

    final pills = switch (_mode) {
      'week' => [for (final w in weeks) (w.text('week_start'), w.text('label'))],
      'month' => [for (final m in months) (m.text('key'), m.text('label'))],
      _ => [for (final y in years) (y.text('key'), y.text('label'))],
    };

    return NxPage(
      onRefresh: _refresh,
      children: [
        if (digest == null && activeAsync.hasError)
          NxErrorState(error: activeAsync.error!, onRetry: _refresh)
        else if (digest == null)
          const NxPageSkeleton()
        else
          _body(context, digest, pills, currentKey, weeks, months, years),
      ],
    );
  }

  Widget _body(
    BuildContext context,
    Json digest,
    List<(String, String)> pills,
    String? currentKey,
    List<Json> weeks,
    List<Json> months,
    List<Json> years,
  ) {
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

    final topTrack = listening.obj('top_track');
    final topTracks = listening.list('top_tracks').isNotEmpty
        ? listening.list('top_tracks')
        : [?topTrack];
    final topArtists = listening.list('top_artists').isNotEmpty
        ? listening.list('top_artists')
        : [?listening.obj('top_artist')];
    final maxArtistPlays = topArtists.fold<int>(1, (m, a) => math.max(m, a.integer('plays') ?? 0));
    final heroArt = topTrack?.str('album_image_url');

    final highlights = sports.list('highlights');
    final cellarItems = cellar.list('items');
    final books = library.list('items');
    final repos = github.list('repos');

    final headline = digest.str('headline') ?? 'Your recap';
    final words = headline.trim().split(' ');
    final accent = words.length > 2 ? words.removeLast() : '';
    final title = words.join(' ');

    final eyebrow = switch (_mode) {
      'month' => 'Month in review · ${digest.text('label')}',
      'year' => 'Year in review · ${digest.text('label')}',
      _ => digest.integer('iso_week') != null ? 'Week ${digest.integer('iso_week')} · ${digest.text('label')}' : 'Weekly recap',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NxStage(
          eyebrow: eyebrow,
          title: title,
          accent: accent,
          lede: '${_fmtDuration(mins)} listened ($plays plays).',
          visual: heroArt == null ? null : NxImage(url: heroArt),
          actions: [
            NxButton(
              'Play story',
              icon: LucideIcons.play,
              onPressed: () => DigestWrappedStory.open(context, digest, _mode),
            ),
          ],
        ),
        const SizedBox(height: 12),
        NxPillNav<String>(
          items: const [('week', 'Week'), ('month', 'Month'), ('year', 'Year')],
          value: _mode,
          onChanged: (m) => _switchMode(m, weeks, months, years),
        ),
        if (pills.isNotEmpty) ...[
          const SizedBox(height: 8),
          NxPillNav<String>(
            items: pills,
            value: currentKey ?? pills.first.$1,
            onChanged: (k) => setState(() => _selectedKey = k),
          ),
        ],
        const SizedBox(height: 12),
        CollectionFields(
          section: SectionKey.listening,
          fields: [
            CollectionField(
              key: 'listening',
              label: 'Listened',
              aside: _mode == 'week' && delta != null ? '${delta >= 0 ? '+' : ''}$delta%' : null,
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
                  ? '${sports.integer('starred_count')} starred'
                  : 'results',
              variant: FieldVariant.tint,
            ),
            CollectionField(
              key: 'code',
              label: 'Active repos',
              value: '${github.integer('active_repos') ?? 0}',
              sub: '${library.integer('count') ?? 0} books',
              variant: FieldVariant.outline,
            ),
          ],
        ),
        const NxSectionHeader('Heavy rotation'),
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (topTracks.isEmpty)
                Text('No plays logged in this period.', style: NxText.muted(context))
              else
                for (var i = 0; i < topTracks.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${i + 1}'.padLeft(2, '0'),
                            style: NxText.mono(size: 11.5, color: c.ink3),
                          ),
                        ),
                        _thumb(context, topTracks[i].str('album_image_url'), LucideIcons.music),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                topTracks[i].text('name'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
                              ),
                              Text(
                                topTracks[i].text('artist'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.sans(size: 12, color: c.ink3),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${topTracks[i].integer('plays') ?? 0}×',
                          style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: c.ink2),
                        ),
                      ],
                    ),
                  ),
              if (_mode == 'week' && days.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  height: 82,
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
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 420),
                                  height: (d.integer('minutes') ?? 0) > 0
                                      ? math.max(6, 48 * ((d.integer('minutes') ?? 0) / maxDay))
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
              ],
            ],
          ),
        ),
        const NxSectionHeader('Top artists'),
        _panel(
          context,
          topArtists.isEmpty
              ? Text('No artists logged in this period.', style: NxText.muted(context))
              : Column(
                  children: [
                    for (var i = 0; i < topArtists.length; i++)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                        child: Row(
                          children: [
                            _avatar(context, topArtists[i].str('image_url'), topArtists[i].text('name')),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          topArtists[i].text('name'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink),
                                        ),
                                      ),
                                      Text(
                                        '${topArtists[i].integer('plays') ?? 0}× · ${topArtists[i].integer('minutes') ?? 0}m',
                                        style: NxText.sans(size: 11.5, color: c.ink3),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: ((topArtists[i].integer('plays') ?? 0) / maxArtistPlays).clamp(0.06, 1.0),
                                      minHeight: 6,
                                      backgroundColor: c.line,
                                      color: c.acc,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        const NxSectionHeader('Sports & F1'),
        if (highlights.isEmpty && f1 == null)
          Text('No completed results recorded in this period.', style: NxText.muted(context))
        else
          _panel(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < highlights.length; i++) ...[
                  if (i > 0) Divider(color: c.line, height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Flexible(
                              child: Text(
                                highlights[i].text('home_team'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: c.ink),
                              ),
                            ),
                            if (highlights[i].str('home_badge_url') case final b?) ...[
                              const SizedBox(width: 6),
                              SizedBox(width: 22, height: 22, child: NxImage(url: b, fit: BoxFit.contain)),
                            ],
                          ],
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: c.tint2, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          '${highlights[i].flag('starred') ? '★ ' : ''}${highlights[i].integer('home_score') ?? 0}–${highlights[i].integer('away_score') ?? 0}',
                          style: NxText.mono(
                            size: 12,
                            weight: FontWeight.w700,
                            color: highlights[i].flag('starred') ? c.acc : c.ink,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            if (highlights[i].str('away_badge_url') case final b?) ...[
                              SizedBox(width: 22, height: 22, child: NxImage(url: b, fit: BoxFit.contain)),
                              const SizedBox(width: 6),
                            ],
                            Flexible(
                              child: Text(
                                highlights[i].text('away_team'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: c.ink),
                              ),
                            ),
                          ],
                        ),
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
                      children: [
                        Icon(LucideIcons.flag, size: 15, color: c.acc),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            f1.text('meeting_name'),
                            style: NxText.sans(size: 13, weight: FontWeight.w600, color: c.ink),
                          ),
                        ),
                        Text(
                          '${f1.integer('sessions_count') ?? 0} sessions',
                          style: NxText.sans(size: 12, color: c.ink3),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        const NxSectionHeader('Cellar, Library & Code'),
        if (cellarItems.isEmpty && books.isEmpty && repos.isEmpty)
          Text('Nothing logged in this period.', style: NxText.muted(context))
        else
          _panel(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in cellarItems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        _thumb(context, item.str('image_url'), LucideIcons.wine),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.text('name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink)),
                              Text(item.text('note'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 12, color: c.ink3)),
                            ],
                          ),
                        ),
                        Text(item.text('tag').toUpperCase(), style: NxText.sans(size: 10.5, color: c.ink3)),
                      ],
                    ),
                  ),
                for (final b in books)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        _thumb(context, b.str('image_url'), LucideIcons.bookOpen),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.text('title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13.5, weight: FontWeight.w600, color: c.ink)),
                              Text(b.text('status'), style: NxText.sans(size: 12, color: c.ink3)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final r in repos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        _thumb(context, null, LucideIcons.codeXml),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(r.text('full_name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.mono(size: 12.5, weight: FontWeight.w600, color: c.ink)),
                        ),
                        if (r.str('language') case final lang?) Text(lang, style: NxText.sans(size: 11.5, color: c.ink3)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _thumb(BuildContext context, String? url, IconData fallback) {
    final c = context.nx;
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(width: 40, height: 40, child: NxImage(url: url)),
      );
    }
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: c.tint2, borderRadius: BorderRadius.circular(8)),
      child: Icon(fallback, size: 16, color: c.ink3),
    );
  }

  Widget _avatar(BuildContext context, String? url, String name) {
    final c = context.nx;
    if (url != null && url.isNotEmpty) {
      return ClipOval(child: SizedBox(width: 38, height: 38, child: NxImage(url: url)));
    }
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: c.tint2, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: NxText.sans(size: 14, weight: FontWeight.w700, color: c.ink2)),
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
}
