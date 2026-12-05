import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/models/track.dart';
import 'package:musicore/services/sync_service.dart';

Track t({String? id, String title = 'Song', String artist = 'Band'}) => Track(
      path: '/x/$title.webm',
      title: title,
      artist: artist,
      album: Track.unknownAlbum,
      genre: Track.unknownGenre,
      duration: const Duration(seconds: 200),
      modified: 0,
      sourceId: id,
    );

void main() {
  test('keys use source id, else normalized artist and title', () {
    expect(trackKey(t(id: 'abc')), 'yt:abc');
    expect(trackKey(t(title: ' Hello ', artist: 'ADELE')), 'm:adele|hello');
  });

  test('row leaves unknown album and genre empty', () {
    final r = trackRow(t(id: 'abc'));
    expect(r['album'], isNull);
    expect(r['genre'], isNull);
    expect(r['duration_ms'], 200000);
    expect(r['deleted'], false);
  });

  test('cloud row parses', () {
    final c = CloudTrack.fromRow({
      'track_key': 'yt:abc',
      'source_id': 'abc',
      'title': 'Song',
      'artist': 'Band',
      'genre': 'Rock',
      'duration_ms': 1000,
    });
    expect(c.sourceId, 'abc');
    expect(c.duration, const Duration(seconds: 1));
  });
}
