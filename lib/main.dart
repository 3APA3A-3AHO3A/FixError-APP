import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'src/ui/home_page.dart';
import 'src/ui/theme.dart';

void main() => runApp(const FixErrorApp());

class FixErrorApp extends StatelessWidget {
  const FixErrorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FixError',
      debugShowCheckedModeBanner: false,
      theme: Fx.theme(),
      darkTheme: Fx.theme(),
      themeMode: ThemeMode.dark,
      home: Platform.isAndroid ? const HomePage() : const _NotYet(),
    );
  }
}

class _NotYet extends StatelessWidget {
  const _NotYet();
  @override
  Widget build(BuildContext context) => const Scaffold(
      body: Center(child: Text('Версия для этой системы скоро появится.')));
}
