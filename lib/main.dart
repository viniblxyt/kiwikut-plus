import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/storage.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  Store.purgeOldTrash();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const KiwiKutApp());
}

class KiwiKutApp extends StatefulWidget {
  const KiwiKutApp({super.key});

  @override
  State<KiwiKutApp> createState() => _KiwiKutAppState();
}

class _KiwiKutAppState extends State<KiwiKutApp> {
  late ThemeMode _mode = switch (Store.setting<String>('theme', 'system')) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void _setMode(ThemeMode m) {
    setState(() => _mode = m);
    Store.setSetting('theme', m.name);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KiwiKut+',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: _mode,
      home: HomeScreen(themeMode: _mode, onThemeMode: _setMode),
    );
  }
}
