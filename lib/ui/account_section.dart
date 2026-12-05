import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';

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
        if (!sync.ready) {
          children.add(ListTile(
              leading: const Icon(Icons.cloud_off),
              title: Text(sync.error ?? 'Připojuji…')));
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
          ]);
        }
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children);
      },
    );
  }
}
