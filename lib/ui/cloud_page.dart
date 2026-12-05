import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/sync_service.dart';
import '../sources/music_source.dart';
import 'format.dart';
import 'playlist_ui.dart';
import '../models/playlist.dart';

/// Skladby z ostatních zařízení, které tady ještě nejsou staženy.
class CloudPage extends StatefulWidget {
  const CloudPage({super.key, required this.app, required this.openSettings});

  final AppServices app;
  final VoidCallback openSettings;

  @override
  State<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends State<CloudPage> {
  final _resolving = <String>{};
  final _failed = <String>{};

  /// Najde skladbu ve zdroji (pokud nemá odkaz) a vrátí ji pro stažení/přehrání.
  Future<OnlineTrack?> _resolve(CloudTrack c) async {
    if (c.sourceId != null) {
      return OnlineTrack(
        id: c.sourceId!,
        title: c.title,
        artist: c.artist,
        duration: c.duration,
        thumbnailUrl: 'https://i.ytimg.com/vi/${c.sourceId}/mqdefault.jpg',
      );
    }
    final found = await widget.app.source.search('${c.artist} ${c.title}');
    if (found.isEmpty) return null;
    final f = found.first;
    // Ponecháme název a interpreta z knihovny.
    return OnlineTrack(
        id: f.id,
        title: c.title,
        artist: c.artist,
        duration: f.duration,
        thumbnailUrl: f.thumbnailUrl);
  }

  Future<void> _download(CloudTrack c) async {
    setState(() => _resolving.add(c.key));
    try {
      final t = await _resolve(c);
      if (t == null) {
        _failed.add(c.key);
        return;
      }
      await widget.app.downloads.download(t, genre: c.genre);
      if (widget.app.downloads.errorOf(t.id) != null) _failed.add(c.key);
    } catch (_) {
      _failed.add(c.key);
    } finally {
      if (mounted) setState(() => _resolving.remove(c.key));
    }
  }

  Future<void> _downloadAll(List<CloudTrack> list) async {
    for (final c in list) {
      if (!mounted) return;
      await _download(c);
    }
  }

  Future<void> _play(CloudTrack c) async {
    final t = await _resolve(c);
    if (t != null) await widget.app.player.playOnline([t], 0);
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: Listenable.merge([app.sync, app.downloads, app.library]),
      builder: (context, _) {
        final sync = app.sync;
        if (sync.user == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.cloud_outlined, size: 48),
                const SizedBox(height: 12),
                Text(
                    sync.configured
                        ? 'Přihlas se a uvidíš tady skladby z ostatních zařízení.\n'
                            'Jedním klikem si je stáhneš i sem.'
                        : 'Cloud je volitelný. Připoj si vlastní Supabase projekt '
                            '(zdarma) a tvoje knihovna i playlisty budou na všech '
                            'tvých zařízeních.\nBez něj Musicore funguje normálně lokálně.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: widget.openSettings,
                    child: Text(sync.configured
                        ? 'Přihlásit v Nastavení'
                        : 'Nastavit cloud')),
              ]),
            ),
          );
        }
        final list = sync.cloudOnly;
        return Column(children: [
          ListTile(
            title: Text(list.isEmpty
                ? 'Všechno z cloudu už tady máš.'
                : '${list.length} skladeb z jiných zařízení'),
            subtitle: Text(sync.syncing
                ? 'Synchronizuji…'
                : sync.error ?? 'Celkem v cloudu ${sync.remote.length} skladeb'),
            trailing: Wrap(spacing: 8, children: [
              IconButton(
                  tooltip: 'Synchronizovat',
                  onPressed: sync.syncing ? null : sync.sync,
                  icon: const Icon(Icons.sync)),
              if (list.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => _downloadAll(list),
                  icon: const Icon(Icons.download),
                  label: const Text('Stáhnout vše'),
                ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final c = list[i];
                final busy = _resolving.contains(c.key) ||
                    (c.sourceId != null &&
                        app.downloads.isDownloading(c.sourceId!));
                final prog = c.sourceId == null
                    ? null
                    : app.downloads.progressOf(c.sourceId!);
                return ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: c.sourceId == null
                        ? const SizedBox(
                            width: 44, height: 44, child: Icon(Icons.cloud))
                        : Image.network(
                            'https://i.ytimg.com/vi/${c.sourceId}/mqdefault.jpg',
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                            cacheWidth: 88,
                            errorBuilder: (_, _, _) => const SizedBox(
                                width: 44, child: Icon(Icons.cloud))),
                  ),
                  title: Text(c.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      [c.artist, ?c.genre, formatDuration(c.duration)]
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  onTap: () => _play(c),
                  trailing: busy
                      ? SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                              value: (prog ?? 0) > 0 ? prog : null,
                              strokeWidth: 3))
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: _failed.contains(c.key)
                                ? 'Nepodařilo se, zkusit znovu'
                                : 'Stáhnout sem',
                            icon: Icon(_failed.contains(c.key)
                                ? Icons.error_outline
                                : Icons.download),
                            onPressed: () => _download(c),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) => v == 'forget'
                                ? sync.forget(c)
                                : showAddToPlaylist(context, app, [
                                    PlaylistItem(
                                        title: c.title,
                                        artist: c.artist,
                                        sourceId: c.sourceId,
                                        genre: c.genre,
                                        duration: c.duration)
                                  ]),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'playlist',
                                  child: Text('Přidat do playlistu')),
                              PopupMenuItem(
                                  value: 'forget',
                                  child: Text('Odebrat z cloudu')),
                            ],
                          ),
                        ]),
                );
              },
            ),
          ),
        ]);
      },
    );
  }
}
