import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/models/track.dart';
import 'package:musicore/services/library.dart';
import 'package:musicore/services/library_scanner.dart';
import 'package:path/path.dart' as p;

Track t(String title, String artist, {String genre = 'Rock', int? n}) => Track(
      path: '/$artist/$title.mp3',
      title: title,
      artist: artist,
      album: 'A',
      genre: genre,
      duration: null,
      trackNumber: n,
      modified: 0,
    );

void main() {
  test('groups by artist and genre, sorted', () {
    final lib = Library([
      t('b', 'Zed', n: 2),
      t('a', 'Zed', n: 1),
      t('c', 'adele', genre: 'Pop'),
    ]);
    expect(lib.byArtist.keys, ['adele', 'Zed']);
    expect(lib.byArtist['Zed']!.map((x) => x.title), ['a', 'b']);
    expect(lib.byGenre.keys, ['Pop', 'Rock']);
    expect(lib.tracks.map((x) => x.title), ['a', 'b', 'c']);
  });

  test('search matches title, artist, album', () {
    final lib = Library([t('Hello', 'Adele'), t('Numb', 'Linkin Park')]);
    expect(lib.search('link').single.title, 'Numb');
    expect(lib.search('').length, 2);
  });

  test('guesses artist and title from file name', () {
    expect(LibraryScanner.guessFromFileName('Adele - Hello'), ('Adele', 'Hello'));
    expect(LibraryScanner.guessFromFileName('song'), (Track.unknownArtist, 'song'));
  });

  test('scan finds audio files, ignores others, falls back on bad tags', () async {
    final dir = await Directory.systemTemp.createTemp('mc');
    await File(p.join(dir.path, 'Queen - Bohemian Rhapsody.mp3')).writeAsString('x');
    await File(p.join(dir.path, 'notes.txt')).writeAsString('x');
    final scanner = LibraryScanner(File(p.join(dir.path, 'cache', 'lib.json')));
    final tracks = await scanner.scan(dir.path);
    expect(tracks.single.artist, 'Queen');
    expect(tracks.single.title, 'Bohemian Rhapsody');
    expect((await scanner.loadCache()).single.title, 'Bohemian Rhapsody');
    await dir.delete(recursive: true);
  });

  test('track json roundtrip', () {
    final a = t('x', 'y', n: 3);
    final b = Track.fromJson(a.toJson());
    expect(b.title, 'x');
    expect(b.trackNumber, 3);
  });
}
