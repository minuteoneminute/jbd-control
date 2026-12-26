import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/connection_options.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'monitoring_test.dart' show reading;
import 'smart_manager_test.dart' show rootTab;

class DeviceListProbe extends BmsController {
  DeviceListProbe() : super(store: MemoryStore(), automaticPolling: false) {
    ready = true;
    connected = true;
    selected = SavedBattery('A', 'Bateria principală');
    batteries.addAll([selected!, SavedBattery('B', 'Bateria de rezervă')]);
    sample = reading(DateTime.now(), current: 1);
  }
  final connections = <String>[];
  @override
  Future<void> connect(String id, String name,
      {bool simulated = false,
      bool retry = false,
      BatteryConnectionOptions? connectionOptions}) async {
    connections.add(id);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, 'ronicGuideSeenVersion': 1});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), (call) async => true);
  });
  tearDown(() {
    binding.platformDispatcher.clearAccessibilityFeaturesTestValue();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_blue_plus/methods'), null);
  });

  testWidgets(
      'Devices lists every saved battery and connects to the selected row MAC',
      (t) async {
    final b = DeviceListProbe();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(
        JbdApp(controller: b, mpptController: m, autoTutorial: false));
    await t.pumpAndSettle();
    await rootTab(t, 'Dispozitive');
    expect(find.byKey(const Key('saved-battery-A')), findsOneWidget);
    expect(find.byKey(const Key('saved-battery-B')), findsOneWidget);
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsNothing);
    await t.tap(find.byKey(const Key('battery-details-B')));
    await t.pumpAndSettle();
    expect(find.textContaining('Identificator Bluetooth: B'), findsOneWidget);
    expect(b.connections, isEmpty);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('battery-connect-B')));
    await t.pumpAndSettle();
    expect(b.connections, ['B']);
    expect(b.selected!.id, 'A');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets('Saved battery cards fit a 320px phone at 200% text', (t) async {
    await binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => binding.setSurfaceSize(null));
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final b = DeviceListProbe();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(
        JbdApp(controller: b, mpptController: m, autoTutorial: false));
    await t.pumpAndSettle();
    await rootTab(t, 'Dispozitive');
    final connect = find.byKey(const Key('battery-connect-B'));
    await t.scrollUntilVisible(connect, 120,
        scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    expect(t.getSize(connect).height, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });
}
