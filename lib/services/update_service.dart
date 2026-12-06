import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Veřejné repo s vydanými verzemi.
const updateRepo = 'jakub207cz/Musicore';

/// Porovná verze „1.2.3“ (bez „v“ a „+build“). Kladné = [a] je novější.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split('+')
      .first
      .split('-')
      .first
      .split('.')
      .map((s) => int.tryParse(s) ?? 0)
      .toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// Soubor z Release pro danou platformu.
String? assetSuffixFor(String os) => switch (os) {
      'android' => '-android.apk',
      'windows' => '.exe',
      'linux' => '-linux-x64.tar.gz',
      _ => null,
    };

class ReleaseInfo {
  const ReleaseInfo(
      {required this.version,
      required this.notes,
      required this.url,
      this.assetName,
      this.assetUrl,
      this.assetSize});

  final String version;
  final String notes;
  final String url;
  final String? assetName;
  final String? assetUrl;
  final int? assetSize;

  /// Z odpovědi GitHub API /releases/latest.
  factory ReleaseInfo.fromGithub(Map<String, dynamic> j, String os) {
    final suffix = assetSuffixFor(os);
    Map<String, dynamic>? asset;
    for (final a in (j['assets'] as List? ?? const [])) {
      final m = Map<String, dynamic>.from(a as Map);
      if (suffix != null && (m['name'] as String).endsWith(suffix)) {
        asset = m;
        break;
      }
    }
    return ReleaseInfo(
      version: (j['tag_name'] as String).replaceFirst(RegExp(r'^[vV]'), ''),
      notes: (j['body'] as String?) ?? '',
      url: j['html_url'] as String,
      assetName: asset?['name'] as String?,
      assetUrl: asset?['browser_download_url'] as String?,
      assetSize: asset?['size'] as int?,
    );
  }
}

enum UpdateStage { idle, checking, available, upToDate, downloading, installing, error }

/// Hlídá nové verze na GitHubu a umí je stáhnout a nainstalovat.
class UpdateService extends ChangeNotifier {
  String current = '';
  ReleaseInfo? latest;
  UpdateStage stage = UpdateStage.idle;
  double progress = 0;
  String? error;

  /// Uživatel nabídku pro tuto verzi zavřel (neotravovat znovu do další).
  String? _dismissed;

  bool get updateAvailable =>
      latest != null && current.isNotEmpty && compareVersions(latest!.version, current) > 0;

  bool get canInstall =>
      latest?.assetUrl != null &&
      (Platform.isAndroid || Platform.isWindows || Platform.isLinux);

  /// Má se ukázat nabídka po spuštění?
  bool get shouldPrompt => updateAvailable && latest!.version != _dismissed;

  Future<void> _loadCurrent() async {
    if (current.isNotEmpty) return;
    final info = await PackageInfo.fromPlatform();
    current = info.version;
  }

  /// Kontrola při spuštění, nejvýš jednou za 6 hodin.
  Future<void> checkOnStartup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dismissed = prefs.getString('updateDismissed');
      final last = prefs.getInt('updateCheckedAt') ?? 0;
      final cached = prefs.getString('updateLatest');
      final now = DateTime.now().millisecondsSinceEpoch;
      await _loadCurrent();
      if (cached != null && now - last < const Duration(hours: 6).inMilliseconds) {
        latest = ReleaseInfo.fromGithub(
            Map<String, dynamic>.from(jsonDecode(cached) as Map), Platform.operatingSystem);
        stage = updateAvailable ? UpdateStage.available : UpdateStage.upToDate;
        notifyListeners();
        return;
      }
      await check();
    } catch (_) {
      // Bez internetu se nic neděje.
    }
  }

  Future<void> check() async {
    stage = UpdateStage.checking;
    error = null;
    notifyListeners();
    try {
      await _loadCurrent();
      final r = await http.get(
          Uri.parse('https://api.github.com/repos/$updateRepo/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json'}).timeout(
          const Duration(seconds: 15));
      if (r.statusCode != 200) throw 'GitHub odpověděl ${r.statusCode}';
      final j = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
      latest = ReleaseInfo.fromGithub(j, Platform.operatingSystem);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('updateCheckedAt', DateTime.now().millisecondsSinceEpoch);
      await prefs.setString('updateLatest', r.body);
      stage = updateAvailable ? UpdateStage.available : UpdateStage.upToDate;
    } catch (e) {
      stage = UpdateStage.error;
      error = 'Nepodařilo se zjistit novou verzi: $e';
    }
    notifyListeners();
  }

  Future<void> dismiss() async {
    final v = latest?.version;
    if (v == null) return;
    _dismissed = v;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('updateDismissed', v);
    notifyListeners();
  }

  /// Stáhne nejnovější verzi a spustí instalaci.
  Future<void> downloadAndInstall() async {
    final rel = latest;
    if (rel?.assetUrl == null) return;
    stage = UpdateStage.downloading;
    progress = 0;
    error = null;
    notifyListeners();
    try {
      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'musicore-update'));
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final file = File(p.join(dir.path, rel!.assetName!));
      final client = http.Client();
      try {
        final resp = await client.send(http.Request('GET', Uri.parse(rel.assetUrl!)));
        if (resp.statusCode != 200) throw 'stažení selhalo (${resp.statusCode})';
        final total = resp.contentLength ?? rel.assetSize ?? 0;
        final sink = file.openWrite();
        var got = 0;
        var lastNotify = DateTime.now();
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0 && DateTime.now().difference(lastNotify).inMilliseconds > 200) {
            lastNotify = DateTime.now();
            progress = got / total;
            notifyListeners();
          }
        }
        await sink.close();
      } finally {
        client.close();
      }
      stage = UpdateStage.installing;
      progress = 1;
      notifyListeners();
      await _install(file);
    } catch (e) {
      stage = UpdateStage.error;
      error = 'Aktualizace selhala: $e';
      notifyListeners();
    }
  }

  Future<void> _install(File file) async {
    if (Platform.isAndroid) {
      // Otevře systémovou instalaci; napoprvé se zeptá na povolení
      // „Instalovat neznámé aplikace“ pro Musicore.
      final r = await OpenFilex.open(file.path,
          type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done) throw r.message;
      stage = UpdateStage.available;
      notifyListeners();
    } else if (Platform.isWindows) {
      // Instalátor zavře Musicore, aktualizuje ho a znovu spustí.
      await Process.start(file.path, ['/SILENT', '/SP-', '/NOCANCEL'],
          mode: ProcessStartMode.detached);
      exit(0);
    } else if (Platform.isLinux) {
      // Přepíše složku, ze které Musicore běží, a spustí novou verzi.
      final appDir = File(Platform.resolvedExecutable).parent.path;
      final r = await Process.run(
          'tar', ['-xzf', file.path, '-C', appDir, '--strip-components=1']);
      if (r.exitCode != 0) {
        throw 'nelze zapsat do $appDir (${(r.stderr as String).trim()})';
      }
      await Process.start(Platform.resolvedExecutable, const [],
          mode: ProcessStartMode.detached);
      exit(0);
    }
  }
}
