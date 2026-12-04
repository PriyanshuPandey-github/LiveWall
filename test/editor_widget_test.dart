import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:livewall_studio/main.dart';
import 'package:livewall_studio/models/project.dart';
import 'package:livewall_studio/providers/studio_provider.dart';
import 'package:livewall_studio/services/storage_service.dart';
import 'package:livewall_studio/services/presets.dart';
import 'package:livewall_studio/screens/editor_screen.dart';
import 'package:livewall_studio/screens/home_screen.dart';
import 'package:livewall_studio/widgets/controls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late StorageService storage;
  late StudioProvider studio;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('livewall-ui-');
    Hive.init(dir.path);
    storage = StorageService()
      ..root = dir
      ..box = await Hive.openBox<String>('ui_${uid()}');
    studio = StudioProvider(storage);
    await studio.seed();
    for (final name in [
      'dev.fluttercommunity.plus/sensors/method',
      'dev.fluttercommunity.plus/sensors/accelerometer',
      'dev.fluttercommunity.plus/sensors/user_accel',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (call) async => null);
    }
  });
  tearDown(() async {
    await storage.box.close();
    await dir.delete(recursive: true);
  });
  Widget app(Widget screen) => ChangeNotifierProvider.value(
    value: studio,
    child: MaterialApp(theme: studioTheme, home: screen),
  );
  testWidgets('property choices follow external layer selection', (
    tester,
  ) async {
    Widget choice(String value) => MaterialApp(
      home: Scaffold(
        body: Choice<String>(
          title: 'Crop',
          value: value,
          values: const ['fill', 'circle'],
          text: (v) => v,
          onChanged: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(choice('fill'));
    await tester.pumpWidget(choice('circle'));
    final field = tester.state<FormFieldState<String>>(
      find.byType(DropdownButtonFormField<String>),
    );
    expect(field.value, 'circle');
  });
  testWidgets('project gallery renders and searches on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const HomeScreen()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Luffy Gear 5 Demo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField), 'unmatched');
    await tester.pump();
    expect(find.textContaining('No scenes here yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  testWidgets('editor shows live properties and adds a shape layer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final p = preset('Gear Shift');
    await tester.pumpWidget(app(EditorScreen(project: p)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('LAYERS'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('PROPERTIES'));
    await tester.pump();
    expect(find.text('Opacity'), findsOneWidget);
    await tester.tap(find.byTooltip('Add layer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Shape').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(p.layers.length, 5);
    expect(p.layers.last.kind, LayerKind.shape);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
