import 'package:material_ui/material_ui.dart';

import '../models/track.dart';
import '../services/app_services.dart';
import 'track_list.dart';

/// Knihovna: skladby, interpreti a žánry pod jednou záložkou.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.app});

  final AppServices app;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  String _query = '';

  AppServices get app => widget.app;

  void _play(List<Track> list, int index) => app.player.playQueue(list, index);

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.library_music_outlined,
                size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              app.library.scanning
                  ? 'Načítám knihovnu…'
                  : 'Zatím tu nic není.\nNajdi hudbu v Objevovat, nebo ji nahraj do složky:\n${app.settings.musicDir}',
              textAlign: TextAlign.center,
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app.library,
      builder: (context, _) {
        final library = app.library.library;
        final list = library.search(_query);
        return DefaultTabController(
          length: 3,
          child: Column(children: [
            const TabBar(tabs: [
              Tab(text: 'Skladby'),
              Tab(text: 'Interpreti'),
              Tab(text: 'Žánry'),
            ]),
            if (app.library.scanning) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: TabBarView(children: [
                Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: SearchBar(
                      leading: const Icon(Icons.search),
                      hintText: 'Hledat ve stažené hudbě',
                      elevation: const WidgetStatePropertyAll(0),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  Expanded(
                    child: list.isEmpty
                        ? _empty()
                        : TrackList(
                            tracks: list,
                            app: app,
                            onPlay: (i) => _play(list, i)),
                  ),
                ]),
                GroupList(
                    groups: library.byArtist,
                    icon: Icons.person,
                    app: app,
                    onPlay: _play),
                GroupList(
                    groups: library.byGenre,
                    icon: Icons.category,
                    app: app,
                    onPlay: _play),
              ]),
            ),
          ]),
        );
      },
    );
  }
}
