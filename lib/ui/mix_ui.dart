import 'package:material_ui/material_ui.dart';

import '../models/playlist.dart';
import '../models/track.dart';
import '../services/app_services.dart';
import '../services/mix_store.dart';
import 'artwork.dart';
import 'format.dart';
import 'now_playing_bar.dart';
import 'playlist_ui.dart';

const mixName = 'Můj mix';

List<PlaylistItem> _libraryItems(AppServices app) =>
    [for (final t in app.library.library.tracks) PlaylistItem.fromTrack(t)];

/// Skladby mixu podle aktuálního nastavení.
List<PlaylistItem> currentMix(AppServices app) => buildMix(app.mix.settings,
    library: _libraryItems(app),
    playlists: app.playlists.playlists,
    hide: app.dislikes.hidesItem);

/// Mix jako dočasný playlist pro přehrávač.
Playlist mixPlaylist(List<PlaylistItem> items) => Playlist(
    id: 'mix',
    name: mixName,
    autoName: false,
    items: items,
    updatedAt: DateTime.now().toUtc());

/// Dlaždice „Můj mix“ nahoře v seznamu playlistů.
class MixTile extends StatelessWidget {
  const MixTile({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    final items = currentMix(app);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Card(
        color: scheme.secondaryContainer,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            child: const Icon(Icons.shuffle),
          ),
          title: const Text(mixName,
              style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(
              '${items.length} skladeb ze všeho, co máš · doplňuje se samo'
              '${app.mix.settings.hasFilters ? ' · s filtry' : ''}'),
          // Barvy natvrdo: ListTile jinak přebarví ikonu v trailing na
          // barvu pozadí tlačítka a ikona pak není vidět.
          trailing: IconButton.filled(
            tooltip: 'Přehrát náhodně',
            style: IconButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
            ),
            icon: Icon(Icons.shuffle, color: scheme.onPrimary),
            onPressed: items.isEmpty
                ? null
                : () => app.player.playPlaylist(mixPlaylist(items), shuffle: true),
          ),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => MixPage(app: app))),
        ),
      ),
    );
  }
}

/// Detail mixu: přehrát, zamíchat, stáhnout, filtry, hledání.
class MixPage extends StatefulWidget {
  const MixPage({super.key, required this.app});

  final AppServices app;

  @override
  State<MixPage> createState() => _MixPageState();
}

class _MixPageState extends State<MixPage> {
  bool _downloading = false;
  final _filter = TextEditingController();
  String _q = '';

  AppServices get app => widget.app;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _downloadMissing(List<PlaylistItem> items) async {
    setState(() => _downloading = true);
    try {
      for (final i in items) {
        if (!mounted) return;
        try {
          await downloadItem(app, i);
        } catch (_) {}
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  void _saveAsPlaylist(List<PlaylistItem> items) {
    final p = app.playlists.create(items: items);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Uloženo jako playlist „${p.name}“')));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [app.mix, app.playlists, app.library, app.downloads, app.player,
            app.dislikes]),
      builder: (context, _) {
        final items = currentMix(app);
        final tracks = [for (final i in items) app.player.trackForItem(i)];
        bool isLocal(Track t) =>
            !app.player.isOnline(t) && !app.player.isPending(t);
        final missing = [
          for (var k = 0; k < items.length; k++)
            if (!isLocal(tracks[k])) items[k]
        ];
        final shown = [
          for (var k = 0; k < items.length; k++)
            if (itemMatches(items[k], _q)) k
        ];
        return Scaffold(
          appBar: AppBar(
            title: const Text(mixName),
            actions: [
              IconButton(
                tooltip: 'Filtry',
                icon: Badge(
                    isLabelVisible: app.mix.settings.hasFilters,
                    smallSize: 8,
                    child: const Icon(Icons.tune)),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => MixFiltersPage(app: app))),
              ),
            ],
          ),
          bottomNavigationBar: NowPlayingBar(app: app),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: items.isEmpty
                        ? null
                        : () => app.player
                            .playPlaylist(mixPlaylist(items), shuffle: true),
                    icon: const Icon(Icons.shuffle),
                    label: const Text('Náhodně'),
                  ),
                  OutlinedButton.icon(
                    onPressed: items.isEmpty
                        ? null
                        : () => app.player.playPlaylist(mixPlaylist(items)),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Popořadě'),
                  ),
                  if (missing.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed:
                          _downloading ? null : () => _downloadMissing(missing),
                      icon: _downloading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.download),
                      label: Text('Stáhnout chybějící (${missing.length})'),
                    ),
                  OutlinedButton.icon(
                    onPressed:
                        items.isEmpty ? null : () => _saveAsPlaylist(items),
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Uložit jako playlist'),
                  ),
                  Text('${items.length} skladeb'),
                ],
              ),
            ),
            if (items.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _filter,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Hledat v mixu',
                    border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(24))),
                    suffixIcon: _q.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _filter.clear();
                              setState(() => _q = '');
                            }),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? const Center(
                      child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                          'Mix je prázdný. Stáhni pár skladeb, vytvoř playlist '
                          'nebo uvolni filtry (ikona vpravo nahoře).',
                          textAlign: TextAlign.center),
                    ))
                  : shown.isEmpty
                      ? const Center(child: Text('Nic nenalezeno.'))
                      : ListView.builder(
                          itemCount: shown.length,
                          itemBuilder: (context, k) {
                            final i = shown[k];
                            final t = tracks[i];
                            final sid = t.sourceId;
                            final prog = sid == null
                                ? null
                                : app.downloads.progressOf(sid);
                            return ListTile(
                              selected: app.player.current?.title == t.title &&
                                  app.player.current?.artist == t.artist,
                              leading: TrackArt(
                                  track: t,
                                  musicDir: app.settings.musicDir,
                                  size: 44),
                              title: Text(t.title,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                  [t.artist, formatDuration(t.duration)]
                                      .where((s) => s.isNotEmpty)
                                      .join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              onTap: () => app.player
                                  .playPlaylist(mixPlaylist(items), index: i),
                              trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (prog != null)
                                      SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                              value: prog > 0 ? prog : null,
                                              strokeWidth: 2))
                                    else
                                      Icon(
                                          isLocal(t)
                                              ? Icons.download_done
                                              : Icons.cloud_outlined,
                                          size: 18),
                                    IconButton(
                                      tooltip: 'Vyřadit z mixu',
                                      icon: const Icon(Icons.block, size: 20),
                                      onPressed: () => app.mix.update(
                                          (s) => s.excludedKeys.add(items[i].key)),
                                    ),
                                  ]),
                            );
                          },
                        ),
            ),
          ]),
        );
      },
    );
  }
}

/// Filtry mixu: zdroje, interpreti a vyřazené skladby.
class MixFiltersPage extends StatefulWidget {
  const MixFiltersPage({super.key, required this.app});

  final AppServices app;

  @override
  State<MixFiltersPage> createState() => _MixFiltersPageState();
}

class _MixFiltersPageState extends State<MixFiltersPage> {
  String _artistQuery = '';

  AppServices get app => widget.app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app.mix, app.playlists, app.library]),
      builder: (context, _) {
        final s = app.mix.settings;
        final candidates = mixCandidates(s,
            library: _libraryItems(app), playlists: app.playlists.playlists);
        // Interpreti s počtem skladeb, seřazení podle jména.
        final names = <String, String>{};
        final counts = <String, int>{};
        for (final i in candidates) {
          final k = MixSettings.norm(i.artist);
          names.putIfAbsent(k, () => i.artist);
          counts[k] = (counts[k] ?? 0) + 1;
        }
        final artists = names.keys.toList()
          ..sort((a, b) => a.compareTo(b));
        final q = _artistQuery.trim().toLowerCase();
        final shownArtists =
            q.isEmpty ? artists : artists.where((a) => a.contains(q)).toList();
        final excluded = [
          for (final i in candidates)
            if (s.excludedKeys.contains(i.key)) i
        ];
        final playlists = app.playlists.playlists;

        void setArtist(String a, bool include) => app.mix.update((s) {
              final inSet = s.artistMode == ArtistMode.exclude ? !include : include;
              inSet ? s.artists.add(a) : s.artists.remove(a);
            });
        void setAll(bool include) => app.mix.update((s) {
              s.artists.clear();
              if (s.artistMode == ArtistMode.exclude && !include) {
                s.artists.addAll(artists);
              } else if (s.artistMode == ArtistMode.only && include) {
                s.artists.addAll(artists);
              }
            });
        void setMode(ArtistMode m) => app.mix.update((s) {
              if (s.artistMode == m) return;
              // Přepnutí nemění aktuální výběr, jen co se stane s novými.
              final allowed = {
                for (final a in artists)
                  if (s.allowsArtist(a)) a
              };
              s.artistMode = m;
              s.artists
                ..clear()
                ..addAll(m == ArtistMode.only
                    ? allowed
                    : artists.where((a) => !allowed.contains(a)));
            });

        return Scaffold(
          appBar: AppBar(
            title: const Text('Filtry mixu'),
            actions: [
              TextButton(
                onPressed: s.hasFilters
                    ? () => app.mix.update((s) {
                          s.useLibrary = true;
                          s.usePlaylists = true;
                          s.skippedPlaylists.clear();
                          s.artistMode = ArtistMode.exclude;
                          s.artists.clear();
                          s.excludedKeys.clear();
                        })
                    : null,
                child: const Text('Zrušit filtry'),
              ),
            ],
          ),
          body: ListView(children: [
            const _Header('Odkud brát skladby'),
            SwitchListTile(
              title: const Text('Stažené skladby'),
              subtitle: Text('${app.library.library.tracks.length} v knihovně'),
              value: s.useLibrary,
              onChanged: (v) => app.mix.update((s) => s.useLibrary = v),
            ),
            SwitchListTile(
              title: const Text('Moje playlisty'),
              subtitle: const Text('Včetně nestažených skladeb'),
              value: s.usePlaylists,
              onChanged: (v) => app.mix.update((s) => s.usePlaylists = v),
            ),
            if (s.usePlaylists)
              for (final p in playlists)
                CheckboxListTile(
                  contentPadding: const EdgeInsets.only(left: 40, right: 16),
                  title: Text(p.name),
                  subtitle: Text('${p.items.length} skladeb'),
                  value: !s.skippedPlaylists.contains(p.id),
                  onChanged: (v) => app.mix.update((s) => v == true
                      ? s.skippedPlaylists.remove(p.id)
                      : s.skippedPlaylists.add(p.id)),
                ),
            const _Header('Interpreti'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<ArtistMode>(
                segments: const [
                  ButtonSegment(
                      value: ArtistMode.exclude,
                      label: Text('I noví interpreti')),
                  ButtonSegment(
                      value: ArtistMode.only,
                      label: Text('Jen zaškrtnutí')),
                ],
                selected: {s.artistMode},
                onSelectionChanged: (v) => setMode(v.first),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Hledat interpreta'),
                    onChanged: (v) => setState(() => _artistQuery = v),
                  ),
                ),
                TextButton(
                    onPressed: () => setAll(true), child: const Text('Vše')),
                TextButton(
                    onPressed: () => setAll(false), child: const Text('Nic')),
              ]),
            ),
            for (final a in shownArtists)
              CheckboxListTile(
                title: Text(names[a]!),
                subtitle: Text('${counts[a]} skladeb'),
                value: s.allowsArtist(a),
                onChanged: (v) => setArtist(a, v == true),
              ),
            if (excluded.isNotEmpty) ...[
              _Header('Vyřazené skladby (${excluded.length})'),
              for (final i in excluded)
                ListTile(
                  title: Text(i.title),
                  subtitle: Text(i.artist),
                  trailing: TextButton(
                    onPressed: () =>
                        app.mix.update((s) => s.excludedKeys.remove(i.key)),
                    child: const Text('Vrátit'),
                  ),
                ),
            ],
            const SizedBox(height: 24),
          ]),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.primary)),
      );
}
