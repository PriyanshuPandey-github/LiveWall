import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../models/project.dart';
import '../providers/studio_provider.dart';
import '../services/platform_bridge.dart';
import '../services/trigger_engine.dart';
import '../widgets/scene_view.dart';
import '../widgets/controls.dart';

class ExportScreen extends StatefulWidget {
  final WallProject project;
  const ExportScreen({super.key, required this.project});
  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  bool busy = false, cancel = false;
  double progress = 0;
  String status = '';
  TriggerEngine? recording;
  final boundary = GlobalKey();
  Future<void> job(String message, Future<void> Function() work) async {
    setState(() {
      busy = true;
      status = message;
      cancel = false;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) notice(context, e);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          recording?.dispose();
          recording = null;
        });
      }
    }
  }

  Future<void> apply(String target) async {
    final studio = context.read<StudioProvider>();
    await studio.save(widget.project);
    await PlatformBridge.apply(
      widget.project,
      target,
      saver: studio.saver,
      quality: studio.quality,
    );
    if (mounted) {
      notice(
        context,
        'Confirm in Android’s wallpaper preview. Select the destination Android offers.',
      );
    }
  }

  Future<void> video() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MP4 encoding currently requires Android');
    }
    final path = await PlatformBridge.channel.invokeMethod<String>(
      'startVideo',
      {'width': 360, 'height': 780, 'fps': 30},
    );
    final engine = TriggerEngine(widget.project.snapshot());
    setState(() => recording = engine);
    try {
      for (var i = 0; i < 90; i++) {
        if (cancel) throw StateError('Export cancelled');
        // Reproducible three-second loop: trigger tap at .5s; the last .5s
        // blends the transformed scene back to its initial state.
        if (i == 15) engine.fire(TriggerKind.tap);
        engine.tick(1 / 30);
        if (i >= 75) {
          for (final l in engine.project.layers) {
            final s = engine.state(l);
            final f = (i - 74) / 15;
            s.opacity =
                s.opacity + ((l.visible ? l.opacity : 0) - s.opacity) * f;
            s.scale = s.scale + (l.scale - s.scale) * f;
            s.x = s.x + (l.x - s.x) * f;
            s.y = s.y + (l.y - s.y) * f;
            s.rotation = s.rotation + (l.rotation - s.rotation) * f;
            s.visible = i == 89 ? l.visible : true;
          }
        }
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) throw StateError('Export closed');
        final render =
            boundary.currentContext?.findRenderObject()
                as RenderRepaintBoundary?;
        if (render == null) throw StateError('Export canvas unavailable');
        final image = await render.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        if (data == null) throw StateError('Unable to read frame');
        await PlatformBridge.channel.invokeMethod('videoFrame', {
          'png': data.buffer.asUint8List(),
          'index': i,
        });
        if (mounted) setState(() => progress = (i + 1) / 90);
      }
      await PlatformBridge.channel.invokeMethod('finishVideo');
      if (path != null) await PlatformBridge.share(path, 'video/mp4');
    } catch (_) {
      await PlatformBridge.channel.invokeMethod('cancelVideo');
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Export your scene')),
      body: Stack(
        children: [
          if (recording != null)
            Positioned(
              left: 0,
              top: 0,
              width: 360,
              height: 780,
              child: RepaintBoundary(
                key: boundary,
                child: SceneView(engine: recording!, interactive: false),
              ),
            ),
          Positioned.fill(
            child: Container(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Icon(
                    Icons.wallpaper,
                    size: 52,
                    color: Color(0xffc1ff72),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.project.name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  for (final target in ['Home Screen', 'Lock Screen', 'Both'])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FilledButton.tonalIcon(
                        onPressed: busy
                            ? null
                            : () => job(
                                'Opening Android wallpaper preview',
                                () => apply(target),
                              ),
                        icon: const Icon(Icons.wallpaper),
                        label: Text('Set as $target Wallpaper'),
                      ),
                    ),
                  const Text(
                    'Android controls the final destination picker. Some devices offer Home or Both only. Interactive lock-only wallpaper cannot be forced by an app; choose the supported destination in the system preview.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => job('Encoding a 3-second loop', video),
                    icon: const Icon(Icons.movie_outlined),
                    label: const Text('Export looping MP4'),
                  ),
                  const Text(
                    '360 × 780 • 30 FPS • silent. Records the scene, a tap transformation, and a return transition. Touch and sensor rules become fixed video frames. Video textures depend on the Android GPU capture path.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => job('Bundling your project', () async {
                            final file = await context
                                .read<StudioProvider>()
                                .storage
                                .exportProject(widget.project);
                            await PlatformBridge.share(
                              file.path,
                              'application/octet-stream',
                            );
                          }),
                    icon: const Icon(Icons.folder_zip_outlined),
                    label: const Text('Export .livewall project'),
                  ),
                  const Text(
                    'Includes your layers, rules and original imported media. Import it from the Projects screen on another device.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  if (busy) ...[
                    const SizedBox(height: 24),
                    Text(status),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: recording == null ? null : progress,
                    ),
                    if (recording != null)
                      TextButton(
                        onPressed: () => setState(() => cancel = true),
                        child: const Text('Cancel export'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
