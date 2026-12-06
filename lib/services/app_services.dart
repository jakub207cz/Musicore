import '../models/track.dart';
import '../sources/music_source.dart';
import '../sources/youtube_playlists.dart';
import '../sources/youtube_recommender.dart';
import '../sources/youtube_source.dart';
import 'discover_controller.dart';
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
      this.ytPlaylists, this.mix, this.updates);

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

  static AppServices create(Settings settings) {
    final source = YoutubeSource();
    final library = LibraryController(settings);
    final genres = GenreLookup();
    final player = PlayerService(
        source: source, recommender: YoutubeRecommender(), library: library);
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
        UpdateService());
  }
}
