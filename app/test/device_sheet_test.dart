import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/connection_test.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/qr_scanner.dart';
import 'package:jbd_companion/screens.dart';
import 'controller_test.dart' show MemoryStore;
import 'qr_scanner_test.dart' show ScannerPlatform;

class ConnectionRecorder extends BmsController {
  final connections = <String>[];
  ConnectionRecorder() : super(store: MemoryStore(), automaticPolling: false);
  @override
  Future<void> connect(String id, String name,
      {bool simulated = false, bool retry = false, connectionOptions}) async {
    connections.add(id);
  }
}

void main() {
  const native = MethodChannel('flutter_blue_plus/methods');
  late MobileScannerPlatform previous;
  late ScannerPlatform camera;
  late ConnectionRecorder c;
  late List<MethodCall> calls;
  setUp(() {
    previous = MobileScannerPlatform.instance;
    camera = ScannerPlatform();
    MobileScannerPlatform.instance = camera;
    c = ConnectionRecorder();
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      calls.add(call);
      return switch (call.method) {
        'flutterRestart' => 0,
        'getAdapterState' => {'adapter_state': 4},
        'isSupported' => true,
        _ => true,
      };
    });
  });
  tearDown(() async {
    await FlutterBluePlus.stopScan();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, null);
    MobileScannerPlatform.instance = previous;
    await camera.captures.close();
    c.dispose();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => DeviceSheet(c: c)),
                    child: const Text('Baterii'))))));
    await tester.tap(find.text('Baterii'));
    await tester.pumpAndSettle();
  }

  Future<void> aim(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Scanează QR-ul bateriei'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.byType(BatteryQrScanner), findsOneWidget);
    expect(FlutterBluePlus.isScanningNow, true);
  }

  Future<void> flush(WidgetTester tester) async {
    // The device sheet deliberately animates its active scan indicator.
    // Let navigation and native channel futures finish without waiting for
    // that ongoing animation to settle.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> advertisement(WidgetTester tester, String id) async {
    await tester.runAsync(() async {
      ServicesBinding.instance.channelBuffers.push(
          native.name,
          const StandardMethodCodec()
              .encodeMethodCall(MethodCall('OnScanResponse', {
            'advertisements': [
              {
                'remote_id': id,
                'adv_name': 'RONIC',
                'rssi': -40,
                'connectable': 1,
              }
            ],
          })),
          (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await flush(tester);
  }

  Future<void> readQr(WidgetTester tester) async {
    await tester.runAsync(() async {
      camera.captures.add(const BarcodeCapture(barcodes: [
        Barcode(rawValue: 'AA:BB:CC:DD:EE:12', format: BarcodeFormat.qrCode),
      ]));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await flush(tester);
    expect(find.byType(BatteryQrScanner), findsNothing);
  }

  testWidgets(
      'Test picker selects a saved MAC without opening a normal connection',
      (tester) async {
    final battery = SavedBattery('AA:BB:CC:DD:EE:12', 'Bateria pentru test');
    c.batteries.add(battery);
    c.selected = battery;
    TestBatteryTarget? picked;
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      picked = await showModalBottomSheet<TestBatteryTarget>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) =>
                              DeviceSheet(c: c, selectionOnly: true));
                    },
                    child: const Text('Alege'))))));
    await tester.tap(find.text('Alege'));
    await tester.pumpAndSettle();
    expect(find.text('Explorează modul demo'), findsNothing);
    expect(find.byTooltip('Opțiuni baterie'), findsNothing);
    await tester.tap(find.text(battery.name));
    await tester.pumpAndSettle();
    expect(picked?.id, battery.id);
    expect(picked?.name, battery.name);
    expect(c.connections, isEmpty);
    expect(calls.where((m) => m.method == 'connect'), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Connection buttons are separated and retain large touch targets',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    await open(tester);
    final qr = tester.getRect(find.ancestor(
        of: find.text('Scanează QR-ul bateriei'),
        matching: find.byWidgetPredicate((w) => w is OutlinedButton)));
    final ble = tester.getRect(find.ancestor(
        of: find.text('Caută baterii prin Bluetooth'),
        matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(qr.height, greaterThanOrEqualTo(48));
    expect(ble.height, greaterThanOrEqualTo(48));
    expect(ble.top - qr.bottom, greaterThanOrEqualTo(12));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('Saved battery menu keeps history and removal without renaming',
      (tester) async {
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
    });
    final a = SavedBattery('AA:BB:CC:DD:EE:12', 'Bateria A');
    final b = SavedBattery('AA:BB:CC:DD:EE:13', 'Bateria B');
    c.batteries.addAll([a, b]);
    c.selected = a;
    await open(tester);
    await tester.tap(find.byTooltip('Opțiuni baterie').last);
    await tester.pumpAndSettle();
    expect(find.text('Redenumește bateria'), findsNothing);
    expect(find.text('Vezi istoricul local'), findsOneWidget);
    expect(find.text('Elimină din listă'), findsOneWidget);
    await tester.tap(find.text('Vezi istoricul local'));
    await tester.pumpAndSettle();
    expect(c.selected, same(b));
    expect(c.connected, false);
    expect(c.connections, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Fresh exact advertisement collected while aiming avoids another scan',
      (tester) async {
    await open(tester);
    await aim(tester);
    await advertisement(tester, 'AA:BB:CC:DD:EE:13');
    await advertisement(tester, 'AA:BB:CC:DD:EE:12');
    expect(c.connections, isEmpty);
    await readQr(tester);
    expect(c.connections, ['AA:BB:CC:DD:EE:12']);
    expect(calls.where((m) => m.method == 'startScan'), hasLength(1));
    expect(FlutterBluePlus.isScanningNow, false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'When only another battery was seen the scan continues for the exact QR MAC',
      (tester) async {
    await open(tester);
    await aim(tester);
    await advertisement(tester, 'AA:BB:CC:DD:EE:13');
    await readQr(tester);
    expect(c.connections, isEmpty);
    expect(FlutterBluePlus.isScanningNow, true);
    expect(calls.where((m) => m.method == 'startScan'), hasLength(1));
    await advertisement(tester, 'AA:BB:CC:DD:EE:12');
    expect(c.connections, ['AA:BB:CC:DD:EE:12']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Canceling the camera stops Bluetooth preparation without connecting',
      (tester) async {
    await open(tester);
    await aim(tester);
    await advertisement(tester, 'AA:BB:CC:DD:EE:12');
    await tester.binding.handlePopRoute();
    await flush(tester);
    expect(FlutterBluePlus.isScanningNow, false);
    expect(c.connections, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('Expired preparation starts a filtered scan after reading QR',
      (tester) async {
    await open(tester);
    await aim(tester);
    await tester.runAsync(() => FlutterBluePlus.stopScan());
    await tester.pumpAndSettle();
    await readQr(tester);
    final scans = calls.where((m) => m.method == 'startScan').toList();
    expect(scans, hasLength(2));
    expect((scans.last.arguments as Map)['with_remote_ids'],
        ['AA:BB:CC:DD:EE:12']);
    expect(c.connections, isEmpty);
    await advertisement(tester, 'AA:BB:CC:DD:EE:12');
    expect(c.connections, ['AA:BB:CC:DD:EE:12']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
