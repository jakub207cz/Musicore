import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import 'music_source.dart';
import 'title_cleaner.dart';

/// Doporučí další skladby k dané skladbě (YouTube „Mix“, jinak podobná videa).
class YoutubeRecommender {
  final _yt = YoutubeExplode();

  Future<List<OnlineTrack>> similarTo(String videoId,
      {Set<String> exclude = const {}, int limit = 15, String? artist}) async {
    final out = <OnlineTrack>[];
    void addVideo(Video v) {
      final id = v.id.value;
      if (id == videoId || exclude.contains(id)) return;
      if (out.any((t) => t.id == id)) return;
      final d = v.duration;
      // Jen délka typická pro písničky (bez hodinových mixů a shorts).
      if (d != null && (d.inSeconds < 60 || d.inMinutes > 12)) return;
      // Související videa často nemají délku: vyřadíme kompilace podle názvu.
      if (_compilation.hasMatch(v.title)) return;
      if (','.allMatches(v.title).length >= 3) return; // „A, B, C, D…“ výběry
      final (artist, title) = cleanYoutubeTitle(v.title, v.author);
      out.add(OnlineTrack(
        id: id,
        title: title,
        artist: artist,
        duration: d,
        thumbnailUrl: v.thumbnails.mediumResUrl,
      ));
    }

    try {
      await for (final v in _yt.playlists.getVideos('RD$videoId').take(40)) {
        addVideo(v);
        if (out.length >= limit) break;
      }
    } catch (_) {}
    Video? video;
    if (out.length < 3) {
      // Mix (RD…) dnes často vrací prázdný seznam, proto související videa.
      // Ta YouTube občas nevrátí, tak to zkusíme dvakrát.
      for (var attempt = 0; attempt < 2 && out.length < 3; attempt++) {
        try {
          video ??= await _yt.videos.get(videoId);
          final related = await _yt.videos.getRelatedVideos(video);
          for (final v in related ?? const <Video>[]) {
            addVideo(v);
            if (out.length >= limit) break;
          }
        } catch (_) {}
      }
    }
    if (out.length < 3) {
      // Poslední možnost: další skladby stejného interpreta z hledání.
      try {
        var who = artist?.trim() ?? '';
        if (who.isEmpty) {
          video ??= await _yt.videos.get(videoId);
          who = cleanYoutubeTitle(video.title, video.author).$1;
        }
        final results = await _yt.search.search(who);
        for (final v in results) {
          addVideo(v);
          if (out.length >= limit) break;
        }
      } catch (_) {}
    }
    return out;
  }

  static final _compilation = RegExp(
      r'greatest hits|full album|full concert|best of|playlist|top \d+|'
      r'\d+\s*hours?|non-?stop|compilation|megamix',
      caseSensitive: false);
}
