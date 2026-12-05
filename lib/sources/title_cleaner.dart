/// Úklid názvů z YouTube: "Interpret - Název (Official Video)" → (Interpret, Název).
(String, String) cleanYoutubeTitle(String rawTitle, String channel) {
  var artist = channel.replaceAll(RegExp(r'\s*-\s*Topic$'), '').trim();
  artist = artist.replaceAll(RegExp(r'VEVO$'), '').trim();
  var title = rawTitle;

  final junk = RegExp(
    r'\s*[\(\[](official|oficiální|lyrics?|lyric video|audio|video|hd|hq|4k|visualizer|music video|mv)[^\)\]]*[\)\]]',
    caseSensitive: false,
  );
  title = title.replaceAll(junk, '').trim();

  final dash = RegExp(r'\s+[-–—]\s+');
  final m = dash.firstMatch(title);
  if (m != null) {
    final left = title.substring(0, m.start).trim();
    final right = title.substring(m.end).trim();
    if (left.isNotEmpty && right.isNotEmpty) {
      artist = left;
      title = right;
    }
  }
  return (artist.isEmpty ? 'Neznámý interpret' : artist, title);
}

/// Bezpečný název souboru pro Windows, Android i Linux.
String safeFileName(String s) {
  final cleaned = s
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  final cut = cleaned.length > 120 ? cleaned.substring(0, 120).trim() : cleaned;
  return cut.isEmpty ? 'skladba' : cut;
}
