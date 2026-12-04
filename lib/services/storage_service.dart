import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/project.dart';

class StorageService {
  late Box<String> box;
  late Directory root;
  Future<void> init() async {
    await Hive.initFlutter();
    box = await Hive.openBox<String>('livewall_projects_v1');
    root = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/livewall',
    );
    await root.create(recursive: true);
  }

  List<WallProject> load() {
    final result = <WallProject>[];
    for (final k in box.keys.where((k) => k != '_settings')) {
      try {
        result.add(WallProject.fromJson(jsonDecode(box.get(k)!) as Map));
      } catch (_) {
        /* Retain corrupt records for recovery rather than overwriting. */
      }
    }
    return result;
  }

  Future<void> save(WallProject p) => box.put(p.id, jsonEncode(p.toJson()));
  Future<void> delete(WallProject p) => box.delete(p.id);
  Future<String?> pickImage(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 4096,
      maxHeight: 4096,
    );
    return file == null ? null : retain(file.path);
  }

  Future<String?> pickFile({bool video = false, bool audio = false}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: video
          ? ['mp4']
          : audio
          ? ['mp3', 'wav', 'ogg', 'm4a']
          : ['png', 'jpg', 'jpeg', 'webp'],
    );
    final path = result?.files.single.path;
    return path == null ? null : retain(path);
  }

  Future<String> retain(String path) async {
    final f = File(path);
    if (await f.length() > 200 * 1024 * 1024) {
      throw const FormatException('Media must be smaller than 200 MB');
    }
    final ext = path
        .split('.')
        .last
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]'), '');
    final target = '${root.path}/${uid()}.$ext';
    await f.copy(target);
    return target;
  }

  Future<String> download(String raw) async {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Enter a valid HTTPS image URL');
    }
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 20));
      final type = response.headers['content-type']?.split(';').first;
      final ext = {
        'image/png': 'png',
        'image/jpeg': 'jpg',
        'image/webp': 'webp',
      }[type];
      if (response.statusCode != 200 || ext == null) {
        throw const FormatException(
          'URL must return a PNG, JPEG, or WebP image',
        );
      }
      final bytes = <int>[];
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        bytes.addAll(chunk);
        if (bytes.length > 25 * 1024 * 1024) {
          throw const FormatException('Image exceeds 25 MB');
        }
      }
      final file = File('${root.path}/${uid()}.$ext');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } finally {
      client.close();
    }
  }

  Future<File> exportProject(WallProject project) async {
    final p = project.snapshot();
    final zip = Archive();
    final sources = <String>{
      ...p.layers.map((l) => l.source),
      ...p.rules
          .expand((r) => r.actions)
          .where((a) => a.kind == ActionKind.sound)
          .map((a) => a.value),
    };
    final mapping = <String, String>{};
    for (final path in sources.where(
      (s) => s.isNotEmpty && !s.startsWith('builtin:'),
    )) {
      final file = File(path);
      if (!await file.exists()) {
        throw FormatException('Missing media: ${file.uri.pathSegments.last}');
      }
      final name = 'media/${mapping.length}.${path.split('.').last}';
      mapping[path] = name;
      zip.addFile(
        ArchiveFile(name, await file.length(), await file.readAsBytes()),
      );
    }
    for (final l in p.layers) {
      l.source = mapping[l.source] ?? l.source;
    }
    for (final a
        in p.rules
            .expand((r) => r.actions)
            .where((a) => a.kind == ActionKind.sound)) {
      a.value = mapping[a.value] ?? a.value;
    }
    final json = utf8.encode(jsonEncode(p.toJson()));
    zip.addFile(ArchiveFile('project.json', json.length, json));
    final out = File(
      '${(await getTemporaryDirectory()).path}/${p.id}.livewall',
    );
    await out.writeAsBytes(ZipEncoder().encode(zip));
    return out;
  }

  Future<WallProject?> importProject() async {
    final selected = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = selected?.files.single.path;
    if (path == null) return null;
    return importArchive(File(path));
  }

  Future<WallProject> importArchive(File file) async {
    if (await file.length() > 250 * 1024 * 1024) {
      throw const FormatException('Project archive exceeds 250 MB');
    }
    final zip = ZipDecoder().decodeBytes(
      await file.readAsBytes(),
      verify: true,
    );
    var total = 0;
    for (final f in zip) {
      total += f.size;
      if (total > 500 * 1024 * 1024 ||
          f.name.startsWith('/') ||
          f.name.contains('..') ||
          f.name.contains('\\') ||
          !f.isFile) {
        throw const FormatException('Unsafe or oversized project archive');
      }
    }
    final manifest = zip.findFile('project.json');
    if (manifest == null || manifest.size > 4 * 1024 * 1024) {
      throw const FormatException('Missing or oversized project.json');
    }
    final p =
        WallProject.fromJson(jsonDecode(utf8.decode(manifest.content)) as Map)
          ..id = uid()
          ..edited = DateTime.now();
    final folder = Directory('${root.path}/${p.id}');
    await folder.create();
    Future<String> resolve(String value) async {
      if (value.isEmpty || value.startsWith('builtin:')) return value;
      if (!RegExp(r'^media/[a-zA-Z0-9_.-]+$').hasMatch(value)) {
        throw const FormatException('Invalid asset reference');
      }
      final asset = zip.findFile(value);
      if (asset == null) throw const FormatException('Missing bundled media');
      final out = File('${folder.path}/${value.substring(6)}');
      await out.writeAsBytes(asset.content);
      return out.path;
    }

    try {
      for (final l in p.layers) {
        l.source = await resolve(l.source);
      }
      for (final a
          in p.rules
              .expand((r) => r.actions)
              .where((a) => a.kind == ActionKind.sound)) {
        a.value = await resolve(a.value);
      }
      await save(p);
      return p;
    } catch (_) {
      await folder.delete(recursive: true);
      rethrow;
    }
  }
}
