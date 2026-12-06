import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/services/update_service.dart';

void main() {
  test('compare versions', () {
    expect(compareVersions('1.0.6', '1.0.5'), greaterThan(0));
    expect(compareVersions('v1.1.0', '1.0.9+12'), greaterThan(0));
    expect(compareVersions('1.0.5', '1.0.5'), 0);
    expect(compareVersions('1.0.4', '1.0.10'), lessThan(0));
    expect(compareVersions('2.0', '1.9.9'), greaterThan(0));
  });

  test('picks the right file for each platform', () {
    final j = {
      'tag_name': 'v1.2.0',
      'body': 'Novinky',
      'html_url': 'https://github.com/x/y/releases/tag/v1.2.0',
      'assets': [
        {'name': 'Musicore-1.2.0-android.apk', 'browser_download_url': 'a', 'size': 1},
        {'name': 'Musicore-1.2.0-linux-x64.tar.gz', 'browser_download_url': 'l', 'size': 2},
        {'name': 'Musicore-Setup-1.2.0.exe', 'browser_download_url': 'w', 'size': 3},
      ],
    };
    expect(ReleaseInfo.fromGithub(j, 'android').assetUrl, 'a');
    expect(ReleaseInfo.fromGithub(j, 'linux').assetUrl, 'l');
    expect(ReleaseInfo.fromGithub(j, 'windows').assetUrl, 'w');
    expect(ReleaseInfo.fromGithub(j, 'macos').assetUrl, isNull);
    expect(ReleaseInfo.fromGithub(j, 'windows').version, '1.2.0');
  });
}
