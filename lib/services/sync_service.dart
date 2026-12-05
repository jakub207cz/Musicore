import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import 'library_controller.dart';
import 'playlist_store.dart';
import 'settings.dart';

// Cloud je volitelný: každý uživatel si připojí vlastní Supabase projekt
// (URL + veřejný klíč v Nastavení). Bez něj appka běží jen lokálně.

/// Skladba uložená v cloudu (jen údaje, ne soubor).
class CloudTrack {
  const CloudTrack({
    required this.key,
    required this.title,
    required this.artist,
    this.sourceId,
    this.album,
    this.genre,
    this.duration,
  });

  final String key;
  final String? sourceId;
  final String title;
  final String artist;
  final String? album;
  final String? genre;
  final Duration? duration;

  factory CloudTrack.fromRow(Map<String, dynamic> r) => CloudTrack(
        key: r['track_key'] as String,
        sourceId: r['source_id'] as String?,
        title: r['title'] as String,
        artist: r['artist'] as String,
        album: r['album'] as String?,
        genre: r['genre'] as String?,
        duration: r['duration_ms'] == null
            ? null
            : Duration(milliseconds: r['duration_ms'] as int),
      );
}

/// Jednoznačný klíč skladby napříč zařízeními.
String trackKey(Track t) => t.sourceId != null
    ? 'yt:${t.sourceId}'
    : 'm:${t.artist.trim().toLowerCase()}|${t.title.trim().toLowerCase()}';

Map<String, dynamic> trackRow(Track t) => {
      'track_key': trackKey(t),
      'source_id': t.sourceId,
      'title': t.title,
      'artist': t.artist,
      'album': t.album == Track.unknownAlbum ? null : t.album,
      'genre': t.genre == Track.unknownGenre ? null : t.genre,
      'duration_ms': t.duration?.inMilliseconds,
      'deleted': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

/// Účet a synchronizace knihovny (jen názvy, interpreti, žánry, odkazy).
class SyncService extends ChangeNotifier {
  SyncService(this.library, this.playlists, this.settings);

  final Settings settings;
  final LibraryController library;
  final PlaylistStore playlists;
  bool ready = false;
  bool syncing = false;
  String? error;
  DateTime? lastSync;
  List<CloudTrack> remote = const [];
  Timer? _debounce;

  SupabaseClient get _db => Supabase.instance.client;
  User? get user => ready ? _db.auth.currentUser : null;
  StreamSubscription<AuthState>? _authSub;
  bool _hooked = false;

  /// Je připojený vlastní Supabase projekt?
  bool get configured => settings.cloudUrl.isNotEmpty;

  Future<void> init() async {
    if (!_hooked) {
      _hooked = true;
      library.addListener(_onLibraryChanged);
      playlists.onLocalChange = _onLibraryChanged;
    }
    if (!configured) {
      ready = false;
      error = null;
      notifyListeners();
      return;
    }
    try {
      await Supabase.initialize(
          url: settings.cloudUrl, publishableKey: settings.cloudKey);
      ready = true;
      error = null;
      await _authSub?.cancel();
      _authSub = _db.auth.onAuthStateChange.listen((_) => notifyListeners());
      notifyListeners();
      if (user != null) unawaited(sync());
    } catch (e) {
      ready = false;
      error = 'Cloud není dostupný: $e';
      notifyListeners();
    }
  }

  Future<void> _teardown() async {
    await _authSub?.cancel();
    _authSub = null;
    if (Supabase.instance.isInitialized) await Supabase.instance.dispose();
    ready = false;
    remote = const [];
    lastSync = null;
  }

  /// Připojí vlastní Supabase projekt. Vrací chybu pro uživatele, nebo null.
  Future<String?> connect(String url, String key) async {
    final k = key.trim();
    if (k.isEmpty) return 'Vlož veřejný klíč (publishable / anon).';
    await _teardown();
    await settings.setCloud(url, k);
    await init();
    return error;
  }

  /// Odpojí projekt: appka dál funguje jen lokálně.
  Future<void> disconnect() async {
    if (user != null) {
      try {
        await _db.auth.signOut();
      } catch (_) {}
    }
    await _teardown();
    await settings.setCloud('', '');
    error = null;
    notifyListeners();
  }

  void _onLibraryChanged() {
    if (user == null || library.scanning) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), sync);
  }

  /// Skladby z cloudu, které na tomhle zařízení nejsou.
  List<CloudTrack> get cloudOnly {
    final local = {for (final t in library.library.tracks) trackKey(t)};
    final list = remote.where((r) => !local.contains(r.key)).toList()
      ..sort((a, b) {
        final c = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
        return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    return list;
  }

  Future<String?> signIn(String email, String password) => _auth(() =>
      _db.auth.signInWithPassword(email: email.trim(), password: password));

  /// Vrací text pro uživatele (např. „potvrď e-mail“), nebo chybu.
  Future<String?> signUp(String email, String password) async {
    try {
      final r =
          await _db.auth.signUp(email: email.trim(), password: password);
      notifyListeners();
      if (r.session == null) {
        return 'Účet je vytvořený. Potvrď ho odkazem v e-mailu a pak se přihlas. '
            '(Stránka po kliknutí se nemusí načíst, to nevadí.)';
      }
      unawaited(sync());
      return null;
    } on AuthException catch (e) {
      return _authError(e);
    }
  }

  Future<String?> _auth(Future<AuthResponse> Function() call) async {
    try {
      await call();
      notifyListeners();
      unawaited(sync());
      return null;
    } on AuthException catch (e) {
      return _authError(e);
    } catch (e) {
      return 'Nepodařilo se: $e';
    }
  }

  String _authError(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Špatný e-mail nebo heslo.';
    if (m.contains('not confirmed')) return 'Nejdřív potvrď e-mail odkazem ze zprávy.';
    if (m.contains('already registered')) return 'Tenhle e-mail už účet má, přihlas se.';
    if (m.contains('password')) return 'Heslo musí mít aspoň 6 znaků.';
    return e.message;
  }

  Future<void> signOut() async {
    await _db.auth.signOut();
    remote = const [];
    lastSync = null;
    notifyListeners();
  }

  /// Nahraje údaje o místních skladbách a stáhne seznam z cloudu.
  Future<void> sync() async {
    if (user == null || syncing) return;
    syncing = true;
    error = null;
    notifyListeners();
    try {
      final rows = {
        for (final t in library.library.tracks) trackKey(t): trackRow(t),
      }.values.toList();
      for (var i = 0; i < rows.length; i += 500) {
        await _db.from('library_tracks').upsert(
            rows.sublist(i, i + 500 > rows.length ? rows.length : i + 500));
      }
      final data = await _db
          .from('library_tracks')
          .select()
          .eq('deleted', false)
          .order('artist');
      remote = [for (final r in data) CloudTrack.fromRow(r)];
      await _syncPlaylists();
      lastSync = DateTime.now();
    } on PostgrestException catch (e) {
      error = e.code == '42P01' || e.code == 'PGRST205' || e.code == 'PGRST204'
          ? 'V tvém Supabase chybí tabulky Musicore. Spusť SQL skript z návodu (Nastavení → Cloud).'
          : 'Synchronizace selhala: ${e.message}';
    } catch (e) {
      error = 'Synchronizace selhala: $e';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// Playlisty: novější verze vyhrává, smazání se také přenáší.
  Future<void> _syncPlaylists() async {
    final rows = await _db.from('playlists').select();
    final remotePl = <Playlist>[];
    for (final r in rows) {
      try {
        remotePl.add(Playlist.fromJson(r));
      } catch (_) {}
    }
    final upload = playlists.merge(remotePl);
    if (upload.isNotEmpty) {
      await _db
          .from('playlists')
          .upsert([for (final p in upload) p.toJson()]);
    }
  }

  /// Odebere skladbu z cloudu (soubory na zařízeních zůstanou).
  Future<void> forget(CloudTrack t) async {
    await _db
        .from('library_tracks')
        .update({
          'deleted': true,
          'updated_at': DateTime.now().toUtc().toIso8601String()
        })
        .eq('track_key', t.key);
    remote = remote.where((r) => r.key != t.key).toList();
    notifyListeners();
  }
}
