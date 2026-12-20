import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/discover_controller.dart';
import '../sources/music_source.dart';
import 'format.dart';
import 'playlist_ui.dart';
import '../sources/youtube_playlists.dart';

/// Hledání nové hudby online. Výsledky zůstanou, dokud nehledáš znovu.
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key, required this.app});

  final AppServices app;

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  late final _controller =
      TextEditingController(text: widget.app.discover.query);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final d = app.discover;
    return ListenableBuilder(
      listenable: Listenable.merge(
          [d, app.downloads, app.library, app.player, app.dislikes]),
      builder: (context, _) {
        // Skladby „Nelíbí se mi“ se ve výsledcích neukazují.
        final results =
            d.results.where((t) => !app.dislikes.hidesOnline(t)).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: d.refresh,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.travel_explore),
                hintText: d.kind == SearchKind.tracks
                    ? 'Hledat skladby na ${app.source.name}'
                    : 'Hledat playlisty na ${app.source.name}',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () => d.refresh(_controller.text)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<SearchKind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: SearchKind.tracks,
                      icon: Icon(Icons.music_note),
                      label: Text('Skladby')),
                  ButtonSegment(
                      value: SearchKind.playlists,
                      icon: Icon(Icons.queue_music),
                      label: Text('Playlisty')),
                ],
                selected: {d.kind},
                onSelectionChanged: (v) =>
                    d.setKind(v.first, _controller.text),
              ),
            ),
          ),
          if (d.loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: d.error != null
                ? Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(d.error!, textAlign: TextAlign.center)))
                : d.kind == SearchKind.playlists
                    ? (d.playlists.isEmpty
                        ? const Center(
                            child: Text(
                                'Najdi playlist, třeba „rock 2000s“ nebo jméno interpreta.\n'
                                'Můžeš ho přehrát, stáhnout nebo uložit k sobě.',
                                textAlign: TextAlign.center))
                        : ListView.builder(
                            itemCount: d.playlists.length,
                            itemBuilder: (context, i) =>
                                _playlistTile(d.playlists[i]),
                          ))
                    : results.isEmpty
                        ? const Center(
                            child: Text(
                                'Najdi interpreta nebo skladbu.\n'
                                'Klik přehraje a pak hrají podobné, šipka stáhne, + přidá do playlistu.',
                                textAlign: TextAlign.center))
                        : ListView.builder(
                            itemCount: results.length,
                            itemBuilder: (context, i) => _tile(results, i),
                          ),
          ),
        ]);
      },
    );
  }

  Widget _tile(List<OnlineTrack> list, int i) {
    final app = widget.app;
    final t = list[i];
    final dl = app.downloads;
    final downloaded = app.library.localFor(t.id) != null;
    final progress = dl.progressOf(t.id);
    final err = dl.errorOf(t.id);
    final cur = app.player.current;
    final isCurrent = cur?.sourceId == t.id;
    Widget trailing;
    if (downloaded) {
      trailing =
          const Tooltip(message: 'Staženo', child: Icon(Icons.download_done));
    } else if (progress != null) {
      trailing = SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
            value: progress > 0 ? progress : null, strokeWidth: 3),
      );
    } else {
      trailing = IconButton(
        tooltip: err == null ? 'Stáhnout' : 'Chyba, zkusit znovu: $err',
        icon: Icon(err == null ? Icons.download : Icons.error_outline),
        onPressed: () => dl.download(t),
      );
    }
    return ListTile(
      selected: isCurrent,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: t.thumbnailUrl == null
            ? const SizedBox(
                width: 64, height: 48, child: Icon(Icons.music_note))
            : Image.network(t.thumbnailUrl!,
                width: 64,
                height: 48,
                fit: BoxFit.cover,
                cacheWidth: 128,
                errorBuilder: (_, _, _) =>
                    const SizedBox(width: 64, child: Icon(Icons.music_note))),
      ),
      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${t.artist} · ${formatDuration(t.duration)}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Přidat do playlistu',
          icon: const Icon(Icons.playlist_add),
          onPressed: () => showAddToPlaylist(context, app, [itemFromOnline(t)]),
        ),
        trailing,
      ]),
      onTap: () => app.player.playOnline([t], 0),
    );
  }

  Widget _playlistTile(OnlinePlaylist pl) {
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: pl.thumbnailUrl == null
            ? const SizedBox(
                width: 64, height: 48, child: Icon(Icons.queue_music))
            : Image.network(pl.thumbnailUrl!,
                width: 64,
                height: 48,
                fit: BoxFit.cover,
                cacheWidth: 128,
                errorBuilder: (_, _, _) =>
                    const SizedBox(width: 64, child: Icon(Icons.queue_music))),
      ),
      title: Text(pl.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(pl.count > 0 ? '${pl.count} videí' : 'Playlist'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => YoutubePlaylistPage(app: widget.app, playlist: pl))),
    );
  }
}
