import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../services/settings.dart';
import 'music_source.dart';
import 'title_cleaner.dart';

/// Klient VISIONOS (převzato z yt-dlp): dává přímé adresy bez JS výzvy
/// a bez PO tokenu. Výchozí klient knihovny (ANDROID) pustí jen ~0,5 MB.
const _visionOs = YoutubeApiClient({
  'context': {
    'client': {
      'clientName': 'VISIONOS',
      'clientVersion': '1.02',
      'deviceMake': 'Apple',
      'deviceModel': 'RealityDevice17,1',
      'userAgent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
      'osName': 'visionOS',
      'osVersion': '26.5.23O471',
      'hl': 'en',
      'timeZone': 'UTC',
      'utcOffsetMinutes': 0,
    },
  },
}, 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false', headers: {
  'X-YouTube-Client-Name': '101',
  'X-YouTube-Client-Version': '1.02',
});

/// Zdroj YouTube přes youtube_explode_dart (bez reklam: bereme jen audio stopu).
class YoutubeSource implements MusicSource {
  final _yt = YoutubeExplode();

  @override
  String get name => 'YouTube';

  @override
  Future<List<OnlineTrack>> search(String query) async {
    final results = await _yt.search.search(query);
    return [
      for (final v in results)
        () {
          final (artist, title) = cleanYoutubeTitle(v.title, v.author);
          return OnlineTrack(
            id: v.id.value,
            title: title,
            artist: artist,
            duration: v.duration,
            thumbnailUrl: v.thumbnails.mediumResUrl,
          );
        }(),
    ];
  }

  Future<List<AudioOnlyStreamInfo>> _audio(String id) async {
    final manifest = await _yt.videos.streams
        .getManifest(id, ytClients: [_visionOs, YoutubeApiClient.androidSdkless]);
    final audio = manifest.audioOnly.toList();
    // Jen výchozí zvuková stopa (ne dabing).
    final original = audio
        .where((a) => a.audioTrack == null || a.audioTrack!.audioIsDefault)
        .toList();
    return original.isNotEmpty ? original : audio;
  }

  AudioOnlyStreamInfo _pick(List<AudioOnlyStreamInfo> s, DownloadQuality q) {
    final options = [
      for (var i = 0; i < s.length; i++)
        AudioOption(
            id: i, kbps: s[i].bitrate.kiloBitsPerSecond, codec: s[i].audioCodec),
    ];
    return s[pickAudio(options, q).id as int];
  }

  @override
  Future<StreamSource> stream(String id) async {
    final s = _pick(await _audio(id), DownloadQuality.high);
    return StreamSource(s.url.toString());
  }

  @override
  Future<String> download(
    String id,
    DownloadQuality quality,
    String targetPathWithoutExt,
    void Function(double progress) onProgress,
  ) async {
    final s = _pick(await _audio(id), quality);
    final ext = s.container.name; // webm nebo mp4
    final finalExt = ext == 'mp4' ? 'm4a' : ext;
    final part = File('$targetPathWithoutExt.$finalExt.part');
    await part.parent.create(recursive: true);
    final total = s.size.totalBytes;
    var done = 0;
    final sink = part.openWrite();
    // Stahujeme sami po kouscích s hlavičkou Range (knihovní get() s ?range=
    // vrací u tohoto klienta chybu).
    const chunkSize = 4 * 1024 * 1024;
    final client = http.Client();
    try {
      while (done < total) {
        final end = (done + chunkSize < total ? done + chunkSize : total) - 1;
        final req = http.Request('GET', s.url)
          ..headers['Range'] = 'bytes=$done-$end';
        final resp = await client.send(req);
        if (resp.statusCode != 206 && resp.statusCode != 200) {
          throw HttpException('Stahování selhalo (${resp.statusCode})');
        }
        final before = done;
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          done += chunk.length;
          if (total > 0) onProgress(done / total);
        }
        if (done == before) throw const HttpException('Server nevrátil data');
      }
      await sink.flush();
    } finally {
      client.close();
      await sink.close();
    }
    await part.rename('$targetPathWithoutExt.$finalExt');
    return finalExt;
  }
}
