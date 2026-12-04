import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/project.dart';
import '../providers/studio_provider.dart';
import '../widgets/controls.dart';

class RuleScreen extends StatefulWidget {
  final WallProject project;
  final WallRule rule;
  const RuleScreen({super.key, required this.project, required this.rule});
  @override
  State<RuleScreen> createState() => _RuleScreenState();
}

class _RuleScreenState extends State<RuleScreen> {
  WallRule get r => widget.rule;
  bool global(ActionKind k) => [
    ActionKind.particles,
    ActionKind.background,
    ActionKind.vibrate,
    ActionKind.sound,
  ].contains(k);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Interaction recipe'),
      actions: [
        TextButton(
          onPressed: () {
            if (r.actions.isEmpty) {
              notice(context, 'Add at least one action');
              return;
            }
            if (r.area == TriggerArea.layer && r.layer.isEmpty) {
              notice(context, 'Choose a trigger layer');
              return;
            }
            if (r.actions.any(
              (a) =>
                  (!global(a.kind) && a.target.isEmpty) ||
                  ([
                        ActionKind.toggle,
                        ActionKind.switchImage,
                      ].contains(a.kind) &&
                      (a.other.isEmpty || a.other == a.target)) ||
                  (a.kind == ActionKind.sound && a.value == 'stars'),
            )) {
              notice(
                context,
                'Choose action targets, distinct transformation partners, and sound files.',
              );
              return;
            }
            Navigator.pop(context, r);
          },
          child: const Text('Save'),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'WHEN THIS HAPPENS',
          style: TextStyle(letterSpacing: 2, fontSize: 11, color: Colors.grey),
        ),
        const SizedBox(height: 10),
        Choice(
          title: 'Trigger',
          value: r.trigger,
          values: TriggerKind.values,
          text: label,
          onChanged: (v) => setState(() => r.trigger = v),
        ),
        Choice(
          title: 'Trigger area',
          value: r.area,
          values: TriggerArea.values,
          text: label,
          onChanged: (v) => setState(() => r.area = v),
        ),
        if (r.area == TriggerArea.layer)
          layerPicker(
            'Trigger layer',
            r.layer,
            (v) => setState(() => r.layer = v),
          ),
        LiveSlider(
          'Sensitivity',
          r.sensitivity,
          (v) => setState(() => r.sensitivity = v),
        ),
        if (r.trigger == TriggerKind.interval)
          LiveSlider(
            'Every seconds',
            r.seconds,
            (v) => setState(() => r.seconds = v),
            min: .2,
            max: 120,
          ),
        if (r.area == TriggerArea.zone) ...[
          LiveSlider(
            'Zone left',
            r.zoneX,
            (v) => setState(() => r.zoneX = v),
            max: 1 - r.zoneW,
          ),
          LiveSlider(
            'Zone top',
            r.zoneY,
            (v) => setState(() => r.zoneY = v),
            max: 1 - r.zoneH,
          ),
          LiveSlider(
            'Zone width',
            r.zoneW,
            (v) => setState(() => r.zoneW = v),
            min: .05,
            max: 1 - r.zoneX,
          ),
          LiveSlider(
            'Zone height',
            r.zoneH,
            (v) => setState(() => r.zoneH = v),
            min: .05,
            max: 1 - r.zoneY,
          ),
        ],
        const SizedBox(height: 20),
        const Text(
          'DO THESE TOGETHER',
          style: TextStyle(letterSpacing: 2, fontSize: 11, color: Colors.grey),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Actions start in order on the same event. Their animations run together. Use Interval for repeating recipes.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        for (var i = 0; i < r.actions.length; i++) actionCard(r.actions[i], i),
        OutlinedButton.icon(
          onPressed: () => setState(
            () => r.actions.add(
              WallAction(target: widget.project.layers.firstOrNull?.id ?? ''),
            ),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Add action'),
        ),
        const SizedBox(height: 15),
        const Text(
          'Music beat detection is not included. Android home-screen scrolling and unlock events depend on the launcher. All listed events can be simulated in device test mode.',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    ),
  );
  Widget layerPicker(String title, String id, ValueChanged<String> set) =>
      Choice(
        title: title,
        value: id,
        values: ['', ...widget.project.layers.map((l) => l.id)],
        text: (v) => v.isEmpty
            ? 'Choose layer'
            : widget.project.layers.firstWhere((l) => l.id == v).name,
        onChanged: set,
      );
  Widget actionCard(WallAction a, int i) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'ACTION ${i + 1}',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Move action up',
                onPressed: i == 0
                    ? null
                    : () => setState(() {
                        r.actions.removeAt(i);
                        r.actions.insert(i - 1, a);
                      }),
                icon: const Icon(Icons.arrow_upward, size: 18),
              ),
              IconButton(
                tooltip: 'Remove action',
                onPressed: () => setState(() => r.actions.remove(a)),
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
          Choice(
            title: 'Action',
            value: a.kind,
            values: ActionKind.values,
            text: label,
            onChanged: (v) => setState(() => a.kind = v),
          ),
          if (!global(a.kind))
            layerPicker(
              'Target layer',
              a.target,
              (v) => setState(() => a.target = v),
            ),
          if (a.kind == ActionKind.toggle || a.kind == ActionKind.switchImage)
            layerPicker(
              'Partner layer',
              a.other,
              (v) => setState(() => a.other = v),
            ),
          LiveSlider(
            'Duration (s)',
            a.duration,
            (v) => setState(() => a.duration = v),
            min: .1,
            max: 2,
          ),
          if ([
            ActionKind.zoomIn,
            ActionKind.zoomOut,
            ActionKind.rotate,
            ActionKind.pulse,
          ].contains(a.kind))
            LiveSlider(
              'Amount',
              a.amount,
              (v) => setState(() => a.amount = v),
              min: .1,
              max: 3,
            ),
          if (a.kind == ActionKind.move || a.kind == ActionKind.parallax) ...[
            LiveSlider(
              'X distance',
              a.dx,
              (v) => setState(() => a.dx = v),
              min: -1,
              max: 1,
            ),
            LiveSlider(
              'Y distance',
              a.dy,
              (v) => setState(() => a.dy = v),
              min: -1,
              max: 1,
            ),
          ],
          if (a.kind == ActionKind.particles)
            Choice(
              title: 'Particle style',
              value: ['stars', 'sparks', 'fire', 'smoke'].contains(a.value)
                  ? a.value
                  : 'stars',
              values: const ['stars', 'sparks', 'fire', 'smoke'],
              text: (v) => v,
              onChanged: (v) => setState(() => a.value = v),
            ),
          if (a.kind == ActionKind.background)
            OutlinedButton(
              onPressed: () => guarded(context, () async {
                final v = await askText(
                  context,
                  'Gradient hex colors',
                  initial: a.value == 'stars' ? '101125,29183f' : a.value,
                  hint: '101125,29183f',
                );
                if (v != null) {
                  if (!RegExp(
                    r'^[0-9a-fA-F]{6}(,[0-9a-fA-F]{6})?$',
                  ).hasMatch(v)) {
                    if (mounted) {
                      notice(context, 'Use one or two 6-digit hex colors');
                    }
                    return;
                  }
                  setState(() => a.value = v);
                }
              }),
              child: const Text('Choose background hex colors'),
            ),
          if (a.kind == ActionKind.sound)
            OutlinedButton.icon(
              onPressed: () => guarded(context, () async {
                final path = await context
                    .read<StudioProvider>()
                    .storage
                    .pickFile(audio: true);
                if (path != null) setState(() => a.value = path);
              }),
              icon: const Icon(Icons.audio_file),
              label: Text(
                a.value == 'stars' ? 'Choose sound file' : 'Sound selected',
              ),
            ),
        ],
      ),
    ),
  );
}
