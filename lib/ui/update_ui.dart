import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/update_service.dart';

/// Dialog s novou verzí: poznámky, stažení a instalace s průběhem.
Future<void> showUpdateDialog(BuildContext context, AppServices app) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => ListenableBuilder(
      listenable: app.updates,
      builder: (context, _) {
        final u = app.updates;
        final rel = u.latest!;
        final busy = u.stage == UpdateStage.downloading ||
            u.stage == UpdateStage.installing;
        final notes = rel.notes.trim();
        return AlertDialog(
          title: Text('Nová verze ${rel.version}'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Máš verzi ${u.current}. Stáhne se rovnou nejnovější '
                    'verze, i když ti jich chybí víc.'),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: SingleChildScrollView(
                        child: Text(notes,
                            style: Theme.of(context).textTheme.bodySmall)),
                  ),
                ],
                if (!u.canInstall) ...[
                  const SizedBox(height: 12),
                  Text('Pro tohle zařízení není v nové verzi balíček. '
                      'Stáhni ji ze stránky ${rel.url}'),
                ],
                if (busy) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                      value: u.stage == UpdateStage.installing
                          ? null
                          : u.progress),
                  const SizedBox(height: 6),
                  Text(u.stage == UpdateStage.installing
                      ? (Platform.isAndroid
                          ? 'Otevírám instalaci…'
                          : 'Instaluji, Musicore se za chvíli znovu spustí…')
                      : 'Stahuji ${(u.progress * 100).round()} %'),
                ],
                if (u.stage == UpdateStage.error && u.error != null) ...[
                  const SizedBox(height: 12),
                  Text(u.error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
                if (Platform.isAndroid && !busy) ...[
                  const SizedBox(height: 12),
                  Text(
                      'Android se napoprvé zeptá, jestli může Musicore '
                      'instalovat aplikace. Povol to a vrať se zpět.',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy
                  ? null
                  : () {
                      u.dismiss();
                      Navigator.pop(context);
                    },
              child: const Text('Později'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.system_update_alt),
              label: const Text('Aktualizovat'),
              onPressed:
                  busy || !u.canInstall ? null : () => u.downloadAndInstall(),
            ),
          ],
        );
      },
    ),
  );
}

/// Sekce „Aktualizace“ v Nastavení.
class UpdateSection extends StatelessWidget {
  const UpdateSection({super.key, required this.app});

  final AppServices app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app.updates,
      builder: (context, _) {
        final u = app.updates;
        final String status = switch (u.stage) {
          UpdateStage.checking => 'Kontroluji…',
          UpdateStage.upToDate => 'Máš nejnovější verzi.',
          UpdateStage.error => u.error ?? 'Kontrola selhala.',
          _ when u.updateAvailable =>
            'Je dostupná verze ${u.latest!.version}.',
          _ => 'Nové verze se kontrolují samy při spuštění.',
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ListTile(
              title: Text('Aktualizace',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          ListTile(
            leading: const Icon(Icons.system_update),
            title: Text(
                'Musicore ${u.current.isEmpty ? '' : u.current}'.trim()),
            subtitle: Text(status),
            trailing: u.updateAvailable
                ? FilledButton(
                    onPressed: () => showUpdateDialog(context, app),
                    child: const Text('Aktualizovat'))
                : OutlinedButton(
                    onPressed:
                        u.stage == UpdateStage.checking ? null : u.check,
                    child: const Text('Zkontrolovat')),
          ),
        ]);
      },
    );
  }
}
