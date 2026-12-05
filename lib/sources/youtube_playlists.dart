import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'music_source.dart';
import 'title_cleaner.dart';

/// Playlist nalezený na YouTube.
class OnlinePlaylist {
  const OnlinePlaylist({
    required this.id,
    required this.title,
    required this.count,
    this.thumbnailUrl,
  });

  final String id;
  final String title;
  final int count;
  final String? thumbnailUrl;
}

/// Hledání a načítání playlistů z YouTube.
class YoutubePlaylists {
  final _yt = YoutubeExplode();

  /// Kolik skladeb z playlistu nejvýš načteme.
  static const maxTracks = 300;

  Future<List<OnlinePlaylist>> search(String query) async {
    final results =
        await _yt.search.searchContent(query, filter: TypeFilters.playlist);
    return [
      for (final r in results)
        if (r is SearchPlaylist)
          OnlinePlaylist(
            id: r.id.value,
            title: r.title,
            count: r.videoCount,
            thumbnailUrl:
                r.thumbnails.isEmpty ? null : r.thumbnails.last.url.toString(),
          ),
    ];
  }

  Future<List<OnlineTrack>> tracks(String playlistId) async {
    final out = <OnlineTrack>[];
    await for (final v in _yt.playlists.getVideos(playlistId)) {
      final (artist, title) = cleanYoutubeTitle(v.title, v.author);
      out.add(OnlineTrack(
        id: v.id.value,
        title: title,
        artist: artist,
        duration: v.duration,
        thumbnailUrl: v.thumbnails.mediumResUrl,
      ));
      if (out.length >= maxTracks) break;
    }
    if (out.isEmpty) {
      // YouTube teď posílá položky playlistu jako „lockupViewModel“, které
      // youtube_explode (3.1.0) neumí přečíst – načteme je sami.
      try {
        out.addAll(await _tracksFromPage(playlistId));
      } catch (_) {}
    }
    return out;
  }

  static const _headers = {
    'user-agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36',
    'accept-language': 'en-US,en;q=0.9',
    'cookie': 'SOCS=CAI; CONSENT=YES+1',
  };

  Future<List<OnlineTrack>> _tracksFromPage(String playlistId) async {
    final res = await http.get(
        Uri.parse('https://www.youtube.com/playlist?list=$playlistId&hl=en'),
        headers: _headers);
    final html = res.body;
    final data = extractInitialData(html);
    if (data == null) return const [];
    final version = RegExp(r'"INNERTUBE_CLIENT_VERSION":"([^"]+)"')
            .firstMatch(html)
            ?.group(1) ??
        '2.20250101.00.00';
    final out = <OnlineTrack>[];
    final seen = <String>{};
    var page = parseLockupPage(data);
    for (var guard = 0; guard < 20; guard++) {
      for (final t in page.tracks) {
        if (seen.add(t.id)) out.add(t);
      }
      final token = page.continuation;
      if (token == null || out.length >= maxTracks) break;
      final r = await http.post(
        Uri.parse('https://www.youtube.com/youtubei/v1/browse?prettyPrint=false'),
        headers: {..._headers, 'content-type': 'application/json'},
        body: jsonEncode({
          'context': {
            'client': {'clientName': 'WEB', 'clientVersion': version, 'hl': 'en'}
          },
          'continuation': token,
        }),
      );
      if (r.statusCode != 200) break;
      page = parseLockupPage(jsonDecode(r.body));
    }
    return out.take(maxTracks).toList();
  }

  /// Vytáhne ytInitialData z HTML stránky.
  static Object? extractInitialData(String html) {
    final m = RegExp(r'var ytInitialData = (\{.*?\});</script>', dotAll: true)
        .firstMatch(html);
    if (m == null) return null;
    return jsonDecode(m.group(1)!);
  }

  /// Najde v odpovědi YouTube skladby (lockupViewModel) a token další stránky.
  static ({List<OnlineTrack> tracks, String? continuation}) parseLockupPage(
      Object? root) {
    final tracks = <OnlineTrack>[];
    String? token;
    void walk(Object? o) {
      if (o is Map) {
        final lockup = o['lockupViewModel'];
        if (lockup is Map &&
            lockup['contentType'] == 'LOCKUP_CONTENT_TYPE_VIDEO') {
          final t = _trackFromLockup(lockup);
          if (t != null) tracks.add(t);
          return;
        }
        // Starý tvar „continuationItemRenderer“ i nový
        // „continuationItemViewModel“: token je v continuationCommand.
        final cont =
            o['continuationItemRenderer'] ?? o['continuationItemViewModel'];
        if (cont is Map) {
          token ??= _findToken(cont);
          return;
        }
        for (final v in o.values) {
          walk(v);
        }
      } else if (o is List) {
        for (final v in o) {
          walk(v);
        }
      }
    }

    walk(root);
    return (tracks: tracks, continuation: token);
  }

  static String? _findToken(Object? o) {
    if (o is Map) {
      final cmd = o['continuationCommand'];
      if (cmd is Map && cmd['token'] is String) return cmd['token'] as String;
      for (final v in o.values) {
        final t = _findToken(v);
        if (t != null) return t;
      }
    } else if (o is List) {
      for (final v in o) {
        final t = _findToken(v);
        if (t != null) return t;
      }
    }
    return null;
  }

  static OnlineTrack? _trackFromLockup(Map lockup) {
    final id = lockup['contentId'];
    if (id is! String || id.isEmpty) return null;
    final meta = _dig(lockup, ['metadata', 'lockupMetadataViewModel']);
    final rawTitle = _dig(meta, ['title', 'content']) as String? ?? '';
    final channel = _dig(meta, [
          'metadata',
          'contentMetadataViewModel',
          'metadataRows',
          0,
          'metadataParts',
          0,
          'text',
          'content'
        ]) as String? ??
        '';
    Duration? duration;
    final overlays =
        _dig(lockup, ['contentImage', 'thumbnailViewModel', 'overlays']);
    if (overlays is List) {
      for (final ov in overlays) {
        final badges =
            _dig(ov, ['thumbnailBottomOverlayViewModel', 'badges']);
        if (badges is! List) continue;
        for (final b in badges) {
          final text = _dig(b, ['thumbnailBadgeViewModel', 'text']);
          if (text is String) duration ??= parseClock(text);
        }
      }
    }
    final (artist, title) = cleanYoutubeTitle(rawTitle, channel);
    return OnlineTrack(
      id: id,
      title: title,
      artist: artist,
      duration: duration,
      thumbnailUrl: 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
    );
  }

  /// „1:02:03“ / „3:45“ → Duration.
  static Duration? parseClock(String s) {
    final parts = s.trim().split(':');
    if (parts.length < 2 || parts.length > 3) return null;
    final n = parts.map(int.tryParse).toList();
    if (n.contains(null)) return null;
    var secs = 0;
    for (final x in n) {
      secs = secs * 60 + x!;
    }
    return Duration(seconds: secs);
  }

  static Object? _dig(Object? o, List<Object> path) {
    for (final k in path) {
      if (k is int && o is List && k < o.length) {
        o = o[k];
      } else if (k is String && o is Map) {
        o = o[k];
      } else {
        return null;
      }
    }
    return o;
  }
}
