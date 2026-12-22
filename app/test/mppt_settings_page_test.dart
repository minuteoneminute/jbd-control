import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/mppt_settings_page.dart';
import 'package:jbd_companion/mppt_transport.dart';
import 'package:jbd_companion/widgets.dart';
import 'controller_test.dart' show MemoryStore;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'mppt_settings_test.dart' show SettingsFakeMpptTransport;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, 'ronicGuideSeenVersion': 1});
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_blue_plus/methods'),
            (call) async => switch (call.method) {
                  'flutterRestart' => 0,
                  'getAdapterState' => {'adapter_state': 4},
                  'isSupported' => true,
                  _ => true,
                });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_blue_plus/methods'), null);
  });
  testWidgets(
      'Hub opens settings on demand; a rejected refresh keeps valid fields and telemetry',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final link = SettingsFakeMpptTransport();
    final mppt =
        MpptController(store: MemoryMpptStore(), factory: (_) async => link);
    final battery = BmsController(store: MemoryStore())..ready = true;
    await mppt.initialize();
    final session =
        await mppt.add(const SavedMppt('M', 'Roof', MpptFamily.chargePro));
    await session.start();
    await tester.pumpWidget(JbdApp(controller: battery, mpptController: mppt));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roof'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.ancestor(
        of: find.text('Setări'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton)));
    await tester.tap(find.ancestor(
        of: find.text('Setări'),
        matching: find.byWidgetPredicate((widget) => widget is TextButton)));
    await tester.pumpAndSettle();
    expect(find.byType(MpptSettingsPage), findsOneWidget);
    expect(link.settingsReads, 0);
    expect(find.text('Tensiune nominală sistem'), findsNothing);
    await tester.tap(find.text('Citește setările'));
    await tester.pumpAndSettle();
    expect(link.settingsReads, 1);
    expect(find.text('Tensiune nominală sistem'), findsOneWidget);
    expect(find.text('12 V'), findsOneWidget);
    link.settingsFailure = const MpptRequestRejected(2);
    await tester.tap(find.text('Citește setările'));
    await tester.pumpAndSettle();
    expect(find.text('Setările nu pot fi citite acum. Reîncearcă.'),
        findsOneWidget);
    expect(find.text('12 V'), findsOneWidget);
    expect(session.fresh, true);
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MpptSettingsPage), findsNothing);
    expect(session.settings, isNotNull);
    await tester.pumpWidget(const SizedBox());
    mppt.dispose();
    battery.dispose();
    await tester.pump();
  });
  testWidgets(
      'Unsupported OLYS settings stay explicitly unavailable on a small phone',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = MpptSession(
        const SavedMppt('O', 'OLYS', MpptFamily.chargerConnect),
        (_) async => SettingsFakeMpptTransport(),
        MemoryMpptStore(),
        () => 10);
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!),
        home: MpptSettingsPage(session: session)));
    await tester.pumpAndSettle();
    expect(find.text('Setările nu sunt disponibile pentru acest dispozitiv.'),
        findsOneWidget);
    expect(find.text('Citește setările'), findsNothing);
    expect(find.textContaining('Ultima citire validă:'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    await tester.pump();
  });
}
