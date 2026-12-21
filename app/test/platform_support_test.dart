import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/alerts.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/remote_monitor.dart';
import 'package:jbd_companion/screens.dart';
import 'package:jbd_companion/update_card.dart';
import 'package:jbd_companion/updates.dart';
import 'package:jbd_companion/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'controller_test.dart' show MemoryStore;
import 'remote_monitor_test.dart' show FakeApi;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  testWidgets('iOS cannot fetch, download or install an Android update',
      (tester) async {
    var networkCalls = 0, nativeCalls = 0;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(AppUpdater.channel, (call) async {
      nativeCalls++;
      return null;
    });
    final updater = AppUpdater(fetch: (client, uri) async {
      networkCalls++;
      throw StateError('Unexpected HTTP request');
    });
    try {
      await updater.check(force: true);
      await updater.setAutomatic(true);
      await updater.download();
      await expectLater(updater.install(), throwsUnsupportedError);
      expect(networkCalls, 0);
      expect(nativeCalls, 0);
      expect(updater.available, false);
      expect(updater.checking, false);
      expect(updater.downloading, false);
      await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: UpdateCard(updater: updater))));
      expect(find.textContaining('TestFlight'), findsOneWidget);
      expect(find.text('Verifică acum'), findsNothing);
      expect(find.text('Actualizează'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    } finally {
      updater.dispose();
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(AppUpdater.channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('iOS rejects unsupported services before changing saved settings',
      () async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    final fleet = FleetController(c, automatic: false);
    final api = FakeApi();
    final remote = RemoteMonitor(fleet, api: api);
    try {
      await remote.initialize();
      await expectLater(
          c.preferences(keepBackground: true), throwsUnsupportedError);
      await expectLater(fleet.setBackground(true), throwsUnsupportedError);
      await expectLater(c.setAlertSettings(const AlertSettings(enabled: true)),
          throwsUnsupportedError);
      await expectLater(
          remote.save(const RemoteSettings(
              endpoint: 'https://monitor.example.com',
              publish: true,
              writerToken: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')),
          throwsUnsupportedError);
      expect(c.background, false);
      expect(fleet.background, false);
      expect(remote.settings.publish, false);
      expect(api.payloads, isEmpty);
      // An iPhone can still be a viewer of an Android gateway.
      await remote.save(const RemoteSettings(
          endpoint: 'https://monitor.example.com',
          view: true,
          viewerToken: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'));
      expect(api.reads, 1);
      expect(remote.settings.view, true);
    } finally {
      remote.dispose();
      fleet.dispose();
      c.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('iOS settings explain foreground monitoring and hide APK actions',
      (tester) async {
    final c = BmsController(store: MemoryStore(), automaticPolling: false)
      ..ready = true;
    try {
      await tester.pumpWidget(JbdApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Control').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Setări aplicație'), 150);
      await tester.tap(find.text('Setări aplicație'));
      await tester.pumpAndSettle();
      expect(find.textContaining('TestFlight'), findsOneWidget);
      expect(find.text('Verifică acum'), findsNothing);
      await tester.scrollUntilVisible(find.text('Monitorizare în fundal'), 150);
      final background = tester.widget<SwitchListTile>(
          find.widgetWithText(SwitchListTile, 'Monitorizare în fundal'));
      expect(background.onChanged, isNull);
      expect(background.value, false);
      expect(find.textContaining('aplicația deschisă'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    } finally {
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('iOS selects from BLE and asks the user to enable Bluetooth',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const channel = MethodChannel('flutter_blue_plus/methods');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'flutterRestart' => 0,
        'isSupported' => true,
        'getAdapterState' => {'adapter_state': 6}, // Native SDK: off.
        _ => null,
      };
    });
    final c = BmsController(store: MemoryStore(), automaticPolling: false);
    try {
      await tester
          .pumpWidget(MaterialApp(home: Scaffold(body: DeviceSheet(c: c))));
      await tester.pumpAndSettle();
      expect(find.text('Scanează QR-ul bateriei'), findsNothing);
      expect(find.textContaining('Pe iPhone, alege bateria'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('Caută baterii prin Bluetooth'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(calls, contains('getAdapterState'));
      expect(calls, isNot(contains('turnOn')));
      expect(calls, isNot(contains('startScan')));
      expect(find.textContaining('Activează Bluetooth'), findsOneWidget,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((text) => text.data ?? text.textSpan.toString())
              .join(' | '));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      c.dispose();
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Apple share sheets receive a nonempty anchor inside the view',
      (tester) async {
    Rect? anchor;
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Builder(builder: (context) {
      return TextButton(
          onPressed: () => anchor = sharePosition(context),
          child: const Text('Share'));
    }))));
    await tester.tap(find.text('Share'));
    expect(anchor, isNotNull);
    expect(anchor!.isEmpty, false);
    expect(anchor!.left, greaterThanOrEqualTo(0));
    expect(anchor!.top, greaterThanOrEqualTo(0));
    expect(anchor!.right, lessThanOrEqualTo(tester.view.physicalSize.width));
    expect(anchor!.bottom, lessThanOrEqualTo(tester.view.physicalSize.height));
    debugDefaultTargetPlatformOverride = null;
  });
}
