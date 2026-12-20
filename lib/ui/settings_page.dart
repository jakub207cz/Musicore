import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/settings.dart';
import 'account_section.dart';
import 'dislike_ui.dart';
import 'update_ui.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.app});

  final AppServices app;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? _genreStatus;
  bool _filling = false;

  Future<void> _fillGenres() async {
    setState(() {
      _filling = true;
      _genreStatus = 'Hledám žánry…';
    });
    final n = await widget.app.library.fillGenres(widget.app.genres, (d, t) {
      if (mounted) setState(() => _genreStatus = 'Hledám žánry… $d / $t');
    });
    if (mounted) {
      setState(() {
        _filling = false;
        _genreStatus = n == 0
            ? 'Nic nového se nenašlo. Žánr můžeš upravit ručně (tužka u skladby).'
            : 'Doplněno $n žánrů.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.app.settings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => ListView(children: [
        AccountSection(app: widget.app),
        const Divider(),
        UpdateSection(app: widget.app),
        const Divider(),
        const ListTile(
            title: Text('Hudba', style: TextStyle(fontWeight: FontWeight.bold))),
        ListTile(
          leading: const Icon(Icons.folder),
          title: const Text('Složka pro hudbu a stahování'),
          subtitle: Text(settings.musicDir),
          trailing: const Icon(Icons.edit),
          onTap: () async {
            // Na Androidu může být cesta mimo složku appky nečitelná (řeší se později).
            // ignore: deprecated_member_use
            final dir = await FilePicker.getDirectoryPath(
                dialogTitle: 'Vyber složku pro hudbu');
            if (dir != null) await settings.setMusicDir(dir);
          },
        ),
        ListTile(
          leading: const Icon(Icons.refresh),
          title: const Text('Znovu načíst knihovnu'),
          onTap: widget.app.library.rescan,
        ),
        ListTile(
          leading: const Icon(Icons.auto_awesome),
          title: const Text('Doplnit chybějící žánry'),
          subtitle: Text(_genreStatus ??
              'Zjistí žánr podle interpreta a názvu (katalog iTunes).'),
          enabled: !_filling,
          onTap: _fillGenres,
        ),
        DislikedSongsTile(app: widget.app),
        const Divider(),
        const ListTile(
            title: Text('Kvalita stahování',
                style: TextStyle(fontWeight: FontWeight.bold))),
        RadioGroup<DownloadQuality>(
          groupValue: settings.quality,
          onChanged: (q) {
            if (q != null) settings.setQuality(q);
          },
          child: Column(children: [
            for (final q in DownloadQuality.values)
              RadioListTile<DownloadQuality>(
                value: q,
                title: Text(q.label),
                subtitle: Text(q.description),
              ),
          ]),
        ),
      ]),
    );
  }
}
