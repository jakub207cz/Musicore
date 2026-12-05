/// Jedna skladba v knihovně (lokální soubor).
class Track {
  const Track({
    required this.path,
    required this.title,
    required this.artist,
    required this.album,
    required this.genre,
    required this.duration,
    required this.modified,
    this.trackNumber,
    this.sourceId,
  });

  final String path;
  final String title;
  final String artist;
  final String album;
  final String genre;
  final Duration? duration;
  final int? trackNumber;

  /// Id skladby ve zdroji (např. YouTube video id), pokud je stažená z Musicore.
  final String? sourceId;

  /// Čas poslední změny souboru (ms), slouží pro cache knihovny.
  final int modified;

  static const unknownArtist = 'Neznámý interpret';
  static const unknownAlbum = 'Neznámé album';
  Track copyWith({String? title, String? artist, String? genre, String? sourceId}) =>
      Track(
        path: path,
        title: title ?? this.title,
        artist: artist ?? this.artist,
        album: album,
        genre: genre ?? this.genre,
        duration: duration,
        modified: modified,
        trackNumber: trackNumber,
        sourceId: sourceId ?? this.sourceId,
      );

  static const unknownGenre = 'Nezařazeno';

  Map<String, dynamic> toJson() => {
        'path': path,
        'title': title,
        'artist': artist,
        'album': album,
        'genre': genre,
        'durationMs': duration?.inMilliseconds,
        'trackNumber': trackNumber,
        'modified': modified,
        'sourceId': sourceId,
      };

  factory Track.fromJson(Map<String, dynamic> j) => Track(
        path: j['path'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String,
        album: j['album'] as String,
        genre: j['genre'] as String,
        duration: j['durationMs'] == null
            ? null
            : Duration(milliseconds: j['durationMs'] as int),
        trackNumber: j['trackNumber'] as int?,
        modified: j['modified'] as int,
        sourceId: j['sourceId'] as String?,
      );
}
