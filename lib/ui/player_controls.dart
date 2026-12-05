import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/player_service.dart';
import 'format.dart';

/// Časová osa s posuvníkem.
class SeekBar extends StatelessWidget {
  const SeekBar({super.key, required this.player, this.compact = false});

  final PlayerService player;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = player.player;
    return StreamBuilder<Duration>(
      stream: p.stream.position,
      builder: (context, _) {
        final pos = p.state.position;
        final dur = p.state.duration;
        final max = dur.inMilliseconds.toDouble();
        final slider = Slider(
          value: max > 0 ? pos.inMilliseconds.clamp(0, max).toDouble() : 0,
          max: max > 0 ? max : 1,
          onChanged: max > 0
              ? (v) => player.seek(Duration(milliseconds: v.round()))
              : null,
        );
        if (compact) {
          return Row(children: [
            Text(formatDuration(pos)),
            Expanded(child: slider),
            Text(formatDuration(dur)),
          ]);
        }
        return Column(children: [
          slider,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text(formatDuration(pos)), Text(formatDuration(dur))],
            ),
          ),
        ]);
      },
    );
  }
}

/// Tlačítko pro stažení právě hrající skladby.
class DownloadCurrentButton extends StatelessWidget {
  const DownloadCurrentButton({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app.downloads, app.player, app.library]),
      builder: (context, _) {
        final t = app.player.current;
        if (t == null || t.sourceId == null) return const SizedBox.shrink();
        final id = t.sourceId!;
        if (!app.player.isOnline(t) || app.library.localFor(id) != null) {
          return const IconButton(
              tooltip: 'Staženo',
              onPressed: null,
              icon: Icon(Icons.download_done));
        }
        final prog = app.downloads.progressOf(id);
        if (prog != null) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  value: prog > 0 ? prog : null, strokeWidth: 3),
            ),
          );
        }
        final err = app.downloads.errorOf(id);
        return IconButton(
          tooltip: err == null ? 'Stáhnout' : 'Chyba, zkusit znovu',
          icon: Icon(err == null ? Icons.download : Icons.error_outline),
          onPressed: () =>
              app.downloads.download(PlayerService.toOnline(t)),
        );
      },
    );
  }
}

/// Výběr časovače vypnutí.
Future<void> showSleepTimerSheet(BuildContext context, PlayerService player) {
  const options = [
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(minutes: 45),
    Duration(hours: 1),
    Duration(hours: 2),
    Duration(hours: 3),
  ];
  String label(Duration d) =>
      d.inMinutes < 60 ? '${d.inMinutes} minut' : '${d.inHours} h';
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        const ListTile(
          title: Text('Časovač vypnutí',
              style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('Hudba se po uplynutí času sama pozastaví.'),
        ),
        for (final d in options)
          ListTile(
            leading: const Icon(Icons.bedtime_outlined),
            title: Text(label(d)),
            onTap: () {
              player.sleepIn(d);
              Navigator.pop(context);
            },
          ),
        ListTile(
          leading: const Icon(Icons.music_off_outlined),
          title: const Text('Po dohrání této skladby'),
          onTap: () {
            player.sleepAtEndOfTrack();
            Navigator.pop(context);
          },
        ),
        if (player.playlistName != null)
          ListTile(
            leading: const Icon(Icons.playlist_play),
            title: const Text('Po dohrání playlistu'),
            subtitle: Text(player.playlistName!),
            onTap: () {
              player.sleepAtEndOfPlaylist();
              Navigator.pop(context);
            },
          ),
        if (player.sleepActive)
          ListTile(
            leading: const Icon(Icons.timer_off_outlined),
            title: const Text('Zrušit časovač'),
            onTap: () {
              player.cancelSleep();
              Navigator.pop(context);
            },
          ),
      ]),
    ),
  );
}

/// Tlačítko časovače; ukazuje zbývající čas.
class SleepTimerButton extends StatelessWidget {
  const SleepTimerButton({super.key, required this.player});

  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    final active = player.sleepActive;
    String? left;
    if (player.sleepAt != null) {
      final m = player.sleepAt!.difference(DateTime.now()).inMinutes + 1;
      left = m >= 60 ? '${m ~/ 60} h ${m % 60} min' : '$m min';
    } else if (player.sleepAfterTrack) {
      left = 'po skladbě';
    } else if (player.sleepAfterPlaylist) {
      left = 'po playlistu';
    }
    return TextButton.icon(
      onPressed: () => showSleepTimerSheet(context, player),
      icon: Icon(active ? Icons.bedtime : Icons.bedtime_outlined),
      label: Text(left ?? 'Časovač'),
    );
  }
}

IconData repeatIcon(LoopMode m) =>
    m == LoopMode.one ? Icons.repeat_one : Icons.repeat;

/// Hlasitost: ikona (klik = ztlumit) a posuvník.
class VolumeControl extends StatefulWidget {
  const VolumeControl({super.key, required this.player, this.width = 120});

  final PlayerService player;
  final double width;

  @override
  State<VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<VolumeControl> {
  double _beforeMute = 70;

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return StreamBuilder<double>(
      stream: p.player.stream.volume,
      builder: (context, _) {
        final v = p.volume;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: v == 0 ? 'Zapnout zvuk' : 'Ztlumit',
            icon: Icon(v == 0
                ? Icons.volume_off
                : v < 50
                    ? Icons.volume_down
                    : Icons.volume_up),
            onPressed: () {
              if (v == 0) {
                p.setVolume(_beforeMute > 0 ? _beforeMute : 70);
              } else {
                _beforeMute = v;
                p.setVolume(0);
              }
            },
          ),
          SizedBox(
            width: widget.width,
            child: Slider(
              value: v.clamp(0, 100).toDouble(),
              max: 100,
              onChanged: p.setVolume,
            ),
          ),
        ]);
      },
    );
  }
}
