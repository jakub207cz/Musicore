import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import 'cloud_page.dart';
import 'discover_page.dart';
import 'library_page.dart';
import 'now_playing_bar.dart';
import 'playlist_ui.dart';
import 'settings_page.dart';
import 'update_ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.app});

  final AppServices app;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 1;

  AppServices get app => widget.app;

  static const _settingsTab = 4;

  @override
  void initState() {
    super.initState();
    // Kontrola nové verze chvíli po spuštění, ať nezdržuje start.
    Future.delayed(const Duration(seconds: 3), () async {
      await app.updates.checkOnStartup();
      if (mounted && app.updates.shouldPrompt) {
        showUpdateDialog(context, app);
      }
    });
  }

  static const _destinations = [
    (Icons.travel_explore_outlined, Icons.travel_explore, 'Objevovat'),
    (Icons.library_music_outlined, Icons.library_music, 'Knihovna'),
    (Icons.queue_music_outlined, Icons.queue_music, 'Playlisty'),
    (Icons.cloud_outlined, Icons.cloud, 'Cloud'),
    (Icons.settings_outlined, Icons.settings, 'Nastavení'),
  ];

  List<Widget> _pages() => [
        DiscoverPage(app: app),
        LibraryPage(app: app),
        PlaylistsPage(app: app),
        CloudPage(
            app: app, openSettings: () => setState(() => _tab = _settingsTab)),
        SettingsPage(app: app),
      ];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 700;
    final scheme = Theme.of(context).colorScheme;
    // Každá záložka si drží svůj stav (hledání, posun seznamu).
    final all = _pages();
    final pages = IndexedStack(
      index: _tab,
      children: [
        for (var i = 0; i < all.length; i++)
          _KeepBuilt(visible: i == _tab, child: all[i]),
      ],
    );

    if (wide) {
      final extended = width >= 1100;
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: _tab,
            extended: extended,
            onDestinationSelected: (i) => setState(() => _tab = i),
            labelType: extended ? null : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: _Logo(expanded: extended),
            ),
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(
                    icon: Icon(d.$1),
                    selectedIcon: Icon(d.$2),
                    label: Text(d.$3)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(children: [
              Expanded(child: pages),
              NowPlayingBar(app: app),
            ]),
          ),
        ]),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const _Logo(expanded: true),
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
      ),
      body: Column(children: [
        Expanded(child: pages),
        NowPlayingBar(app: app, floating: true),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
                icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
        ],
      ),
    );
  }
}

/// Záložku postaví až při prvním otevření, pak ji nechá žít.
class _KeepBuilt extends StatefulWidget {
  const _KeepBuilt({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  State<_KeepBuilt> createState() => _KeepBuiltState();
}

class _KeepBuiltState extends State<_KeepBuilt> {
  bool _built = false;

  @override
  Widget build(BuildContext context) {
    if (widget.visible) _built = true;
    return _built ? widget.child : const SizedBox.shrink();
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mark = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.tertiary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(Icons.graphic_eq, color: scheme.onPrimary, size: 20),
    );
    if (!expanded) return mark;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      mark,
      const SizedBox(width: 10),
      Text('Musicore',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5)),
    ]);
  }
}
