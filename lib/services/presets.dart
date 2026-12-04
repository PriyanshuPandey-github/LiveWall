import '../models/project.dart';

WallProject preset(String name) {
  final bg = WallLayer(
    name: 'Dark city',
    kind: LayerKind.image,
    source: 'builtin:city',
    width: 1,
    height: 1,
    locked: true,
    color: 0xff22253f,
  );
  final normal = WallLayer(
    name: 'Luffy Normal • replace image',
    kind: LayerKind.image,
    source: 'builtin:normal',
    width: .85,
    height: .63,
    y: .59,
    color: 0xffed5a62,
  );
  final gear = WallLayer(
    name: 'Luffy Gear 5 • replace image',
    kind: LayerKind.image,
    source: 'builtin:gear',
    width: .85,
    height: .63,
    y: .59,
    visible: false,
    opacity: 0,
    glow: 18,
    color: 0xfff4edff,
  );
  final title = WallLayer(
    name: 'Caption',
    kind: LayerKind.text,
    text: 'TAP TO\nTRANSFORM',
    y: .18,
    width: .9,
    height: .15,
    color: 0xffeaf2ff,
  );
  final p = WallProject(name: name, layers: [bg, normal, gear, title]);
  WallAction transform() =>
      WallAction(kind: ActionKind.toggle, target: normal.id, other: gear.id);
  p.rules = [
    WallRule(
      trigger: TriggerKind.tap,
      area: TriggerArea.layer,
      layer: normal.id,
      actions: [
        transform(),
        WallAction(kind: ActionKind.particles, value: 'sparks'),
        WallAction(kind: ActionKind.vibrate),
      ],
    ),
    WallRule(
      trigger: TriggerKind.doubleTap,
      actions: [
        WallAction(kind: ActionKind.fadeIn, target: normal.id),
        WallAction(kind: ActionKind.fadeOut, target: gear.id),
      ],
    ),
    WallRule(
      trigger: TriggerKind.tiltLeft,
      actions: [
        WallAction(kind: ActionKind.parallax, target: normal.id),
        WallAction(kind: ActionKind.parallax, target: gear.id),
      ],
    ),
  ];
  if (name == 'Parallax World') {
    title.text = 'A LITTLE\nPERSPECTIVE';
    bg.depth = 5;
    normal.depth = 35;
    gear.depth = 35;
    title.depth = 60;
    p.rules = [
      WallRule(
        trigger: TriggerKind.tiltLeft,
        actions: p.layers
            .map((l) => WallAction(kind: ActionKind.parallax, target: l.id))
            .toList(),
      ),
    ];
  } else if (name == 'Swipe Story') {
    title.text = 'SWIPE INTO\nANOTHER WORLD';
    p.rules = [
      for (final t in [TriggerKind.swipeLeft, TriggerKind.swipeRight])
        WallRule(
          trigger: t,
          actions: [
            transform(),
            WallAction(kind: ActionKind.particles),
          ],
        ),
    ];
  } else if (name == 'Touch Magic') {
    title.text = 'MAKE\nSOME MAGIC';
    p.rules = [
      WallRule(
        actions: [
          WallAction(kind: ActionKind.particles, value: 'stars'),
          WallAction(kind: ActionKind.pulse, target: normal.id),
          WallAction(kind: ActionKind.vibrate),
        ],
      ),
    ];
    p.layers.add(
      WallLayer(
        name: 'Ambient stars',
        kind: LayerKind.particle,
        width: 1,
        height: 1,
      ),
    );
  } else if (name == 'Day/Night') {
    title.text = 'CHASING\nTHE LIGHT';
    p.rules = [
      for (final t in [TriggerKind.morning, TriggerKind.tiltRight])
        WallRule(
          trigger: t,
          actions: [
            WallAction(kind: ActionKind.background, value: '7162e8,ffc78d'),
          ],
        ),
      for (final t in [TriggerKind.night, TriggerKind.tiltLeft])
        WallRule(
          trigger: t,
          actions: [
            WallAction(kind: ActionKind.background, value: '080c21,33254c'),
          ],
        ),
    ];
  }
  return p;
}

const presetNames = [
  'Gear Shift',
  'Parallax World',
  'Swipe Story',
  'Touch Magic',
  'Day/Night',
];
