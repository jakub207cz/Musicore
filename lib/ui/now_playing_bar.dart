import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/player_service.dart';
import 'artwork.dart';
import 'dislike_ui.dart';
import 'now_playing_page.dart';
import 'player_controls.dart';
import 'playlist_ui.dart';

/// Lišta dole. Klik otevře velký přehrávač.
/// [floating] = mobilní vzhled: zaoblená karta nad navigací.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key, required this.app, this.floating = false});

  final AppServices app;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final player = app.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final width = MediaQuery.sizeOf(context).width;
        final compact = floating || width < 560;
        final subtitle = player.error ??
            (player.loading ? 'Načítám…' : track.artist);

        final info = Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: player.error != null
                          ? scheme.error
                          : scheme.onSurfaceVariant)),
            ],
          ),
        );
        final art = Hero(
          tag: 'now-playing-art',
          child: TrackArt(
              track: track,
              musicDir: app.settings.musicDir,
              size: compact ? 44 : 48,
              radius: compact ? 10 : 6),
        );
        final play = IconButton.filled(
          icon: Icon(player.playing ? Icons.pause : Icons.play_arrow),
          onPressed: player.playOrPause,
        );
        final next = IconButton(
            icon: const Icon(Icons.skip_next), onPressed: () => player.next());

        if (compact) {
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
              child: Material(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                elevation: 2,
                child: InkWell(
                  onTap: () => openNowPlaying(context, app),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
                      child: Row(children: [
                        art,
                        const SizedBox(width: 12),
                        info,
                        AddCurrentToPlaylistIcon(app: app),
                        DownloadCurrentButton(app: app),
                        play,
                        next,
                      ]),
                    ),
                    _ThinProgress(player: player),
                  ]),
                ),
              ),
            ),
          );
        }

        return Material(
          elevation: 3,
          color: scheme.surfaceContainer,
          child: InkWell(
            onTap: () => openNowPlaying(context, app),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 8, 6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SeekBar(player: player, compact: true),
                  Row(children: [
                    art,
                    const SizedBox(width: 12),
                    info,
                    DislikeCurrentIcon(app: app),
                    AddCurrentToPlaylistIcon(app: app),
                    DownloadCurrentButton(app: app),
                    IconButton(
                        icon: const Icon(Icons.skip_previous),
                        onPressed: player.previous),
                    play,
                    next,
                    if (width >= 700) VolumeControl(player: player),
                  ]),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Tenká čára průběhu skladby (mobilní lišta).
class _ThinProgress extends StatelessWidget {
  const _ThinProgress({required this.player});

  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    final p = player.player;
    return StreamBuilder<Duration>(
      stream: p.stream.position,
      builder: (context, _) {
        final d = p.state.duration.inMilliseconds;
        final v = d > 0 ? p.state.position.inMilliseconds / d : 0.0;
        return LinearProgressIndicator(
          value: player.loading ? null : v.clamp(0.0, 1.0),
          minHeight: 3,
          backgroundColor: Colors.transparent,
        );
      },
    );
  }
}
