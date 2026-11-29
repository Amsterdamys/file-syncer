import 'package:flutter/material.dart';

import 'home_screen.dart';

/// Starts the app on the phone.
void phoneMain() => runApp(const PhoneApp());

class PhoneApp extends StatelessWidget {
  const PhoneApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'File Syncer',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    home: const HomeScreen(),
  );
}
