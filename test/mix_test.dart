import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/models/playlist.dart';
import 'package:musicore/services/mix_store.dart';
import 'package:musicore/ui/playlist_ui.dart' show itemMatches;

PlaylistItem it(String artist, String title, {String? id}) =>
    PlaylistItem(title: title, artist: artist, sourceId: id);

Playlist pl(String id, List<PlaylistItem> items) => Playlist(
    id: id,
    name: id,
    autoName: false,
    items: items,
    updatedAt: DateTime.utc(2026));

void main() {
  final lib = [it('PTK', 'Gôňo', id: 'a'), it('Queen', 'Bohemian', id: 'b')];
  final pls = [
    pl('p1', [it('PTK', 'Gôňo', id: 'a'), it('Muse', 'Uprising', id: 'c')]),
    pl('p2', [it('Lady Gaga', 'Just Dance', id: 'd')]),
  ];

  test('mix takes library and playlists without duplicates', () {
    final m = buildMix(MixSettings(), library: lib, playlists: pls);
    expect(m.map((i) => i.sourceId), ['a', 'b', 'c', 'd']);
  });

  test('new songs show up automatically', () {
    final more = [...pls, pl('p3', [it('Muse', 'Hysteria', id: 'e')])];
    expect(buildMix(MixSettings(), library: lib, playlists: more).length, 5);
  });

  test('sources, skipped playlists, excluded tracks', () {
    final s = MixSettings(useLibrary: false, skippedPlaylists: {'p2'});
    expect(buildMix(s, library: lib, playlists: pls).map((i) => i.sourceId),
        ['a', 'c']);
    s.excludedKeys.add('yt:c');
    expect(buildMix(s, library: lib, playlists: pls).map((i) => i.sourceId),
        ['a']);
  });

  test('artist exclude and only modes', () {
    final ex = MixSettings(artists: {'ptk'});
    expect(buildMix(ex, library: lib, playlists: pls).map((i) => i.artist),
        ['Queen', 'Muse', 'Lady Gaga']);
    final only = MixSettings(artistMode: ArtistMode.only, artists: {'muse'});
    expect(buildMix(only, library: lib, playlists: pls).map((i) => i.title),
        ['Uprising']);
  });

  test('settings survive json', () {
    final s = MixSettings(
        useLibrary: false,
        artistMode: ArtistMode.only,
        artists: {'ptk'},
        excludedKeys: {'yt:x'},
        skippedPlaylists: {'p1'});
    final r = MixSettings.fromJson(s.toJson());
    expect(r.useLibrary, false);
    expect(r.artistMode, ArtistMode.only);
    expect(r.artists, {'ptk'});
    expect(r.excludedKeys, {'yt:x'});
    expect(r.skippedPlaylists, {'p1'});
  });

  test('search matches title and artist words', () {
    final i = it('Lady Gaga', 'Just Dance');
    expect(itemMatches(i, 'gaga dance'), isTrue);
    expect(itemMatches(i, 'just'), isTrue);
    expect(itemMatches(i, 'queen'), isFalse);
  });
}
