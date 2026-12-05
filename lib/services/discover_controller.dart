import 'package:flutter/foundation.dart';

import '../sources/music_source.dart';
import '../sources/youtube_playlists.dart';

enum SearchKind { tracks, playlists }

/// Stav hledání; přežije přepínání záložek, dokud nehledáš něco jiného.
class DiscoverController extends ChangeNotifier {
  DiscoverController(this.source, this.playlistSource);

  final MusicSource source;
  final YoutubePlaylists playlistSource;
  String query = '';
  SearchKind kind = SearchKind.tracks;
  List<OnlineTrack> results = const [];
  List<OnlinePlaylist> playlists = const [];
  bool loading = false;
  String? error;
  String? _searchedTracks;
  String? _searchedPlaylists;

  /// Přepne mezi skladbami a playlisty; pro stejný dotaz hledá jen jednou.
  void setKind(SearchKind k, [String? text]) {
    if (kind == k) return;
    kind = k;
    error = null;
    notifyListeners();
    final q = (text ?? '').trim().isNotEmpty ? text! : query;
    if (q.trim().isNotEmpty) search(q);
  }

  Future<void> search(String q) async {
    q = q.trim();
    if (q.isEmpty) return;
    final k = kind;
    if (q == query &&
        (k == SearchKind.tracks ? _searchedTracks : _searchedPlaylists) == q) {
      return;
    }
    query = q;
    loading = true;
    error = null;
    notifyListeners();
    try {
      if (k == SearchKind.tracks) {
        results = await source.search(q);
        _searchedTracks = q;
      } else {
        playlists = await playlistSource.search(q);
        _searchedPlaylists = q;
      }
    } catch (e) {
      error = 'Hledání selhalo. Jsi online?\n$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Nové hledání stejného dotazu (tlačítko lupy).
  Future<void> refresh(String q) {
    _searchedTracks = null;
    _searchedPlaylists = null;
    return search(q);
  }
}
