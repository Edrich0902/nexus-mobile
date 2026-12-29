import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/photography/photography_screen.dart';

final photoDetailProvider = FutureProvider.autoDispose.family<Json, int>(
  (ref, id) async =>
      asJson(await ref.watch(apiClientProvider).get('/photos/$id')).obj('data') ??
      const <String, dynamic>{},
);

class PhotoDetailScreen extends ConsumerStatefulWidget {
  const PhotoDetailScreen({required this.photoId, super.key});

  final int photoId;

  @override
  ConsumerState<PhotoDetailScreen> createState() => _PhotoDetailScreenState();
}

class _PhotoDetailScreenState extends ConsumerState<PhotoDetailScreen> {
  final _notesCtrl = TextEditingController();
  final _newColCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _captionCtrl = TextEditingController();
  final _newPresetCtrl = TextEditingController();

  String _mode = 'coach'; // coach | darkroom | info
  String _gridMode = 'off'; // off | thirds | golden | diag | cross
  bool _uploadingRetry = false;
  bool _splitMode = false;
  double _splitPos = 0.5;
  bool _showNewPreset = false;
  int? _selectedPresetId;
  double _exposure = 0;
  double _contrast = 0;
  double _highlights = 0;
  double _shadows = 0;
  double _saturation = 0;
  double _temperature = 0;
  double _vignette = 0;
  bool _hydrated = false;
  bool _showBefore = false;
  bool _showNewCol = false;
  bool _saving = false;
  bool _metaSaving = false;
  bool _colSaving = false;
  bool _analyzing = false;
  bool _exporting = false;
  Uint8List? _histThumbRgba;
  bool _histLoading = false;
  String? _histUrl;
  List<double>? _histLuma;
  List<double>? _histR;
  List<double>? _histG;
  List<double>? _histB;
  bool _clipShadows = false;
  bool _clipHighlights = false;

  @override
  void dispose() {
    _notesCtrl.dispose();
    _newColCtrl.dispose();
    _titleCtrl.dispose();
    _captionCtrl.dispose();
    _newPresetCtrl.dispose();
    super.dispose();
  }

  static const _gridOrder = ['off', 'thirds', 'golden', 'diag', 'cross'];
  static const _gridLabels = {'off': 'GRID', 'thirds': '3×3', 'golden': 'PHI', 'diag': 'DIAG', 'cross': 'CROSS'};

  void _cycleGrid() {
    final next = (_gridOrder.indexOf(_gridMode) + 1) % _gridOrder.length;
    setState(() => _gridMode = _gridOrder[next]);
  }

  Future<void> _uploadRetry(Json photo) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 100);
    if (picked == null || !mounted) return;
    setState(() => _uploadingRetry = true);
    try {
      final form = FormData.fromMap({
        'file': await MultipartFile.fromFile(picked.path, filename: picked.name),
        'parent_photo_id': widget.photoId,
        'title': '${photo.str('title') ?? 'Shot'} (Retry)',
      });
      final res = asJson(await ref.read(apiClientProvider).post('/photos', data: form));
      final createdId = res.obj('data')?.integer('id');
      ref
        ..invalidate(photoDetailProvider(widget.photoId))
        ..invalidate(photosProvider);
      if (mounted && createdId != null) context.push('/photography/$createdId');
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Retry upload failed: $e')));
    } finally {
      if (mounted) setState(() => _uploadingRetry = false);
    }
  }

  void _hydrate(Json photo) {
    if (_hydrated) return;
    _hydrated = true;
    _titleCtrl.text = photo.str('title') ?? '';
    _captionCtrl.text = photo.str('caption') ?? '';
    final e = photo.obj('edit_params');
    if (e != null) {
      _exposure = (e.number('exposure') ?? 0).clamp(-50, 50);
      _contrast = (e.number('contrast') ?? 0).clamp(-50, 50);
      _highlights = (e.number('highlights') ?? 0).clamp(-50, 50);
      _shadows = (e.number('shadows') ?? 0).clamp(-50, 50);
      _saturation = (e.number('saturation') ?? 0).clamp(-50, 50);
      _temperature = (e.number('temperature') ?? 0).clamp(-50, 50);
      _vignette = (e.number('vignette') ?? 0).clamp(0, 50);
    }
    final thumbUrl = photo.str('thumb_url') ?? photo.str('url');
    if (thumbUrl != null) _loadHistogramSource(thumbUrl);
  }

  Future<void> _loadHistogramSource(String url) async {
    if (_histLoading || _histUrl == url) return;
    _histLoading = true;
    _histUrl = url;
    try {
      final resp = await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
      final bytes = resp.data;
      if (bytes == null || bytes.isEmpty) return;
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes), targetWidth: 96);
      try {
        final frame = await codec.getNextFrame();
        final img = frame.image;
        final bd = await img.toByteData();
        img.dispose();
        if (bd == null || !mounted) return;
        _histThumbRgba = bd.buffer.asUint8List();
        _recomputeHistogram();
      } finally {
        codec.dispose();
      }
    } on Object {
      // Non-critical preview aid.
    } finally {
      _histLoading = false;
    }
  }

  void _recomputeHistogram() {
    final rgba = _histThumbRgba;
    if (rgba == null || rgba.isEmpty) return;
    final m = _colorMatrix();
    final rBins = List<int>.filled(48, 0);
    final gBins = List<int>.filled(48, 0);
    final bBins = List<int>.filled(48, 0);
    final lBins = List<int>.filled(48, 0);
    var shadowClips = 0;
    var hiClips = 0;
    final totalPx = rgba.length ~/ 4;
    if (totalPx == 0) return;

    for (var i = 0; i < rgba.length; i += 4) {
      final sr = rgba[i].toDouble();
      final sg = rgba[i + 1].toDouble();
      final sb = rgba[i + 2].toDouble();
      final r = (m[0] * sr + m[1] * sg + m[2] * sb + m[4]).clamp(0.0, 255.0).round();
      final g = (m[5] * sr + m[6] * sg + m[7] * sb + m[9]).clamp(0.0, 255.0).round();
      final b = (m[10] * sr + m[11] * sg + m[12] * sb + m[14]).clamp(0.0, 255.0).round();
      final l = (0.2126 * r + 0.7152 * g + 0.0722 * b).clamp(0.0, 255.0).round();
      rBins[(r * 47) ~/ 255]++;
      gBins[(g * 47) ~/ 255]++;
      bBins[(b * 47) ~/ 255]++;
      lBins[(l * 47) ~/ 255]++;
      if (l <= 3) shadowClips++;
      if (l >= 252) hiClips++;
    }

    var maxVal = 1;
    for (var i = 0; i < 48; i++) {
      if (rBins[i] > maxVal) maxVal = rBins[i];
      if (gBins[i] > maxVal) maxVal = gBins[i];
      if (bBins[i] > maxVal) maxVal = bBins[i];
      if (lBins[i] > maxVal) maxVal = lBins[i];
    }

    if (!mounted) return;
    setState(() {
      _histR = rBins.map((v) => v / maxVal).toList();
      _histG = gBins.map((v) => v / maxVal).toList();
      _histB = bBins.map((v) => v / maxVal).toList();
      _histLuma = lBins.map((v) => v / maxVal).toList();
      _clipShadows = shadowClips / totalPx > 0.02;
      _clipHighlights = hiClips / totalPx > 0.02;
    });
  }

  void _showHistogramGuide() {
    final c = context.nx;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.lineStrong)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('DARKROOM GUIDE', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(height: 4),
            Text('How to read a histogram', style: NxText.serif(size: 23, color: c.ink)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('• Left = dark shadows\n• Middle = normal tones\n• Right = bright highlights', style: NxText.sans(size: 13, color: c.ink2, height: 1.5)),
            const SizedBox(height: 10),
            Text('Lines:\n• White — overall brightness\n• Red — skin, sunsets, warm light\n• Green — plants, grass, midtones\n• Blue — sky, water, cool shadows', style: NxText.sans(size: 13, color: c.ink2, height: 1.45)),
            const SizedBox(height: 10),
            Text('• S (blue): crushed blacks → lift Shadows / Exposure\n• H (red): blown whites → lower Highlights / Exposure', style: NxText.sans(size: 13, color: c.ink2, height: 1.45)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Got it', style: NxText.sans(color: c.acc, weight: FontWeight.w600))),
        ],
      ),
    );
  }

  Map<String, dynamic> get _editPayload => {
        'exposure': _exposure.round(),
        'contrast': _contrast.round(),
        'highlights': _highlights.round(),
        'shadows': _shadows.round(),
        'saturation': _saturation.round(),
        'temperature': _temperature.round(),
        'vignette': _vignette.round(),
      };

  List<double> _colorMatrix() {
    final b = (_exposure + (_highlights + _shadows) * 0.25) * 1.6;
    final c = 1.0 + (_contrast / 100.0);
    final t = (1.0 - c) * 128.0 + b;
    final s = (1.0 + _saturation / 100.0).clamp(0.0, 2.0);
    final rTint = _temperature > 0 ? _temperature * 0.5 : 0.0;
    final bTint = _temperature < 0 ? -_temperature * 0.5 : 0.0;

    final sr = 0.2126 * (1 - s);
    final sg = 0.7152 * (1 - s);
    final sb = 0.0722 * (1 - s);

    return <double>[
      c * (sr + s), c * sg, c * sb, 0, t + rTint,
      c * sr, c * (sg + s), c * sb, 0, t,
      c * sr, c * sg, c * (sb + s), 0, t + bTint,
      0, 0, 0, 1, 0,
    ];
  }

  void _reset() {
    setState(() {
      _exposure = 0;
      _contrast = 0;
      _highlights = 0;
      _shadows = 0;
      _saturation = 0;
      _temperature = 0;
      _vignette = 0;
    });
    _recomputeHistogram();
  }

  void _applyAi(Json? suggested) {
    if (suggested == null) return;
    setState(() {
      _exposure = (suggested.number('exposure') ?? 0).clamp(-50, 50);
      _contrast = (suggested.number('contrast') ?? 0).clamp(-50, 50);
      _highlights = (suggested.number('highlights') ?? 0).clamp(-50, 50);
      _shadows = (suggested.number('shadows') ?? 0).clamp(-50, 50);
      _saturation = (suggested.number('saturation') ?? 0).clamp(-50, 50);
      _temperature = (suggested.number('temperature') ?? 0).clamp(-50, 50);
      _vignette = (suggested.number('vignette') ?? 0).clamp(0, 50);
      _mode = 'darkroom';
    });
    _recomputeHistogram();
  }

  Future<void> _savePreset() async {
    final name = _newPresetCtrl.text.trim();
    if (name.isEmpty) return;
    try {
      await ref.read(apiClientProvider).post('/photos/presets', data: {'name': name, 'params': _editPayload});
      _newPresetCtrl.clear();
      if (mounted) setState(() => _showNewPreset = false);
      ref.invalidate(photoPresetsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Preset saved')));
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save preset: $e')));
    }
  }

  Future<void> _confirmDeletePreset(Json preset) async {
    final pid = preset.integer('id');
    if (pid == null) return;
    final c = context.nx;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.lineStrong)),
        title: Text('Remove "${preset.text('name')}"?', style: NxText.serif(size: 22, color: c.ink)),
        content: Text('Saved photo edits stay untouched.', style: NxText.sans(size: 13, color: c.ink2)),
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
      await ref.read(apiClientProvider).delete('/photos/presets/$pid');
      if (_selectedPresetId == pid && mounted) setState(() => _selectedPresetId = null);
      ref.invalidate(photoPresetsProvider);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not remove preset: $e')));
    }
  }

  void _applyPreset(Json preset) {
    final e = preset.obj('params');
    if (e == null) return;
    setState(() {
      _selectedPresetId = preset.integer('id');
      _exposure = (e.number('exposure') ?? 0).clamp(-50, 50);
      _contrast = (e.number('contrast') ?? 0).clamp(-50, 50);
      _highlights = (e.number('highlights') ?? 0).clamp(-50, 50);
      _shadows = (e.number('shadows') ?? 0).clamp(-50, 50);
      _saturation = (e.number('saturation') ?? 0).clamp(-50, 50);
      _temperature = (e.number('temperature') ?? 0).clamp(-50, 50);
      _vignette = (e.number('vignette') ?? 0).clamp(0, 50);
    });
    _recomputeHistogram();
  }

  Future<void> _saveEdits() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(apiClientProvider).patch('/photos/${widget.photoId}', data: {'edit_params': _editPayload});
      ref.invalidate(photoDetailProvider(widget.photoId));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Edits saved')));
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save edits: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveMeta() async {
    if (_metaSaving) return;
    setState(() => _metaSaving = true);
    try {
      await ref.read(apiClientProvider).patch('/photos/${widget.photoId}', data: {
        'title': _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
        'caption': _captionCtrl.text.trim().isEmpty ? null : _captionCtrl.text.trim(),
      });
      ref
        ..invalidate(photoDetailProvider(widget.photoId))
        ..invalidate(photosProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Details saved')));
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save details: $e')));
    } finally {
      if (mounted) setState(() => _metaSaving = false);
    }
  }

  Future<void> _toggleCollection(Json photo, int colId) async {
    if (_colSaving) return;
    setState(() => _colSaving = true);
    final current = photo.list('collections').map((e) => e.integer('id')).whereType<int>().toSet();
    if (!current.add(colId)) current.remove(colId);
    try {
      await ref.read(apiClientProvider).patch('/photos/${widget.photoId}', data: {'collection_ids': current.toList()});
      ref
        ..invalidate(photoDetailProvider(widget.photoId))
        ..invalidate(photoCollectionsProvider)
        ..invalidate(photosProvider);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update collections: $e')));
    } finally {
      if (mounted) setState(() => _colSaving = false);
    }
  }

  Future<void> _createCollection(Json photo) async {
    final name = _newColCtrl.text.trim();
    if (name.isEmpty) return;
    try {
      final raw = asJson(await ref.read(apiClientProvider).post('/photos/collections', data: {'name': name}));
      final cid = raw.obj('data')?.integer('id');
      _newColCtrl.clear();
      if (mounted) setState(() => _showNewCol = false);
      ref.invalidate(photoCollectionsProvider);
      if (cid != null) await _toggleCollection(photo, cid);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create collection: $e')));
    }
  }

  Future<void> _analyze() async {
    if (_analyzing) return;
    setState(() => _analyzing = true);
    try {
      final notes = _notesCtrl.text.trim();
      await ref.read(apiClientProvider).post(
        '/photos/${widget.photoId}/analyze',
        data: {if (notes.isNotEmpty) 'notes': notes},
      );
      ref.invalidate(photoDetailProvider(widget.photoId));
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Analysis failed: $e')));
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _toggleFeatured(Json photo) async {
    try {
      await ref.read(apiClientProvider).patch('/photos/${widget.photoId}', data: {'is_featured': !photo.flag('is_featured')});
      ref
        ..invalidate(photoDetailProvider(widget.photoId))
        ..invalidate(photosProvider);
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update featured: $e')));
    }
  }

  Future<void> _downloadEdited(Json photo) async {
    final url = photo.str('url');
    if (url == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final resp = await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
      final bytes = resp.data;
      if (bytes == null || bytes.isEmpty) throw StateError('Empty image response');

      final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
      ui.Image? src;
      ui.Picture? picture;
      ui.Image? rendered;
      ByteData? outData;
      try {
        final frame = await codec.getNextFrame();
        src = frame.image;
        final w = src.width.toDouble();
        final h = src.height.toDouble();
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
        canvas.drawImage(src, Offset.zero, Paint()..colorFilter = ColorFilter.matrix(_colorMatrix()));
        if (_vignette > 0) {
          final center = Offset(w / 2, h / 2);
          final radius = (w > h ? w : h) * 0.72;
          canvas.drawRect(
            Rect.fromLTWH(0, 0, w, h),
            Paint()
              ..shader = RadialGradient(
                radius: 0.9,
                colors: [Colors.transparent, Colors.black.withValues(alpha: (_vignette / 70).clamp(0.0, 0.7))],
              ).createShader(Rect.fromCircle(center: center, radius: radius)),
          );
        }
        picture = recorder.endRecording();
        rendered = await picture.toImage(src.width, src.height);
        outData = await rendered.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        rendered?.dispose();
        picture?.dispose();
        src?.dispose();
        codec.dispose();
      }
      if (outData == null) throw StateError('Could not encode edited image');

      final hasAccess = await Gal.hasPermission();
      if (!hasAccess && !await Gal.requestPermission()) {
        throw StateError('Photos permission denied');
      }
      final name = (photo.str('title') ?? 'nexus-photo-${widget.photoId}').replaceAll(RegExp('[^a-zA-Z0-9_-]+'), '_');
      await Gal.putImageBytes(outData.buffer.asUint8List(), name: '$name-edited');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved edited photo to Photos')));
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $e')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openFullscreen(Json photo) {
    final c = context.nx;
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: const Color(0xF5040707),
        pageBuilder: (ctx, _, _) {
          var showBefore = false;
          return StatefulBuilder(
            builder: (ctx, setFsState) => Scaffold(
              backgroundColor: const Color(0xF5040707),
              body: Stack(
                fit: StackFit.expand,
                children: [
                  InteractiveViewer(
                    minScale: 1,
                    maxScale: 5,
                    child: Center(
                      child: ColorFiltered(
                        colorFilter: showBefore
                            ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                            : ColorFilter.matrix(_colorMatrix()),
                        child: NxImage(url: photo.str('url'), fit: BoxFit.contain),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                photo.str('title') ?? 'Untitled',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: NxText.serif(size: 20, color: Colors.white),
                              ),
                            ),
                            Listener(
                              onPointerDown: (_) => setFsState(() => showBefore = true),
                              onPointerUp: (_) => setFsState(() => showBefore = false),
                              onPointerCancel: (_) => setFsState(() => showBefore = false),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                                ),
                                child: Text(
                                  showBefore ? 'ORIGINAL' : 'BEFORE',
                                  style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: Colors.white),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _glassCircle(LucideIcons.x, () => Navigator.of(ctx).pop(), c),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(Json photo) async {
    final c = context.nx;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: c.lineStrong)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('DELETE PHOTO', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(height: 4),
            Text('Remove "${photo.str('title') ?? 'Untitled'}"?', style: NxText.serif(size: 24, color: c.ink)),
          ],
        ),
        content: Text('This permanently deletes the photo from Cloudinary and Nexus.', style: NxText.sans(size: 13.5, color: c.ink2, height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel', style: NxText.sans(color: c.ink2))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(apiClientProvider).delete('/photos/${widget.photoId}');
      ref
        ..invalidate(photosProvider)
        ..invalidate(photoCollectionsProvider);
      if (mounted) context.pop();
    } on Object catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not delete photo: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final async = ref.watch(photoDetailProvider(widget.photoId));
    final collections = ref.watch(photoCollectionsProvider).value ?? const <Json>[];
    final photo = async.value;
    if (photo != null && photo.isNotEmpty) _hydrate(photo);

    if (photo == null && async.hasError) {
      return NxPage(children: [NxErrorState(error: async.error!, onRetry: () => ref.invalidate(photoDetailProvider(widget.photoId)))]);
    }
    if (photo == null) {
      return const NxPage(children: [NxPageSkeleton()]);
    }

    final filmstrip = [
      photo.str('focal_length'),
      photo.str('aperture'),
      photo.str('shutter_speed'),
      if (photo.integer('iso') != null) 'ISO ${photo.integer('iso')}',
      photo.str('camera_model'),
    ].whereType<String>().where((s) => s.isNotEmpty).toList();

    final insets = ShellInsets.maybeOf(context);
    final topPad = insets?.top ?? MediaQuery.paddingOf(context).top;
    final bottomPad = (insets?.bottom ?? MediaQuery.paddingOf(context).bottom) + 20;

    return ColoredBox(
      color: c.amb,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.22,
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                child: NxImage(url: photo.str('url')),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: topPad),
            child: Column(
              children: [
                // Compact Title & Action Bar (shell provides back button)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 14, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          photo.str('title') ?? 'Untitled',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: NxText.serif(size: 22, color: c.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _glassCircle(LucideIcons.maximize2, () => _openFullscreen(photo), c),
                      const SizedBox(width: 6),
                      _glassCircle(LucideIcons.star, () => _toggleFeatured(photo), c, active: photo.flag('is_featured')),
                      const SizedBox(width: 6),
                      _glassCircle(_exporting ? LucideIcons.loader : LucideIcons.download, () => _downloadEdited(photo), c),
                      const SizedBox(width: 6),
                      _glassCircle(LucideIcons.trash2, () => _confirmDelete(photo), c, danger: true),
                    ],
                  ),
                ),

                // Pinned Sharp Print Stage (tap expand icon or double-tap for fullscreen pinch-to-zoom)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: GestureDetector(
                    onDoubleTap: () => _openFullscreen(photo),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(
                        height: MediaQuery.sizeOf(context).height * 0.28,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Color(0xFF060908)),
                            ColorFiltered(
                              colorFilter: _showBefore
                                  ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                                  : ColorFilter.matrix(_colorMatrix()),
                              child: NxImage(url: photo.str('url'), fit: BoxFit.contain),
                            ),
                            if (!_showBefore && _vignette > 0)
                              IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      radius: 0.9,
                                      colors: [Colors.transparent, Colors.black.withValues(alpha: (_vignette / 70).clamp(0.0, 0.7))],
                                    ),
                                  ),
                                ),
                              ),
                            if (_splitMode && !_showBefore)
                              Positioned.fill(
                                child: LayoutBuilder(
                                  builder: (_, box) => Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ClipRect(
                                        clipper: _LeftClipper(_splitPos),
                                        child: NxImage(url: photo.str('url'), fit: BoxFit.contain),
                                      ),
                                      GestureDetector(
                                        behavior: HitTestBehavior.translucent,
                                        onHorizontalDragUpdate: (d) {
                                          setState(() => _splitPos = (_splitPos + d.delta.dx / box.maxWidth).clamp(0.05, 0.95));
                                        },
                                        child: Stack(
                                          children: [
                                            Positioned(
                                              left: box.maxWidth * _splitPos - 1,
                                              top: 0,
                                              bottom: 0,
                                              width: 2,
                                              child: const ColoredBox(color: Colors.white),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (_gridMode != 'off')
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(painter: _CompositionGridPainter(mode: _gridMode)),
                                ),
                              ),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GestureDetector(
                                    onTap: _cycleGrid,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      margin: const EdgeInsets.only(right: 6),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.62),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _gridMode != 'off' ? c.acc : Colors.white.withValues(alpha: 0.25)),
                                      ),
                                      child: Text(
                                        _gridLabels[_gridMode] ?? 'GRID',
                                        style: NxText.mono(size: 9, weight: FontWeight.w700, color: _gridMode != 'off' ? c.acc : Colors.white),
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => setState(() => _splitMode = !_splitMode),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      margin: const EdgeInsets.only(right: 6),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.62),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _splitMode ? c.acc : Colors.white.withValues(alpha: 0.25)),
                                      ),
                                      child: Text(
                                        _splitMode ? 'SPLIT ON' : 'SPLIT',
                                        style: NxText.mono(size: 9, weight: FontWeight.w700, color: _splitMode ? c.acc : Colors.white),
                                      ),
                                    ),
                                  ),
                                  Listener(
                                    onPointerDown: (_) => setState(() => _showBefore = true),
                                    onPointerUp: (_) => setState(() => _showBefore = false),
                                    onPointerCancel: (_) => setState(() => _showBefore = false),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.62),
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(color: _showBefore ? c.acc : Colors.white.withValues(alpha: 0.25)),
                                      ),
                                      child: Text(
                                        _showBefore ? 'ORIGINAL' : 'HOLD BEFORE',
                                        style: NxText.mono(size: 9, weight: FontWeight.w700, color: _showBefore ? c.acc : Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Compact EXIF Filmstrip
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Text(
                      filmstrip.isNotEmpty
                          ? filmstrip.join('  ·  ')
                          : (photo.integer('width') != null && photo.integer('height') != null
                              ? '${photo.integer('width')} × ${photo.integer('height')}  ·  No camera EXIF'
                              : 'No camera EXIF recorded'),
                      style: NxText.mono(size: 10.5, color: c.ink3),
                    ),
                  ),
                ),

                // Shared Design-System Segmented Tabs
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: NxPillNav<String>(
                    expand: true,
                    value: _mode,
                    onChanged: (v) => setState(() => _mode = v),
                    items: const [
                      ('coach', 'Coach'),
                      ('darkroom', 'Darkroom'),
                      ('info', 'Info'),
                    ],
                  ),
                ),

                // Independently Scrollable Studio Panel
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: SingleChildScrollView(
                      key: ValueKey(_mode),
                      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomPad),
                      child: _mode == 'coach'
                          ? _coachPane(c, photo)
                          : _mode == 'darkroom'
                              ? _darkroomPane(c, photo)
                              : _infoPane(c, photo, collections),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _coachPane(NexusColors c, Json photo) {
    final fb = photo.obj('ai_feedback');
    final rec = fb?.obj('recommended_settings');
    final score = fb?.integer('score') ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fb != null) ...[
          Row(
            children: [
              SizedBox(
                width: 60,
                height: 60,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: (score / 10).clamp(0.0, 1.0),
                      strokeWidth: 4.5,
                      color: c.acc,
                      backgroundColor: c.line,
                    ),
                    Center(child: Text('$score/10', style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: c.ink))),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(fb.text('summary'), style: NxText.sans(size: 13, color: c.ink2, height: 1.45))),
            ],
          ),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: _notesCtrl,
          maxLines: 2,
          style: NxText.sans(size: 13, color: c.ink),
          decoration: InputDecoration(
            hintText: 'Optional intent (e.g. handheld at dusk)',
            hintStyle: NxText.sans(size: 12.5, color: c.ink3),
            filled: true,
            fillColor: c.tint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.line)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.line)),
          ),
        ),
        const SizedBox(height: 10),
        NxButton(_analyzing ? 'Analyzing…' : (fb != null ? 'Re-analyze shot' : 'Analyze with Gemini'), icon: LucideIcons.sparkles, onPressed: _analyzing ? null : _analyze),
        if (fb != null) ...[
          if (fb.obj('suggested_edits') != null) ...[
            const SizedBox(height: 10),
            NxButton('Apply AI suggested edits', icon: LucideIcons.wandSparkles, onPressed: () => _applyAi(fb.obj('suggested_edits'))),
          ],
          if (fb.obj('skill_scores') != null) ...[
            const SizedBox(height: 18),
            Text('SKILL SCORES', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(height: 8),
            for (final entry in [('Composition', 'composition'), ('Lighting', 'lighting'), ('Color', 'color'), ('Exposure', 'exposure'), ('Focus', 'focus')])
              if (fb.obj('skill_scores')!.number(entry.$2) != null) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(entry.$1, style: NxText.sans(size: 12.5, color: c.ink2)),
                    Text('${fb.obj('skill_scores')!.integer(entry.$2)}/10', style: NxText.mono(size: 11, weight: FontWeight.w700, color: c.ink)),
                  ],
                ),
                const SizedBox(height: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (fb.obj('skill_scores')!.number(entry.$2)! / 10).clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: c.tint,
                    valueColor: AlwaysStoppedAnimation(c.acc),
                  ),
                ),
                const SizedBox(height: 8),
              ],
          ],
          if (fb.obj('reshoot_drill') != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line), bottom: BorderSide(color: c.line))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('RE-SHOOT DRILL', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
                  const SizedBox(height: 4),
                  Text(fb.obj('reshoot_drill')!.text('title'), style: NxText.serif(size: 20, color: c.ink)),
                  const SizedBox(height: 6),
                  Text(fb.obj('reshoot_drill')!.text('instructions'), style: NxText.sans(size: 13, color: c.ink2, height: 1.45)),
                  const SizedBox(height: 6),
                  Text(fb.obj('reshoot_drill')!.text('target_setting'), style: NxText.mono(size: 11, color: c.acc)),
                  const SizedBox(height: 4),
                  Text('Goal: ${fb.obj('reshoot_drill')!.text('goal')}', style: NxText.sans(size: 12, color: c.ink3)),
                  const SizedBox(height: 10),
                  NxButton(_uploadingRetry ? 'Uploading…' : 'Upload retry shot', icon: LucideIcons.upload, onPressed: _uploadingRetry ? null : () => _uploadRetry(photo)),
                ],
              ),
            ),
          ],
          if (photo.obj('parent_photo') != null || photo.list('retries').isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(photo.obj('parent_photo') != null ? 'ORIGINAL SHOT' : 'RETRIES', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(height: 6),
            if (photo.obj('parent_photo') != null) _linkedShotRow(c, photo.obj('parent_photo')!),
            for (final rt in photo.list('retries')) _linkedShotRow(c, rt),
          ],
          if (rec != null) ...[
            const SizedBox(height: 20),
            Text('TARGET SETTINGS FOR THIS SHOT', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(height: 8),
            Column(
              children: [
                for (final item in [
                  ('APERTURE', rec.str('aperture'), photo.str('aperture')),
                  ('SHUTTER', rec.str('shutter_speed'), photo.str('shutter_speed')),
                  ('ISO', rec.str('iso'), photo.integer('iso') != null ? 'ISO ${photo.integer('iso')}' : null),
                  ('FOCAL', rec.str('focal_length'), photo.str('focal_length')),
                  ('MODE', rec.str('mode'), null),
                  ('WHITE BAL.', rec.str('white_balance'), null),
                  ('METERING', rec.str('metering'), null),
                ])
                  if (item.$2 != null && item.$2!.trim().isNotEmpty)
                    _compactDialRow(c, item.$1, item.$2!, item.$3),
              ],
            ),
            if (rec.str('why') != null && rec.text('why').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(rec.text('why'), style: NxText.sans(size: 13, color: c.ink2, height: 1.5)),
            ],
          ],
          const SizedBox(height: 16),
          _fbLine(c, 'COMPOSITION', fb.text('composition')),
          _fbLine(c, 'LIGHTING', fb.text('lighting')),
          _fbLine(c, 'COLOR', fb.text('color')),
          _fbLine(c, 'SHOOTING NOTES', fb.text('settings_advice')),
        ],
      ],
    );
  }

  Widget _darkroomPane(NexusColors c, Json photo) {
    final suggested = photo.obj('ai_feedback')?.obj('suggested_edits');
    final presets = ref.watch(photoPresetsProvider).value ?? const <Json>[];
    final selectedPreset = _selectedPresetId == null
        ? null
        : presets.cast<Json?>().firstWhere((p) => p?.integer('id') == _selectedPresetId, orElse: () => null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live RGB + Luma Histogram
        Row(
          children: [
            Text('HISTOGRAM', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _showHistogramGuide,
              child: Icon(LucideIcons.circleHelp, size: 13.5, color: c.ink3),
            ),
            const Spacer(),
            _clipBadge('S', _clipShadows, const Color(0xFF60A5FA), c),
            const SizedBox(width: 5),
            _clipBadge('H', _clipHighlights, const Color(0xFFF87171), c),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          height: 64,
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: const Color(0x66000000),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.line),
          ),
          child: _histLuma == null
              ? Center(child: Text('Loading histogram…', style: NxText.mono(size: 9.5, color: c.ink3)))
              : ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: CustomPaint(
                    painter: _HistogramPainter(r: _histR!, g: _histG!, b: _histB!, luma: _histLuma!),
                  ),
                ),
        ),
        // Saved Presets
        Row(
          children: [
            Text('PRESETS', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const Spacer(),
            TextButton(onPressed: () => setState(() => _showNewPreset = !_showNewPreset), child: Text('+ Save look', style: NxText.sans(size: 12, color: c.acc))),
          ],
        ),
        if (_showNewPreset) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _newPresetCtrl,
                  style: NxText.sans(size: 13, color: c.ink),
                  decoration: InputDecoration(
                    hintText: 'Preset name',
                    isDense: true,
                    filled: true,
                    fillColor: c.tint,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _savePreset, child: const Text('Save')),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (presets.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final pr in presets)
                GestureDetector(
                  onTap: () => _applyPreset(pr),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _selectedPresetId == pr.integer('id') ? c.acc.withValues(alpha: 0.16) : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: _selectedPresetId == pr.integer('id') ? c.acc : c.line),
                    ),
                    child: Text(
                      pr.text('name'),
                      style: NxText.sans(size: 12, weight: FontWeight.w600, color: _selectedPresetId == pr.integer('id') ? c.acc : c.ink2),
                    ),
                  ),
                ),
            ],
          ),
          if (selectedPreset != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _confirmDeletePreset(selectedPreset),
                child: Text('Remove preset', style: NxText.sans(size: 11.5, color: const Color(0xFFF87171))),
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],
        if (suggested != null) ...[
          NxButton('Apply AI suggested edits', icon: LucideIcons.wandSparkles, onPressed: () => _applyAi(suggested)),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Text('ADJUSTMENTS', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const Spacer(),
            TextButton(onPressed: _reset, child: Text('Reset all', style: NxText.sans(size: 12, color: c.ink3))),
          ],
        ),
        _slider(c, 'Exposure', _exposure, -50, 50, (v) { setState(() => _exposure = v); _recomputeHistogram(); }),
        _slider(c, 'Contrast', _contrast, -50, 50, (v) { setState(() => _contrast = v); _recomputeHistogram(); }),
        _slider(c, 'Highlights', _highlights, -50, 50, (v) { setState(() => _highlights = v); _recomputeHistogram(); }),
        _slider(c, 'Shadows', _shadows, -50, 50, (v) { setState(() => _shadows = v); _recomputeHistogram(); }),
        _slider(c, 'Saturation', _saturation, -50, 50, (v) { setState(() => _saturation = v); _recomputeHistogram(); }),
        _slider(c, 'Temperature', _temperature, -50, 50, (v) { setState(() => _temperature = v); _recomputeHistogram(); }),
        _slider(c, 'Vignette', _vignette, 0, 50, (v) { setState(() => _vignette = v); _recomputeHistogram(); }),
        const SizedBox(height: 12),
        NxButton(_saving ? 'Saving…' : 'Save edits', icon: LucideIcons.check, onPressed: _saving ? null : _saveEdits),
        const SizedBox(height: 8),
        NxButton(_exporting ? 'Saving to Photos…' : 'Save full-res edited to Photos', icon: LucideIcons.download, onPressed: _exporting ? null : () => _downloadEdited(photo)),
      ],
    );
  }

  Widget _infoPane(NexusColors c, Json photo, List<Json> collections) {
    final assignedIds = photo.list('collections').map((e) => e.integer('id')).whereType<int>().toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('TECHNICAL SHEET', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
        const SizedBox(height: 8),
        Column(
          children: [
            _exifRow(c, 'CAMERA', [photo.str('camera_make'), photo.str('camera_model')].whereType<String>().join(' ')),
            _exifRow(c, 'LENS', photo.str('lens')),
            _exifRow(c, 'FOCAL', photo.str('focal_length')),
            _exifRow(c, 'APERTURE', photo.str('aperture')),
            _exifRow(c, 'SHUTTER', photo.str('shutter_speed')),
            _exifRow(c, 'ISO', photo.integer('iso') != null ? 'ISO ${photo.integer('iso')}' : null),
            _exifRow(c, 'RESOLUTION', photo.integer('width') != null && photo.integer('height') != null ? '${photo.integer('width')} × ${photo.integer('height')}' : null),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text('COLLECTIONS', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
            const Spacer(),
            TextButton(onPressed: () => setState(() => _showNewCol = !_showNewCol), child: Text('+ New', style: NxText.sans(size: 12, color: c.acc))),
          ],
        ),
        if (_showNewCol) ...[
          Row(
            children: [
              Expanded(child: TextField(controller: _newColCtrl, style: NxText.sans(size: 13, color: c.ink), decoration: InputDecoration(hintText: 'Collection name', isDense: true, filled: true, fillColor: c.tint, border: OutlineInputBorder(borderRadius: BorderRadius.circular(999))))),
              const SizedBox(width: 8),
              FilledButton(onPressed: () => _createCollection(photo), child: const Text('Add')),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final col in collections)
              Builder(
                builder: (_) {
                  final cid = col.integer('id') ?? 0;
                  final active = assignedIds.contains(cid);
                  return GestureDetector(
                    onTap: _colSaving ? null : () => _toggleCollection(photo, cid),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? c.acc.withValues(alpha: 0.16) : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: active ? c.acc : c.line),
                      ),
                      child: Text('${active ? '✓' : '+'} ${col.text('name')}', style: NxText.sans(size: 12, weight: FontWeight.w600, color: active ? c.acc : c.ink2)),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 22),
        Text('DETAILS', style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
        const SizedBox(height: 8),
        TextField(controller: _titleCtrl, style: NxText.sans(size: 13.5, color: c.ink), decoration: InputDecoration(labelText: 'Title', filled: true, fillColor: c.tint, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.line)))),
        const SizedBox(height: 10),
        TextField(controller: _captionCtrl, maxLines: 3, style: NxText.sans(size: 13.5, color: c.ink), decoration: InputDecoration(labelText: 'Caption / story', filled: true, fillColor: c.tint, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.line)))),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: NxButton(_metaSaving ? 'Saving…' : 'Save details', onPressed: _metaSaving ? null : _saveMeta),
        ),
      ],
    );
  }

  Widget _clipBadge(String label, bool active, Color activeColor, NexusColors c) => Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? activeColor.withValues(alpha: 0.2) : Colors.transparent,
          border: Border.all(color: active ? activeColor : c.line),
        ),
        child: Text(label, style: NxText.mono(size: 8.5, weight: FontWeight.w700, color: active ? activeColor : c.ink3)),
      );

  Widget _glassCircle(IconData icon, VoidCallback onTap, NexusColors c, {bool active = false, bool danger = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? c.acc.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.35),
            border: Border.all(color: active ? c.acc : (danger ? const Color(0x66EF4444) : c.lineStrong)),
          ),
          child: Icon(icon, size: 16, color: active ? c.acc : (danger ? const Color(0xFFF87171) : c.ink)),
        ),
      );

  Widget _compactDialRow(NexusColors c, String label, String target, String? now) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            SizedBox(
              width: 88,
              child: Text(label, style: NxText.mono(size: 9.5, color: c.ink3)),
            ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (now != null && now.trim().isNotEmpty) ...[
                    Text(now, style: NxText.mono(size: 11, color: c.ink3)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(LucideIcons.arrowRight, size: 11, color: c.ink3),
                    ),
                  ],
                  Flexible(
                    child: Text(
                      target,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: NxText.mono(size: 12.5, weight: FontWeight.w700, color: c.acc),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _exifRow(NexusColors c, String label, String? value) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            Text(label, style: NxText.mono(size: 9.5, color: c.ink3)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value != null && value.trim().isNotEmpty ? value : '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: NxText.mono(size: 12, weight: FontWeight.w600, color: c.ink),
              ),
            ),
          ],
        ),
      );

  Widget _slider(NexusColors c, String label, double value, double min, double max, ValueChanged<double> onChanged) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Column(
          children: [
            Row(
              children: [
                Text(label, style: NxText.sans(size: 12, color: c.ink2)),
                const Spacer(),
                Text(
                  value.round() > 0 ? '+${value.round()}' : '${value.round()}',
                  style: NxText.mono(size: 11, weight: value.round() != 0 ? FontWeight.w700 : FontWeight.w400, color: value.round() != 0 ? c.acc : c.ink3),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(value: value, min: min, max: max, activeColor: c.acc, onChanged: onChanged),
            ),
          ],
        ),
      );

  Widget _linkedShotRow(NexusColors c, Json shot) {
    final id = shot.integer('id');
    final score = shot.obj('ai_feedback')?.integer('score');
    return InkWell(
      onTap: id == null ? null : () => context.push('/photography/$id'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 44, height: 44, child: NxImage(url: shot.str('thumb_url') ?? shot.str('url'))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(shot.str('title') ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: NxText.sans(size: 13, color: c.ink)),
            ),
            if (score != null) Text('$score/10', style: NxText.mono(size: 11.5, weight: FontWeight.w700, color: c.acc)),
          ],
        ),
      ),
    );
  }

  Widget _fbLine(NexusColors c, String label, String text) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 12),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: NxText.mono(size: 9.5, weight: FontWeight.w700, color: c.acc)),
          const SizedBox(height: 4),
          Text(text, style: NxText.sans(size: 13, color: c.ink2, height: 1.5)),
        ],
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  _LeftClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClipper old) => old.fraction != fraction;
}

class _HistogramPainter extends CustomPainter {
  _HistogramPainter({required this.r, required this.g, required this.b, required this.luma});

  final List<double> r;
  final List<double> g;
  final List<double> b;
  final List<double> luma;

  void _drawCurve(Canvas canvas, Size size, List<double> bins, Color stroke, Color fill) {
    final path = Path()..moveTo(0, size.height);
    for (var i = 0; i < bins.length; i++) {
      final x = (i / (bins.length - 1)) * size.width;
      final y = size.height - bins[i] * (size.height - 4);
      path.lineTo(x, y);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = fill)
      ..drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawCurve(canvas, size, r, const Color(0xCCEF4444), const Color(0x22EF4444));
    _drawCurve(canvas, size, g, const Color(0xCC34D399), const Color(0x2234D399));
    _drawCurve(canvas, size, b, const Color(0xCC60A5FA), const Color(0x2260A5FA));
    _drawCurve(canvas, size, luma, const Color(0xB3FFFFFF), const Color(0x1AFFFFFF));
  }

  @override
  bool shouldRepaint(_HistogramPainter old) => old.luma != luma;
}

class _CompositionGridPainter extends CustomPainter {
  _CompositionGridPainter({required this.mode});

  final String mode;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x8CFFFFFF)
      ..strokeWidth = 0.9;

    switch (mode) {
      case 'thirds':
        for (final f in [1 / 3, 2 / 3]) {
          canvas
            ..drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), paint)
            ..drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), paint);
        }
      case 'golden':
        for (final f in [0.382, 0.618]) {
          canvas
            ..drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), paint)
            ..drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), paint);
        }
      case 'diag':
        canvas
          ..drawLine(Offset.zero, Offset(size.width, size.height), paint)
          ..drawLine(Offset(size.width, 0), Offset(0, size.height), paint);
      case 'cross':
        canvas
          ..drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), paint)
          ..drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_CompositionGridPainter old) => old.mode != mode;
}
