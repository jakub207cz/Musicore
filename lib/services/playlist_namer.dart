import '../models/playlist.dart';

/// Vymyslí název playlistu podle toho, co v něm je.
/// [genreOf] umí doplnit žánr z knihovny, když ho položka nemá.
String suggestPlaylistName(List<PlaylistItem> items,
    {String? Function(PlaylistItem i)? genreOf}) {
  if (items.isEmpty) return 'Nový playlist';

  List<String> ranked(Iterable<String?> values) {
    final counts = <String, int>{};
    final first = <String, int>{};
    var n = 0;
    for (final v in values) {
      n++;
      final s = v?.trim() ?? '';
      if (s.isEmpty) continue;
      counts[s] = (counts[s] ?? 0) + 1;
      first.putIfAbsent(s, () => n);
    }
    return counts.keys.toList()
      ..sort((a, b) {
        final c = counts[b]!.compareTo(counts[a]!);
        return c != 0 ? c : first[a]!.compareTo(first[b]!);
      });
  }

  int count(Iterable<String?> values, String v) =>
      values.where((x) => x?.trim() == v).length;

  final artists = items.map((i) => i.artist).toList();
  final genres = items.map((i) => i.genre ?? genreOf?.call(i)).toList();
  final topArtists = ranked(artists);
  final topGenres = ranked(genres);
  final total = items.length;

  if (topArtists.length == 1) return topArtists.first;
  final lead = topArtists.first;
  if (count(artists, lead) * 10 >= total * 6) return '$lead a další';

  String names(int n) {
    final list = topArtists.take(n).toList();
    if (list.length < 2) return list.join();
    return '${list.sublist(0, list.length - 1).join(', ')} a ${list.last}';
  }

  if (topGenres.isNotEmpty && count(genres, topGenres.first) * 2 >= total) {
    return '${topGenres.first} mix · ${names(2)}';
  }
  return 'Mix · ${names(3)}';
}
