import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' hide Playlist, Track;

import '../models/playlist.dart';
import '../models/track.dart';
import '../sources/music_source.dart';
import '../sources/youtube_recommender.dart';
import 'library_controller.dart';

enum LoopMode { off, all, one }

/// Přehrávač celé appky. Frontu řídí sám (ne mpv), aby uměl online skladby
/// načítat až při přehrání, doplňovat doporučení a časovač vypnutí.
class PlayerService extends ChangeNotifier {
  PlayerService({
    required this.source,
    required this.recommender,
    required this.library,
  }) : player = Player() {
    _subs.add(player.stream.completed.listen((done) {
      if (done) _onEnded();
    }));
    _subs.add(player.stream.playing.listen((_) => notifyListeners()));
  }

  final Player player;
  final MusicSource source;
  final YoutubeRecommender recommender;
  final LibraryController library;
  final _subs = <StreamSubscription<dynamic>>[];

  List<Track> _queue = const [];
  int _index = -1;
  bool _loading = false;
  String? error;

  LoopMode repeat = LoopMode.off;

  /// Po konci fronty pokračovat podobnými skladbami.
  bool radio = true;
  bool _fetchingRadio = false;
  final _played = <String>{};
  final _streamCache = <String, Future<StreamSource>>{};

  // Časovač vypnutí.
  Timer? _sleepTimer;
  DateTime? sleepAt;
  bool sleepAfterTrack = false;

  List<Track> get queue => _queue;
  int get index => _index;
  bool get loading => _loading;
  bool get playing => player.state.playing;
  Track? get current =>
      (_index >= 0 && _index < _queue.length) ? _queue[_index] : null;

  static Track fromOnline(OnlineTrack t) => Track(
        path: 'yt:${t.id}',
        title: t.title,
        artist: t.artist,
        album: 'Online',
        genre: Track.unknownGenre,
        duration: t.duration,
        modified: 0,
        sourceId: t.id,
      );

  static OnlineTrack toOnline(Track t) => OnlineTrack(
        id: t.sourceId!,
        title: t.title,
        artist: t.artist,
        duration: t.duration,
        thumbnailUrl: 'https://i.ytimg.com/vi/${t.sourceId}/mqdefault.jpg',
      );

  bool isOnline(Track t) => t.path.startsWith('yt:');

  /// Skladba bez odkazu, kterou při přehrání dohledáme ve zdroji.
  bool isPending(Track t) => t.path.startsWith('q:');

  /// Položka playlistu jako skladba: stažená kopie, jinak online.
  Track trackForItem(PlaylistItem i) {
    if (i.sourceId != null) {
      return library.localFor(i.sourceId) ??
          fromOnline(OnlineTrack(
              id: i.sourceId!,
              title: i.title,
              artist: i.artist,
              duration: i.duration,
              thumbnailUrl: null));
    }
    final local = _localByKey()[i.key];
    if (local != null) return local;
    return Track(
      path: 'q:${i.artist} ${i.title}',
      title: i.title,
      artist: i.artist,
      album: 'Online',
      genre: i.genre ?? Track.unknownGenre,
      duration: i.duration,
      modified: 0,
    );
  }

  Object? _keyLib;
  Map<String, Track> _byKey = const {};

  /// Stažené skladby podle klíče položky playlistu (cache dle knihovny).
  Map<String, Track> _localByKey() {
    final lib = library.library;
    if (!identical(lib, _keyLib)) {
      _keyLib = lib;
      _byKey = {for (final t in lib.tracks) PlaylistItem.fromTrack(t).key: t};
    }
    return _byKey;
  }

  /// Název playlistu, který právě hraje (pro časovač „po playlistu“).
  String? playlistName;
  int _playlistEnd = -1;
  bool sleepAfterPlaylist = false;

  Future<void> playQueue(List<Track> tracks, int index) async {
    playlistName = null;
    _playlistEnd = -1;
    if (sleepAfterPlaylist) cancelSleep(notify: false);
    _queue = List.of(tracks);
    await _playAt(index);
  }

  /// Přehraje playlist; [shuffle] zamíchá pořadí.
  Future<void> playPlaylist(Playlist p, {int index = 0, bool shuffle = false}) async {
    var tracks = [for (final i in p.items) trackForItem(i)];
    if (tracks.isEmpty) return;
    if (shuffle) {
      tracks = tracks..shuffle(Random());
      index = 0;
    }
    await playQueue(tracks, index);
    playlistName = p.name;
    _playlistEnd = tracks.length - 1;
    notifyListeners();
  }

  /// Přehraje online skladbu; zbytek výsledků hledání dá do fronty.
  Future<void> playOnline(List<OnlineTrack> list, int index) =>
      playQueue([for (final t in list) fromOnline(t)], index);

  Future<void> _playAt(int i) async {
    if (i < 0 || i >= _queue.length) return;
    _index = i;
    error = null;
    var t = _queue[i];
    if (isPending(t)) {
      _loading = true;
      notifyListeners();
      try {
        final found = await source.search('${t.artist} ${t.title}');
        if (_index != i) return;
        if (found.isEmpty) throw StateError('nenalezeno');
        final f = found.first;
        t = fromOnline(OnlineTrack(
            id: f.id,
            title: t.title,
            artist: t.artist,
            duration: f.duration,
            thumbnailUrl: f.thumbnailUrl));
        _queue = [..._queue]..[i] = t;
      } catch (e) {
        error = 'Skladbu se nepodařilo najít: ${t.artist} – ${t.title}';
        _loading = false;
        notifyListeners();
        return;
      }
    }
    // Stažená verze má přednost (offline, bez dat).
    final local = isOnline(t) ? library.localFor(t.sourceId) : null;
    if (local != null) {
      t = local;
      _queue = [..._queue]..[i] = local;
    }
    if (t.sourceId != null) _played.add(t.sourceId!);
    _loading = true;
    notifyListeners();
    try {
      Media media;
      if (isOnline(t)) {
        final s = await _streamFor(t.sourceId!);
        if (_index != i) return; // mezitím uživatel přepnul
        media = Media(s.url, httpHeaders: s.headers);
      } else {
        media = Media(t.path);
      }
      await player.open(media);
      _prepareNext();
    } catch (e) {
      _streamCache.remove(t.sourceId);
      error = 'Skladbu se nepodařilo spustit: $e';
    } finally {
      if (_index == i) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<StreamSource> _streamFor(String id) =>
      _streamCache.putIfAbsent(id, () => source.stream(id));

  /// Během hraní připraví další skladbu: doplní doporučení a předem
  /// zjistí adresu streamu, aby mezi skladbami nebyla pauza.
  Future<void> _prepareNext() async {
    if (radio && repeat == LoopMode.off && _index >= _queue.length - 2) {
      await _appendRecommendations();
    }
    final n = _index + 1;
    if (n < _queue.length) {
      final next = _queue[n];
      if (isOnline(next) && library.localFor(next.sourceId) == null) {
        _streamFor(next.sourceId!).catchError((Object _) {
          _streamCache.remove(next.sourceId);
          return const StreamSource('');
        });
      }
    }
    if (_streamCache.length > 50) {
      _streamCache.remove(_streamCache.keys.first);
    }
  }

  Future<void> _onEnded() async {
    if (sleepAfterPlaylist && _playlistEnd >= 0 && _index >= _playlistEnd) {
      cancelSleep();
      await player.pause();
      return;
    }
    if (sleepAfterTrack) {
      cancelSleep();
      await player.pause();
      return;
    }
    if (repeat == LoopMode.one) {
      await _playAt(_index);
      return;
    }
    await next(auto: true);
  }

  Future<void> next({bool auto = false}) async {
    if (_index + 1 < _queue.length) {
      await _playAt(_index + 1);
      return;
    }
    if (repeat == LoopMode.all && _queue.isNotEmpty) {
      await _playAt(0);
      return;
    }
    if (radio && await _appendRecommendations()) {
      await _playAt(_index + 1);
      return;
    }
    if (auto) await player.pause();
  }

  /// Skok na položku ve frontě (playlist zůstává).
  Future<void> jumpTo(int i) => _playAt(i);

  Future<void> previous() async {
    if (player.state.position > const Duration(seconds: 3) || _index <= 0) {
      await player.seek(Duration.zero);
      return;
    }
    await _playAt(_index - 1);
  }

  Future<bool> _appendRecommendations() async {
    final seed = current;
    if (seed == null || _fetchingRadio) return false;
    _fetchingRadio = true;
    notifyListeners();
    try {
      var seedId = seed.sourceId;
      if (seedId == null) {
        // Vlastní soubor: najdeme ho na YouTube a od něj doporučujeme.
        final found = await source.search('${seed.artist} ${seed.title}');
        if (found.isEmpty) return false;
        seedId = found.first.id;
      }
      final recs = await recommender.similarTo(seedId,
          exclude: _played, artist: seed.artist);
      if (recs.isEmpty) return false;
      final inQueue = {for (final q in _queue) q.sourceId};
      _queue = [
        ..._queue,
        for (final r in recs.where((r) => !inQueue.contains(r.id)).take(10))
          fromOnline(r)
      ];
      return true;
    } catch (_) {
      return false;
    } finally {
      _fetchingRadio = false;
      notifyListeners();
    }
  }

  Future<void> playOrPause() async {
    if (current == null) return;
    await player.playOrPause();
  }

  Future<void> seek(Duration d) => player.seek(d);

  void toggleRepeat() {
    repeat = LoopMode.values[(repeat.index + 1) % LoopMode.values.length];
    notifyListeners();
  }

  void toggleRadio() {
    radio = !radio;
    notifyListeners();
    if (radio) _prepareNext();
  }

  double get volume => player.state.volume;

  Future<void> setVolume(double v) async {
    await player.setVolume(v.clamp(0, 100));
    onVolumeChanged?.call(v);
  }

  /// Uložení hlasitosti (nastaví appka).
  void Function(double v)? onVolumeChanged;

  void shuffleRest() {
    if (_index < 0) return;
    final rest = _queue.sublist(_index + 1)..shuffle(Random());
    _queue = [..._queue.sublist(0, _index + 1), ...rest];
    notifyListeners();
  }

  /// Časovač: po [d] se přehrávání pozastaví.
  void sleepIn(Duration d) {
    cancelSleep(notify: false);
    sleepAt = DateTime.now().add(d);
    _sleepTimer = Timer(d, () async {
      cancelSleep();
      await player.pause();
    });
    notifyListeners();
  }

  void sleepAtEndOfTrack() {
    cancelSleep(notify: false);
    sleepAfterTrack = true;
    notifyListeners();
  }

  /// Zastaví po poslední skladbě právě hraného playlistu.
  void sleepAtEndOfPlaylist() {
    if (_playlistEnd < 0) return;
    cancelSleep(notify: false);
    sleepAfterPlaylist = true;
    notifyListeners();
  }

  bool get sleepActive => sleepAt != null || sleepAfterTrack || sleepAfterPlaylist;

  void cancelSleep({bool notify = true}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepAt = null;
    sleepAfterTrack = false;
    sleepAfterPlaylist = false;
    if (notify) notifyListeners();
  }

  /// Po stažení nahradí online položku ve frontě souborem (bez přerušení).
  void refreshFromLibrary() {
    var changed = false;
    final q = [..._queue];
    for (var i = 0; i < q.length; i++) {
      if (i == _index) continue;
      final local = isOnline(q[i]) ? library.localFor(q[i].sourceId) : null;
      if (local != null) {
        q[i] = local;
        changed = true;
      }
    }
    if (changed) {
      _queue = q;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _sleepTimer?.cancel();
    player.dispose();
    super.dispose();
  }
}
