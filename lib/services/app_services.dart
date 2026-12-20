import '../models/playlist.dart';
import '../models/track.dart';
import '../sources/music_source.dart';
import '../sources/youtube_playlists.dart';
import '../sources/youtube_recommender.dart';
import '../sources/youtube_source.dart';
import 'discover_controller.dart';
import 'dislike_store.dart';
import 'download_manager.dart';
import 'genre_lookup.dart';
import 'library_controller.dart';
import 'mix_store.dart';
import 'player_service.dart';
import 'playlist_store.dart';
import 'settings.dart';
import 'sync_service.dart';
import 'update_service.dart';

/// Všechny služby appky na jednom místě.
class AppServices {
  AppServices._(this.settings, this.source, this.library, this.player,
      this.downloads, this.discover, this.genres, this.sync, this.playlists,
      this.ytPlaylists, this.mix, this.updates, this.dislikes);

  final Settings settings;
  final MusicSource source;
  final LibraryController library;
  final PlayerService player;
  final DownloadManager downloads;
  final DiscoverController discover;
  final GenreLookup genres;
  final SyncService sync;
  final PlaylistStore playlists;
  final YoutubePlaylists ytPlaylists;
  final MixStore mix;
  final UpdateService updates;
  final DislikeStore dislikes;

  /// Odebere právě hranou skladbu z playlistu, který hraje (u „Můj mix“
  /// ji z mixu vyřadí). Hraje dál. Vrací akci pro „Zpět“, nebo null,
  /// když nehraje žádný playlist nebo v něm skladba není.
  void Function()? removeCurrentFromPlaylist({bool keepPlaying = true}) {
    final t = player.current;
    final id = player.playlistId;
    if (t == null || id == null) return null;
    final item = PlaylistItem.fromTrack(t);
    if (id == 'mix') {
      final key = _mixKeyFor(item);
      mix.update((s) => s.excludedKeys.add(key));
      if (keepPlaying) player.playlistShrunk();
      return () => mix.update((s) => s.excludedKeys.remove(key));
    }
    final pl = playlists.byId(id);
    if (pl == null) return null;
    final at = pl.items.indexWhere(item.sameSongAs);
    if (at < 0) return null;
    final removed = pl.items[at];
    playlists.removeAt(pl, at);
    if (keepPlaying) player.playlistShrunk();
    return () {
      final p = playlists.byId(id);
      if (p != null && !p.items.any(removed.sameSongAs)) {
        playlists.insertAt(p, at, removed);
      }
    };
  }

  /// Klíč položky mixu pro stejnou skladbu (mix filtruje podle klíče).
  String _mixKeyFor(PlaylistItem item) {
    for (final p in playlists.playlists) {
      for (final i in p.items) {
        if (i.sameSongAs(item)) return i.key;
      }
    }
    for (final t in library.library.tracks) {
      final i = PlaylistItem.fromTrack(t);
      if (i.sameSongAs(item)) return i.key;
    }
    return item.key;
  }

  /// „Nelíbí se mi“: skladbu skryje (doporučení, hledání, mix, fronty),
  /// odebere z hraného playlistu a pustí další. Vrací akci pro „Zpět“.
  Future<void Function()?> dislikeCurrent() async {
    final t = player.current;
    if (t == null || player.isPending(t)) return null;
    final item = PlaylistItem.fromTrack(t);
    dislikes.add(item);
    // Z mixu ji vyřadí samotné „Nelíbí se mi“, z playlistu ji odebereme.
    final undoPlaylist = player.playlistId == 'mix'
        ? null
        : removeCurrentFromPlaylist(keepPlaying: false);
    await player.dropCurrent((o) => PlaylistItem.fromTrack(o).sameSongAs(item));
    return () {
      dislikes.remove(item);
      undoPlaylist?.call();
    };
  }

  static AppServices create(Settings settings) {
    final source = YoutubeSource();
    final library = LibraryController(settings);
    final genres = GenreLookup();
    final player = PlayerService(
        source: source, recommender: YoutubeRecommender(), library: library);
    final dislikes = DislikeStore();
    player.isHidden = dislikes.hidesTrack;
    player.hiddenIds = () => dislikes.sourceIds;
    player.setVolume(settings.volume);
    player.onVolumeChanged = settings.setVolume;
    final downloads = DownloadManager(source, settings, genres,
        onDownloaded: () async {
      await library.rescan();
      player.refreshFromLibrary();
    });
    final playlists = PlaylistStore(genreOf: (i) {
      final t = i.sourceId == null ? null : library.localFor(i.sourceId);
      return t == null || t.genre == Track.unknownGenre ? null : t.genre;
    });
    final yt = YoutubePlaylists();
    return AppServices._(
        settings,
        source,
        library,
        player,
        downloads,
        DiscoverController(source, yt),
        genres,
        SyncService(library, playlists, settings),
        playlists,
        yt,
        MixStore(),
        UpdateService(),
        dislikes);
  }
}
