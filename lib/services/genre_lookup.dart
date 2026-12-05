import 'dart:convert';

import 'package:http/http.dart' as http;

/// Zjistí žánr skladby z veřejného katalogu iTunes (bez klíče, zdarma).
class GenreLookup {
  GenreLookup({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, String?> _cache = {};

  Future<String?> find(String artist, String title) async {
    final key = '${artist.toLowerCase()}|${title.toLowerCase()}';
    if (_cache.containsKey(key)) return _cache[key];
    String? genre;
    try {
      genre = await _query('$artist $title', 'song') ??
          await _query(artist, 'musicArtist');
    } catch (_) {
      genre = null;
    }
    _cache[key] = genre;
    return genre;
  }

  Future<String?> _query(String term, String entity) async {
    final uri = Uri.https('itunes.apple.com', '/search',
        {'term': term, 'entity': entity, 'limit': '1'});
    final r = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return null;
    return parseGenre(r.body);
  }

  static String? parseGenre(String body) {
    final results = (jsonDecode(body) as Map<String, dynamic>)['results'];
    if (results is! List || results.isEmpty) return null;
    final g = (results.first as Map<String, dynamic>)['primaryGenreName'];
    return (g is String && g.trim().isNotEmpty) ? g.trim() : null;
  }
}
