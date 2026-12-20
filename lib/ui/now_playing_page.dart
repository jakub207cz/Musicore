import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/player_service.dart';
import 'artwork.dart';
import 'dislike_ui.dart';
import 'player_controls.dart';
import 'playlist_ui.dart';

void openNowPlaying(BuildContext context, AppServices app) {
  Navigator.of(context).push(PageRouteBuilder<void>(
    pageBuilder: (_, _, _) => NowPlayingPage(app: app),
    transitionsBuilder: (_, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero)
          .chain(CurveTween(curve: Curves.easeOutCubic))
          .animate(anim),
      child: child,
    ),
  ));
}

/// Velký přehrávač: miniatura, časová osa, ovládání, časovač, fronta.
class NowPlayingPage extends StatelessWidget {
  const NowPlayingPage({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    final player = app.player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final t = player.current;
        final scheme = Theme.of(context).colorScheme;
        final art = artFor(t, app.settings.musicDir, large: true);
        return Scaffold(
          body: Stack(children: [
            // Rozmazaná miniatura jako pozadí.
            if (art != null)
              Positioned.fill(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                  child: Image(
                      image: art,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox()),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      scheme.surface.withValues(alpha: 0.55),
                      scheme.surface.withValues(alpha: 0.95),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(builder: (context, c) {
                final wide = c.maxWidth > 900;
                final player0 = _player(context, player, c, wide);
                return Column(children: [
                  Row(children: [
                    IconButton(
                      tooltip: 'Zavřít',
                      icon: const Icon(Icons.keyboard_arrow_down),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    SleepTimerButton(player: player),
                    const SizedBox(width: 8),
                  ]),
                  Expanded(
                    child: wide
                        ? Row(children: [
                            Expanded(flex: 3, child: player0),
                            Expanded(flex: 2, child: _queue(context, player)),
                          ])
                        : player0,
                  ),
                ]);
              }),
            ),
          ]),
        );
      },
    );
  }

  Widget _player(BuildContext context, PlayerService player, BoxConstraints c,
      bool wide) {
    final t = player.current;
    final artSize = (c.maxHeight * 0.45).clamp(160.0, 420.0);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(children: [
            const SizedBox(height: 8),
            Hero(
              tag: 'now-playing-art',
              child: Material(
                elevation: 12,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: TrackArt(
                  track: t,
                  musicDir: app.settings.musicDir,
                  size: artSize,
                  radius: 16,
                  large: true,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(t?.title ?? '',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              player.error ??
                  (player.loading ? 'Načítám…' : (t?.artist ?? '')),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SeekBar(player: player),
            VolumeControl(player: player, width: 260),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(
                tooltip: 'Zamíchat zbytek fronty',
                icon: const Icon(Icons.shuffle),
                onPressed: player.shuffleRest,
              ),
              IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.skip_previous),
                  onPressed: player.previous),
              IconButton.filled(
                iconSize: 48,
                icon: Icon(player.playing ? Icons.pause : Icons.play_arrow),
                onPressed: player.playOrPause,
              ),
              IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.skip_next),
                  onPressed: () => player.next()),
              IconButton(
                tooltip: switch (player.repeat) {
                  LoopMode.off => 'Opakování vypnuto',
                  LoopMode.all => 'Opakovat frontu',
                  LoopMode.one => 'Opakovat skladbu',
                },
                isSelected: player.repeat != LoopMode.off,
                icon: Icon(repeatIcon(player.repeat)),
                onPressed: player.toggleRepeat,
              ),
            ]),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  showCheckmark: false,
                  avatar: Icon(player.radio ? Icons.radio : Icons.radio_outlined,
                      size: 18),
                  label: const Text('Doporučovat další'),
                  selected: player.radio,
                  onSelected: (_) => player.toggleRadio(),
                ),
                DownloadCurrentButton(app: app),
                AddCurrentToPlaylistButton(app: app),
              ],
            ),
            const SizedBox(height: 8),
            CurrentTrackActions(app: app),
            if (!wide) ...[
              const SizedBox(height: 16),
              SizedBox(height: 320, child: _queue(context, player)),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _queue(BuildContext context, PlayerService player) {
    final q = player.queue;
    final start = (player.index + 1).clamp(0, q.length);
    final upNext = q.sublist(start);
    return Card(
      margin: const EdgeInsets.all(16),
      color: Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.7),
      child: Column(children: [
        ListTile(
          title: const Text('Další v pořadí',
              style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: upNext.isEmpty && player.radio
              ? const Text('Hledám podobné skladby…')
              : null,
        ),
        Expanded(
          child: ListView.builder(
            itemCount: upNext.length,
            itemBuilder: (context, i) {
              final t = upNext[i];
              return ListTile(
                dense: true,
                leading: TrackArt(
                    track: t, musicDir: app.settings.musicDir, size: 40),
                title:
                    Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(t.artist,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => player.jumpTo(start + i),
              );
            },
          ),
        ),
      ]),
    );
  }
}
