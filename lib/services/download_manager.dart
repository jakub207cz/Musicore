import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../sources/music_source.dart';
import '../sources/title_cleaner.dart';
import 'background_downloads.dart';
import 'download_index.dart';
import 'genre_lookup.dart';
import 'settings.dart';

/// Fronta stahování. Hlídá průběh, aby UI mohlo ukázat procenta.
class DownloadManager extends ChangeNotifier {
  DownloadManager(this.source, this.settings, this.genres,
      {required this.onDownloaded});

  final MusicSource source;
  final Settings settings;
  final GenreLookup genres;
  final Future<void> Function() onDownloaded;

  final Map<String, double> _progress = {};
  final Map<String, String> _titles = {};
  final Map<String, String> _errors = {};

  @override
  void notifyListeners() {
    super.notifyListeners();
    if (_progress.isEmpty) {
      BackgroundDownloads.update(0);
    } else {
      final id = _progress.keys.first;
      BackgroundDownloads.update(_progress.length,
          title: _titles[id], progress: _progress[id]);
    }
  }

  double? progressOf(String id) => _progress[id];
  String? errorOf(String id) => _errors[id];
  bool isDownloading(String id) => _progress.containsKey(id);

  Future<void> download(OnlineTrack t, {String? genre}) async {
    if (isDownloading(t.id)) return;
    _errors.remove(t.id);
    _progress[t.id] = 0;
    _titles[t.id] = '${t.artist} – ${t.title}';
    notifyListeners();
    final dir = settings.musicDir;
    final base = p.join(dir, safeFileName(t.artist),
        safeFileName('${t.artist} - ${t.title}'));
    try {
      final genreFuture = genre != null
          ? Future.value(genre)
          : genres.find(t.artist, t.title);
      final thumbFuture = _saveThumb(dir, t.id);
      final ext = await source.download(t.id, settings.quality, base, (v) {
        _progress[t.id] = v;
        notifyListeners();
      });
      final foundGenre = await genreFuture;
      await thumbFuture;
      await DownloadIndex.add(dir, '$base.$ext',
          title: t.title, artist: t.artist, sourceId: t.id, genre: foundGenre);
      _progress.remove(t.id);
      _titles.remove(t.id);
      notifyListeners();
      await onDownloaded();
    } catch (e) {
      _progress.remove(t.id);
      _titles.remove(t.id);
      _errors[t.id] = e.toString();
      notifyListeners();
    }
  }

  /// Miniatura se uloží k hudbě, aby byla vidět i offline.
  Future<void> _saveThumb(String dir, String id) async {
    try {
      final r = await http
          .get(Uri.parse('https://i.ytimg.com/vi/$id/mqdefault.jpg'))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final d = DownloadIndex.thumbsDir(dir);
      await d.create(recursive: true);
      await File(p.join(d.path, '$id.jpg')).writeAsBytes(r.bodyBytes);
    } catch (_) {}
  }
}
