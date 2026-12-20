import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_service_mpris/audio_service_mpris.dart';
import 'package:audio_session/audio_session.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import 'app_services.dart';
import 'mix_store.dart';
import 'player_service.dart';
import 'windows_media_controls.dart';

/// Ovládání přehrávání mimo appku:
/// - Android: oznámení, zamykací obrazovka, tlačítka na sluchátkách
///   a Bluetooth, Android Auto (procházení knihovny a playlistů).
/// - Linux: MPRIS (mediální klávesy, applet v panelu).
/// - Windows: SMTC, viz [WindowsMediaControls].
class MusicoreAudioHandler extends BaseAudioHandler with SeekHandler {
  MusicoreAudioHandler(this.app) {
    p.addListener(_sync);
    p.player.stream.duration.listen((_) => _sync());
    p.player.stream.buffering.listen((_) => _syncState());
    // Systém si pozici dopočítává sám, posíláme ji jen po skoku (seek).
    p.player.stream.position.listen((pos) {
      final s = playbackState.value;
      if ((pos - s.position).abs() > const Duration(seconds: 2)) _syncState();
    });
  }

  final AppServices app;
  PlayerService get p => app.player;
  String? _lastId;

  static Future<void> initIfSupported(AppServices app) async {
    if (Platform.isWindows) {
      WindowsMediaControls(app.player,
              onPlayWhenIdle: () => playSomething(app))
          .start();
      return;
    }
    if (!Platform.isAndroid && !Platform.isLinux) return;
    try {
      if (Platform.isLinux) {
        AudioServiceMpris.init(
          dBusName: 'musicore',
          identity: 'Musicore',
          desktopEntry: 'musicore',
          canControl: true,
          canPlay: true,
          canPause: true,
          canGoNext: true,
          canGoPrevious: true,
        );
      }
      await AudioService.init(
        builder: () => MusicoreAudioHandler(app),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'cz.musicore.playback',
          androidNotificationChannelName: 'Přehrávání',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
        ),
      );
    } catch (_) {
      // Bez D-Bus (Linux) nebo služby se appka obejde, jen bez ovládání.
      return;
    }
    if (Platform.isAndroid) await _initAudioFocus(app.player);
  }

  /// Audio focus: bez něj Android Auto zvuk appky ztlumí a tlačítka
  /// na sluchátkách/v autě míří jinam. Taky pauza při odpojení sluchátek,
  /// hovoru nebo navigaci.
  static Future<void> _initAudioFocus(PlayerService p) async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    var resumeAfterInterruption = false;
    double? volumeBeforeDuck;
    session.interruptionEventStream.listen((e) {
      if (e.begin) {
        switch (e.type) {
          case AudioInterruptionType.duck:
            if (p.playing && volumeBeforeDuck == null) {
              volumeBeforeDuck = p.player.state.volume;
              p.player.setVolume(volumeBeforeDuck! * 0.3);
            }
          case AudioInterruptionType.pause:
          case AudioInterruptionType.unknown:
            resumeAfterInterruption =
                p.playing && e.type == AudioInterruptionType.pause;
            p.player.pause();
        }
      } else {
        switch (e.type) {
          case AudioInterruptionType.duck:
            if (volumeBeforeDuck != null) {
              p.player.setVolume(volumeBeforeDuck!);
              volumeBeforeDuck = null;
            }
          case AudioInterruptionType.pause:
            if (resumeAfterInterruption) p.player.play();
            resumeAfterInterruption = false;
          case AudioInterruptionType.unknown:
            resumeAfterInterruption = false;
        }
      }
    });
    // Vytažená sluchátka / odpojený Bluetooth: pauza místo hraní nahlas.
    session.becomingNoisyEventStream.listen((_) => p.player.pause());
    // Kdykoli se rozehraje (z appky, oznámení, auta), požádáme o focus.
    p.player.stream.playing.listen((playing) async {
      if (!playing) return;
      resumeAfterInterruption = false;
      if (!await session.setActive(true)) await p.player.pause();
    });
  }

  /// Play bez fronty (tlačítko na sluchátkách, v autě, mediální klávesa):
  /// zamíchaný „Můj mix“, jinak celá knihovna.
  static Future<void> playSomething(AppServices app) async {
    final mix = buildMix(app.mix.settings,
        library: [
          for (final t in app.library.library.tracks) PlaylistItem.fromTrack(t)
        ],
        playlists: app.playlists.playlists,
        hide: app.dislikes.hidesItem);
    if (mix.isNotEmpty) {
      await app.player.playPlaylist(_mixPlaylist(mix), shuffle: true);
      return;
    }
    final tracks = app.library.library.tracks;
    if (tracks.isEmpty) return;
    await app.player.playQueue(tracks, Random().nextInt(tracks.length));
  }

  static Playlist _mixPlaylist(List<PlaylistItem> items) => Playlist(
      id: 'mix',
      name: 'Můj mix',
      autoName: false,
      items: items,
      updatedAt: DateTime.now().toUtc());

  static Uri? _art(String? sourceId) => sourceId == null
      ? null
      : Uri.parse('https://i.ytimg.com/vi/$sourceId/hqdefault.jpg');

  void _sync() {
    final t = p.current;
    if (t != null) {
      final id = '${t.path}#${p.index}';
      final dur = p.player.state.duration;
      final duration = dur > Duration.zero ? dur : t.duration;
      if (id != _lastId || mediaItem.value?.duration != duration) {
        _lastId = id;
        mediaItem.add(MediaItem(
          id: id,
          title: t.title,
          artist: t.artist,
          album: t.album,
          duration: duration,
          artUri: _art(t.sourceId),
        ));
      }
    }
    _syncState();
  }

  void _syncState() {
    final repeatControl = MediaControl.custom(
      androidIcon: p.repeat == LoopMode.one
          ? 'drawable/ic_repeat_one'
          : 'drawable/ic_repeat',
      label: 'Opakovat',
      name: 'repeat',
    );
    // „Nelíbí se mi“: v oznámení, na zamykací obrazovce i v Android Auto.
    final dislikeControl = MediaControl.custom(
      androidIcon: 'drawable/ic_thumb_down',
      label: 'Nelíbí se mi',
      name: 'dislike',
    );
    final state = PlaybackState(
      controls: [
        dislikeControl,
        MediaControl.skipToPrevious,
        p.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        repeatControl,
      ],
      androidCompactActionIndices: const [1, 2, 3],
      systemActions: const {
        MediaAction.seek,
        MediaAction.play,
        MediaAction.pause,
        MediaAction.playPause,
        MediaAction.stop,
        MediaAction.skipToNext,
        MediaAction.skipToPrevious,
        MediaAction.playFromMediaId,
        MediaAction.playFromSearch,
      },
      processingState: p.current == null
          ? AudioProcessingState.idle
          : p.loading || p.player.state.buffering
              ? AudioProcessingState.buffering
              : AudioProcessingState.ready,
      playing: p.playing,
      updatePosition: p.player.state.position,
      speed: 1.0,
      queueIndex: p.index < 0 ? null : p.index,
      repeatMode: switch (p.repeat) {
        LoopMode.off => AudioServiceRepeatMode.none,
        LoopMode.all => AudioServiceRepeatMode.all,
        LoopMode.one => AudioServiceRepeatMode.one,
      },
    );
    final old = playbackState.value;
    // Stejný stav neposíláme znovu (šetří baterii a oznámení neblikají).
    if (old.playing == state.playing &&
        old.processingState == state.processingState &&
        old.repeatMode == state.repeatMode &&
        old.queueIndex == state.queueIndex &&
        (old.position - state.updatePosition).abs() <
            const Duration(seconds: 2)) {
      return;
    }
    playbackState.add(state);
  }

  // ---- Příkazy ze systému (sluchátka, oznámení, auto) ----

  @override
  Future<void> play() async {
    if (p.current == null) return playSomething(app);
    await p.player.play();
  }

  @override
  Future<void> pause() => p.player.pause();
  @override
  Future<void> stop() => p.player.pause();
  @override
  Future<void> seek(Duration position) async {
    await p.seek(position);
    playbackState.add(playbackState.value.copyWith(updatePosition: position));
  }

  @override
  Future<void> skipToNext() => p.next();
  @override
  Future<void> skipToPrevious() => p.previous();
  @override
  Future<void> skipToQueueItem(int index) => p.jumpTo(index);

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final want = switch (repeatMode) {
      AudioServiceRepeatMode.none => LoopMode.off,
      AudioServiceRepeatMode.one => LoopMode.one,
      _ => LoopMode.all,
    };
    while (p.repeat != want) {
      p.toggleRepeat();
    }
  }

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    switch (name) {
      case 'repeat':
        p.toggleRepeat();
      case 'dislike':
        await app.dislikeCurrent();
    }
  }

  // ---- Android Auto: procházení ----

  static const _library = 'library';
  static const _playlists = 'playlists';
  static const _mix = 'mix';

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
      [Map<String, dynamic>? options]) async {
    switch (parentMediaId) {
      case AudioService.browsableRootId:
        return const [
          MediaItem(id: _mix, title: 'Můj mix', playable: true),
          MediaItem(id: _library, title: 'Knihovna', playable: false),
          MediaItem(id: _playlists, title: 'Playlisty', playable: false),
        ];
      case AudioService.recentRootId:
        final item = mediaItem.value;
        return item == null ? const [] : [item];
      case _library:
        final tracks = app.library.library.tracks;
        return [
          for (var i = 0; i < tracks.length && i < 500; i++)
            _trackItem('lib:$i', tracks[i]),
        ];
      case _playlists:
        return [
          for (final pl in app.playlists.playlists)
            MediaItem(
              id: 'pl:${pl.id}',
              title: pl.name,
              displaySubtitle: '${pl.items.length} skladeb',
              playable: false,
            ),
        ];
    }
    if (parentMediaId.startsWith('pl:')) {
      final pl = app.playlists.byId(parentMediaId.substring(3));
      if (pl == null) return const [];
      return [
        for (var i = 0; i < pl.items.length && i < 500; i++)
          MediaItem(
            id: 'pli:${pl.id}:$i',
            title: pl.items[i].title,
            artist: pl.items[i].artist,
            duration: pl.items[i].duration,
            artUri: _art(pl.items[i].sourceId),
            playable: true,
          ),
      ];
    }
    return const [];
  }

  MediaItem _trackItem(String id, Track t) => MediaItem(
        id: id,
        title: t.title,
        artist: t.artist,
        album: t.album,
        duration: t.duration,
        artUri: _art(t.sourceId),
        playable: true,
      );

  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    if (mediaId == _mix) return playSomething(app);
    if (mediaId.startsWith('lib:')) {
      final i = int.tryParse(mediaId.substring(4)) ?? 0;
      final tracks = app.library.library.tracks;
      if (i < tracks.length) await p.playQueue(tracks, i);
      return;
    }
    if (mediaId.startsWith('pli:')) {
      final rest = mediaId.substring(4);
      final sep = rest.lastIndexOf(':');
      if (sep < 0) return;
      final pl = app.playlists.byId(rest.substring(0, sep));
      final i = int.tryParse(rest.substring(sep + 1)) ?? 0;
      if (pl != null) await p.playPlaylist(pl, index: i);
    }
  }

  /// Hlasové hledání („Ok Google, pusť … v Musicore“).
  @override
  Future<void> playFromSearch(String query,
      [Map<String, dynamic>? extras]) async {
    final q = query.trim();
    if (q.isEmpty) return playSomething(app);
    final local = app.library.library.search(q);
    if (local.isNotEmpty) {
      await p.playQueue(local, 0);
      return;
    }
    final online = await app.source.search(q);
    if (online.isNotEmpty) await p.playOnline(online, 0);
  }
}
