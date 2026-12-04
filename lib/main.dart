import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'models/project.dart';
import 'providers/studio_provider.dart';
import 'services/storage_service.dart';
import 'services/platform_bridge.dart';
import 'services/presets.dart';
import 'widgets/scene_player.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final storage = StorageService();
    await storage.init();
    final studio = StudioProvider(storage);
    await studio.seed();
    runApp(
      ChangeNotifierProvider.value(value: studio, child: const StudioApp()),
    );
  } catch (e) {
    runApp(
      MaterialApp(
        theme: studioTheme,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Unable to open local projects. Restart the app.\n$e',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final studioTheme = ThemeData(
  brightness: Brightness.dark,
  useMaterial3: true,
  scaffoldBackgroundColor: const Color(0xff0d0e12),
  colorScheme: const ColorScheme.dark(
    primary: Color(0xffc1ff72),
    secondary: Color(0xffb3a0ff),
    surface: Color(0xff191b23),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Color(0xff0d0e12),
    elevation: 0,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: const Color(0xff22242e),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  ),
  sliderTheme: const SliderThemeData(trackHeight: 3),
  cardTheme: CardThemeData(
    color: const Color(0xff191b23),
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
  ),
);

class StudioApp extends StatelessWidget {
  const StudioApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LIVEWALL STUDIO',
    debugShowCheckedModeBanner: false,
    theme: studioTheme,
    home: const HomeScreen(),
  );
}

@pragma('vm:entry-point')
Future<void> wallpaperMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final json = await PlatformBridge.channel.invokeMethod<String>('loadActive');
  final project = json == null
      ? preset('Gear Shift')
      : WallProject.fromJson(jsonDecode(json) as Map);
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: studioTheme,
      home: Scaffold(body: WallpaperHost(project: project)),
    ),
  );
}
