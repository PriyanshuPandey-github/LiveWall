import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../models/project.dart';

class LayerState {
  double opacity, scale, rotation, x, y, glow;
  bool visible;
  LayerState(WallLayer l)
    : opacity = l.opacity,
      scale = l.scale,
      rotation = l.rotation,
      x = l.x,
      y = l.y,
      glow = l.glow,
      visible = l.visible;
}

class Burst {
  final double x, y, born;
  final String style;
  Burst(this.x, this.y, this.born, this.style);
}

class _Tween {
  final double start, duration, from, to;
  final void Function(double) set;
  _Tween(this.start, this.duration, this.from, this.to, this.set);
}

class TriggerEngine extends ChangeNotifier {
  WallProject project;
  final Map<String, LayerState> states = {};
  final List<Burst> bursts = [];
  final List<String> log = [];
  final List<_Tween> _tweens = [];
  final Map<String, double> _last = {};
  final Map<String, double> _interval = {};
  final void Function(WallAction)? effect;
  double time = 0, tiltX = 0, tiltY = 0, scroll = 0;
  int background;
  int backgroundEnd;
  bool running = true;
  double? _px, _py;
  double _downTime = 0, _lastTap = -2;
  double _lastTapX = 0, _lastTapY = 0;
  Timer? _hold, _tap;
  bool _held = false, _swipeHeld = false;
  TriggerEngine(this.project, {this.effect})
    : background = project.background,
      backgroundEnd = project.backgroundEnd {
    reset();
  }
  void reset() {
    _hold?.cancel();
    _tap?.cancel();
    _px = null;
    _py = null;
    states.clear();
    for (final l in project.layers) {
      states[l.id] = LayerState(l);
    }
    _tweens.clear();
    bursts.clear();
    _last.clear();
    _interval.clear();
    background = project.background;
    backgroundEnd = project.backgroundEnd;
    notifyListeners();
  }

  void sync() {
    reset();
  }

  LayerState state(WallLayer l) =>
      states.putIfAbsent(l.id, () => LayerState(l));
  void tick(double dt) {
    if (!running) return;
    time += dt.clamp(0, .1);
    for (final t in List<_Tween>.of(_tweens)) {
      final f = ((time - t.start) / t.duration).clamp(0.0, 1.0);
      t.set(t.from + (t.to - t.from) * (1 - math.pow(1 - f, 3)));
      if (f >= 1) _tweens.remove(t);
    }
    bursts.removeWhere((b) => time - b.born > 1.5);
    for (final r in project.rules.where(
      (r) => r.enabled && r.trigger == TriggerKind.interval,
    )) {
      final next = _interval.putIfAbsent(r.id, () => time + r.seconds);
      if (time >= next) {
        _interval[r.id] = time + r.seconds;
        _run(r, .5, .5);
      }
    }
    notifyListeners();
  }

  bool hit(String id, double x, double y, {double aspect = 9 / 19.5}) {
    final l = project.layers.where((l) => l.id == id).firstOrNull;
    if (l == null) return false;
    final s = state(l);
    // Invisible transform partners share their interaction footprint, allowing a
    // layer-scoped transformation to toggle back after the original fades out.
    final dx = (x - s.x) * aspect, dy = y - s.y;
    final a = -s.rotation * math.pi / 180;
    final rx = dx * math.cos(a) - dy * math.sin(a);
    final ry = dx * math.sin(a) + dy * math.cos(a);
    return rx.abs() <= l.width * s.scale * aspect / 2 &&
        ry.abs() <= l.height * s.scale / 2;
  }

  void fire(
    TriggerKind kind, {
    double x = .5,
    double y = .5,
    double strength = 1,
  }) {
    if (!running) return;
    for (final r in project.rules.where(
      (r) => r.enabled && r.trigger == kind,
    )) {
      if (strength < 1 - r.sensitivity * .85) continue;
      if (r.area == TriggerArea.layer && !hit(r.layer, x, y)) continue;
      if (r.area == TriggerArea.zone &&
          (x < r.zoneX ||
              x > r.zoneX + r.zoneW ||
              y < r.zoneY ||
              y > r.zoneY + r.zoneH)) {
        continue;
      }
      if (time - (_last[r.id] ?? -100) < .3) continue;
      _last[r.id] = time;
      _run(r, x, y);
    }
    notifyListeners();
  }

  void _run(WallRule r, double x, double y) {
    log.insert(
      0,
      '${time.toStringAsFixed(1)}s  ${label(r.trigger)} → ${r.actions.map((a) => label(a.kind)).join(' + ')}',
    );
    if (log.length > 40) log.removeLast();
    for (final a in r.actions) {
      _act(a, x, y);
    }
  }

  void _animate(double from, double to, double d, void Function(double) set) {
    _tweens.add(_Tween(time, d, from, to, set));
  }

  void _act(WallAction a, double x, double y) {
    final l = project.layers.where((l) => l.id == a.target).firstOrNull;
    final s = l == null ? null : state(l);
    final other = project.layers.where((l) => l.id == a.other).firstOrNull;
    switch (a.kind) {
      case ActionKind.vibrate:
      case ActionKind.sound:
        effect?.call(a);
        return;
      case ActionKind.particles:
        bursts.add(Burst(x, y, time, a.value));
        return;
      case ActionKind.background:
        final colors = a.value
            .split(',')
            .map((v) => int.tryParse(v.replaceFirst('#', ''), radix: 16))
            .toList();
        background = 0xff000000 | (colors.firstOrNull ?? 0x242146);
        backgroundEnd =
            0xff000000 |
            (colors.length > 1 ? colors[1] ?? background : background);
        return;
      default:
        break;
    }
    if (s == null) return;
    switch (a.kind) {
      case ActionKind.show:
        s.visible = true;
        s.opacity = 1;
        break;
      case ActionKind.hide:
        s.visible = false;
        break;
      case ActionKind.fadeIn:
        s.visible = true;
        _animate(s.opacity, 1, a.duration, (v) => s.opacity = v);
        break;
      case ActionKind.fadeOut:
        _animate(s.opacity, 0, a.duration, (v) => s.opacity = v);
        break;
      case ActionKind.switchImage:
        s.visible = false;
        if (other != null) {
          state(other)
            ..visible = true
            ..opacity = 1;
        }
        break;
      case ActionKind.toggle:
        final on = s.visible && s.opacity > .5;
        s.visible = true;
        _animate(s.opacity, on ? 0 : 1, a.duration, (v) => s.opacity = v);
        if (other != null) {
          final o = state(other)..visible = true;
          _animate(o.opacity, on ? 1 : 0, a.duration, (v) => o.opacity = v);
        }
        break;
      case ActionKind.zoomIn:
        _animate(
          s.scale,
          (s.scale * a.amount).clamp(.05, 5),
          a.duration,
          (v) => s.scale = v,
        );
        break;
      case ActionKind.zoomOut:
        _animate(
          s.scale,
          (s.scale / a.amount.clamp(.1, 5)).clamp(.05, 5),
          a.duration,
          (v) => s.scale = v,
        );
        break;
      case ActionKind.move:
        _animate(s.x, s.x + a.dx, a.duration, (v) => s.x = v);
        _animate(s.y, s.y + a.dy, a.duration, (v) => s.y = v);
        break;
      case ActionKind.parallax:
        s.x = l!.x + tiltX * l.depth / 400 + scroll * a.dx;
        s.y = l.y + tiltY * l.depth / 400;
        break;
      case ActionKind.rotate:
      case ActionKind.spin:
        _animate(
          s.rotation,
          s.rotation + (a.kind == ActionKind.spin ? 360 : a.amount * 90),
          a.duration,
          (v) => s.rotation = v,
        );
        break;
      case ActionKind.pulse:
      case ActionKind.bounce:
      case ActionKind.shake:
      case ActionKind.wobble:
      case ActionKind.flip:
      case ActionKind.glowPulse:
        final baseScale = s.scale,
            baseY = s.y,
            baseX = s.x,
            baseR = s.rotation,
            baseG = s.glow;
        _animate(0, 1, a.duration, (v) {
          final wave = math.sin(v * math.pi);
          switch (a.kind) {
            case ActionKind.pulse:
              s.scale = baseScale * (1 + wave * .2 * a.amount);
              break;
            case ActionKind.bounce:
              s.y = baseY - wave * .1;
              break;
            case ActionKind.shake:
              s.x = baseX + math.sin(v * math.pi * 8) * .025 * (1 - v);
              break;
            case ActionKind.wobble:
              s.rotation = baseR + math.sin(v * math.pi * 6) * 15 * (1 - v);
              break;
            case ActionKind.flip:
              s.scale =
                  baseScale * math.cos(v * math.pi * 2).abs().clamp(.02, 1);
              break;
            case ActionKind.glowPulse:
              s.glow = baseG + wave * 25;
              break;
            default:
              break;
          }
        });
        break;
      default:
        break;
    }
  }

  void tilt(double x, double y) {
    tiltX = (tiltX * .8 + x * .2).clamp(-1, 1);
    tiltY = (tiltY * .8 + y * .2).clamp(-1, 1);
    fire(
      tiltX < 0 ? TriggerKind.tiltLeft : TriggerKind.tiltRight,
      strength: tiltX.abs(),
    );
    fire(
      tiltY < 0 ? TriggerKind.tiltUp : TriggerKind.tiltDown,
      strength: tiltY.abs(),
    );
    // Continuous parallax is applied each sensor sample, without event cooldown.
    for (final r in project.rules.where(
      (r) =>
          r.enabled &&
          (r.trigger.name.startsWith('tilt') ||
              r.trigger == TriggerKind.scroll),
    )) {
      for (final a in r.actions.where((a) => a.kind == ActionKind.parallax)) {
        _act(a, .5, .5);
      }
    }
  }

  void offset(double value) {
    scroll = value - .5;
    tilt(tiltX, tiltY);
    fire(TriggerKind.scroll);
  }

  void pointer(String phase, double x, double y) {
    if (phase == 'down') {
      _px = x;
      _py = y;
      _held = false;
      _swipeHeld = false;
      _downTime = time;
      _hold?.cancel();
      _hold = Timer(const Duration(milliseconds: 500), () {
        if (_px == null) return;
        _held = true;
        fire(TriggerKind.longPress, x: _px!, y: _py!);
      });
    } else if (phase == 'move' && _px != null) {
      final distance = math.sqrt(math.pow(x - _px!, 2) + math.pow(y - _py!, 2));
      if (distance > .07 && !_swipeHeld) {
        _hold?.cancel();
        _hold = Timer(const Duration(milliseconds: 500), () {
          if (_px != null) {
            _held = true;
            _swipeHeld = true;
            fire(TriggerKind.swipeHold, x: x, y: y);
          }
        });
        _swipeHeld = true;
      }
    } else if (phase == 'cancel') {
      _hold?.cancel();
      _px = null;
      _py = null;
    } else if (phase == 'up' && _px != null) {
      _hold?.cancel();
      final dx = x - _px!, dy = y - _py!;
      if (!_held && math.max(dx.abs(), dy.abs()) > .07) {
        fire(
          dx.abs() > dy.abs()
              ? (dx < 0 ? TriggerKind.swipeLeft : TriggerKind.swipeRight)
              : (dy < 0 ? TriggerKind.swipeUp : TriggerKind.swipeDown),
          x: _px!,
          y: _py!,
          strength: math.max(dx.abs(), dy.abs()) * 4,
        );
      } else if (!_held && time - _downTime < .5) {
        if (time - _lastTap < .3 &&
            (x - _lastTapX).abs() < .08 &&
            (y - _lastTapY).abs() < .08) {
          _tap?.cancel();
          _lastTap = -2;
          fire(TriggerKind.doubleTap, x: x, y: y);
        } else {
          _lastTap = time;
          _lastTapX = x;
          _lastTapY = y;
          _tap?.cancel();
          _tap = Timer(
            const Duration(milliseconds: 300),
            () => fire(TriggerKind.tap, x: x, y: y),
          );
        }
      }
      _px = null;
      _py = null;
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    _tap?.cancel();
    super.dispose();
  }
}
