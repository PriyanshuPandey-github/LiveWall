import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:livewall_studio/models/project.dart';
import 'package:livewall_studio/providers/studio_provider.dart';
import 'package:livewall_studio/services/storage_service.dart';
import 'package:livewall_studio/services/presets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late StorageService storage;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('livewall-test-');
    Hive.init(dir.path);
    storage = StorageService()
      ..root = dir
      ..box = await Hive.openBox<String>('test_${uid()}');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
  });
  tearDown(() async {
    await storage.box.close();
    await dir.delete(recursive: true);
  });
  test('projects and battery settings survive provider recreation', () async {
    final s = StudioProvider(storage);
    await s.seed();
    s.saver = true;
    s.quality = 'Medium';
    await s.settings();
    final p = preset('Touch Magic');
    await s.save(p);
    final copy = StudioProvider(storage);
    expect(copy.projects.length, 2);
    expect(copy.saver, true);
    expect(copy.quality, 'Medium');
    await copy.remove(p);
    expect(storage.load().length, 1);
  });
  test(
    'portable export/import carries assets and sound without source paths',
    () async {
      final image = File('${dir.path}/test.png');
      await image.writeAsBytes([1, 2, 3, 4]);
      final audio = File('${dir.path}/sound.wav');
      await audio.writeAsBytes([5, 6, 7, 8]);
      final l = WallLayer(kind: LayerKind.image, source: image.path);
      final p = WallProject(
        name: 'Portable',
        layers: [l],
        rules: [
          WallRule(
            actions: [WallAction(kind: ActionKind.sound, value: audio.path)],
          ),
        ],
      );
      final zip = await storage.exportProject(p);
      final decoded = ZipDecoder().decodeBytes(await zip.readAsBytes());
      final json = utf8.decode(decoded.findFile('project.json')!.content);
      expect(json, isNot(contains(dir.path)));
      final imported = await storage.importArchive(zip);
      expect(imported.id, isNot(p.id));
      expect(await File(imported.layers.first.source).readAsBytes(), [
        1,
        2,
        3,
        4,
      ]);
      expect(
        await File(imported.rules.first.actions.first.value).readAsBytes(),
        [5, 6, 7, 8],
      );
      await zip.delete();
    },
  );
  test('archive traversal and missing asset references are rejected', () async {
    final zip = Archive()..addFile(ArchiveFile('../escaped', 1, [0]));
    final file = File('${dir.path}/unsafe.livewall');
    await file.writeAsBytes(ZipEncoder().encode(zip));
    await expectLater(storage.importArchive(file), throwsFormatException);
    expect(await File('${dir.parent.path}/escaped').exists(), false);
    final p = WallProject(layers: [WallLayer(source: 'media/missing.png')]);
    final bytes = utf8.encode(jsonEncode(p.toJson()));
    final broken = Archive()
      ..addFile(ArchiveFile('project.json', bytes.length, bytes));
    await file.writeAsBytes(ZipEncoder().encode(broken));
    await expectLater(storage.importArchive(file), throwsFormatException);
    expect(storage.load(), isEmpty);
  });
  test('invalid URL protocols are rejected before network access', () async {
    await expectLater(
      storage.download('file:///etc/passwd'),
      throwsFormatException,
    );
    await expectLater(
      storage.download('http://example.com/a.png'),
      throwsFormatException,
    );
  });
}
