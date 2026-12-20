import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'services/app_services.dart';
import 'services/media_notification.dart';
import 'services/settings.dart';
import 'ui/home_page.dart';
import 'ui/welcome_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final settings = await Settings.load();
  final app = AppServices.create(settings);
  await MusicoreAudioHandler.initIfSupported(app);
  app.library.init();
  final support = await getApplicationSupportDirectory();
  await app.playlists.load(File(p.join(support.path, 'playlists.json')));
  await app.mix.load(File(p.join(support.path, 'mix.json')));
  await app.dislikes.load(File(p.join(support.path, 'dislikes.json')));
  // Kvůli úvodní stránce potřebujeme vědět, jestli je uživatel přihlášený.
  await app.sync.init().timeout(const Duration(seconds: 4), onTimeout: () {});
  if (!app.settings.onboarded && app.sync.user != null) {
    await app.settings.setOnboarded();
  }
  runApp(MusicoreApp(app: app));
}

class MusicoreApp extends StatelessWidget {
  const MusicoreApp({super.key, required this.app});

  final AppServices app;

  static ThemeData _theme(Brightness b) {
    var scheme = ColorScheme.fromSeed(
        seedColor: const Color(0xFF7C4DFF), brightness: b);
    if (b == Brightness.dark) {
      // AMOLED: čistě černé pozadí, povrchy jen lehce nad černou,
      // aby karty, lišty a dialogy zůstaly rozlišitelné.
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceDim: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF0B0B0D),
        surfaceContainer: const Color(0xFF121215),
        surfaceContainerHigh: const Color(0xFF1A1A1E),
        surfaceContainerHighest: const Color(0xFF232328),
        surfaceBright: const Color(0xFF2A2A30),
      );
    }
    final rounded12 =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      listTileTheme: ListTileThemeData(shape: rounded12),
      dialogTheme: DialogThemeData(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
      ),
      tabBarTheme: const TabBarThemeData(dividerHeight: 0),
      sliderTheme: const SliderThemeData(trackHeight: 3),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Musicore',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: app.settings.onboarded
          ? HomePage(app: app)
          : WelcomePage(app: app),
    );
  }
}
