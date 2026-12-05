import '../models/track.dart';

/// Pomocné funkce pro řazení a seskupení knihovny.
class Library {
  Library(List<Track> tracks)
      : tracks = List.unmodifiable(
            [...tracks]..sort((a, b) => _cmp(a.title, b.title)));

  final List<Track> tracks;

  static int _cmp(String a, String b) =>
      a.toLowerCase().compareTo(b.toLowerCase());

  Map<String, List<Track>> get byArtist => _group((t) => t.artist);
  Map<String, List<Track>> get byGenre => _group((t) => t.genre);

  Map<String, List<Track>> _group(String Function(Track) key) {
    final map = <String, List<Track>>{};
    for (final t in tracks) {
      map.putIfAbsent(key(t), () => []).add(t);
    }
    final keys = map.keys.toList()..sort(_cmp);
    return {
      for (final k in keys)
        k: map[k]!
          ..sort((a, b) {
            final c = _cmp(a.album, b.album);
            if (c != 0) return c;
            final n = (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
            return n != 0 ? n : _cmp(a.title, b.title);
          }),
    };
  }

  List<Track> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return tracks;
    return tracks
        .where((t) =>
            t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            t.album.toLowerCase().contains(q))
        .toList();
  }
}
