import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../models/track.dart';
import '../services/download_index.dart';

/// Obrázek skladby: uložená miniatura, jinak z YouTube, jinak ikona.
ImageProvider? artFor(Track? t, String musicDir, {bool large = false}) {
  final id = t?.sourceId;
  if (id == null) return null;
  final local = File(p.join(DownloadIndex.thumbsDir(musicDir).path, '$id.jpg'));
  if (local.existsSync()) return FileImage(local);
  return NetworkImage(
      'https://i.ytimg.com/vi/$id/${large ? 'hqdefault' : 'mqdefault'}.jpg');
}

class TrackArt extends StatelessWidget {
  const TrackArt(
      {super.key,
      required this.track,
      required this.musicDir,
      this.size = 48,
      this.radius = 6,
      this.large = false});

  final Track? track;
  final String musicDir;
  final double size;
  final double radius;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final img = artFor(track, musicDir, large: large);
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.tertiaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(Icons.music_note,
          size: size * 0.5, color: scheme.onPrimaryContainer),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: img == null
          ? placeholder
          : Image(
              image: img,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}
