import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/models/playlist.dart';
import 'package:musicore/models/track.dart';
import 'package:musicore/services/playlist_namer.dart';
import 'package:musicore/services/playlist_store.dart';

PlaylistItem it(String artist, String title, {String? id, String? genre}) =>
    PlaylistItem(title: title, artist: artist, sourceId: id, genre: genre);

void main() {
  group('auto name', () {
    test('empty and single artist', () {
      expect(suggestPlaylistName([]), 'Nový playlist');
      expect(suggestPlaylistName([it('Queen', 'A'), it('Queen', 'B')]),
          'Queen');
    });

    test('dominant artist', () {
      expect(
          suggestPlaylistName([
            it('Queen', 'A'),
            it('Queen', 'B'),
            it('Queen', 'C'),
            it('Muse', 'D'),
          ]),
          'Queen a další');
    });

    test('dominant genre with top artists', () {
      expect(
          suggestPlaylistName([
            it('Muse', 'A', genre: 'Rock'),
            it('Queen', 'B', genre: 'Rock'),
            it('Muse', 'C', genre: 'Rock'),
            it('Adele', 'D', genre: 'Pop'),
          ]),
          'Rock mix · Muse a Queen');
    });

    test('mixed content', () {
      expect(
          suggestPlaylistName([
            it('Muse', 'A', genre: 'Rock'),
            it('Adele', 'B', genre: 'Pop'),
            it('Eminem', 'C', genre: 'Hip-Hop'),
          ]),
          'Mix · Muse, Adele a Eminem');
    });

    test('genre from library lookup', () {
      expect(
          suggestPlaylistName([it('Muse', 'A', id: '1'), it('Queen', 'B', id: '2')],
              genreOf: (_) => 'Rock'),
          'Rock mix · Muse a Queen');
    });
  });

  test('item keys match library sync keys and survive json', () {
    final local = Track(
        path: '/m/x.mp3',
        title: ' Hello ',
        artist: 'ADELE',
        album: Track.unknownAlbum,
        genre: Track.unknownGenre,
        duration: const Duration(seconds: 3),
        modified: 0);
    final i = PlaylistItem.fromTrack(local);
    expect(i.key, 'm:adele|hello');
    expect(i.genre, isNull);
    final back = PlaylistItem.fromJson(it('A', 'B', id: 'x', genre: 'Pop').toJson());
    expect(back.key, 'yt:x');
    expect(back.genre, 'Pop');
  });

  test('store: create, dedupe, reorder, rename, persist', () async {
    final dir = await Directory.systemTemp.createTemp('mc_pl');
    final file = File('${dir.path}/playlists.json');
    final s = PlaylistStore();
    await s.load(file);
    var changes = 0;
    s.onLocalChange = () => changes++;

    final p = s.create(items: [it('Queen', 'A', id: 'a'), it('Queen', 'A', id: 'a')]);
    expect(p.items.length, 1);
    expect(p.autoName, isTrue);
    expect(p.name, 'Queen');
    expect(s.add(p, [it('Muse', 'B', id: 'b'), it('Queen', 'A', id: 'a')]), 1);
    expect(p.name, 'Mix · Queen a Muse');
    s.add(p, [it('Adele', 'C', id: 'c')]);
    s.move(p, 2, 0);
    expect(p.items.map((i) => i.sourceId), ['c', 'a', 'b']);
    s.rename(p, 'Na cestu');
    expect(p.autoName, isFalse);
    s.add(p, [it('X', 'Y', id: 'y')]);
    expect(p.name, 'Na cestu'); // ruční název se nemění
    expect(changes, greaterThan(3));

    await Future<void>.delayed(const Duration(milliseconds: 200));
    final s2 = PlaylistStore();
    await s2.load(file);
    expect(s2.playlists.single.name, 'Na cestu');
    expect(s2.playlists.single.items.length, 4);
    await dir.delete(recursive: true);
  });

  test('merge: newer wins, local-only gets uploaded, deletes sync', () {
    final s = PlaylistStore();
    final mine = s.create(name: 'Moje');
    final t0 = DateTime.utc(2020);
    final remoteNew = Playlist(
        id: 'r1', name: 'Z mobilu', autoName: false, items: [], updatedAt: t0);
    final remoteOld = Playlist(
        id: mine.id, name: 'Stará', autoName: false, items: [], updatedAt: t0);
    final up = s.merge([remoteNew, remoteOld]);
    expect(up.map((p) => p.id), [mine.id]);
    expect(s.byId('r1')!.name, 'Z mobilu');
    expect(s.byId(mine.id)!.name, 'Moje');

    final gone = Playlist(
        id: 'r1',
        name: 'Z mobilu',
        autoName: false,
        items: [],
        updatedAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
        deleted: true);
    s.merge([gone]);
    expect(s.byId('r1'), isNull);
    expect(s.playlists.map((p) => p.name), ['Moje']);
  });
}
