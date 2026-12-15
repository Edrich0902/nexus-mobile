import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/format.dart';
import 'package:nexus_mobile/design/art_ambient.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';
import 'package:nexus_mobile/features/collections/collection_fields.dart';
import 'package:nexus_mobile/features/home/home_modules.dart';
import 'package:nexus_mobile/features/listening/listening.dart';
import 'package:nexus_mobile/features/listening/live_position.dart';
import 'package:nexus_mobile/features/listening/player.dart';
import 'package:nexus_mobile/features/listening/player_sheet.dart';
import 'package:nexus_mobile/features/listening/spotify_api.dart';
import 'package:nexus_mobile/features/listening/spotify_playlist.dart';

typedef _Hero = ({bool live, String name, String? uri, String? art, String? album, List<Json> artists, DateTime? when});

/// Listening home (web SpotifyView): the live or last track as the stage,
/// listening fields, recent plays, track character, playlists, on repeat and
/// suggestions.
class ListeningScreen extends ConsumerWidget {
  const new({super.key});

  _Hero? _hero(PlayerState p, List<Json> recent) {
    if (p.item case final item? when item.str('name') != null) {
      return (
        live: true,
        name: item.text('name'),
        uri: item.str('uri'),
        art: p.art,
        album: item.obj('album')?.str('name'),
        artists: item.list('artists').where((a) => a.str('id') != null).toList(),
        when: null,
      );
    }
    final last = recent.map((r) => (r, r.obj('track'))).where((e) => e.$2 != null).firstOrNull;
    if (last == null) return null;
    final (row, track) = (last.$1, last.$2!);
    return (
      live: false,
      name: track.text('name'),
      uri: track.str('uri'),
      art: track.str('album_image_url'),
      album: track.str('album_name'),
      artists: track.list('artists').where((a) => a.str('id') != null).toList(),
      when: DateTime.tryParse(row.text('played_at')),
    );
  }

  Future<void> _refresh(WidgetRef ref) async {
    refreshListening(ref);
    await ref.read(playerProvider.notifier).refresh();
  }

  Future<void> _disconnect(BuildContext context, WidgetRef ref) async {
    final ok = await showNxConfirm(
      context,
      message: 'Disconnect Spotify from Nexus?',
      confirmLabel: 'Disconnect',
      cancelLabel: 'Cancel',
    );
    if (!ok) return;
    try {
      await ref.read(spotifyApiProvider).disconnect();
      refreshListening(ref);
    } on Object catch (e) {
      if (context.mounted) showApiError(context, e, 'Could not disconnect.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(spotifyStatusProvider);
    if (status.isLoading && !status.hasValue) return const NxPageSkeleton();
    if (!(status.value?.flag('connected') ?? false)) {
      return NxPage(
        onRefresh: () async => ref.invalidate(spotifyStatusProvider),
        children: [
          NxStage(
            eyebrow: 'Listening',
            title: 'Bring your',
            accent: 'music in',
            lede: 'Connect Spotify to control playback from anywhere in Nexus, see what you have been playing and keep your playlists close. Audio stays on Spotify.',
            visual: const SpotifyMark(),
            actions: [NxButton('Connect Spotify', onPressed: () => connectSpotify(context, ref))],
          ),
        ],
      );
    }

    final c = context.nx;
    final player = ref.watch(playerProvider);
    final recentAsync = ref.watch(recentlyPlayedProvider);
    final recent = (recentAsync.value ?? const <Json>[]).where((r) => r.obj('track') != null).take(8).toList();
    final taste = ref.watch(spotifyTasteProvider).value;
    final summary = taste?.obj('summary');
    final playlists = ref.watch(spotifyPlaylistsProvider);
    final suggestions = ref.watch(spotifySuggestionsProvider).value ?? const [];
    final onRepeat = (taste?.list('on_repeat') ?? const []).take(6).toList();
    final genres = (taste?.list('genres') ?? const []).take(8).map((g) => capitalise(g.str('genre'))).toList();
    final hero = _hero(player, recentAsync.value ?? const []);
    final (title, accent) = hero == null ? ('Your', 'listening') : splitTrackTitle(hero.name);
    final device = player.device?.str('name');
    final own = (playlists.value ?? const []).where((p) => p.flag('is_owner')).length;

    return ArtAmbient(
      url: hero?.art,
      child: ColoredBox(
        color: c.surface2,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _AuroraBackdrop(active: (hero?.live ?? false) && player.isPlaying, artUrl: hero?.art),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            c.surface2.withValues(alpha: 0.35),
                            c.surface2.withValues(alpha: 0.85),
                            c.surface2,
                          ],
                          stops: const [0.0, 0.45, 0.8, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            NxPage(
              transparent: true,
              onRefresh: () => _refresh(ref),
              children: [
                NxStage(
                  live: (hero?.live ?? false) && player.isPlaying,
                  eyebrow: hero == null
                      ? 'Listening'
                      : hero.live
                      ? '${player.isPlaying ? 'Playing' : 'Paused'}${device == null ? '' : ' on $device'}'
                      : 'Last played · ${relativeTime(hero.when)}',
                  title: title,
                  accent: accent,
                  progressRail: (hero?.live ?? false) ? const _TrackRail() : null,
                  visual: hero?.art == null
                      ? Icon(LucideIcons.headphones, size: 48, color: c.ink3)
                      : NxImage(url: hero!.art),
                  ledeWidget: hero == null ? null : _ArtistLinks(artists: hero.artists, album: hero.album),
                  lede: hero == null
                      ? 'Nothing has played yet. Start something on Spotify and it shows up here.'
                      : null,
                  actions: [
                    _StageControls(
                      live: hero?.live ?? false,
                      uri: hero?.uri,
                      onDisconnect: () => _disconnect(context, ref),
                    ),
                  ],
                ),
                if (player.hasTrack) ...[
                  const NxSectionHeader('Track character', top: 26),
                  NxPanel(child: TrackCharacter(player: player)),
                ],
                const SizedBox(height: 22),
                _RevealIn(
                  delayMs: 60,
                  child: CollectionFields(
                    section: SectionKey.listening,
                    fields: [
                      CollectionField(
                        key: 'plays',
                        label: 'Plays this week',
                        value: summary?.integer('plays_last_7d')?.toString() ?? '—',
                        sub: summary == null
                            ? 'Sync to count your plays'
                            : plural(summary.integer('unique_tracks_last_7d') ?? 0, 'different track'),
                        span: 2,
                      ),
                      if (summary?.str('top_genre') case final genre?)
                        CollectionField(
                          key: 'genre',
                          label: 'Top genre',
                          title: capitalise(genre),
                          variant: FieldVariant.tint,
                          to: '/spotify/stats',
                        )
                      else
                        const CollectionField(
                          key: 'genre',
                          label: 'Top genre',
                          title: 'After a sync',
                          variant: FieldVariant.outline,
                        ),
                      CollectionField(
                        key: 'peak',
                        label: 'You listen most',
                        title: capitalise(summary?.str('peak_bucket')).ifBlank('—'),
                        variant: summary?.str('peak_bucket') == null ? FieldVariant.outline : FieldVariant.tint,
                      ),
                      CollectionField(
                        key: 'playlists',
                        label: 'Playlists',
                        value: '${playlists.value?.length ?? '—'}',
                        sub: own > 0 ? '$own made by you' : null,
                        variant: FieldVariant.outline,
                        span: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const ListeningNav(value: '/spotify'),
                if (status.value?.flag('needs_reauth') ?? false) ...[
                  const SizedBox(height: 18),
                  NxPanel(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            [
                              'Spotify needs re-authorising',
                              if (status.value!.strings('missing_scopes') case final s when s.isNotEmpty)
                                '(missing ${s.join(', ')})',
                            ].join(' '),
                            style: NxText.sans(size: 13.5, color: c.ink2),
                          ),
                        ),
                        NxButton('Reconnect', compact: true, onPressed: () => connectSpotify(context, ref)),
                      ],
                    ),
                  ),
                ],
                NxSectionHeader(
                  'Recently played',
                  actionLabel: 'Your stats',
                  onAction: () => context.go('/spotify/stats'),
                ),
                if (recentAsync.isLoading && recent.isEmpty)
                  const NxSkeleton(height: 200, radius: NxRadius.lg)
                else if (recent.isEmpty)
                  Text('No recent plays yet. Listen on Spotify, then sync.', style: NxText.muted(context, size: 14))
                else
                  _RevealIn(
                    delayMs: 120,
                    child: TrackList(
                      tracks: [for (final r in recent) r.obj('track')!],
                      meta: (i, _) => relativeTime(DateTime.tryParse(recent[i].text('played_at'))),
                    ),
                  ),
                NxSectionHeader(
                  'Playlists',
                  actionLabel: 'New playlist',
                  onAction: () async {
                    final created = await showPlaylistSheet(context);
                    if (created?.str('id') case final id? when context.mounted) {
                      unawaited(context.push('/spotify/playlists/$id'));
                    }
                  },
                ),
                if (playlists.isLoading && !playlists.hasValue)
                  const NxSkeleton(height: 180, radius: NxRadius.lg)
                else if (playlists.value?.isEmpty ?? true)
                  Text('No playlists synced yet.', style: NxText.muted(context, size: 14))
                else
                  _RevealIn(
                    delayMs: 180,
                    child: NxGrid(
                      children: [
                        for (final p in playlists.value!)
                          NxCoverCard(
                            title: p.text('name'),
                            subtitle: plural(p.integer('item_count') ?? 0, 'track'),
                            url: p.str('image_url'),
                            fallbackIcon: LucideIcons.listMusic,
                            onTap: () => context.push('/spotify/playlists/${p.text('id')}'),
                          ),
                      ],
                    ),
                  ),
                const NxSectionHeader('On repeat'),
                if (onRepeat.isEmpty)
                  Text('Play a track a few times this week and it lands here.', style: NxText.muted(context, size: 14))
                else
                  _RevealIn(
                    delayMs: 220,
                    child: TrackList(
                      tracks: [for (final r in onRepeat) r.obj('track') ?? const {}],
                      numbered: true,
                      meta: (i, _) => plural(onRepeat[i].integer('play_count') ?? 0, 'play'),
                    ),
                  ),
                const NxSectionHeader('For you'),
                if (genres.isNotEmpty) ...[
                  NxChipRow(children: [for (final g in genres) NxChip(g)]),
                  const SizedBox(height: 12),
                ],
                if (suggestions.isEmpty)
                  Text('Suggestions appear once recent and top tracks sync.', style: NxText.muted(context, size: 14))
                else
                  _RevealIn(
                    delayMs: 260,
                    child: TrackList(
                      tracks: [for (final s in suggestions.take(6)) s.obj('track') ?? const {}],
                      meta: (i, _) => suggestions[i].str('reason'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RevealIn extends StatefulWidget {
  const new({required this.child, this.delayMs = 0});

  final Widget child;
  final int delayMs;

  @override
  State<_RevealIn> createState() => _RevealInState();
}

class _RevealInState extends State<_RevealIn> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    if (widget.delayMs == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _shown = true);
      });
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) setState(() => _shown = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.05),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _AuroraBackdrop extends StatefulWidget {
  const new({required this.active, this.artUrl});

  final bool active;
  final String? artUrl;

  @override
  State<_AuroraBackdrop> createState() => _AuroraBackdropState();
}

class _AuroraBackdropState extends State<_AuroraBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void initState() {
    super.initState();
    if (widget.active) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _AuroraBackdrop old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (widget.active) {
      _ctrl.repeat(reverse: true);
    } else {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final dx = math.sin(t * math.pi) * 0.25;
        final dy = math.cos(t * math.pi) * 0.16;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (widget.artUrl case final url?)
              Positioned.fill(
                child: ClipRect(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Opacity(
                      opacity: 0.65,
                      child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.55 - dx, -0.55 + dy),
                    radius: 1.05,
                    colors: [c.acc.withValues(alpha: .44), c.acc.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-0.55 + dx, -0.15 - dy),
                    radius: 1.15,
                    colors: [c.amb2.withValues(alpha: .58), c.amb2.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.35 + dx * 0.6, 0.25 - dy * 0.6),
                    radius: 0.9,
                    colors: [c.acc.withValues(alpha: .22), c.acc.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

extension on String {
  String ifBlank(String fallback) => isEmpty ? fallback : this;
}

class _ArtistLinks extends StatelessWidget {
  const new({required this.artists, this.album});

  final List<Json> artists;
  final String? album;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final style = NxText.sans(size: 15.5, color: c.ink2, height: 1.45);
    return Wrap(
      children: [
        for (var i = 0; i < artists.length; i++)
          GestureDetector(
            onTap: () => context.push('/spotify/artists/${artists[i].text('id')}'),
            child: Text(
              '${artists[i].text('name')}${i < artists.length - 1 ? ', ' : ''}',
              style: style.copyWith(decoration: TextDecoration.underline, decorationColor: c.line),
            ),
          ),
        if (album != null) Text(' · $album', style: style),
      ],
    );
  }
}

/// The stage rail for the live track, with elapsed and total time.
class _TrackRail extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final time = NxText.mono(size: 11, color: c.ink3);
    return LiveTrackPosition(
      builder: (context, position, duration) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NxProgressRail(value: duration == 0 ? 0 : position / duration, color: c.ink),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(formatMs(position), style: time),
              const Spacer(),
              Text(formatMs(duration), style: time),
            ],
          ),
        ],
      ),
    );
  }
}

/// Transport on the left (or "Play again" for the last track), track and
/// account actions on the right (mockup: prev · play · next, then extras).
class _StageControls extends ConsumerWidget {
  const new({required this.live, required this.uri, required this.onDisconnect});

  final bool live;
  final String? uri;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (playing, busy) = ref.watch(playerProvider.select((p) => (p.isPlaying, p.busy)));
    final ctl = ref.read(playerProvider.notifier);
    final track = uri;
    return SizedBox(
      width: double.infinity,
      child: Row(
        children: [
          if (live) ...[
            NxIconButton(LucideIcons.skipBack, tooltip: 'Previous', onPressed: busy ? null : ctl.previous),
            const SizedBox(width: 6),
            PlayToggle(playing: playing, onPressed: busy ? null : ctl.toggle),
            const SizedBox(width: 6),
            NxIconButton(LucideIcons.skipForward, tooltip: 'Next', onPressed: busy ? null : ctl.next),
          ] else if (track != null)
            NxButton('Play again', icon: LucideIcons.play, onPressed: busy ? null : () => ctl.playUri(track)),
          const Spacer(),
          if (track != null) ...[
            LikeButton(uri: track),
            const SizedBox(width: 2),
            NxIconButton(
              LucideIcons.plus,
              tooltip: 'Add to playlist',
              onPressed: () => showAddToPlaylistSheet(context, track),
            ),
          ],
          NxIconButton(LucideIcons.listMusic, tooltip: 'Queue', onPressed: () => showQueueSheet(context)),
          NxIconButton(
            LucideIcons.ellipsis,
            tooltip: 'More',
            onPressed: () => _showSpotifyMenu(context, ref, onDisconnect),
          ),
        ],
      ),
    );
  }
}

Future<void> _showSpotifyMenu(BuildContext context, WidgetRef ref, VoidCallback onDisconnect) => showNxSheet<void>(
  context,
  title: 'Spotify',
  builder: (sheet) {
    void run(VoidCallback action) {
      Navigator.of(sheet).pop();
      action();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        NxListRow(
          label: 'Play on another device',
          icon: LucideIcons.speaker,
          onTap: () => run(() => showDevicesSheet(context)),
        ),
        NxListRow(
          label: 'Sync with Spotify',
          icon: LucideIcons.refreshCw,
          onTap: () => run(() => syncSpotify(context, ref)),
        ),
        NxListRow(
          label: 'Disconnect Spotify',
          icon: LucideIcons.unplug,
          destructive: true,
          onTap: () => run(onDisconnect),
        ),
      ],
    );
  },
);

const _keys = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];

/// Tempo, key and audio meters for the playing track (web NexusSpotifyTrackMetrics).
class TrackCharacter extends StatelessWidget {
  const new({required this.player, super.key});

  final PlayerState player;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final f = player.features;
    final meters = audioMeters(f);
    if (player.featuresStatus == 'loading' || (player.featuresStatus == 'idle' && player.hasTrack)) {
      return const NxSkeleton(height: 120, radius: NxRadius.md);
    }
    if (player.featuresStatus != 'ready' || meters.isEmpty) {
      return Text('No acoustic profile for this track yet.', style: NxText.muted(context, size: 14));
    }
    final tempo = f?.number('tempo')?.round();
    final key = f?.integer('key');
    final mode = switch (f?.integer('mode')) {
      1 => ' major',
      0 => ' minor',
      _ => '',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tempo != null || (key != null && key >= 0))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                if (tempo != null) ...[
                  Text('$tempo', style: NxText.serif(color: c.ink)),
                  const SizedBox(width: 6),
                  Text('bpm', style: NxText.sans(size: 13, color: c.ink3)),
                  const SizedBox(width: 28),
                ],
                if (key != null && key >= 0 && key < _keys.length)
                  Text('${_keys[key]}$mode', style: NxText.serif(size: 30, color: c.ink)),
              ],
            ),
          ),
        NxMeters(meters, labelWidth: 90, showWords: true),
      ],
    );
  }
}
