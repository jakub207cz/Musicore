import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/playlist.dart';

/// Jak filtrovat interprety v mixu.
enum ArtistMode {
  /// Všichni kromě vybraných.
  exclude,

  /// Jen vybraní.
  only,
}

/// Nastavení „Můj mix“: chytrý playlist ze všech skladeb, který se sám
/// doplňuje o nové skladby z knihovny a z playlistů.
class MixSettings {
  MixSettings({
    this.useLibrary = true,
    this.usePlaylists = true,
    Set<String>? skippedPlaylists,
    this.artistMode = ArtistMode.exclude,
    Set<String>? artists,
    Set<String>? excludedKeys,
  })  : skippedPlaylists = skippedPlaylists ?? {},
        artists = artists ?? {},
        excludedKeys = excludedKeys ?? {};

  /// Brát stažené skladby z knihovny.
  bool useLibrary;

  /// Brát skladby z vlastních playlistů.
  bool usePlaylists;

  /// Id playlistů, které se do mixu nepočítají (nové se počítají).
  final Set<String> skippedPlaylists;

  ArtistMode artistMode;

  /// Interpreti (malými písmeny) podle [artistMode].
  final Set<String> artists;

  /// Klíče jednotlivých vyřazených skladeb.
  final Set<String> excludedKeys;

  static String norm(String artist) => artist.trim().toLowerCase();

  bool allowsArtist(String artist) {
    final a = norm(artist);
    return artistMode == ArtistMode.exclude
        ? !artists.contains(a)
        : artists.contains(a);
  }

  bool get hasFilters =>
      !useLibrary ||
      !usePlaylists ||
      skippedPlaylists.isNotEmpty ||
      artistMode == ArtistMode.only ||
      artists.isNotEmpty ||
      excludedKeys.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'library': useLibrary,
        'playlists': usePlaylists,
        'skipped_playlists': skippedPlaylists.toList(),
        'artist_mode': artistMode.name,
        'artists': artists.toList(),
        'excluded': excludedKeys.toList(),
      };

  factory MixSettings.fromJson(Map<String, dynamic> j) => MixSettings(
        useLibrary: j['library'] as bool? ?? true,
        usePlaylists: j['playlists'] as bool? ?? true,
        skippedPlaylists: {
          for (final s in (j['skipped_playlists'] as List? ?? const []))
            s as String
        },
        artistMode: j['artist_mode'] == 'only'
            ? ArtistMode.only
            : ArtistMode.exclude,
        artists: {for (final s in (j['artists'] as List? ?? const [])) s as String},
        excludedKeys: {
          for (final s in (j['excluded'] as List? ?? const [])) s as String
        },
      );
}

/// Všechny kandidáty mixu bez filtrů interpretů a skladeb
/// (kvůli nabídce interpretů ve filtrech). Bez duplicit.
List<PlaylistItem> mixCandidates(MixSettings s,
    {required List<PlaylistItem> library, required List<Playlist> playlists}) {
  final seen = <String>{};
  final out = <PlaylistItem>[];
  if (s.useLibrary) {
    for (final i in library) {
      if (seen.add(i.key)) out.add(i);
    }
  }
  if (s.usePlaylists) {
    for (final p in playlists) {
      if (p.deleted || s.skippedPlaylists.contains(p.id)) continue;
      for (final i in p.items) {
        if (seen.add(i.key)) out.add(i);
      }
    }
  }
  return out;
}

/// Skladby mixu po všech filtrech.
/// [hide] vyřadí skladby označené „Nelíbí se mi“.
List<PlaylistItem> buildMix(MixSettings s,
        {required List<PlaylistItem> library,
        required List<Playlist> playlists,
        bool Function(PlaylistItem i)? hide}) =>
    [
      for (final i
          in mixCandidates(s, library: library, playlists: playlists))
        if (s.allowsArtist(i.artist) &&
            !s.excludedKeys.contains(i.key) &&
            !(hide?.call(i) ?? false))
          i
    ];

/// Uloží nastavení mixu do souboru vedle playlistů.
class MixStore extends ChangeNotifier {
  MixSettings settings = MixSettings();
  File? _file;
  Future<void> _writing = Future.value();

  Future<void> load(File file) async {
    _file = file;
    try {
      if (await file.exists()) {
        settings = MixSettings.fromJson(
            Map<String, dynamic>.from(jsonDecode(await file.readAsString()) as Map));
      }
    } catch (_) {
      // Poškozený soubor: výchozí nastavení.
    }
    notifyListeners();
  }

  /// Uloží po změně nastavení.
  void update(void Function(MixSettings s) change) {
    change(settings);
    notifyListeners();
    final file = _file;
    if (file == null) return;
    final text = jsonEncode(settings.toJson());
    _writing = _writing.then((_) async {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(text);
      await tmp.rename(file.path);
    }).catchError((Object _) {});
  }
}
