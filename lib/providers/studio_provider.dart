import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/project.dart';
import '../services/storage_service.dart';
import '../services/presets.dart';

class StudioProvider extends ChangeNotifier {
  final StorageService storage;
  late List<WallProject> projects;
  bool saver = false;
  String quality = 'High';
  StudioProvider(this.storage) {
    projects = storage.load();
    final settings = storage.box.get('_settings');
    if (settings != null) {
      final m = jsonDecode(settings) as Map;
      saver = m['saver'] == true;
      quality = m['quality'] as String? ?? 'High';
    }
  }
  int get fps {
    final target =
        {'Low': 20, 'Medium': 30, 'High': 45, 'Ultra': 60}[quality] ?? 45;
    return saver && target > 30 ? 30 : target;
  }

  Future<void> seed() async {
    if (projects.isEmpty && !storage.box.containsKey('_settings')) {
      final demo = preset('Luffy Gear 5 Demo');
      projects.add(demo);
      await storage.save(demo);
    }
    await settings();
  }

  Future<void> settings() async {
    await storage.box.put(
      '_settings',
      jsonEncode({'saver': saver, 'quality': quality}),
    );
    notifyListeners();
  }

  Future<void> save(WallProject p) async {
    p.edited = DateTime.now();
    await storage.save(p);
    final i = projects.indexWhere((v) => v.id == p.id);
    if (i < 0) {
      projects.add(p);
    } else {
      projects[i] = p;
    }
    notifyListeners();
  }

  Future<void> remove(WallProject p) async {
    await storage.delete(p);
    projects.removeWhere((v) => v.id == p.id);
    notifyListeners();
  }

  Future<WallProject> duplicate(WallProject p) async {
    final copy = p.duplicate();
    await save(copy);
    return copy;
  }
}
