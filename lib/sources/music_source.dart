import '../services/settings.dart';

/// Výsledek hledání z online zdroje.
class OnlineTrack {
  const OnlineTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String artist;
  final Duration? duration;
  final String? thumbnailUrl;
}

/// Adresa pro přehrávání přes internet.
class StreamSource {
  const StreamSource(this.url, {this.headers = const {}});
  final String url;
  final Map<String, String> headers;
}

/// Jedna audio stopa, kterou zdroj nabízí (pro výběr kvality).
class AudioOption {
  const AudioOption({required this.id, required this.kbps, required this.codec});
  final Object id;
  final double kbps;
  final String codec;

  bool get isOpus => codec.toLowerCase().contains('opus');
  bool get isAac => codec.toLowerCase().contains('mp4a');
}

/// Vybere stopu podle kvality bez překódování:
/// nízká = nejmenší Opus, střední = AAC ~128 kb/s, vysoká = nejvyšší datový tok.
AudioOption pickAudio(List<AudioOption> options, DownloadQuality quality) {
  if (options.isEmpty) throw StateError('Žádná audio stopa');
  final byRate = [...options]..sort((a, b) => a.kbps.compareTo(b.kbps));
  switch (quality) {
    case DownloadQuality.low:
      return byRate.firstWhere((o) => o.isOpus, orElse: () => byRate.first);
    case DownloadQuality.medium:
      final aac = byRate.where((o) => o.isAac).toList();
      if (aac.isNotEmpty) {
        aac.sort((a, b) => (a.kbps - 128).abs().compareTo((b.kbps - 128).abs()));
        return aac.first;
      }
      final near = [...byRate]
        ..sort((a, b) => (a.kbps - 128).abs().compareTo((b.kbps - 128).abs()));
      return near.first;
    case DownloadQuality.high:
      return byRate.last;
  }
}

/// Zásuvný zdroj hudby. Dnes YouTube, později lze přidat další.
abstract class MusicSource {
  String get name;

  Future<List<OnlineTrack>> search(String query);

  Future<StreamSource> stream(String id);

  /// Stáhne stopu; vrátí příponu souboru (např. "webm" nebo "m4a").
  Future<String> download(
    String id,
    DownloadQuality quality,
    String targetPathWithoutExt,
    void Function(double progress) onProgress,
  );
}
