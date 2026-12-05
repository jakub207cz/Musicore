import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/cloud_setup.dart';
import '../services/sync_service.dart';

/// Návod na založení vlastního Supabase projektu s SQL skriptem.
Future<void> showCloudGuide(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Vlastní cloud přes Supabase'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                  '1. Založ si zdarma účet na supabase.com a vytvoř nový projekt.\n'
                  '2. V projektu otevři SQL Editor → New query, vlož skript níže a dej Run.\n'
                  '3. V Project Settings → API (nebo tlačítko Connect) zkopíruj '
                  'Project URL a veřejný klíč (publishable, případně anon public).\n'
                  '4. Vlož je sem do Nastavení a klikni na Připojit.\n'
                  '5. Vytvoř si účet e-mailem a heslem a přihlas se. Stejně se pak '
                  'přihlásíš na dalších zařízeních.\n\n'
                  'Nikdy sem nevkládej secret ani service_role klíč. '
                  'Data jsou jen tvoje, každý uživatel vidí jen svoje řádky.'),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 220),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(cloudSetupSql,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 12)),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Kopírovat SQL'),
          onPressed: () async {
            await Clipboard.setData(const ClipboardData(text: cloudSetupSql));
            if (context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(content: Text('SQL skript zkopírován')));
            }
          },
        ),
        FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Zavřít')),
      ],
    ),
  );
}

/// Přihlášení a stav synchronizace (v Nastavení).
class AccountSection extends StatefulWidget {
  const AccountSection({super.key, required this.app});

  final AppServices app;

  @override
  State<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<AccountSection> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _url = TextEditingController();
  final _key = TextEditingController();
  bool _busy = false;
  String? _message;

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final msg = await action();
    if (mounted) {
      setState(() {
        _busy = false;
        _message = msg;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _url.text = widget.app.settings.cloudUrl;
    _key.text = widget.app.settings.cloudKey;
  }

  @override
  void dispose() {
    for (final c in [_email, _password, _url, _key]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _projectTile(SyncService sync) => ListTile(
        leading: const Icon(Icons.storage),
        title: const Text('Supabase projekt'),
        subtitle: Text(Uri.parse(widget.app.settings.cloudUrl).host),
        trailing: TextButton(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Odpojit cloud?'),
                content: const Text(
                    'Odhlásíš se a appka bude fungovat jen lokálně. '
                    'Data v tvém Supabase zůstanou.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Zrušit')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Odpojit')),
                ],
              ),
            );
            if (ok == true) await sync.disconnect();
          },
          child: const Text('Odpojit'),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sync = widget.app.sync;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final user = sync.user;
        final children = <Widget>[
          const ListTile(
              title: Text('Účet a synchronizace',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  'Do cloudu se ukládají jen údaje o skladbách (název, interpret, žánr), ne soubory.')),
        ];
        if (!sync.configured || (!sync.ready && sync.error != null)) {
          children.add(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                      'Cloud je volitelný a používá tvůj vlastní Supabase projekt '
                      '(zdarma). Bez něj Musicore funguje jen lokálně.'),
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                        labelText: 'Project URL',
                        hintText: 'https://xxxx.supabase.co nebo jen ID projektu'),
                  ),
                  TextField(
                    controller: _key,
                    decoration: const InputDecoration(
                        labelText: 'Veřejný klíč (publishable / anon)',
                        hintText: 'sb_publishable_… nebo eyJ…'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                                final url = normalizeSupabaseUrl(_url.text);
                                if (url == null) {
                                  return 'Zadej Project URL svého Supabase projektu.';
                                }
                                return sync.connect(url, _key.text);
                              }),
                      child: const Text('Připojit'),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.help_outline),
                      label: const Text('Návod a SQL skript'),
                      onPressed: () => showCloudGuide(context),
                    ),
                    if (sync.configured)
                      TextButton(
                          onPressed: sync.disconnect,
                          child: const Text('Zrušit')),
                  ]),
                  if (_message != null || sync.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_message ?? sync.error!),
                    ),
                ]),
          ));
        } else if (!sync.ready) {
          children.add(const ListTile(
              leading: Icon(Icons.cloud_sync), title: Text('Připojuji…')));
        } else if (user == null) {
          children.add(Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: AutofillGroup(
              child: Column(children: [
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'E-mail'),
                ),
                TextField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(
                      labelText: 'Heslo (aspoň 6 znaků)'),
                  onSubmitted: (_) => _run(
                      () => sync.signIn(_email.text, _password.text)),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => sync.signIn(_email.text, _password.text)),
                    child: const Text('Přihlásit'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => sync.signUp(_email.text, _password.text)),
                    child: const Text('Vytvořit účet'),
                  ),
                  if (_busy) ...[
                    const SizedBox(width: 12),
                    const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                ]),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_message!),
                  ),
              ]),
            ),
          ));
          children.add(_projectTile(sync));
        } else {
          final last = sync.lastSync;
          children.addAll([
            ListTile(
              leading: const Icon(Icons.account_circle),
              title: Text(user.email ?? 'Přihlášen'),
              subtitle: Text(sync.error ??
                  (sync.syncing
                      ? 'Synchronizuji…'
                      : last == null
                          ? 'Zatím nesynchronizováno'
                          : 'Synchronizováno v ${last.hour}:${last.minute.toString().padLeft(2, '0')} · '
                              'v cloudu ${sync.remote.length} skladeb')),
              trailing: TextButton(
                  onPressed: sync.signOut, child: const Text('Odhlásit')),
            ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Synchronizovat teď'),
              enabled: !sync.syncing,
              onTap: sync.sync,
            ),
            _projectTile(sync),
          ]);
        }
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children);
      },
    );
  }
}
