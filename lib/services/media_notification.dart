import 'dart:io';

import 'package:audio_service/audio_service.dart';

import 'player_service.dart';

/// Ovládání v oznámení a na zamykací obrazovce (Android).
/// Tlačítka: předchozí, pauza/přehrát, další, opakování.
class MusicoreAudioHandler extends BaseAudioHandler with SeekHandler {
  MusicoreAudioHandler(this.p) {
    p.addListener(_sync);
    p.player.stream.position.listen((_) => _syncState());
    p.player.stream.duration.listen((_) => _sync());
  }

  final PlayerService p;
  String? _lastId;

  static Future<void> initIfSupported(PlayerService p) async {
    if (!Platform.isAndroid) return;
    await AudioService.init(
      builder: () => MusicoreAudioHandler(p),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'cz.musicore.playback',
        androidNotificationChannelName: 'Přehrávání',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  }

  void _sync() {
    final t = p.current;
    if (t != null) {
      final id = '${t.path}#${p.index}';
      final dur = p.player.state.duration;
      if (id != _lastId || mediaItem.value?.duration != dur) {
        _lastId = id;
        mediaItem.add(MediaItem(
          id: id,
          title: t.title,
          artist: t.artist,
          album: t.album,
          duration: dur > Duration.zero ? dur : t.duration,
          artUri: t.sourceId == null
              ? null
              : Uri.parse('https://i.ytimg.com/vi/${t.sourceId}/hqdefault.jpg'),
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
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        p.playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        repeatControl,
      ],
      androidCompactActionIndices: const [0, 1, 2],
      systemActions: const {MediaAction.seek},
      processingState: p.current == null
          ? AudioProcessingState.idle
          : p.loading
              ? AudioProcessingState.loading
              : AudioProcessingState.ready,
      playing: p.playing,
      updatePosition: p.player.state.position,
      repeatMode: switch (p.repeat) {
        LoopMode.off => AudioServiceRepeatMode.none,
        LoopMode.all => AudioServiceRepeatMode.all,
        LoopMode.one => AudioServiceRepeatMode.one,
      },
    ));
  }

  @override
  Future<void> play() => p.player.play();
  @override
  Future<void> pause() => p.player.pause();
  @override
  Future<void> stop() => p.player.pause();
  @override
  Future<void> seek(Duration position) => p.seek(position);
  @override
  Future<void> skipToNext() => p.next();
  @override
  Future<void> skipToPrevious() => p.previous();

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    if (name == 'repeat') p.toggleRepeat();
  }
}
