import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kvalita stahování. Bere se přímo stopa zdroje, nic se nepřekódovává.
enum DownloadQuality {
  low('Nízká', 'Opus ~50–70 kb/s, šetří místo'),
  medium('Střední', 'AAC 128 kb/s (m4a)'),
  high('Vysoká', 'Nejlepší stopa zdroje, Opus ~160 kb/s, bez překódování');

  const DownloadQuality(this.label, this.description);
  final String label;
  final String description;
}

class Settings extends ChangeNotifier {
  Settings._(this._prefs, this._musicDir, this._quality);

  double get volume => _prefs.getDouble('volume') ?? 100;
  Future<void> setVolume(double v) => _prefs.setDouble('volume', v);

  final SharedPreferences _prefs;
  String _musicDir;
  DownloadQuality _quality;

  String get musicDir => _musicDir;
  DownloadQuality get quality => _quality;

  static Future<Settings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final dir = prefs.getString('musicDir') ?? await defaultMusicDir();
    final q = DownloadQuality.values.asNameMap()[prefs.getString('quality')] ??
        DownloadQuality.high;
    return Settings._(prefs, dir, q);
  }

  static Future<String> defaultMusicDir() async {
    if (Platform.isAndroid) {
      // Složka aplikace na úložišti nepotřebuje žádná oprávnění.
      final ext = await getExternalStorageDirectory();
      final base = ext ?? await getApplicationDocumentsDirectory();
      return p.join(base.path, 'Music');
    }
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        (await getApplicationDocumentsDirectory()).path;
    return p.join(home, 'Music', 'Musicore');
  }

  Future<void> setMusicDir(String dir) async {
    _musicDir = dir;
    await _prefs.setString('musicDir', dir);
    notifyListeners();
  }

  /// Úvodní stránka (přihlášení) se ukazuje jen při prvním spuštění.
  bool get onboarded => _prefs.getBool('onboarded') ?? false;
  Future<void> setOnboarded() => _prefs.setBool('onboarded', true);

  /// Vlastní Supabase projekt uživatele (prázdné = jen offline).
  String get cloudUrl => _prefs.getString('cloudUrl') ?? '';
  String get cloudKey => _prefs.getString('cloudKey') ?? '';

  Future<void> setCloud(String url, String key) async {
    if (url.isEmpty) {
      await _prefs.remove('cloudUrl');
      await _prefs.remove('cloudKey');
    } else {
      await _prefs.setString('cloudUrl', url);
      await _prefs.setString('cloudKey', key);
    }
    notifyListeners();
  }

  Future<void> setQuality(DownloadQuality q) async {
    _quality = q;
    await _prefs.setString('quality', q.name);
    notifyListeners();
  }
}
