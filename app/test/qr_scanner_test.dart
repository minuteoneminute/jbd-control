import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
// The plugin's public platform interface uses these types without exporting them.
import 'package:mobile_scanner/src/mobile_scanner_view_attributes.dart';
import 'package:mobile_scanner/src/objects/start_options.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/qr_scanner.dart';

class ScannerPlatform extends MobileScannerPlatform {
  final captures = StreamController<BarcodeCapture?>.broadcast();
  final windows = <Rect?>[];
  StartOptions? options;
  final zooms = <double>[];
  int stops = 0, starts = 0;
  Completer<void>? starting;
  bool failStart = false;
  @override
  Stream<BarcodeCapture?> get barcodesStream => captures.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    starts++;
    options = startOptions;
    await starting?.future;
    if (failStart) {
      throw const MobileScannerException(
          errorCode: MobileScannerErrorCode.permissionDenied);
    }
    return const MobileScannerViewAttributes(
        currentTorchMode: TorchState.off,
        numberOfCameras: 1,
        size: Size(720, 1280));
  }

  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);
  @override
  Future<void> updateScanWindow(Rect? window) async => windows.add(window);
  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> setZoomScale(double zoom) async => zooms.add(zoom);

  @override
  Future<void> dispose() async {}
}

Future<void> openScanner(
    WidgetTester tester, void Function(String?) result) async {
  await tester.pumpWidget(MaterialApp(
      theme: ronicTheme(),
      home: Builder(
          builder: (context) => Scaffold(
              body: FilledButton(
                  onPressed: () async {
                    result(await Navigator.push<String>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const BatteryQrScanner())));
                  },
                  child: const Text('Scanner'))))));
  await tester.tap(find.text('Scanner'));
  await tester.pumpAndSettle();
}

void main() {
  late MobileScannerPlatform previous;
  late ScannerPlatform platform;
  setUp(() {
    previous = MobileScannerPlatform.instance;
    platform = ScannerPlatform();
    MobileScannerPlatform.instance = platform;
  });
  tearDown(() async {
    MobileScannerPlatform.instance = previous;
    await platform.captures.close();
  });
  testWidgets(
      'QR callbacks return one exact MAC from terminated text or text bytes',
      (tester) async {
    for (final barcode in [
      const Barcode(
          rawValue: 'A5C200112233\u0000', format: BarcodeFormat.qrCode),
      const Barcode(
          rawValue: '',
          displayValue: 'A5:C2:00:11:22:33',
          format: BarcodeFormat.qrCode),
      Barcode(
          rawBytes: Uint8List.fromList(utf8.encode('A5C200112233\u0000')),
          format: BarcodeFormat.qrCode),
    ]) {
      String? result;
      await openScanner(tester, (v) => result = v);
      expect(platform.options!.cameraResolution, const Size(1920, 1080));
      expect(platform.windows.whereType<Rect>(), isEmpty);
      expect(tester.widget<MobileScanner>(find.byType(MobileScanner)).fit,
          BoxFit.contain);
      platform.captures.add(BarcodeCapture(barcodes: [barcode]));
      await tester.pumpAndSettle();
      expect(result, 'A5:C2:00:11:22:33');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    expect(platform.stops, 3);
  });
  testWidgets('Unknown QR exposes a stable local diagnostic that can be copied',
      (tester) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    String? result;
    await openScanner(tester, (v) => result = v);
    platform.captures.add(const BarcodeCapture(barcodes: [
      Barcode(
          rawValue: 'unrecognized-format\u0000', format: BarcodeFormat.qrCode)
    ]));
    await tester.pumpAndSettle();
    expect(result, isNull);
    await tester.ensureVisible(find.text('Conținut QR'));
    await tester.tap(find.text('Conținut QR'));
    await tester.pumpAndSettle();
    expect(find.text('Conținutul QR-ului'), findsOneWidget);
    platform.captures.add(const BarcodeCapture(barcodes: [
      Barcode(rawValue: 'different-format', format: BarcodeFormat.qrCode)
    ]));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copiază'));
    await tester.pumpAndSettle();
    final entries = jsonDecode(copiedText!) as List;
    expect(entries.single['text'], 'unrecognized-format\u0000');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'Multiple QR codes stay unselected and manual MAC fits a small phone with keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.view.viewInsets = const FakeViewPadding(bottom: 360);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    String? result;
    await openScanner(tester, (v) => result = v);
    platform.captures.add(const BarcodeCapture(barcodes: [
      Barcode(rawValue: 'AA:BB:CC:DD:EE:12', format: BarcodeFormat.qrCode),
      Barcode(rawValue: 'AA:BB:CC:DD:EE:13', format: BarcodeFormat.qrCode),
    ]));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.textContaining('Sunt mai multe adrese MAC'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField), 'AA:BB:CC:DD:EE:12');
    await tester.ensureVisible(find.byTooltip('Folosește acest MAC'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Folosește acest MAC'));
    await tester.pumpAndSettle();
    expect(result, 'AA:BB:CC:DD:EE:12');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('App-download QR does not block the battery QR on the same label',
      (tester) async {
    String? result;
    await openScanner(tester, (v) => result = v);
    platform.captures.add(const BarcodeCapture(barcodes: [
      Barcode(
          rawValue: 'https://example.test/download',
          format: BarcodeFormat.qrCode),
      Barcode(rawValue: 'A5:C2:00:11:22:33', format: BarcodeFormat.qrCode),
      Barcode(rawValue: 'A5C200112233', format: BarcodeFormat.qrCode),
    ]));
    await tester.pumpAndSettle();
    expect(result, 'A5:C2:00:11:22:33');
    expect(platform.stops, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Display text and bytes are checked even when raw text is present',
      (tester) async {
    for (final barcode in [
      const Barcode(
          rawValue: 'wrapper',
          displayValue: 'A5C200112233',
          format: BarcodeFormat.qrCode),
      Barcode(
          rawValue: 'wrapper',
          rawBytes: Uint8List.fromList(utf8.encode('A5C200112233')),
          format: BarcodeFormat.qrCode),
    ]) {
      String? result;
      await openScanner(tester, (v) => result = v);
      platform.captures.add(BarcodeCapture(barcodes: [barcode]));
      await tester.pumpAndSettle();
      expect(result, 'A5:C2:00:11:22:33');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
      'Conflicting representations and ambiguous QR cannot select a battery',
      (tester) async {
    String? result;
    await openScanner(tester, (v) => result = v);
    for (final barcodes in [
      [
        const Barcode(
            rawValue: 'A5:C2:00:11:22:33',
            displayValue: 'AA:BB:CC:DD:EE:12',
            format: BarcodeFormat.qrCode)
      ],
      [
        const Barcode(
            rawValue: 'A5:C2:00:11:22:33 AA:BB:CC:DD:EE:12',
            format: BarcodeFormat.qrCode),
        const Barcode(
            rawValue: 'A5:C2:00:11:22:33', format: BarcodeFormat.qrCode)
      ],
    ]) {
      platform.captures.add(BarcodeCapture(barcodes: barcodes));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.textContaining('Sunt mai multe adrese MAC'), findsOneWidget);
      expect(platform.stops, 0);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Zoom, reset and restart reach the native camera; resume restores zoom',
      (tester) async {
    await openScanner(tester, (_) {});
    tester.widget<Slider>(find.byType(Slider)).onChanged!(.4);
    await tester.pumpAndSettle();
    expect(platform.zooms.last, .4);
    await tester.tap(find.byTooltip('Resetează mărirea'));
    await tester.pumpAndSettle();
    expect(platform.zooms.last, 0);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(.2);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Repornește camera'));
    await tester.pumpAndSettle();
    expect(platform.stops, 1);
    expect(platform.starts, 2);
    expect(platform.zooms.last, .2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(platform.stops, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(platform.starts, 3);
    expect(platform.zooms.last, .2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Pending permission startup is stopped if the app becomes inactive',
      (tester) async {
    platform.starting = Completer<void>();
    await openScanner(tester, (_) {});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    platform.starting!.complete();
    await tester.pumpAndSettle();
    expect(platform.stops, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(platform.starts, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('A camera error can be retried after returning from settings',
      (tester) async {
    platform.failStart = true;
    await openScanner(tester, (_) {});
    expect(find.textContaining('Verifică permisiunea'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    platform.failStart = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(platform.starts, 2);
    expect(find.textContaining('Verifică permisiunea'), findsNothing);
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNotNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Decoder errors are visible and restarting clears the error',
      (tester) async {
    await openScanner(tester, (_) {});
    expect(find.text('Caut QR-ul bateriei…'), findsOneWidget);
    platform.captures.addError(StateError('Native image analysis failed'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Nu pot analiza imaginea camerei'), findsOneWidget);
    await tester.tap(find.byTooltip('Repornește camera'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Nu pot analiza imaginea camerei'), findsNothing);
    expect(find.text('Caut QR-ul bateriei…'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'A valid detection cannot dismiss the diagnostic dialog as a scan result',
      (tester) async {
    String? result;
    await openScanner(tester, (v) => result = v);
    platform.captures.add(const BarcodeCapture(barcodes: [
      Barcode(rawValue: 'unrecognized', format: BarcodeFormat.qrCode)
    ]));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Conținut QR'));
    await tester.tap(find.text('Conținut QR'));
    await tester.pumpAndSettle();
    expect(platform.stops, 1);
    final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
    const capture = BarcodeCapture(barcodes: [
      Barcode(rawValue: 'A5:C2:00:11:22:33', format: BarcodeFormat.qrCode)
    ]);
    scanner.onDetect!(capture);
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('Conținutul QR-ului'), findsOneWidget);
    await tester.tap(find.text('Închide'));
    await tester.pumpAndSettle();
    expect(platform.starts, 2);
    platform.captures.add(capture);
    await tester.pumpAndSettle();
    expect(result, 'A5:C2:00:11:22:33');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
