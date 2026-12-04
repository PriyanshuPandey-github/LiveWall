import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/project.dart';
import '../services/trigger_engine.dart';
import '../services/platform_bridge.dart';
import 'scene_view.dart';

class ScenePlayer extends StatefulWidget {
  final WallProject project;
  final bool interactive;
  const ScenePlayer({
    super.key,
    required this.project,
    this.interactive = false,
  });
  @override
  State<ScenePlayer> createState() => _ScenePlayerState();
}

class _ScenePlayerState extends State<ScenePlayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TriggerEngine engine;
  late Ticker ticker;
  Duration last = Duration.zero;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = TriggerEngine(widget.project);
    ticker = createTicker((t) {
      if (t - last >= const Duration(milliseconds: 50)) {
        engine.tick((t - last).inMicroseconds / 1e6);
        last = t;
      }
    })..start();
  }

  @override
  void didUpdateWidget(covariant ScenePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project != widget.project) {
      engine.dispose();
      engine = TriggerEngine(widget.project);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    engine.running = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SceneView(engine: engine, interactive: widget.interactive);
}

class WallpaperHost extends StatefulWidget {
  final WallProject project;
  const WallpaperHost({super.key, required this.project});
  @override
  State<WallpaperHost> createState() => _WallpaperHostState();
}

class _WallpaperHostState extends State<WallpaperHost>
    with SingleTickerProviderStateMixin {
  late TriggerEngine engine;
  late DeviceInputs inputs;
  late Ticker ticker;
  Duration last = Duration.zero;
  int fps = 30;
  @override
  void initState() {
    super.initState();
    engine = TriggerEngine(widget.project, effect: (a) => inputs.effect(a));
    inputs = DeviceInputs(engine)
      ..start(
        nativeWallpaper: true,
        onNative: (m) {
          if (m['type'] == 'touch') {
            engine.pointer(
              m['phase'] as String,
              (m['x'] as num).toDouble(),
              (m['y'] as num).toDouble(),
            );
          }
          if (m['type'] == 'offset') engine.offset((m['x'] as num).toDouble());
          if (m['type'] == 'project') {
            engine.project = WallProject.fromJson(
              jsonDecode(m['project'] as String) as Map,
            );
            engine.reset();
          }
          if (m['type'] == 'config') fps = (m['fps'] as num?)?.toInt() ?? 30;
        },
      );
    ticker = createTicker((t) {
      if ((t - last).inMicroseconds >= 1000000 / fps) {
        engine.tick((t - last).inMicroseconds / 1e6);
        last = t;
      }
    })..start();
  }

  @override
  void dispose() {
    ticker.dispose();
    inputs.dispose();
    engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SceneView(engine: engine, interactive: false);
}
