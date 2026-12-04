import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/project.dart';
import '../providers/studio_provider.dart';
import '../services/trigger_engine.dart';
import '../services/platform_bridge.dart';
import '../widgets/scene_view.dart';
import '../widgets/controls.dart';
import 'rule_screen.dart';
import 'preview_screen.dart';
import 'export_screen.dart';

class EditorScreen extends StatefulWidget {
  final WallProject project;
  const EditorScreen({super.key, required this.project});
  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late WallProject p;
  late TriggerEngine engine;
  late DeviceInputs inputs;
  late Ticker ticker;
  String? selected;
  bool test = false, dirty = false, saving = false;
  String? saveError;
  int panel = 0;
  Duration last = Duration.zero;
  Timer? autosave;
  int revision = 0;
  Future<void>? pendingSave;
  final List<WallProject> history = [];
  WallLayer? get layer => p.layers.where((l) => l.id == selected).firstOrNull;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    p = widget.project;
    selected = p.layers.lastOrNull?.id;
    _engine();
    final targetFps = context.read<StudioProvider>().fps;
    ticker = createTicker((t) {
      if ((t - last).inMicroseconds >= 1000000 / targetFps) {
        engine.tick((t - last).inMicroseconds / 1e6);
        last = t;
      }
    })..start();
  }

  void _engine() {
    engine = TriggerEngine(p, effect: (a) => inputs.effect(a));
    inputs = DeviceInputs(engine)..start();
  }

  void change(VoidCallback update) {
    history.add(p.snapshot());
    if (history.length > 40) history.removeAt(0);
    update();
    revision++;
    engine.sync();
    setState(() => dirty = true);
    autosave?.cancel();
    autosave = Timer(const Duration(milliseconds: 800), save);
  }

  Future<void> save() async {
    if (saving) {
      await pendingSave;
      if (dirty && mounted) await save();
      return;
    }
    if (!dirty) return;
    final completion = Completer<void>();
    pendingSave = completion.future;
    saving = true;
    final snapshot = p.snapshot();
    final savingRevision = revision;
    try {
      await context.read<StudioProvider>().save(snapshot);
      if (mounted) {
        setState(() {
          dirty = revision != savingRevision;
          saveError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => saveError = e.toString());
    } finally {
      saving = false;
      completion.complete();
    }
  }

  Future<void> leave() async {
    autosave?.cancel();
    await save();
    if (!mounted) return;
    if (saveError != null) {
      notice(context, 'Could not save: $saveError');
      return;
    }
    Navigator.pop(context);
  }

  void undo() {
    if (history.isEmpty) return;
    inputs.dispose();
    engine.dispose();
    setState(() {
      p = history.removeLast();
      _engine();
      dirty = true;
      revision++;
    });
    autosave?.cancel();
    autosave = Timer(const Duration(milliseconds: 800), save);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    inputs.pause(state != AppLifecycleState.resumed);
    if (state != AppLifecycleState.resumed) save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    autosave?.cancel();
    ticker.dispose();
    inputs.dispose();
    engine.dispose();
    super.dispose();
  }

  Future<void> addLayer() async {
    final kind = await showModalBottomSheet<LayerKind>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            for (final k in LayerKind.values)
              ListTile(
                leading: Icon(icon(k)),
                title: Text(label(k)),
                onTap: () => Navigator.pop(ctx, k),
              ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    final l = WallLayer(
      name: '${label(kind)} ${p.layers.length + 1}',
      kind: kind,
      text: kind == LayerKind.sticker ? '✦' : 'YOUR TEXT',
    );
    if (kind == LayerKind.image || kind == LayerKind.video) {
      final source = await sourceMenu(video: kind == LayerKind.video);
      if (source == null) return;
      l.source = source;
    }
    if (mounted) {
      change(() {
        p.layers.add(l);
        selected = l.id;
        panel = 1;
      });
    }
  }

  IconData icon(LayerKind k) => [
    Icons.image_outlined,
    Icons.text_fields,
    Icons.crop_square,
    Icons.emoji_emotions_outlined,
    Icons.auto_awesome,
    Icons.movie_outlined,
  ][k.index];
  Future<String?> sourceMenu({bool video = false}) async {
    final storage = context.read<StudioProvider>().storage;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!video) ...[
              for (final entry in ['Gallery', 'Camera', 'URL'])
                ListTile(
                  title: Text(entry),
                  onTap: () => Navigator.pop(ctx, entry),
                ),
            ],
            ListTile(
              title: Text(video ? 'Choose MP4' : 'Files'),
              onTap: () => Navigator.pop(ctx, 'Files'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return null;
    if (choice == 'URL') {
      final url = await askText(
        context,
        'Import from HTTPS URL',
        hint: 'https://example.com/image.png',
      );
      return url == null || url.isEmpty ? null : await storage.download(url);
    }
    if (choice == 'Gallery') return storage.pickImage(ImageSource.gallery);
    if (choice == 'Camera') {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Use your camera'),
          content: const Text(
            'Take a photo to add it to this project. Android may ask for camera access. You can choose Gallery if access is denied.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (proceed != true) return null;
      return storage.pickImage(ImageSource.camera);
    }
    return storage.pickFile(video: video);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) leave();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Save and back',
          onPressed: leave,
          icon: const Icon(Icons.arrow_back),
        ),
        title: InkWell(
          onTap: () => guarded(context, () async {
            final name = await askText(
              context,
              'Project name',
              initial: p.name,
            );
            if (name != null && name.isNotEmpty) change(() => p.name = name);
          }),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.name,
                style: const TextStyle(fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                saveError != null
                    ? 'Save failed • tap export to retry'
                    : dirty
                    ? 'Saving changes…'
                    : 'Saved on device',
                style: TextStyle(
                  fontSize: 10,
                  color: saveError != null ? Colors.orange : Colors.grey,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Undo',
            onPressed: history.isEmpty ? null : undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Export and apply',
            onPressed: () => guarded(context, () async {
              await save();
              if (!context.mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ExportScreen(project: p.snapshot()),
                ),
              );
            }),
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 5,
            child: Container(
              color: const Color(0xff090a0e),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: AspectRatio(
                      aspectRatio: 9 / 19.5,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SceneView(
                          engine: engine,
                          editing: !test,
                          selected: selected,
                          onSelect: (id) => setState(() => selected = id),
                          onDrag: (l, dx, dy) => change(() {
                            l.x = (l.x + dx).clamp(-1, 2);
                            l.y = (l.y + dy).clamp(-1, 2);
                          }),
                        ),
                      ),
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: '${test ? 'Edit' : 'Interact'} with scene',
                        onPressed: () => setState(() => test = !test),
                        icon: Icon(
                          test ? Icons.touch_app : Icons.open_with,
                          color: test ? const Color(0xffc1ff72) : Colors.grey,
                        ),
                      ),
                      Text(
                        test ? 'TEST' : 'EDIT',
                        style: const TextStyle(fontSize: 9),
                      ),
                      const SizedBox(height: 18),
                      IconButton(
                        tooltip: 'Full-screen device test',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PreviewScreen(project: p.snapshot()),
                          ),
                        ),
                        icon: const Icon(Icons.fullscreen),
                      ),
                      IconButton(
                        tooltip: 'Reset preview',
                        onPressed: engine.reset,
                        icon: const Icon(Icons.restart_alt),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Expanded(
                    child: TextButton(
                      onPressed: () => setState(() => panel = i),
                      style: TextButton.styleFrom(
                        foregroundColor: panel == i
                            ? const Color(0xffc1ff72)
                            : Colors.grey,
                      ),
                      child: Text(
                        ['LAYERS', 'PROPERTIES', 'TRIGGERS'][i],
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: .5,
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Add layer',
                  onPressed: () => guarded(context, addLayer),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            flex: 4,
            child: panel == 0
                ? layers()
                : panel == 1
                ? properties()
                : rules(),
          ),
        ],
      ),
    ),
  );
  Widget layers() => ReorderableListView.builder(
    padding: const EdgeInsets.all(10),
    itemCount: p.layers.length,
    onReorder: (oldIndex, newIndex) => change(() {
      if (newIndex > oldIndex) newIndex--;
      final reversed = p.layers.reversed.toList();
      final l = reversed.removeAt(oldIndex);
      reversed.insert(newIndex, l);
      p.layers = reversed.reversed.toList();
    }),
    itemBuilder: (ctx, i) {
      final l = p.layers.reversed.elementAt(i);
      return Card(
        key: ValueKey(l.id),
        color: selected == l.id ? const Color(0xff2b3330) : null,
        child: ListTile(
          dense: true,
          leading: Icon(icon(l.kind), size: 20),
          title: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(label(l.kind), style: const TextStyle(fontSize: 10)),
          onTap: () => setState(() => selected = l.id),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Visibility',
                onPressed: () => change(() => l.visible = !l.visible),
                icon: Icon(
                  l.visible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
              ),
              IconButton(
                tooltip: 'Lock',
                onPressed: () => change(() => l.locked = !l.locked),
                icon: Icon(l.locked ? Icons.lock : Icons.lock_open, size: 18),
              ),
              const Icon(Icons.drag_handle, size: 16),
            ],
          ),
        ),
      );
    },
  );
  Widget properties() {
    final l = layer;
    if (l == null) {
      return const Center(child: Text('Select a layer or add your first one.'));
    }
    Widget slider(
      String title,
      double value,
      void Function(double) set, {
      double min = 0,
      double max = 1,
    }) => LiveSlider(
      title,
      value,
      (v) => change(() => set(v)),
      min: min,
      max: max,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: 'Rename',
              onPressed: () => guarded(context, () async {
                final name = await askText(
                  context,
                  'Layer name',
                  initial: l.name,
                );
                if (name != null && name.isNotEmpty) {
                  change(() => l.name = name);
                }
              }),
              icon: const Icon(Icons.edit, size: 18),
            ),
            IconButton(
              tooltip: 'Duplicate layer',
              onPressed: () => change(() {
                final c = l.copy()..name = '${l.name} copy';
                p.layers.insert(p.layers.indexOf(l) + 1, c);
                selected = c.id;
              }),
              icon: const Icon(Icons.copy, size: 18),
            ),
            IconButton(
              tooltip: 'Delete layer',
              onPressed: () => change(() {
                p.layers.remove(l);
                p.rules.removeWhere(
                  (r) => r.layer == l.id && r.area == TriggerArea.layer,
                );
                for (final r in p.rules) {
                  r.actions.removeWhere(
                    (a) => a.target == l.id || a.other == l.id,
                  );
                }
                selected = p.layers.lastOrNull?.id;
              }),
              icon: const Icon(Icons.delete_outline, size: 18),
            ),
          ],
        ),
        if (l.kind == LayerKind.image || l.kind == LayerKind.video)
          OutlinedButton.icon(
            onPressed: () => guarded(context, () async {
              final path = await sourceMenu(video: l.kind == LayerKind.video);
              if (path != null) change(() => l.source = path);
            }),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Replace media'),
          ),
        if (l.kind == LayerKind.text || l.kind == LayerKind.sticker)
          OutlinedButton(
            onPressed: () => guarded(context, () async {
              final t = await askText(
                context,
                'Text or emoji',
                initial: l.text,
              );
              if (t != null) change(() => l.text = t);
            }),
            child: const Text('Edit text / sticker'),
          ),
        colorPicker(l.color, (v) => change(() => l.color = v)),
        const SizedBox(height: 10),
        slider('Opacity', l.opacity, (v) => l.opacity = v),
        slider('Scale', l.scale, (v) => l.scale = v, min: .05, max: 5),
        slider(
          'Rotation',
          l.rotation,
          (v) => l.rotation = v,
          min: -180,
          max: 180,
        ),
        slider('X position', l.x, (v) => l.x = v, min: -1, max: 2),
        slider('Y position', l.y, (v) => l.y = v, min: -1, max: 2),
        slider('Width', l.width, (v) => l.width = v, min: .02, max: 2),
        slider('Height', l.height, (v) => l.height = v, min: .02, max: 2),
        Choice(
          title: 'Crop / shape',
          value: l.fit,
          values: const ['fill', 'fit', 'stretch', 'circle', 'rounded'],
          text: (v) => v,
          onChanged: (v) => change(() => l.fit = v),
        ),
        Choice(
          title: 'Blend mode',
          value: l.blend,
          values: const [
            'srcOver',
            'multiply',
            'screen',
            'overlay',
            'plus',
            'difference',
          ],
          text: (v) => v,
          onChanged: (v) => change(() => l.blend = v),
        ),
        slider('Blur', l.blur, (v) => l.blur = v, max: 30),
        slider(
          'Brightness',
          l.brightness,
          (v) => l.brightness = v,
          min: -1,
          max: 1,
        ),
        slider('Contrast', l.contrast, (v) => l.contrast = v, max: 3),
        slider('Saturation', l.saturation, (v) => l.saturation = v, max: 3),
        slider('Hue', l.hue, (v) => l.hue = v, min: -180, max: 180),
        slider('Grayscale', l.grayscale, (v) => l.grayscale = v),
        slider('Sepia', l.sepia, (v) => l.sepia = v),
        slider('Glow', l.glow, (v) => l.glow = v, max: 30),
        slider('Vignette', l.vignette, (v) => l.vignette = v),
        slider('Depth', l.depth, (v) => l.depth = v, max: 100),
        Choice(
          title: 'Mask',
          value: l.mask,
          values: const ['none', 'fade', 'gradient'],
          text: (v) => v,
          onChanged: (v) => change(() => l.mask = v),
        ),
        if (l.kind == LayerKind.particle)
          Choice(
            title: 'Particle style',
            value: l.particleStyle,
            values: const ['stars', 'sparks', 'fire', 'smoke'],
            text: (v) => v,
            onChanged: (v) => change(() => l.particleStyle = v),
          ),
        if (l.kind == LayerKind.image)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Background remover • PNG cutout'),
            subtitle: const Text(
              'Preserve PNG/WebP transparency. Turn off to add a solid backdrop. Opaque images need a prepared cutout; no AI segmentation is performed.',
            ),
            value: l.transparent,
            onChanged: (v) => change(() => l.transparent = v),
          ),
        const Divider(),
        const Text('SCENE BACKGROUND'),
        const SizedBox(height: 10),
        colorPicker(p.background, (v) => change(() => p.background = v)),
        const SizedBox(height: 10),
        colorPicker(p.backgroundEnd, (v) => change(() => p.backgroundEnd = v)),
      ],
    );
  }

  Future<void> editRule(WallRule? r) async {
    final draft = r == null
        ? WallRule(
            layer: selected ?? '',
            actions: [
              WallAction(kind: ActionKind.toggle, target: selected ?? ''),
            ],
          )
        : WallRule.fromJson(r.toJson());
    final result = await Navigator.push<WallRule>(
      context,
      MaterialPageRoute(
        builder: (_) => RuleScreen(project: p, rule: draft),
      ),
    );
    if (result != null && mounted) {
      change(() {
        final i = p.rules.indexWhere((r) => r.id == result.id);
        if (i < 0) {
          p.rules.add(result);
        } else {
          p.rules[i] = result;
        }
      });
    }
  }

  Widget rules() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      FilledButton.icon(
        onPressed: () => editRule(null),
        icon: const Icon(Icons.bolt),
        label: const Text('Add trigger + action chain'),
      ),
      const SizedBox(height: 10),
      for (final r in p.rules)
        Card(
          child: ListTile(
            onTap: () => editRule(r),
            leading: Switch(
              value: r.enabled,
              onChanged: (v) => change(() => r.enabled = v),
            ),
            title: Text(label(r.trigger)),
            subtitle: Text(
              '${label(r.area)} • ${r.actions.map((a) => label(a.kind)).join(' + ')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: 'Delete rule',
              onPressed: () => change(() => p.rules.remove(r)),
              icon: const Icon(Icons.close),
            ),
          ),
        ),
    ],
  );
}
