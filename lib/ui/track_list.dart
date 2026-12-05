import 'package:material_ui/material_ui.dart';

import '../models/track.dart';
import '../services/app_services.dart';
import 'artwork.dart';
import 'format.dart';
import 'now_playing_bar.dart';
import 'playlist_ui.dart';
import '../models/playlist.dart';

class TrackList extends StatelessWidget {
  const TrackList(
      {super.key, required this.tracks, required this.app, required this.onPlay});

  final List<Track> tracks;
  final AppServices app;
  final void Function(int index) onPlay;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: tracks.length,
      itemBuilder: (context, i) {
        final t = tracks[i];
        return ListTile(
          leading: TrackArt(track: t, musicDir: app.settings.musicDir, size: 44),
          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${t.artist} · ${t.genre}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(formatDuration(t.duration)),
            PopupMenuButton<String>(
              tooltip: 'Možnosti',
              onSelected: (v) => v == 'edit'
                  ? editTrackDialog(context, app, t)
                  : showAddToPlaylist(
                      context, app, [PlaylistItem.fromTrack(t)]),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'playlist',
                    child: ListTile(
                        leading: Icon(Icons.playlist_add),
                        title: Text('Přidat do playlistu'))),
                PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Upravit údaje'))),
              ],
            ),
          ]),
          onTap: () => onPlay(i),
          onLongPress: () => editTrackDialog(context, app, t),
        );
      },
    );
  }
}

/// Ruční úprava názvu, interpreta a žánru.
Future<void> editTrackDialog(
    BuildContext context, AppServices app, Track t) async {
  final title = TextEditingController(text: t.title);
  final artist = TextEditingController(text: t.artist);
  final genre = TextEditingController(
      text: t.genre == Track.unknownGenre ? '' : t.genre);
  final known = app.library.library.byGenre.keys
      .where((g) => g != Track.unknownGenre)
      .toList();
  var finding = false;
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Upravit skladbu'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Název')),
            TextField(
                controller: artist,
                decoration: const InputDecoration(labelText: 'Interpret')),
            TextField(
              controller: genre,
              decoration: InputDecoration(
                labelText: 'Žánr',
                hintText: 'např. Rock, Pop, Hip-Hop',
                suffixIcon: finding
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2)))
                    : IconButton(
                        tooltip: 'Zjistit žánr automaticky',
                        icon: const Icon(Icons.auto_awesome),
                        onPressed: () async {
                          setState(() => finding = true);
                          final g = await app.genres
                              .find(artist.text, title.text);
                          setState(() {
                            finding = false;
                            if (g != null) genre.text = g;
                          });
                        },
                      ),
              ),
            ),
            if (known.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in known.take(12))
                  ActionChip(
                      label: Text(g), onPressed: () => genre.text = g),
              ]),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Zrušit')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Uložit')),
        ],
      ),
    ),
  );
  if (saved == true) {
    String v(TextEditingController c, String def) =>
        c.text.trim().isEmpty ? def : c.text.trim();
    await app.library.editTrack(t,
        title: v(title, t.title),
        artist: v(artist, t.artist),
        genre: v(genre, Track.unknownGenre));
  }
}

/// Seznam skupin (interpreti nebo žánry); klik otevře jejich skladby.
class GroupList extends StatelessWidget {
  const GroupList(
      {super.key,
      required this.groups,
      required this.icon,
      required this.app,
      required this.onPlay});

  final Map<String, List<Track>> groups;
  final IconData icon;
  final AppServices app;
  final void Function(List<Track> list, int index) onPlay;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return const Center(child: Text('Knihovna je prázdná.'));
    }
    final names = groups.keys.toList();
    return ListView.builder(
      itemCount: names.length,
      itemBuilder: (context, i) {
        final name = names[i];
        final list = groups[name]!;
        final withArt = list.where((t) => t.sourceId != null);
        return ListTile(
          leading: withArt.isEmpty
              ? CircleAvatar(child: Icon(icon))
              : TrackArt(
                  track: withArt.first,
                  musicDir: app.settings.musicDir,
                  size: 44,
                  radius: 22),
          title: Text(name),
          subtitle: Text('${list.length} skladeb'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ListenableBuilder(
              listenable: app.library,
              builder: (context, _) {
                final fresh = (icon == Icons.person
                        ? app.library.library.byArtist
                        : app.library.library.byGenre)[name] ??
                    const <Track>[];
                return Scaffold(
                  appBar: AppBar(
                    title: Text(name),
                    actions: [
                      IconButton(
                        tooltip: 'Přehrát vše',
                        icon: const Icon(Icons.play_arrow),
                        onPressed: () => onPlay(fresh, 0),
                      ),
                    ],
                  ),
                  bottomNavigationBar: NowPlayingBar(app: app),
                  body: TrackList(
                      tracks: fresh,
                      app: app,
                      onPlay: (j) => onPlay(fresh, j)),
                );
              },
            ),
          )),
        );
      },
    );
  }
}
