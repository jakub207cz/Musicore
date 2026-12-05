import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:path/path.dart' as p;

import '../models/track.dart';
import 'download_index.dart';

const audioExtensions = {
  '.mp3', '.m4a', '.aac', '.flac', '.ogg', '.opus', '.wav', '.webm', '.aiff',
};

/// Prohledá složku s hudbou a přečte tagy. Běží v samostatném isolate,
/// aby se UI nezaseklo. Soubory, které se od minula nezměnily, bere z cache.
class LibraryScanner {
  LibraryScanner(this.cacheFile);

  final File cacheFile;

  Future<List<Track>> loadCache() async {
    try {
      if (!await cacheFile.exists()) return [];
      final list = jsonDecode(await cacheFile.readAsString()) as List;
      return list.map((e) => Track.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<Track>> scan(String folder) async {
    final cached = {for (final t in await loadCache()) t.path: t};
    final tracks = await Isolate.run(() => scanSync(folder, cached));
    await cacheFile.parent.create(recursive: true);
    await cacheFile
        .writeAsString(jsonEncode(tracks.map((t) => t.toJson()).toList()));
    return tracks;
  }

  static List<Track> scanSync(String folder, Map<String, Track> cached) {
    final dir = Directory(folder);
    if (!dir.existsSync()) return [];
    final index = DownloadIndex.readSync(folder);
    final result = <Track>[];
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      if (p.split(p.relative(entity.path, from: folder)).first == '.musicore') {
        continue;
      }
      if (!audioExtensions.contains(p.extension(entity.path).toLowerCase())) {
        continue;
      }
      final modified = entity.lastModifiedSync().millisecondsSinceEpoch;
      final old = cached[entity.path];
      var track = (old != null && old.modified == modified)
          ? old
          : readTrack(entity, modified);
      final info = index[p.relative(entity.path, from: folder)];
      if (info != null) {
        track = track.copyWith(
          title: info['title'] as String?,
          artist: info['artist'] as String?,
          genre: info['genre'] as String?,
          sourceId: info['sourceId'] as String?,
        );
      }
      result.add(track);
    }
    return result;
  }

  static Track readTrack(File file, int modified) {
    final fallback = guessFromFileName(p.basenameWithoutExtension(file.path));
    AudioMetadata? meta;
    try {
      meta = readMetadata(file);
    } catch (_) {
      meta = null;
    }
    String pick(String? v, String def) =>
        (v == null || v.trim().isEmpty) ? def : v.trim();
    return Track(
      path: file.path,
      title: pick(meta?.title, fallback.$2),
      artist: pick(meta?.artist ?? meta?.albumArtist, fallback.$1),
      album: pick(meta?.album, Track.unknownAlbum),
      genre: pick(
          meta != null && meta.genres.isNotEmpty ? meta.genres.first : null,
          Track.unknownGenre),
      duration: meta?.duration,
      trackNumber: meta?.trackNumber,
      modified: modified,
    );
  }

  /// "Interpret - Název" → (interpret, název). Jinak neznámý interpret.
  static (String, String) guessFromFileName(String name) {
    final i = name.indexOf(' - ');
    if (i > 0) {
      return (name.substring(0, i).trim(), name.substring(i + 3).trim());
    }
    return (Track.unknownArtist, name.trim());
  }
}
