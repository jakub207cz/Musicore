import 'track.dart';

/// Skladba v playlistu. Ukládáme jen údaje, ne soubor, takže funguje
/// pro stažené i nestažené skladby a i na jiném zařízení.
class PlaylistItem {
  const PlaylistItem({
    required this.title,
    required this.artist,
    this.sourceId,
    this.genre,
    this.duration,
  });

  final String title;
  final String artist;

  /// Id ve zdroji (YouTube). U vlastních souborů bez odkazu je prázdné.
  final String? sourceId;
  final String? genre;
  final Duration? duration;

  /// Stejný klíč jako v synchronizaci knihovny.
  String get key => sourceId != null
      ? 'yt:$sourceId'
      : 'm:${artist.trim().toLowerCase()}|${title.trim().toLowerCase()}';

  /// Klíč podle interpreta a názvu: stejná skladba i bez odkazu na zdroj
  /// (položka bez id se při přehrání dohledá a id dostane až pak).
  String get nameKey =>
      'm:${artist.trim().toLowerCase()}|${title.trim().toLowerCase()}';

  /// Stejná skladba (podle id nebo interpreta a názvu).
  bool sameSongAs(PlaylistItem o) =>
      key == o.key ||
      (sourceId != null && sourceId == o.sourceId) ||
      nameKey == o.nameKey;

  factory PlaylistItem.fromTrack(Track t) => PlaylistItem(
        title: t.title,
        artist: t.artist,
        sourceId: t.sourceId,
        genre: t.genre == Track.unknownGenre ? null : t.genre,
        duration: t.duration,
      );

  Map<String, dynamic> toJson() => {
        't': title,
        'a': artist,
        if (sourceId != null) 's': sourceId,
        if (genre != null) 'g': genre,
        if (duration != null) 'd': duration!.inMilliseconds,
      };

  factory PlaylistItem.fromJson(Map<String, dynamic> j) => PlaylistItem(
        title: j['t'] as String,
        artist: j['a'] as String,
        sourceId: j['s'] as String?,
        genre: j['g'] as String?,
        duration: j['d'] == null ? null : Duration(milliseconds: j['d'] as int),
      );
}

/// Vlastní playlist. Název buď zadá uživatel, nebo se tvoří podle obsahu.
class Playlist {
  Playlist({
    required this.id,
    required this.name,
    required this.autoName,
    required this.items,
    required this.updatedAt,
    this.deleted = false,
  });

  final String id;
  String name;
  bool autoName;
  List<PlaylistItem> items;
  DateTime updatedAt;
  bool deleted;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'auto_name': autoName,
        'items': [for (final i in items) i.toJson()],
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };

  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
        id: j['id'] as String,
        name: j['name'] as String,
        autoName: j['auto_name'] as bool? ?? false,
        items: [
          for (final i in (j['items'] as List? ?? const []))
            PlaylistItem.fromJson(Map<String, dynamic>.from(i as Map))
        ],
        updatedAt: DateTime.parse(j['updated_at'] as String),
        deleted: j['deleted'] as bool? ?? false,
      );
}
