import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/playlist.dart';
import 'playlist_namer.dart';

/// Vlastní playlisty uložené v souboru; synchronizace je bere odtud.
class PlaylistStore extends ChangeNotifier {
  PlaylistStore({this.genreOf});

  /// Doplní žánr z knihovny pro automatické názvy.
  final String? Function(PlaylistItem i)? genreOf;

  File? _file;
  final _all = <String, Playlist>{};
  Future<void> _writing = Future.value();

  /// Zavolá se po každé změně (spouští synchronizaci).
  VoidCallback? onLocalChange;

  /// Viditelné playlisty, naposledy změněné nahoře.
  List<Playlist> get playlists => _all.values.where((p) => !p.deleted).toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  /// Všechny včetně smazaných (kvůli synchronizaci).
  Iterable<Playlist> get everything => _all.values;

  Playlist? byId(String id) {
    final p = _all[id];
    return p == null || p.deleted ? null : p;
  }

  Future<void> load(File file) async {
    _file = file;
    try {
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as List;
        for (final j in data) {
          final p = Playlist.fromJson(Map<String, dynamic>.from(j as Map));
          _all[p.id] = p;
        }
      }
    } catch (_) {
      // Poškozený soubor: začneme znovu, nic nespadne.
    }
    notifyListeners();
  }

  /// Počká, až se zapíšou všechny rozpracované změny.
  Future<void> flush() => _writing;

  Future<void> _save() {
    final file = _file;
    if (file == null) return Future.value();
    final text = jsonEncode([for (final p in _all.values) p.toJson()]);
    return _writing = _writing.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text);
      await tmp.rename(file.path);
    }).catchError((Object _) {});
  }

  void _changed(Playlist p) {
    p.updatedAt = DateTime.now().toUtc();
    if (p.autoName) p.name = suggestPlaylistName(p.items, genreOf: genreOf);
    _save();
    notifyListeners();
    onLocalChange?.call();
  }

  static String _newId() {
    final r = Random.secure();
    final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final s = List.generate(8, (_) => r.nextInt(36).toRadixString(36)).join();
    return '$t$s';
  }

  /// Nový playlist. Bez názvu se název vytvoří podle obsahu.
  Playlist create({String? name, List<PlaylistItem> items = const []}) {
    final manual = name != null && name.trim().isNotEmpty;
    final p = Playlist(
      id: _newId(),
      name: manual ? name.trim() : '',
      autoName: !manual,
      items: _dedupe(items),
      updatedAt: DateTime.now().toUtc(),
    );
    _all[p.id] = p;
    _changed(p);
    return p;
  }

  List<PlaylistItem> _dedupe(Iterable<PlaylistItem> items) {
    final seen = <String>{};
    return [for (final i in items) if (seen.add(i.key)) i];
  }

  /// Přidá skladby na konec; vrací počet opravdu přidaných (bez duplicit).
  int add(Playlist p, List<PlaylistItem> items) {
    final have = {for (final i in p.items) i.key};
    final fresh = _dedupe(items.where((i) => !have.contains(i.key)));
    if (fresh.isEmpty) return 0;
    p.items = [...p.items, ...fresh];
    _changed(p);
    return fresh.length;
  }

  /// Vloží položku zpět na pozici [index] (vrácení odebrání).
  void insertAt(Playlist p, int index, PlaylistItem item) {
    p.items = [...p.items]..insert(index.clamp(0, p.items.length), item);
    _changed(p);
  }

  void removeAt(Playlist p, int index) {
    p.items = [...p.items]..removeAt(index);
    _changed(p);
  }

  /// Přesune položku z [from] na pozici [to] (index po vyjmutí).
  void move(Playlist p, int from, int to) {
    final list = [...p.items];
    final item = list.removeAt(from);
    list.insert(to.clamp(0, list.length), item);
    p.items = list;
    _changed(p);
  }

  /// Ruční název; prázdný vrátí automatický.
  void rename(Playlist p, String name) {
    final n = name.trim();
    p.autoName = n.isEmpty;
    if (n.isNotEmpty) p.name = n;
    _changed(p);
  }

  void delete(Playlist p) {
    p.deleted = true;
    p.items = const [];
    _changed(p);
  }

  /// Sloučí verze z cloudu: novější vyhrává. Vrací playlisty, které
  /// je potřeba nahrát (tady novější nebo v cloudu chybí).
  List<Playlist> merge(List<Playlist> remote) {
    final remoteIds = <String>{};
    var changed = false;
    final upload = <Playlist>[];
    for (final r in remote) {
      remoteIds.add(r.id);
      final l = _all[r.id];
      if (l == null || r.updatedAt.isAfter(l.updatedAt)) {
        _all[r.id] = r;
        changed = true;
      } else if (l.updatedAt.isAfter(r.updatedAt)) {
        upload.add(l);
      }
    }
    for (final l in _all.values) {
      if (!remoteIds.contains(l.id)) upload.add(l);
    }
    if (changed) {
      _save();
      notifyListeners();
    }
    return upload;
  }
}
