import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

typedef PhotoFilter = ({int? collectionId, String camera, String lens, String aperture, int? minScore, bool featured, String sort});

final photosProvider = FutureProvider.autoDispose.family<Json, PhotoFilter>((ref, f) async {
  final q = <String, dynamic>{'sort': f.sort};
  if (f.collectionId != null) q['collection_id'] = f.collectionId;
  if (f.camera.isNotEmpty) q['camera'] = f.camera;
  if (f.lens.isNotEmpty) q['lens'] = f.lens;
  if (f.aperture.isNotEmpty) q['aperture'] = f.aperture;
  if (f.minScore != null) q['min_score'] = f.minScore;
  if (f.featured) q['featured'] = true;
  return asJson(await ref.watch(apiClientProvider).get('/photos', query: q));
});

final photoCollectionsProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final raw = asJson(await ref.watch(apiClientProvider).get('/photos/collections'));
  return raw.list('data');
});

final photoPresetsProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final raw = asJson(await ref.watch(apiClientProvider).get('/photos/presets'));
  return raw.list('data');
});

final photoStatsProvider = FutureProvider.autoDispose<Json>((ref) async {
  final raw = asJson(await ref.watch(apiClientProvider).get('/photos/stats'));
  return raw.obj('data') ?? const <String, dynamic>{};
});

class PhotographyScreen extends ConsumerStatefulWidget {
  const PhotographyScreen({super.key});

  @override
  ConsumerState<PhotographyScreen> createState() => _PhotographyScreenState();
}

class _PhotographyScreenState extends ConsumerState<PhotographyScreen> {
  int? _collectionId;
  String _camera = '';
  String _lens = '';
  String _aperture = '';
  int? _minScore;
  bool _featured = false;
  final String _sort = 'newest';
  bool _uploading = false;

  PhotoFilter get _filter => (
        collectionId: _collectionId,
        camera: _camera,
        lens: _lens,
        aperture: _aperture,
        minScore: _minScore,
        featured: _featured,
        sort: _sort,
      );

  Future<void> _refresh() async {
    ref
      ..invalidate(photosProvider(_filter))
      ..invalidate(photoCollectionsProvider)
      ..invalidate(photoStatsProvider);
    await ref.read(photosProvider(_filter).future);
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source, imageQuality: 100);
    if (picked == null || !mounted) return;

    setState(() => _uploading = true);
    try {
      final form = FormData.fromMap({
        'file': await MultipartFile.fromFile(picked.path, filename: picked.name),
        if (_collectionId != null) 'collection_ids[]': _collectionId,
      });
      await ref.read(apiClientProvider).post('/photos', data: form);
      ref.invalidate(photosProvider(_filter));
      ref.invalidate(photoCollectionsProvider);
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _confirmDeleteCollection(Json col) async {
    final c = context.nx;
    final cid = col.integer('id');
    if (cid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.lineStrong)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('DELETE COLLECTION', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(height: 4),
            Text('Remove "${col.text('name')}"?', style: NxText.serif(size: 24, color: c.ink)),
          ],
        ),
        content: Text(
          'Photos inside stay safe on Cloudinary and in your gallery.',
          style: NxText.sans(size: 13.5, color: c.ink2, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel', style: NxText.sans(color: c.ink2))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(apiClientProvider).delete('/photos/collections/$cid');
      if (_collectionId == cid && mounted) setState(() => _collectionId = null);
      ref
        ..invalidate(photoCollectionsProvider)
        ..invalidate(photosProvider);
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not remove collection: $e')));
      }
    }
  }

  void _showUploadSheet() {
    final c = context.nx;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: c.lineStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Text('Add photo', style: NxText.serif(size: 26, color: c.ink)),
              const SizedBox(height: 4),
              Text(
                'Stored on Cloudinary · EXIF extracted automatically',
                style: NxText.sans(size: 12.5, color: c.ink3),
              ),
              const SizedBox(height: 18),
              NxButton(
                'Choose from library',
                icon: LucideIcons.images,
                onPressed: () {
                  Navigator.pop(ctx);
                  _pickAndUpload(ImageSource.gallery);
                },
              ),
              const SizedBox(height: 10),
              NxButton(
                'Take photo',
                icon: LucideIcons.camera,
                onPressed: () {
                  Navigator.pop(ctx);
                  _pickAndUpload(ImageSource.camera);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(photosProvider(_filter));
    final collections = ref.watch(photoCollectionsProvider).value ?? const <Json>[];
    final activeChallenge = ref.watch(photoStatsProvider).value?.obj('active_challenge');
    final payload = async.value;
    final items = payload?.list('data') ?? const <Json>[];

    return NxPage(
      onRefresh: _refresh,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PERSONAL ARCHIVE', style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc)),
                  Text('Photography', style: NxText.serif(size: 36, color: c.ink, height: 1.05)),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => context.push('/photography/progress'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(NxRadius.pill),
                  border: Border.all(color: c.lineStrong),
                ),
                child: Icon(LucideIcons.trendingUp, size: 15, color: c.ink2),
              ),
            ),
            GestureDetector(
              onTap: _uploading ? null : _showUploadSheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: c.acc,
                  borderRadius: BorderRadius.circular(NxRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_uploading ? LucideIcons.loader : LucideIcons.plus, size: 15, color: const Color(0xFF06211E)),
                    const SizedBox(width: 6),
                    Text(
                      _uploading ? 'Uploading' : 'Upload',
                      style: NxText.sans(size: 12.5, weight: FontWeight.w700, color: const Color(0xFF06211E)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (activeChallenge != null) _activeChallengeBanner(c, activeChallenge),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(c, 'All', _collectionId == null && !_featured && _minScore == null, () {
                setState(() {
                  _collectionId = null;
                  _featured = false;
                  _camera = '';
                  _lens = '';
                  _aperture = '';
                  _minScore = null;
                });
              }),
              const SizedBox(width: 8),
              _chip(c, '★ Featured', _featured, () => setState(() => _featured = !_featured)),
              for (final s in [6, 7, 8]) ...[
                const SizedBox(width: 8),
                _chip(c, '$s+', _minScore == s, () => setState(() => _minScore = _minScore == s ? null : s)),
              ],
              for (final col in collections) ...[
                const SizedBox(width: 8),
                _chip(
                  c,
                  col.text('name'),
                  _collectionId == col.integer('id'),
                  () {
                    setState(() {
                      final cid = col.integer('id');
                      _collectionId = _collectionId == cid ? null : cid;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
        if (_collectionId != null)
          for (final col in collections)
            if (col.integer('id') == _collectionId)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: c.line),
                    bottom: BorderSide(color: c.line),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('COLLECTION', style: NxText.mono(size: 9, weight: FontWeight.w700, color: c.acc)),
                          Text(col.text('name'), style: NxText.serif(size: 20, color: c.ink, height: 1.1)),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _confirmDeleteCollection(col),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(NxRadius.pill),
                          border: Border.all(color: const Color(0x66EF4444)),
                        ),
                        child: Text(
                          'Remove',
                          style: NxText.sans(size: 12, weight: FontWeight.w600, color: const Color(0xFFF87171)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        const SizedBox(height: 16),
        if (payload == null && async.hasError)
          NxErrorState(error: async.error!, onRetry: _refresh)
        else if (payload == null)
          const NxPageSkeleton()
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(LucideIcons.camera, size: 32, color: c.ink3),
                const SizedBox(height: 10),
                Text('No photos yet', style: NxText.serif(size: 24, color: c.ink)),
                const SizedBox(height: 4),
                Text('Upload a shot to start your feed & get AI coaching.', style: NxText.sans(size: 13, color: c.ink3)),
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.85,
            ),
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final p = items[i];
              final id = p.integer('id');
              final thumb = p.str('thumb_url') ?? p.str('url');
              final fb = p.obj('ai_feedback');
              return GestureDetector(
                onTap: id == null ? null : () => context.push('/photography/$id'),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NxImage(url: thumb),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.65)],
                          ),
                        ),
                      ),
                      if (fb != null)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${fb.integer('score') ?? '-'}/10',
                              style: NxText.mono(size: 10, weight: FontWeight.w700, color: c.acc),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 9,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.str('title') ?? 'Untitled',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: NxText.sans(size: 12.5, weight: FontWeight.w600, color: Colors.white),
                            ),
                            if (p.str('focal_length') != null || p.str('aperture') != null)
                              Text(
                                [p.str('focal_length'), p.str('aperture'), p.integer('iso') != null ? 'ISO ${p.integer('iso')}' : null]
                                    .whereType<String>()
                                    .join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.mono(size: 9.5, color: Colors.white70),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _activeChallengeBanner(NexusColors c, Json ch) {
    final endsAt = DateTime.tryParse(ch.str('ends_at') ?? '');
    final daysLeft = endsAt == null ? null : endsAt.difference(DateTime.now()).inDays.clamp(0, 99);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: c.line),
          bottom: BorderSide(color: c.line),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  daysLeft != null ? 'ACTIVE CHALLENGE · ${daysLeft}D LEFT' : 'ACTIVE CHALLENGE',
                  style: NxText.mono(size: 9, weight: FontWeight.w700, color: c.acc),
                ),
                const SizedBox(height: 3),
                Text(ch.text('title'), style: NxText.serif(size: 21, color: c.ink, height: 1.1)),
                const SizedBox(height: 3),
                Text(
                  ch.text('prompt'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: NxText.sans(size: 12.5, color: c.ink2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: () => context.push('/photography/progress'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: c.acc,
                borderRadius: BorderRadius.circular(NxRadius.pill),
              ),
              child: Text(
                'Open',
                style: NxText.sans(size: 12, weight: FontWeight.w700, color: const Color(0xFF06211E)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(NexusColors c, String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: active ? c.acc.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(NxRadius.pill),
          border: Border.all(color: active ? c.acc : c.line),
        ),
        child: Text(
          label,
          style: NxText.sans(size: 12, weight: FontWeight.w600, color: active ? c.acc : c.ink2),
        ),
      ),
    );
  }
}
