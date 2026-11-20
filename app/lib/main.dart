import 'package:flutter/material.dart';

import 'src/home_screen.dart';

void main() => runApp(const ScreenshotSyncApp());

class ScreenshotSyncApp extends StatelessWidget {
  const ScreenshotSyncApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Screenshot Sync',
        theme: ThemeData(colorSchemeSeed: Colors.indigo),
        home: const HomeScreen(),
      );
}
