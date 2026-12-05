import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/sources/youtube_playlists.dart';

void main() {
  test('parses lockupViewModel items and new continuation token', () {
    final data = {
      'contents': [
        {
          'lockupViewModel': {
            'contentId': 'abc123',
            'contentType': 'LOCKUP_CONTENT_TYPE_VIDEO',
            'contentImage': {
              'thumbnailViewModel': {
                'overlays': [
                  {
                    'thumbnailBottomOverlayViewModel': {
                      'badges': [
                        {'thumbnailBadgeViewModel': {'text': '3:45'}}
                      ]
                    }
                  }
                ]
              }
            },
            'metadata': {
              'lockupMetadataViewModel': {
                'title': {'content': 'Queen - We Will Rock You'},
                'metadata': {
                  'contentMetadataViewModel': {
                    'metadataRows': [
                      {
                        'metadataParts': [
                          {'text': {'content': 'Some Channel'}}
                        ]
                      }
                    ]
                  }
                }
              }
            }
          }
        },
        {
          'lockupViewModel': {
            'contentId': 'pl1',
            'contentType': 'LOCKUP_CONTENT_TYPE_PLAYLIST'
          }
        },
        {
          'continuationItemViewModel': {
            'continuationCommand': {
              'innertubeCommand': {
                'continuationCommand': {'token': 'TOKEN1'}
              }
            }
          }
        }
      ]
    };
    final page = YoutubePlaylists.parseLockupPage(data);
    expect(page.tracks.length, 1);
    expect(page.tracks.first.id, 'abc123');
    expect(page.tracks.first.artist, 'Queen');
    expect(page.tracks.first.title, 'We Will Rock You');
    expect(page.tracks.first.duration, const Duration(minutes: 3, seconds: 45));
    expect(page.continuation, 'TOKEN1');
    expect(YoutubePlaylists.parseClock('1:02:03'),
        const Duration(hours: 1, minutes: 2, seconds: 3));
    expect(YoutubePlaylists.parseClock('LIVE'), isNull);
  });
}
