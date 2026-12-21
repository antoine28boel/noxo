// Noxo TV: the home screen of the TV (Google TV / Android TV).
//
// Built with `flutter build apk -t lib/tv/main_tv.dart` (see
// .github/workflows/build-tv.yml); the Windows companion is lib/main.dart.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' as services;
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen.dart';
import 'tv_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(NoxoTvApp(prefs: prefs));
}

class NoxoTvApp extends StatelessWidget {
  const NoxoTvApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Noxo',
      debugShowCheckedModeBanner: false,
      theme: noxoTvTheme(),
      // OK on the remote presses the focused tile, whatever the TV sends.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(services.LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(services.LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(services.LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
        const SingleActivator(services.LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      home: TvHome(prefs: prefs),
    );
  }
}
