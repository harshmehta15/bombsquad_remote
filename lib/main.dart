import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/scan_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load saved preferences
  final prefs = await SharedPreferences.getInstance();

  // Landscape lock
  final landscapeLock = prefs.getBool('landscapeLock') ?? true;
  if (landscapeLock) {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  } else {
    SystemChrome.setPreferredOrientations([]);
  }

  runApp(const BombSquadRemoteApp());
}

class BombSquadRemoteApp extends StatelessWidget {
  const BombSquadRemoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BombSquad Remote',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF6C63FF),
        scaffoldBackgroundColor: const Color(0xFF0A0A1A),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const ScanScreen(),
    );
  }
}
