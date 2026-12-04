import 'package:flutter_test/flutter_test.dart';
import 'package:livewall_studio/models/project.dart';
import 'package:livewall_studio/services/presets.dart';
import 'package:livewall_studio/services/trigger_engine.dart';

void advance(TriggerEngine e, double seconds) {
  for (var t = 0.0; t < seconds; t += .02) {
    e.tick(.02);
  }
}

void main() {
  test('project round-trip preserves rules, media and transforms', () {
    final p = preset('Luffy Gear 5 Demo');
    final copy = p.snapshot();
    expect(copy.toJson(), p.toJson());
    expect(identical(copy.layers.first, p.layers.first), false);
    copy.layers.first.name = 'changed';
    expect(p.layers.first.name, 'Dark city');
  });
  test('demo tap fades normal out and transformation in together', () {
    final p = preset('Luffy Gear 5 Demo');
    final effects = <ActionKind>[];
    final e = TriggerEngine(p, effect: (a) => effects.add(a.kind));
    addTearDown(e.dispose);
    e.fire(TriggerKind.tap, x: .5, y: .6);
    advance(e, .4);
    expect(e.state(p.layers[1]).opacity, 0);
    expect(e.state(p.layers[2]).opacity, 1);
    expect(e.state(p.layers[2]).visible, true);
    expect(e.bursts.length, 1);
    expect(effects, [ActionKind.vibrate]);
    e.fire(TriggerKind.tap, x: .5, y: .6);
    advance(e, .4);
    expect(e.state(p.layers[1]).opacity, 1);
    expect(e.state(p.layers[2]).opacity, 0);
    expect(p.layers[1].opacity, 1);
    expect(p.layers[2].visible, false);
  });
  test('double tap restores normal from transformed state', () {
    final p = preset('Gear Shift');
    final e = TriggerEngine(p);
    addTearDown(e.dispose);
    e.fire(TriggerKind.tap, x: .5, y: .6);
    advance(e, .4);
    e.fire(TriggerKind.doubleTap);
    advance(e, .4);
    expect(e.state(p.layers[1]).opacity, 1);
    expect(e.state(p.layers[2]).opacity, 0);
  });
  test('layer and custom zones reject touches outside their footprint', () {
    final l = WallLayer(width: .2, height: .2);
    final r = WallRule(
      area: TriggerArea.layer,
      layer: l.id,
      actions: [WallAction(kind: ActionKind.hide, target: l.id)],
    );
    final p = WallProject(layers: [l], rules: [r]);
    final e = TriggerEngine(p);
    addTearDown(e.dispose);
    e.fire(TriggerKind.tap, x: .1, y: .1);
    expect(e.state(l).visible, true);
    r.area = TriggerArea.zone;
    r.zoneX = .4;
    r.zoneY = .4;
    r.zoneW = .2;
    r.zoneH = .2;
    e.fire(TriggerKind.tap, x: .1, y: .1);
    expect(e.log, isEmpty);
    e.fire(TriggerKind.tap);
    expect(e.state(l).visible, false);
  });
  test('interval fires independently and stops while paused', () {
    final p = WallProject(
      rules: [
        WallRule(
          trigger: TriggerKind.interval,
          seconds: .2,
          actions: [WallAction(kind: ActionKind.particles)],
        ),
      ],
    );
    final e = TriggerEngine(p);
    addTearDown(e.dispose);
    advance(e, .7);
    expect(e.log.length, 3);
    e.running = false;
    advance(e, 2);
    expect(e.log.length, 3);
  });
  test('sensitivity gates sensor triggers and disabled rules do nothing', () {
    final r = WallRule(
      trigger: TriggerKind.shake,
      sensitivity: 0,
      actions: [WallAction(kind: ActionKind.particles)],
    );
    final e = TriggerEngine(WallProject(rules: [r]));
    addTearDown(e.dispose);
    e.fire(TriggerKind.shake, strength: .5);
    expect(e.bursts, isEmpty);
    r.sensitivity = 1;
    e.fire(TriggerKind.shake, strength: .5);
    expect(e.bursts.length, 1);
    advance(e, .4);
    r.enabled = false;
    e.fire(TriggerKind.shake);
    expect(e.bursts.length, 1);
  });
  test('parallax updates continuously at sensor sampling speed', () {
    final l = WallLayer(depth: 20);
    final e = TriggerEngine(
      WallProject(
        layers: [l],
        rules: [
          WallRule(
            trigger: TriggerKind.tiltLeft,
            actions: [WallAction(kind: ActionKind.parallax, target: l.id)],
          ),
        ],
      ),
    );
    addTearDown(e.dispose);
    e.tilt(1, 0);
    final first = e.state(l).x;
    e.tilt(1, 0);
    expect(e.state(l).x, greaterThan(first));
    e.offset(1);
    expect(e.state(l).x, greaterThan(.55));
  });
  test(
    'rotated/scaled hit testing respects normalized portrait coordinates',
    () {
      final l = WallLayer(width: .2, height: .4, rotation: 90);
      final e = TriggerEngine(WallProject(layers: [l]));
      addTearDown(e.dispose);
      expect(e.hit(l.id, .8, .5), true);
      expect(e.hit(l.id, .5, .7), false);
    },
  );
  testWidgets('single tap is delayed to disambiguate a double tap', (
    tester,
  ) async {
    final p = WallProject(
      rules: [
        WallRule(
          trigger: TriggerKind.tap,
          actions: [WallAction(kind: ActionKind.particles)],
        ),
      ],
    );
    final e = TriggerEngine(p);
    addTearDown(e.dispose);
    e.pointer('down', .5, .5);
    e.tick(.04);
    e.pointer('up', .5, .5);
    expect(e.bursts, isEmpty);
    await tester.pump(const Duration(milliseconds: 310));
    expect(e.bursts.length, 1);
  });
  testWidgets('double tap cancels pending single tap', (tester) async {
    final p = WallProject(
      rules: [
        WallRule(
          trigger: TriggerKind.tap,
          actions: [WallAction(kind: ActionKind.particles)],
        ),
        WallRule(
          trigger: TriggerKind.doubleTap,
          actions: [WallAction(kind: ActionKind.background, value: 'ff0000')],
        ),
      ],
    );
    final e = TriggerEngine(p);
    addTearDown(e.dispose);
    e.pointer('down', .5, .5);
    e.tick(.04);
    e.pointer('up', .5, .5);
    e.tick(.1);
    e.pointer('down', .5, .5);
    e.tick(.04);
    e.pointer('up', .5, .5);
    await tester.pump(const Duration(milliseconds: 400));
    expect(e.bursts, isEmpty);
    expect(e.background, 0xffff0000);
  });
  testWidgets('hold threshold and swipe hold fire distinct events', (
    tester,
  ) async {
    final e = TriggerEngine(
      WallProject(
        rules: [
          for (final t in [TriggerKind.longPress, TriggerKind.swipeHold])
            WallRule(
              trigger: t,
              actions: [WallAction(kind: ActionKind.particles)],
            ),
        ],
      ),
    );
    addTearDown(e.dispose);
    e.pointer('down', .5, .5);
    await tester.pump(const Duration(milliseconds: 499));
    expect(e.bursts, isEmpty);
    await tester.pump(const Duration(milliseconds: 2));
    expect(e.log.first, contains('Long press'));
    e.pointer('up', .5, .5);
    advance(e, .6);
    e.pointer('down', .5, .5);
    e.pointer('move', .2, .5);
    await tester.pump(const Duration(milliseconds: 501));
    expect(e.log.first, contains('Swipe hold'));
    e.pointer('up', .2, .5);
  });
  test('all four directional swipes route correctly', () {
    for (final entry in [
      (TriggerKind.swipeLeft, .1, .5),
      (TriggerKind.swipeRight, .9, .5),
      (TriggerKind.swipeUp, .5, .1),
      (TriggerKind.swipeDown, .5, .9),
    ]) {
      final e = TriggerEngine(
        WallProject(
          rules: [
            WallRule(
              trigger: entry.$1,
              actions: [WallAction(kind: ActionKind.particles)],
            ),
          ],
        ),
      );
      e.pointer('down', .5, .5);
      e.pointer('up', entry.$2, entry.$3);
      expect(e.log.single, contains(label(entry.$1)));
      e.dispose();
    }
  });
  test('every action executes without mutating project data', () {
    final a = WallLayer(), b = WallLayer();
    final p = WallProject(layers: [a, b]);
    final before = p.snapshot().toJson();
    final e = TriggerEngine(p);
    addTearDown(e.dispose);
    for (final kind in ActionKind.values) {
      p.rules = [
        WallRule(
          actions: [
            WallAction(
              kind: kind,
              target: a.id,
              other: b.id,
              value: kind == ActionKind.background ? '123456,abcdef' : 'stars',
            ),
          ],
        ),
      ];
      e.reset();
      e.fire(TriggerKind.tap);
      advance(e, .5);
    }
    expect(p.layers.map((l) => l.toJson()).toList(), before['layers']);
  });
  test('malformed manifests and duplicate layer ids are rejected', () {
    expect(() => WallProject.fromJson({}), throwsFormatException);
    final l = WallLayer();
    final p = WallProject(layers: [l, l]);
    expect(() => WallProject.fromJson(p.toJson()), throwsFormatException);
  });
  test('imported trigger zones stay within screen bounds', () {
    final r = WallRule.fromJson({
      'zoneX': 4,
      'zoneY': -2,
      'zoneW': 8,
      'zoneH': -1,
      'sensitivity': double.infinity,
    });
    expect(r.zoneX, .95);
    expect(r.zoneY, 0);
    expect(r.zoneW, closeTo(.05, .00001));
    expect(r.zoneH, .05);
    expect(r.sensitivity, .5);
  });
  test('five presets are serializable and editable', () {
    for (final name in presetNames) {
      final p = preset(name).snapshot();
      expect(p.name, name);
      expect(p.rules, isNotEmpty);
      expect(p.layers.length, greaterThanOrEqualTo(4));
    }
  });
}
