import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../models/project.dart';
import 'trigger_engine.dart';

class PlatformBridge {
  static const channel = MethodChannel('livewall/platform');
  static const events = EventChannel('livewall/events');
  static Future<void> share(String path, String mime) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'File sharing is currently implemented on Android',
      );
    }
    await channel.invokeMethod('share', {'path': path, 'mime': mime});
  }

  static Future<void> apply(
    WallProject p,
    String target, {
    required bool saver,
    required String quality,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Interactive system wallpaper is available on Android. Use the full-screen preview on this platform.',
      );
    }
    await channel.invokeMethod('apply', {
      'project': jsonEncode(p.toJson()),
      'target': target,
      'saver': saver,
      'quality': quality,
    });
  }
}

class DeviceInputs {
  final TriggerEngine engine;
  final List<StreamSubscription<dynamic>> _subs = [];
  final List<StreamSubscription<dynamic>> _motion = [];
  bool _disposed = false;
  AudioPlayer? _audio;
  Timer? _clock;
  int? _hour;
  bool active = true;
  DeviceInputs(this.engine);
  void start({bool nativeWallpaper = false, void Function(Map)? onNative}) {
    _startMotion();
    if (Platform.isAndroid) {
      _subs.add(
        PlatformBridge.events.receiveBroadcastStream().listen((event) {
          final m = Map<String, dynamic>.from(event as Map);
          if (m['type'] == 'visibility') {
            pause(m['visible'] != true);
          }
          if (active) {
            if (m['type'] == 'unlock') engine.fire(TriggerKind.unlock);
            if (m['type'] == 'charging') engine.fire(TriggerKind.charging);
            if (m['type'] == 'lowBattery') engine.fire(TriggerKind.lowBattery);
          }
          onNative?.call(m);
        }, onError: (_) {}),
      );
    }
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      final hour = DateTime.now().hour;
      if (active && hour != _hour) {
        _hour = hour;
        engine.fire(
          hour >= 6 && hour < 18 ? TriggerKind.morning : TriggerKind.night,
        );
      }
    });
  }

  void _startMotion() {
    if (_disposed || !active || _motion.isNotEmpty) return;
    _motion.add(
      accelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 50),
      ).listen((e) {
        if (active) engine.tilt(-e.x / 5, (e.y - 3) / 7);
      }, onError: (_) {}),
    );
    _motion.add(
      userAccelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 100),
      ).listen((e) {
        if (active && e.x * e.x + e.y * e.y + e.z * e.z > 100) {
          engine.fire(
            TriggerKind.shake,
            strength: (e.x.abs() + e.y.abs() + e.z.abs()) / 30,
          );
        }
      }, onError: (_) {}),
    );
  }

  Future<void> effect(WallAction a) async {
    try {
      if (a.kind == ActionKind.vibrate) {
        if (Platform.isAndroid) {
          await PlatformBridge.channel.invokeMethod('vibrate');
        } else {
          await HapticFeedback.mediumImpact();
        }
      }
      if (a.kind == ActionKind.sound && a.value.isNotEmpty) {
        await (_audio ??= AudioPlayer()).play(DeviceFileSource(a.value));
      }
    } catch (_) {
      /* Some launchers and devices deliberately suppress effects. */
    }
  }

  void pause(bool paused) {
    active = !paused;
    engine.running = !paused;
    if (paused) {
      _audio?.pause();
      for (final sub in _motion) {
        sub.cancel();
      }
      _motion.clear();
    } else {
      _startMotion();
    }
  }

  void dispose() {
    _disposed = true;
    for (final s in _motion) {
      s.cancel();
    }
    _motion.clear();
    for (final s in _subs) {
      s.cancel();
    }
    _clock?.cancel();
    _audio?.dispose();
  }
}
