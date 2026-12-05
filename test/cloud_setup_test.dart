import 'package:flutter_test/flutter_test.dart';
import 'package:musicore/services/cloud_setup.dart';

void main() {
  test('normalize Supabase URL', () {
    expect(normalizeSupabaseUrl('abcd1234'), 'https://abcd1234.supabase.co');
    expect(normalizeSupabaseUrl('https://abcd.supabase.co/'),
        'https://abcd.supabase.co');
    expect(normalizeSupabaseUrl('abcd.supabase.co/rest/v1'),
        'https://abcd.supabase.co');
    expect(normalizeSupabaseUrl('http://localhost:54321'),
        'http://localhost:54321');
    expect(normalizeSupabaseUrl('  '), isNull);
  });

  test('setup SQL creates both tables with RLS', () {
    expect(cloudSetupSql, contains('public.library_tracks'));
    expect(cloudSetupSql, contains('public.playlists'));
    expect('enable row level security'.allMatches(cloudSetupSql).length, 2);
  });
}
