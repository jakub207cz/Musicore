import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';
import 'download_index.dart';
import 'genre_lookup.dart';
import 'library.dart';
import 'library_scanner.dart';
import 'settings.dart';

/// Drží knihovnu a umí ji znovu načíst. Sdílí ji celá appka.
class LibraryController extends ChangeNotifier {
  LibraryController(this.settings) {
    settings.addListener(_onSettings);
  }

  final Settings settings;
  Library library = Library(const []);
  bool scanning = false;
  LibraryScanner? _scanner;
  String? _lastDir;
  bool _again = false;

  Future<void> init() async {
    final support = await getApplicationSupportDirectory();
    _scanner = LibraryScanner(File(p.join(support.path, 'library.json')));
    library = Library(await _scanner!.loadCache());
    notifyListeners();
    await rescan();
  }

  void _onSettings() {
    if (settings.musicDir != _lastDir) rescan();
  }

  /// Stažená kopie skladby podle id ze zdroje, pokud existuje.
  Track? localFor(String? sourceId) {
    if (sourceId == null) return null;
    for (final t in library.tracks) {
      if (t.sourceId == sourceId) return t;
    }
    return null;
  }

  /// Ruční úprava údajů skladby (uloží se do indexu Musicore).
  Future<void> editTrack(Track t,
      {required String title,
      required String artist,
      required String genre}) async {
    await DownloadIndex.update(settings.musicDir, t.path,
        title: title, artist: artist, genre: genre);
    await rescan();
  }

  /// Doplní žánry skladbám, které žádný nemají. Vrací počet doplněných.
  Future<int> fillGenres(GenreLookup lookup,
      void Function(int done, int total) onProgress) async {
    final missing =
        library.tracks.where((t) => t.genre == Track.unknownGenre).toList();
    var filled = 0;
    for (var i = 0; i < missing.length; i++) {
      final t = missing[i];
      final g = await lookup.find(t.artist, t.title);
      if (g != null) {
        await DownloadIndex.update(settings.musicDir, t.path, genre: g);
        filled++;
      }
      onProgress(i + 1, missing.length);
    }
    if (filled > 0) await rescan();
    return filled;
  }

  Future<void> rescan() async {
    final scanner = _scanner;
    if (scanner == null) return;
    if (scanning) {
      _again = true;
      return;
    }
    final dir = settings.musicDir;
    _lastDir = dir;
    try {
      await Directory(dir).create(recursive: true);
    } catch (_) {}
    scanning = true;
    notifyListeners();
    try {
      library = Library(await scanner.scan(dir));
    } finally {
      scanning = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await rescan();
    }
  }
}
