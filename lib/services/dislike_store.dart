import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import '../sources/music_source.dart';

/// Skladby označené „Nelíbí se mi“. Už se nedoporučují, nehrají
/// automaticky (fronta, mix, rádio) a nezobrazují se ve výsledcích hledání.
/// Ručně vybraná skladba (klik v seznamu) se ale přehraje.
class DislikeStore extends ChangeNotifier {
  final _items = <String, PlaylistItem>{};
  final _ids = <String>{};
  final _names = <String>{};
  File? _file;
  Future<void> _writing = Future.value();

  /// Naposledy označené nahoře.
  List<PlaylistItem> get items => _items.values.toList().reversed.toList();

  /// YouTube id skrytých skladeb (pro vyřazení z doporučení).
  Set<String> get sourceIds => _ids;

  bool get isEmpty => _items.isEmpty;

  bool hidesItem(PlaylistItem i) =>
      _items.containsKey(i.key) ||
      (i.sourceId != null && _ids.contains(i.sourceId)) ||
      _names.contains(i.nameKey);

  bool hidesTrack(Track t) => hidesItem(PlaylistItem.fromTrack(t));

  bool hidesOnline(OnlineTrack t) =>
      hidesItem(PlaylistItem(title: t.title, artist: t.artist, sourceId: t.id));

  Future<void> load(File file) async {
    _file = file;
    try {
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString()) as List;
        for (final j in data) {
          _put(PlaylistItem.fromJson(Map<String, dynamic>.from(j as Map)));
        }
      }
    } catch (_) {
      // Poškozený soubor: začneme s prázdným seznamem.
    }
    notifyListeners();
  }

  void _put(PlaylistItem i) {
    _items.remove(i.key);
    _items[i.key] = i;
    _reindex();
  }

  void _reindex() {
    _ids
      ..clear()
      ..addAll(_items.values.map((i) => i.sourceId).whereType<String>());
    _names
      ..clear()
      ..addAll(_items.values.map((i) => i.nameKey));
  }

  void add(PlaylistItem i) {
    _put(i);
    _changed();
  }

  /// Vrátí skladbu zpět (zruší „Nelíbí se mi“).
  void remove(PlaylistItem i) {
    _items.removeWhere(
      (k, v) =>
          k == i.key ||
          (i.sourceId != null && v.sourceId == i.sourceId) ||
          v.nameKey == i.nameKey,
    );
    _reindex();
    _changed();
  }

  void _changed() {
    notifyListeners();
    final file = _file;
    if (file == null) return;
    final text = jsonEncode([for (final i in _items.values) i.toJson()]);
    _writing = _writing
        .then((_) async {
          await file.parent.create(recursive: true);
          final tmp = File('${file.path}.tmp');
          await tmp.writeAsString(text);
          await tmp.rename(file.path);
        })
        .catchError((Object _) {});
  }

  /// Počká na zápis (testy).
  Future<void> flush() => _writing;
}
