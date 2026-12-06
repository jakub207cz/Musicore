import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/cloud_setup.dart';
import 'account_section.dart';
import 'home_page.dart';

/// Úvodní stránka při prvním spuštění: přihlášení, registrace,
/// nebo pokračování bez účtu.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, required this.app});

  final AppServices app;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

enum _Mode { signIn, signUp }

class _WelcomePageState extends State<WelcomePage> {
  _Mode _mode = _Mode.signIn;
  final _url = TextEditingController();
  final _key = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _password2 = TextEditingController();
  bool _editCloud = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  AppServices get app => widget.app;

  @override
  void initState() {
    super.initState();
    _url.text = app.settings.cloudUrl;
    _key.text = app.settings.cloudKey;
    _editCloud = !app.sync.configured;
  }

  @override
  void dispose() {
    for (final c in [_url, _key, _email, _password, _password2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _finish() async {
    await app.settings.setOnboarded();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => HomePage(app: app)));
  }

  String? _validate() {
    if (_editCloud || !app.sync.configured) {
      if (normalizeSupabaseUrl(_url.text) == null) {
        return 'Vyplň Project URL svého Supabase projektu.';
      }
      if (_key.text.trim().isEmpty) return 'Vyplň veřejný klíč projektu.';
    }
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Zadej platný e-mail.';
    }
    if (_password.text.length < 6) return 'Heslo musí mít aspoň 6 znaků.';
    if (_mode == _Mode.signUp && _password.text != _password2.text) {
      return 'Hesla se neshodují.';
    }
    return null;
  }

  Future<void> _submit() async {
    final invalid = _validate();
    setState(() {
      _error = invalid;
      _info = null;
    });
    if (invalid != null) return;
    setState(() => _busy = true);
    try {
      final sync = app.sync;
      final url = normalizeSupabaseUrl(_url.text)!;
      if (!sync.configured ||
          url != app.settings.cloudUrl ||
          _key.text.trim() != app.settings.cloudKey ||
          !sync.ready) {
        final err = await sync.connect(url, _key.text);
        if (err != null) {
          setState(() => _error = err);
          return;
        }
      }
      if (_mode == _Mode.signIn) {
        final err = await sync.signIn(_email.text, _password.text);
        if (err != null) {
          setState(() => _error = err);
          return;
        }
        await _finish();
      } else {
        final msg = await sync.signUp(_email.text, _password.text);
        if (sync.user != null) {
          await _finish();
          return;
        }
        // Účet čeká na potvrzení e-mailem, nebo nastala chyba.
        setState(() {
          if (msg != null && msg.startsWith('Účet je vytvořený')) {
            _info = msg;
            _mode = _Mode.signIn;
            _password2.clear();
          } else {
            _error = msg;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final signUp = _mode == _Mode.signUp;
    final cloudHost = Uri.tryParse(app.settings.cloudUrl)?.host ?? '';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
              children: [
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(
                        colors: [scheme.primary, scheme.tertiary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Icon(Icons.graphic_eq,
                        color: scheme.onPrimary, size: 40),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Vítej v Musicore',
                    textAlign: TextAlign.center,
                    style: text.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                    'S účtem se ti knihovna a playlisty synchronizují mezi '
                    'zařízeními. Hudba sama zůstává jen u tebe.',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 24),
                SegmentedButton<_Mode>(
                  segments: const [
                    ButtonSegment(
                        value: _Mode.signIn,
                        icon: Icon(Icons.login),
                        label: Text('Přihlášení')),
                    ButtonSegment(
                        value: _Mode.signUp,
                        icon: Icon(Icons.person_add_alt),
                        label: Text('Registrace')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (v) => setState(() {
                    _mode = v.first;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  color: scheme.surfaceContainer,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(Icons.storage, size: 18, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text('Tvůj cloud (Supabase)',
                                  style: text.titleSmall)),
                          TextButton(
                            onPressed: () => showCloudGuide(context),
                            child: const Text('Jak na to?'),
                          ),
                        ]),
                        if (!_editCloud) ...[
                          Text(cloudHost,
                              style: TextStyle(color: scheme.onSurfaceVariant)),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _editCloud = true),
                              child: const Text('Změnit projekt'),
                            ),
                          ),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Column(children: [
                              Text(
                                  'Každý používá svůj vlastní projekt zdarma. '
                                  'Návod najdeš pod „Jak na to?“.',
                                  style: text.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant)),
                              TextField(
                                controller: _url,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                    labelText: 'Project URL',
                                    hintText: 'https://xxxx.supabase.co'),
                              ),
                              TextField(
                                controller: _key,
                                decoration: const InputDecoration(
                                    labelText:
                                        'Veřejný klíč (publishable / anon)'),
                              ),
                            ]),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AutofillGroup(
                  child: Column(children: [
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                          labelText: 'E-mail',
                          prefixIcon: Icon(Icons.alternate_email)),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _password,
                      obscureText: !_showPassword,
                      autofillHints: [
                        signUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password
                      ],
                      decoration: InputDecoration(
                        labelText: signUp ? 'Heslo (aspoň 6 znaků)' : 'Heslo',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _showPassword ? 'Skrýt heslo' : 'Ukázat heslo',
                          icon: Icon(_showPassword
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                      ),
                      onSubmitted: signUp ? null : (_) => _submit(),
                    ),
                    if (signUp) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _password2,
                        obscureText: !_showPassword,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: const InputDecoration(
                            labelText: 'Heslo znovu',
                            prefixIcon: Icon(Icons.lock_outline)),
                        onSubmitted: (_) => _submit(),
                      ),
                    ],
                  ]),
                ),
                if (_error != null || _info != null) ...[
                  const SizedBox(height: 12),
                  Text(_error ?? _info!,
                      style: TextStyle(
                          color:
                              _error != null ? scheme.error : scheme.primary)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(signUp ? 'Vytvořit účet' : 'Přihlásit se'),
                ),
                const SizedBox(height: 28),
                const Divider(),
                TextButton(
                  onPressed: _busy ? null : _finish,
                  child: const Text('Pokračovat bez přihlášení'),
                ),
                Text('Přihlásit se můžeš kdykoli později v Nastavení.',
                    textAlign: TextAlign.center,
                    style: text.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
