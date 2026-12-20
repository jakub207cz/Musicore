import 'package:material_ui/material_ui.dart';

import '../models/track.dart';
import '../services/app_services.dart';

/// Hláška s tlačítkem „Zpět“.
void _undoSnack(BuildContext context, String text, void Function()? undo) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: undo == null
            ? null
            : SnackBarAction(label: 'Zpět', onPressed: undo),
      ),
    );
}

/// „Nelíbí se mi“ u právě hrané skladby.
Future<void> dislikeCurrent(BuildContext context, AppServices app) async {
  final t = app.player.current;
  if (t == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final undo = await app.dislikeCurrent();
  if (undo == null || messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('„${t.title}“ se už nebude zobrazovat ani hrát.'),
        action: SnackBarAction(label: 'Zpět', onPressed: undo),
      ),
    );
}

/// Odebere právě hranou skladbu z playlistu, který hraje.
void removeCurrentFromPlaylist(BuildContext context, AppServices app) {
  final name = app.player.playlistName ?? 'playlistu';
  final undo = app.removeCurrentFromPlaylist();
  _undoSnack(
    context,
    undo == null ? 'Skladba v playlistu „$name“ není.' : 'Odebráno z „$name“.',
    undo,
  );
}

bool _canAct(AppServices app, Track? t) =>
    t != null && !app.player.isPending(t);

/// Ikona palce dolů (lišta přehrávače na PC i mobilu).
class DislikeCurrentIcon extends StatelessWidget {
  const DislikeCurrentIcon({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    final t = app.player.current;
    return IconButton(
      tooltip: 'Nelíbí se mi (skrýt a přeskočit)',
      icon: const Icon(Icons.thumb_down_outlined),
      onPressed: _canAct(app, t) ? () => dislikeCurrent(context, app) : null,
    );
  }
}

/// Tlačítka pod velkým přehrávačem: „Nelíbí se mi“ a „Odebrat z playlistu“.
class CurrentTrackActions extends StatelessWidget {
  const CurrentTrackActions({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    final t = app.player.current;
    final inPlaylist = app.player.playlistId != null;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: _canAct(app, t)
              ? () => dislikeCurrent(context, app)
              : null,
          icon: const Icon(Icons.thumb_down_outlined),
          label: const Text('Nelíbí se mi'),
        ),
        if (inPlaylist)
          OutlinedButton.icon(
            onPressed: _canAct(app, t)
                ? () => removeCurrentFromPlaylist(context, app)
                : null,
            icon: const Icon(Icons.playlist_remove),
            label: Text(
              app.player.playlistId == 'mix'
                  ? 'Odebrat z mixu'
                  : 'Odebrat z playlistu',
            ),
          ),
      ],
    );
  }
}

/// Položka v Nastavení, otevře seznam skrytých skladeb.
class DislikedSongsTile extends StatelessWidget {
  const DislikedSongsTile({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app.dislikes,
      builder: (context, _) {
        final n = app.dislikes.items.length;
        return ListTile(
          leading: const Icon(Icons.thumb_down_outlined),
          title: const Text('Skladby, které se mi nelíbí'),
          subtitle: Text(
            n == 0
                ? 'Zatím žádné. Palec dolů u hrající skladby ji skryje.'
                : '$n skrytých · nehrají a nedoporučují se',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DislikedSongsPage(app: app),
            ),
          ),
        );
      },
    );
  }
}

/// Seznam skrytých skladeb s možností je vrátit.
class DislikedSongsPage extends StatelessWidget {
  const DislikedSongsPage({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nelíbí se mi')),
      body: ListenableBuilder(
        listenable: app.dislikes,
        builder: (context, _) {
          final items = app.dislikes.items;
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Žádné skryté skladby.\n'
                  'Palcem dolů u hrající skladby ji skryješ z doporučení, '
                  'hledání, mixu a front.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) {
              final it = items[i];
              return ListTile(
                leading: const Icon(Icons.music_off_outlined),
                title: Text(
                  it.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  it.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => app.dislikes.remove(it),
                  child: const Text('Vrátit'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
