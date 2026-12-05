import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/services/discover_controller.dart';
import 'package:musicore/services/download_index.dart';
import 'package:musicore/services/genre_lookup.dart';
import 'package:musicore/services/settings.dart';
import 'package:musicore/sources/music_source.dart';
import 'package:musicore/sources/youtube_playlists.dart';
import 'package:path/path.dart' as p;

class FakeSource implements MusicSource {
  int calls = 0;
  @override
  String get name => 'Fake';
  @override
  Future<List<OnlineTrack>> search(String q) async {
    calls++;
    return [
      OnlineTrack(
          id: q, title: q, artist: 'A', duration: null, thumbnailUrl: null)
    ];
  }

  @override
  Future<StreamSource> stream(String id) async => StreamSource(id);
  @override
  Future<String> download(String id, DownloadQuality q, String base,
          void Function(double) onProgress) async =>
      'webm';
}

void main() {
  test('parses genre from iTunes answer', () {
    expect(
        GenreLookup.parseGenre(
            '{"resultCount":1,"results":[{"primaryGenreName":"Rock"}]}'),
        'Rock');
    expect(GenreLookup.parseGenre('{"resultCount":0,"results":[]}'), isNull);
  });

  test('index update merges fields instead of overwriting', () async {
    final dir = await Directory.systemTemp.createTemp('mc');
    final f = p.join(dir.path, 'x.webm');
    await DownloadIndex.add(dir.path, f,
        title: 'T', artist: 'A', sourceId: 'id1');
    await DownloadIndex.update(dir.path, f, genre: 'Pop');
    final e = DownloadIndex.readSync(dir.path)['x.webm']!;
    expect(e['sourceId'], 'id1');
    expect(e['genre'], 'Pop');
    expect(e['title'], 'T');
    await dir.delete(recursive: true);
  });

  test('discover keeps results until next search', () async {
    final src = FakeSource();
    final d = DiscoverController(src, YoutubePlaylists());
    await d.search('queen');
    expect(d.query, 'queen');
    expect(d.results.single.id, 'queen');
    await d.search('   ');
    expect(d.results.single.id, 'queen');
    expect(src.calls, 1);
    await d.search('queen'); // stejný dotaz se znovu nehledá
    expect(src.calls, 1);
    await d.refresh('queen');
    expect(src.calls, 2);
  });
}
