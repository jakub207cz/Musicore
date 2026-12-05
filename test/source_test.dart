import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/services/download_index.dart';
import 'package:musicore/services/library_scanner.dart';
import 'package:musicore/services/settings.dart';
import 'package:musicore/sources/music_source.dart';
import 'package:musicore/sources/title_cleaner.dart';
import 'package:path/path.dart' as p;

void main() {
  const opts = [
    AudioOption(id: 249, kbps: 52, codec: 'opus'),
    AudioOption(id: 250, kbps: 70, codec: 'opus'),
    AudioOption(id: 140, kbps: 129, codec: 'mp4a.40.2'),
    AudioOption(id: 251, kbps: 160, codec: 'opus'),
  ];

  test('quality picks the right stream', () {
    expect(pickAudio(opts, DownloadQuality.low).id, 249);
    expect(pickAudio(opts, DownloadQuality.medium).id, 140);
    expect(pickAudio(opts, DownloadQuality.high).id, 251);
  });

  test('quality falls back when codec missing', () {
    const onlyOpus = [
      AudioOption(id: 1, kbps: 60, codec: 'opus'),
      AudioOption(id: 2, kbps: 140, codec: 'opus'),
    ];
    expect(pickAudio(onlyOpus, DownloadQuality.medium).id, 2);
  });

  test('cleans YouTube titles', () {
    expect(cleanYoutubeTitle('Queen - Bohemian Rhapsody (Official Video Remastered)', 'Queen Official'),
        ('Queen', 'Bohemian Rhapsody'));
    expect(cleanYoutubeTitle('Numb', 'Linkin Park - Topic'), ('Linkin Park', 'Numb'));
    expect(cleanYoutubeTitle('Hello [Lyrics]', 'AdeleVEVO'), ('Adele', 'Hello'));
  });

  test('safe file names', () {
    expect(safeFileName('AC/DC: Back in Black?'), 'ACDC Back in Black');
    expect(safeFileName('...'), 'skladba');
  });

  test('scanner uses download index for titles and ids', () async {
    final dir = await Directory.systemTemp.createTemp('mc');
    final f = File(p.join(dir.path, 'Queen', 'Queen - Song.webm'));
    await f.parent.create();
    await f.writeAsString('x');
    await DownloadIndex.add(dir.path, f.path,
        title: 'Song', artist: 'Queen', sourceId: 'abc123');
    final tracks = await LibraryScanner(File(p.join(dir.path, 'c.json'))).scan(dir.path);
    expect(tracks.single.sourceId, 'abc123');
    expect(tracks.single.artist, 'Queen');
    await dir.delete(recursive: true);
  });
}
