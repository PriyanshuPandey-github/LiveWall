import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import '../providers/studio_provider.dart';
import '../models/project.dart';
import '../services/platform_bridge.dart';
import '../services/trigger_engine.dart';
import '../widgets/scene_view.dart';

class PreviewScreen extends StatefulWidget {
  final WallProject project;
  const PreviewScreen({super.key, required this.project});
  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TriggerEngine engine;
  late DeviceInputs inputs;
  late Ticker ticker;
  Duration last = Duration.zero;
  double fps = 0;
  bool debug = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = TriggerEngine(widget.project, effect: (a) => inputs.effect(a));
    inputs = DeviceInputs(engine)..start();
    final targetFps = context.read<StudioProvider>().fps;
    ticker = createTicker((t) {
      final dt = (t - last).inMicroseconds / 1e6;
      if (dt >= 1 / targetFps) {
        fps = fps * .9 + (1 / dt) * .1;
        engine.tick(dt);
        last = t;
      }
    })..start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) =>
      inputs.pause(s != AppLifecycleState.resumed);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    inputs.dispose();
    engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        Positioned.fill(child: SceneView(engine: engine)),
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Exit test',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Reset test',
                    onPressed: engine.reset,
                    icon: const Icon(Icons.restart_alt),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'FPS and trigger log',
                    onPressed: () => setState(() => debug = !debug),
                    icon: const Icon(Icons.bug_report_outlined),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (debug)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .82),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AnimatedBuilder(
                  animation: engine,
                  builder: (ctx, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${fps.toStringAsFixed(0)} FPS',
                            style: const TextStyle(
                              color: Color(0xffc1ff72),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'DEVICE TEST',
                            style: TextStyle(fontSize: 10, letterSpacing: 2),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 70,
                        child: ListView(
                          children: engine.log
                              .take(6)
                              .map(
                                (line) => Text(
                                  line,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      DropdownButton<TriggerKind>(
                        isExpanded: true,
                        hint: const Text('Simulate event (no sensor needed)'),
                        items: TriggerKind.values
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(label(t)),
                              ),
                            )
                            .toList(),
                        onChanged: (t) {
                          if (t == null) return;
                          if (t.name.startsWith('tilt')) {
                            engine.tilt(
                              t == TriggerKind.tiltLeft
                                  ? -1
                                  : t == TriggerKind.tiltRight
                                  ? 1
                                  : 0,
                              t == TriggerKind.tiltUp
                                  ? -1
                                  : t == TriggerKind.tiltDown
                                  ? 1
                                  : 0,
                            );
                          }
                          engine.fire(t);
                        },
                      ),
                      Slider(
                        value: (engine.scroll + .5).clamp(0, 1),
                        onChanged: engine.offset,
                      ),
                      const Text(
                        'Home-screen scroll simulation',
                        style: TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
