import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Údaje o skladbách, které Musicore zná lépe než tagy v souboru
/// (stažené skladby, ručně upravené údaje, doplněné žánry).
/// Leží ve složce s hudbou: `.musicore/downloads.json`.
class DownloadIndex {
  static File fileFor(String musicDir) =>
      File(p.join(musicDir, '.musicore', 'downloads.json'));

  static Directory thumbsDir(String musicDir) =>
      Directory(p.join(musicDir, '.musicore', 'thumbs'));

  /// Klíč je cesta relativně ke složce s hudbou.
  static Map<String, Map<String, dynamic>> readSync(String musicDir) {
    try {
      final f = fileFor(musicDir);
      if (!f.existsSync()) return {};
      final m = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, (v as Map).cast<String, dynamic>()));
    } catch (_) {
      return {};
    }
  }

  static Future<void>? _pending;

  /// Doplní nebo přepíše údaje u jednoho souboru (null = beze změny).
  static Future<void> update(String musicDir, String filePath,
      {String? title, String? artist, String? sourceId, String? genre}) async {
    // Zápisy řadíme za sebe, aby se nepřepsaly.
    final previous = _pending;
    final job = () async {
      if (previous != null) await previous;
      final all = readSync(musicDir);
      final key = p.relative(filePath, from: musicDir);
      all[key] = {
        ...?all[key],
        'title': ?title,
        'artist': ?artist,
        'sourceId': ?sourceId,
        'genre': ?genre,
      };
      final f = fileFor(musicDir);
      await f.parent.create(recursive: true);
      await f.writeAsString(const JsonEncoder.withIndent('  ').convert(all));
    }();
    _pending = job;
    await job;
  }

  static Future<void> add(String musicDir, String filePath,
          {required String title,
          required String artist,
          required String sourceId,
          String? genre}) =>
      update(musicDir, filePath,
          title: title, artist: artist, sourceId: sourceId, genre: genre);
}
