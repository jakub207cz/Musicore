import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/models/playlist.dart';
import 'package:musicore/services/dislike_store.dart';
import 'package:musicore/services/mix_store.dart';
import 'package:musicore/sources/music_source.dart';

PlaylistItem it(String artist, String title, {String? id}) =>
    PlaylistItem(title: title, artist: artist, sourceId: id);

void main() {
  test('dislike hides the same song by id or by artist and title', () {
    final d = DislikeStore()..add(it('Queen', 'Bohemian Rhapsody', id: 'q1'));
    expect(d.hidesItem(it('Queen', 'Bohemian Rhapsody', id: 'q1')), isTrue);
    // Položka playlistu bez odkazu na YouTube.
    expect(d.hidesItem(it(' queen', 'Bohemian rhapsody ')), isTrue);
    expect(
      d.hidesOnline(
        const OnlineTrack(
          id: 'q1',
          title: 'x',
          artist: 'y',
          duration: null,
          thumbnailUrl: null,
        ),
      ),
      isTrue,
    );
    expect(d.hidesItem(it('Queen', 'Radio Ga Ga', id: 'q2')), isFalse);
    expect(d.sourceIds, {'q1'});
    d.remove(it('Queen', 'Bohemian Rhapsody'));
    expect(d.isEmpty, isTrue);
    expect(d.hidesItem(it('Queen', 'Bohemian Rhapsody', id: 'q1')), isFalse);
  });

  test('dislikes survive restart', () async {
    final dir = await Directory.systemTemp.createTemp('dislike');
    final f = File('${dir.path}/dislikes.json');
    final d = DislikeStore();
    await d.load(f);
    d.add(it('Muse', 'Uprising', id: 'm1'));
    await d.flush();
    final again = DislikeStore();
    await again.load(f);
    expect(again.items.single.title, 'Uprising');
    expect(again.hidesItem(it('Muse', 'Uprising', id: 'm1')), isTrue);
    await dir.delete(recursive: true);
  });

  test('mix leaves out disliked songs', () {
    final d = DislikeStore()..add(it('Muse', 'Uprising', id: 'b'));
    final lib = [it('Queen', 'A', id: 'a'), it('Muse', 'Uprising', id: 'b')];
    final m = buildMix(
      MixSettings(),
      library: lib,
      playlists: const [],
      hide: d.hidesItem,
    );
    expect(m.map((i) => i.sourceId), ['a']);
  });

  test('sameSongAs matches resolved and unresolved items', () {
    expect(it('A', 'B').sameSongAs(it('a', 'b', id: 'x')), isTrue);
    expect(it('A', 'B', id: 'x').sameSongAs(it('C', 'D', id: 'x')), isTrue);
    expect(it('A', 'B', id: 'x').sameSongAs(it('A', 'C', id: 'y')), isFalse);
  });
}
