import 'package:material_ui/material_ui.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import '../services/app_services.dart';
import '../services/player_service.dart';
import '../services/playlist_namer.dart';
import '../sources/music_source.dart';
import '../sources/youtube_playlists.dart';
import 'artwork.dart';
import 'format.dart';
import 'mix_ui.dart';
import 'now_playing_bar.dart';

PlaylistItem itemFromOnline(OnlineTrack t) => PlaylistItem(
  title: t.title,
  artist: t.artist,
  sourceId: t.id,
  duration: t.duration,
);

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Dialog s názvem playlistu. Vrací '' pro automatický název, null = zrušit.
Future<String?> playlistNameDialog(
  BuildContext context, {
  String initial = '',
  required String suggestion,
  String title = 'Nový playlist',
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: c,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Název',
                hintText: suggestion,
                helperText: 'Nech prázdné a název se vytvoří podle skladeb.',
              ),
              onSubmitted: (v) => Navigator.pop(context, v.trim()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Zrušit'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, ''),
          child: const Text('Automatický název'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, c.text.trim()),
          child: const Text('Uložit'),
        ),
      ],
    ),
  );
}

/// Výběr playlistu, kam přidat skladby (nebo založení nového).
Future<void> showAddToPlaylist(
  BuildContext context,
  AppServices app,
  List<PlaylistItem> items,
) async {
  if (items.isEmpty) return;
  final store = app.playlists;
  final picked = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                items.length == 1
                    ? 'Přidat „${items.first.title}“ do playlistu'
                    : 'Přidat ${items.length} skladeb do playlistu',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.add)),
              title: const Text('Nový playlist…'),
              onTap: () => Navigator.pop(context, 'new'),
            ),
            for (final p in store.playlists)
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.queue_music)),
                title: Text(p.name),
                subtitle: Text('${p.items.length} skladeb'),
                onTap: () => Navigator.pop(context, p),
              ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted || picked == null) return;
  if (picked == 'new') {
    final name = await playlistNameDialog(
      context,
      suggestion: suggestPlaylistName(items, genreOf: store.genreOf),
    );
    if (name == null) return;
    final p = store.create(name: name, items: items);
    if (context.mounted) _snack(context, 'Vytvořen playlist „${p.name}“');
  } else if (picked is Playlist) {
    final n = store.add(picked, items);
    _snack(
      context,
      n == 0
          ? 'Už v playlistu „${picked.name}“ je'
          : 'Přidáno do „${picked.name}“',
    );
  }
}

/// Stáhne položku playlistu (u skladby bez odkazu ji nejdřív najde).
Future<void> downloadItem(AppServices app, PlaylistItem i) async {
  var t = app.player.trackForItem(i);
  if (!app.player.isOnline(t) && !app.player.isPending(t)) return; // už je
  OnlineTrack online;
  if (i.sourceId != null) {
    online = PlayerService.toOnline(t);
  } else {
    final found = await app.source.search('${i.artist} ${i.title}');
    if (found.isEmpty) return;
    final f = found.first;
    online = OnlineTrack(
      id: f.id,
      title: i.title,
      artist: i.artist,
      duration: f.duration,
      thumbnailUrl: f.thumbnailUrl,
    );
  }
  await app.downloads.download(online, genre: i.genre);
}

/// Shoda položky s hledaným textem (název nebo interpret, bez velikosti písmen).
bool itemMatches(PlaylistItem i, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final words = q.split(RegExp(r'\s+'));
  final hay = '${i.title} ${i.artist}'.toLowerCase();
  return words.every(hay.contains);
}

/// Záložka s vlastními playlisty.
class PlaylistsPage extends StatefulWidget {
  const PlaylistsPage({super.key, required this.app});

  final AppServices app;

  @override
  State<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends State<PlaylistsPage> {
  final _search = TextEditingController();
  String _query = '';

  AppServices get app => widget.app;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app.playlists, app.library, app.mix]),
      builder: (context, _) {
        final list = app.playlists.playlists;
        return Column(
          children: [
            ListTile(
              title: Text(
                list.isEmpty
                    ? 'Zatím žádné playlisty'
                    : '${list.length} playlistů',
              ),
              subtitle: const Text(
                'Skládej je ze stažených i nestažených skladeb. '
                'Přidáš je přes ⋮ u skladby nebo ikonu + v hledání.',
              ),
              trailing: FilledButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Nový'),
                onPressed: () async {
                  final name = await playlistNameDialog(
                    context,
                    suggestion: 'Vytvoří se podle skladeb',
                  );
                  if (name == null || !context.mounted) return;
                  final p = app.playlists.create(name: name);
                  openPlaylist(context, app, p);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SearchBar(
                controller: _search,
                hintText: 'Hledat ve všech playlistech',
                leading: const Icon(Icons.search),
                elevation: const WidgetStatePropertyAll(0),
                trailing: [
                  if (_query.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
                ],
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _query.trim().isEmpty
                  ? _playlistList(list)
                  : _searchResults(list),
            ),
          ],
        );
      },
    );
  }

  Widget _playlistList(List<Playlist> list) {
    return ListView.builder(
      itemCount: list.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return MixTile(app: app);
        final p = list[i - 1];
        final first = p.items.isEmpty
            ? null
            : app.player.trackForItem(p.items.first);
        final total = p.items.fold<int>(
          0,
          (s, i) => s + (i.duration?.inSeconds ?? 0),
        );
        return ListTile(
          leading: TrackArt(
            track: first,
            musicDir: app.settings.musicDir,
            size: 48,
          ),
          title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [
              '${p.items.length} skladeb',
              if (total > 0) formatDuration(Duration(seconds: total)),
              if (p.autoName) 'automatický název',
            ].join(' · '),
          ),
          trailing: IconButton(
            tooltip: 'Přehrát',
            icon: const Icon(Icons.play_circle_outline),
            onPressed: p.items.isEmpty
                ? null
                : () => app.player.playPlaylist(p),
          ),
          onTap: () => openPlaylist(context, app, p),
        );
      },
    );
  }

  /// Výsledky hledání: playlisty podle názvu a skladby ze všech playlistů.
  Widget _searchResults(List<Playlist> list) {
    final q = _query.trim().toLowerCase();
    final byName = [
      for (final p in list)
        if (p.name.toLowerCase().contains(q)) p,
    ];
    final hits = <(Playlist, int)>[
      for (final p in list)
        for (var i = 0; i < p.items.length; i++)
          if (itemMatches(p.items[i], _query)) (p, i),
    ];
    if (byName.isEmpty && hits.isEmpty) {
      return const Center(child: Text('Nic nenalezeno.'));
    }
    return ListView(
      children: [
        for (final p in byName)
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.queue_music)),
            title: Text(p.name),
            subtitle: Text('Playlist · ${p.items.length} skladeb'),
            onTap: () => openPlaylist(context, app, p),
          ),
        if (hits.isNotEmpty)
          ListTile(
            dense: true,
            title: Text(
              'Skladby (${hits.length})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        for (final (p, i) in hits) _hitTile(p, i),
      ],
    );
  }

  Widget _hitTile(Playlist p, int i) {
    final t = app.player.trackForItem(p.items[i]);
    return ListTile(
      leading: TrackArt(track: t, musicDir: app.settings.musicDir, size: 44),
      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${t.artist} · v playlistu „${p.name}“',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => app.player.playPlaylist(p, index: i),
      trailing: IconButton(
        tooltip: 'Otevřít playlist',
        icon: const Icon(Icons.chevron_right),
        onPressed: () => openPlaylist(context, app, p),
      ),
    );
  }
}

void openPlaylist(BuildContext context, AppServices app, Playlist p) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlaylistDetailPage(app: app, id: p.id),
    ),
  );
}

/// Detail playlistu: přehrát, zamíchat, stáhnout, přejmenovat, řadit.
class PlaylistDetailPage extends StatefulWidget {
  const PlaylistDetailPage({super.key, required this.app, required this.id});

  final AppServices app;
  final String id;

  @override
  State<PlaylistDetailPage> createState() => _PlaylistDetailPageState();
}

class _PlaylistDetailPageState extends State<PlaylistDetailPage> {
  bool _downloading = false;
  final _filter = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  AppServices get app => widget.app;

  Future<void> _downloadMissing(Playlist p) async {
    setState(() => _downloading = true);
    try {
      for (final i in [...p.items]) {
        if (!mounted) return;
        try {
          await downloadItem(app, i);
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _rename(Playlist p) async {
    final name = await playlistNameDialog(
      context,
      title: 'Přejmenovat playlist',
      initial: p.autoName ? '' : p.name,
      suggestion: suggestPlaylistName(p.items, genreOf: app.playlists.genreOf),
    );
    if (name != null) app.playlists.rename(p, name);
  }

  Future<void> _delete(Playlist p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Smazat „${p.name}“?'),
        content: const Text(
          'Smaže se jen playlist, stažené skladby zůstanou. '
          'Zmizí i z ostatních zařízení.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Zrušit'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Smazat'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      app.playlists.delete(p);
      Navigator.pop(context);
    }
  }

  Widget _filtered(Playlist p, List<Track> tracks) {
    final idx = [
      for (var i = 0; i < p.items.length; i++)
        if (itemMatches(p.items[i], _q)) i,
    ];
    if (idx.isEmpty) return const Center(child: Text('Nic nenalezeno.'));
    return ListView.builder(
      itemCount: idx.length,
      itemBuilder: (context, k) => _tile(p, tracks, idx[k], drag: false),
    );
  }

  Widget _tile(Playlist p, List<Track> tracks, int i, {bool drag = true}) {
    final t = tracks[i];
    final local = !app.player.isOnline(t) && !app.player.isPending(t);
    final sid = t.sourceId;
    final prog = sid == null ? null : app.downloads.progressOf(sid);
    return ListTile(
      key: ValueKey('${p.items[i].key}#$i'),
      selected:
          app.player.current?.title == t.title &&
          app.player.current?.artist == t.artist,
      leading: TrackArt(track: t, musicDir: app.settings.musicDir, size: 44),
      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          t.artist,
          formatDuration(t.duration),
        ].where((s) => s.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => app.player.playPlaylist(p, index: i),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (prog != null)
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: prog > 0 ? prog : null,
                strokeWidth: 2,
              ),
            )
          else
            Tooltip(
              message: local ? 'Staženo' : 'Online',
              child: Icon(
                local ? Icons.download_done : Icons.cloud_outlined,
                size: 18,
              ),
            ),
          IconButton(
            tooltip: 'Odebrat z playlistu',
            icon: const Icon(Icons.remove_circle_outline, size: 20),
            onPressed: () => app.playlists.removeAt(p, i),
          ),
          if (drag)
            ReorderableDragStartListener(
              index: i,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        app.playlists,
        app.library,
        app.downloads,
        app.player,
      ]),
      builder: (context, _) {
        final p = app.playlists.byId(widget.id);
        if (p == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Playlist už neexistuje.')),
          );
        }
        final tracks = [for (final i in p.items) app.player.trackForItem(i)];
        final missing = tracks
            .where((t) => app.player.isOnline(t) || app.player.isPending(t))
            .length;
        return Scaffold(
          appBar: AppBar(
            title: Text(p.name),
            actions: [
              IconButton(
                tooltip: 'Přejmenovat',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _rename(p),
              ),
              PopupMenuButton<String>(
                onSelected: (v) => v == 'delete' ? _delete(p) : null,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Smazat playlist'),
                  ),
                ],
              ),
            ],
          ),
          bottomNavigationBar: NowPlayingBar(app: app),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: p.items.isEmpty
                          ? null
                          : () => app.player.playPlaylist(p),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Přehrát'),
                    ),
                    OutlinedButton.icon(
                      onPressed: p.items.isEmpty
                          ? null
                          : () => app.player.playPlaylist(p, shuffle: true),
                      icon: const Icon(Icons.shuffle),
                      label: const Text('Náhodně'),
                    ),
                    if (missing > 0)
                      OutlinedButton.icon(
                        onPressed: _downloading
                            ? null
                            : () => _downloadMissing(p),
                        icon: _downloading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download),
                        label: Text('Stáhnout chybějící ($missing)'),
                      ),
                    Text(
                      '${p.items.length} skladeb'
                      '${p.autoName ? ' · název podle obsahu' : ''}',
                    ),
                  ],
                ),
              ),
              if (p.items.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _filter,
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Hledat v playlistu',
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(24)),
                      ),
                      suffixIcon: _q.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _filter.clear();
                                setState(() => _q = '');
                              },
                            ),
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: _q.trim().isNotEmpty
                    ? _filtered(p, tracks)
                    : p.items.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Playlist je prázdný.\nPřidej skladby přes ⋮ u skladby, '
                            'ikonu + v hledání nebo ve velkém přehrávači.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        itemCount: p.items.length,
                        onReorderItem: (a, b) => app.playlists.move(p, a, b),
                        itemBuilder: (context, i) => _tile(p, tracks, i),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Playlist z YouTube: přehrát, uložit k sobě, stáhnout.
class YoutubePlaylistPage extends StatefulWidget {
  const YoutubePlaylistPage({
    super.key,
    required this.app,
    required this.playlist,
  });

  final AppServices app;
  final OnlinePlaylist playlist;

  @override
  State<YoutubePlaylistPage> createState() => _YoutubePlaylistPageState();
}

class _YoutubePlaylistPageState extends State<YoutubePlaylistPage> {
  List<OnlineTrack>? _tracks;
  String? _error;

  AppServices get app => widget.app;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final t = await app.ytPlaylists.tracks(widget.playlist.id);
      if (mounted) setState(() => _tracks = t);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Playlist se nepodařilo načíst.\n$e');
      }
    }
  }

  void _save(List<OnlineTrack> tracks) {
    final p = app.playlists.create(
      name: widget.playlist.title,
      items: [for (final t in tracks) itemFromOnline(t)],
    );
    _snack(context, 'Uloženo do tvých playlistů jako „${p.name}“');
  }

  @override
  Widget build(BuildContext context) {
    final tracks = _tracks;
    return Scaffold(
      appBar: AppBar(title: Text(widget.playlist.title)),
      bottomNavigationBar: NowPlayingBar(app: app),
      body: _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _load,
                    child: const Text('Zkusit znovu'),
                  ),
                ],
              ),
            )
          : tracks == null
          ? const Center(child: CircularProgressIndicator())
          : ListenableBuilder(
              listenable: Listenable.merge([app.library, app.downloads]),
              builder: (context, _) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: tracks.isEmpty
                              ? null
                              : () => app.player.playOnline(tracks, 0),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Přehrát'),
                        ),
                        OutlinedButton.icon(
                          onPressed: tracks.isEmpty
                              ? null
                              : () => _save(tracks),
                          icon: const Icon(Icons.playlist_add),
                          label: const Text('Uložit k sobě'),
                        ),
                        OutlinedButton.icon(
                          onPressed: tracks.isEmpty
                              ? null
                              : () => showAddToPlaylist(context, app, [
                                  for (final t in tracks) itemFromOnline(t),
                                ]),
                          icon: const Icon(Icons.add),
                          label: const Text('Přidat do playlistu'),
                        ),
                        OutlinedButton.icon(
                          onPressed: tracks.isEmpty
                              ? null
                              : () async {
                                  for (final t in tracks) {
                                    if (!mounted) return;
                                    if (app.library.localFor(t.id) != null) {
                                      continue;
                                    }
                                    await app.downloads.download(t);
                                  }
                                },
                          icon: const Icon(Icons.download),
                          label: const Text('Stáhnout vše'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.builder(
                      itemCount: tracks.length,
                      itemBuilder: (context, i) {
                        final t = tracks[i];
                        final local = app.library.localFor(t.id) != null;
                        final prog = app.downloads.progressOf(t.id);
                        return ListTile(
                          leading: TrackArt(
                            track: PlayerService.fromOnline(t),
                            musicDir: app.settings.musicDir,
                            size: 44,
                          ),
                          title: Text(
                            t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${t.artist} · ${formatDuration(t.duration)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => app.player.playOnline(tracks, i),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (prog != null)
                                const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else if (local)
                                const Icon(Icons.download_done, size: 18),
                              IconButton(
                                tooltip: 'Přidat do playlistu',
                                icon: const Icon(Icons.playlist_add),
                                onPressed: () => showAddToPlaylist(
                                  context,
                                  app,
                                  [itemFromOnline(t)],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Ikona „přidat do playlistu“ pro právě hranou skladbu (spodní lišta).
class AddCurrentToPlaylistIcon extends StatelessWidget {
  const AddCurrentToPlaylistIcon({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    final Track? t = app.player.current;
    return IconButton(
      tooltip: 'Přidat do playlistu',
      icon: const Icon(Icons.playlist_add),
      onPressed: t == null || app.player.isPending(t)
          ? null
          : () => showAddToPlaylist(context, app, [PlaylistItem.fromTrack(t)]),
    );
  }
}

/// Tlačítko „do playlistu“ pro právě hranou skladbu.
class AddCurrentToPlaylistButton extends StatelessWidget {
  const AddCurrentToPlaylistButton({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    final Track? t = app.player.current;
    return OutlinedButton.icon(
      onPressed: t == null || app.player.isPending(t)
          ? null
          : () => showAddToPlaylist(context, app, [PlaylistItem.fromTrack(t)]),
      icon: const Icon(Icons.playlist_add),
      label: const Text('Do playlistu'),
    );
  }
}
