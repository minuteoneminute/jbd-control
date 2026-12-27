import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/background_monitoring.dart';
import 'package:jbd_companion/connection_help.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/palette.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;
import 'refinement_ui_test.dart' show TestNotifications;
import 'readability_ui_test.dart' show capture;

class BackgroundRecorder extends BmsController {
  final changes = <bool>[];
  bool reject = false;
  BackgroundRecorder() : super(store: MemoryStore(), automaticPolling: false);
  @override
  Future<void> preferences(
      {int? pollInterval, bool? reconnect, bool? keepBackground}) async {
    if (keepBackground != null) changes.add(keepBackground);
    if (reject) return;
    await super.preferences(
        pollInterval: pollInterval,
        reconnect: reconnect,
        keepBackground: keepBackground);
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
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());

  Future<void> phone(WidgetTester t, double bottom, double scale) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    t.view.padding = FakeViewPadding(bottom: bottom);
    t.view.viewPadding = FakeViewPadding(bottom: bottom);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.resetPadding);
    addTearDown(t.view.resetViewPadding);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  }

  for (final brightness in Brightness.values) {
    for (final bottom in [24.0, 48.0]) {
      testWidgets(
          'Help close button stays above the phone bar: $brightness / $bottom',
          (t) async {
        await phone(t, bottom, bottom == 48 ? 2 : 1.4);
        final retry = bottom == 48;
        bool? result;
        final key = GlobalKey();
        await t.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ronicTheme(brightness: brightness),
                home: Builder(
                    builder: (context) => Scaffold(
                        body: TextButton(
                            onPressed: () async {
                              result = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          ConnectionHelpPage(canRetry: retry)));
                            },
                            child: const Text('Ajutor')))))));
        await t.tap(find.text('Ajutor'));
        await t.pumpAndSettle();
        final close = find.byKey(const Key('connection-help-close'));
        final initial = t.getRect(close);
        expect(initial.bottom, lessThanOrEqualTo(640 - bottom));
        expect(initial.height, greaterThanOrEqualTo(48));
        await t.scrollUntilVisible(find.text('5. Încearcă din nou'), 220,
            scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        expect(t.getRect(close), initial);
        expect(find.text('5. Încearcă din nou'), findsOneWidget);
        final lastCard = find.ancestor(
            of: find.text('5. Încearcă din nou'), matching: find.byType(Card));
        await Scrollable.ensureVisible(t.element(lastCard), alignment: 1);
        await t.pumpAndSettle();
        expect(t.getRect(lastCard).bottom, lessThan(initial.top));
        await capture(t, key,
            'connection_help_safe_${brightness.name}_${bottom.toInt()}');
        expect(t.takeException(), isNull);
        await t.tap(close);
        await t.pumpAndSettle();
        expect(result, retry);
        expect(find.byType(ConnectionHelpPage), findsNothing);
        await t.pumpWidget(const SizedBox());
      });
    }
    testWidgets(
        'Alerts link changes background monitoring and preserves the draft: $brightness',
        (t) async {
      await phone(t, 48, 1.4);
      final c = BackgroundRecorder()
        ..ready = true
        ..connected = true;
      c.selected = SavedBattery('A', 'Bateria Garaj');
      c.batteries.add(c.selected!);
      c.sample = reading(DateTime.now());
      final original = c.alertSettings.toJson();
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ronicTheme(brightness: brightness),
              home: AlertSettingsPage(
                  c: c, notifications: TestNotifications()))));
      await t.pumpAndSettle();
      final enabled = !c.alertSettings.enabled;
      await t.tap(find.byType(SwitchListTile));
      await t.pumpAndSettle();
      final link = find.byKey(const Key('background-monitoring-settings'));
      await t.scrollUntilVisible(link, 120,
          scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(t.element(link), alignment: .5);
      await t.pumpAndSettle();
      await capture(t, key, 'alerts_background_link_${brightness.name}');
      expect(find.text('Oprită'), findsOneWidget);
      await t.tap(link);
      await t.pumpAndSettle();
      expect(find.byType(BackgroundMonitoringPage), findsOneWidget);
      final toggle = find.byKey(const Key('background-monitoring-toggle'));
      await t.ensureVisible(toggle);
      await t.pumpAndSettle();
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(c.changes, [true]);
      expect(c.background, true);
      await capture(t, key, 'background_monitoring_${brightness.name}');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(AlertSettingsPage), findsOneWidget);
      expect(
          t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, enabled);
      expect(c.alertSettings.toJson(), original);
      expect(find.text('Activată'), findsOneWidget);
      expect(c.selected!.id, 'A');
      expect(c.connected, true);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
  testWidgets(
      'A rejected monitoring request keeps the toggle off and explains the failure',
      (t) async {
    final c = BackgroundRecorder()
      ..ready = true
      ..reject = true;
    await t.pumpWidget(
        MaterialApp(theme: ronicTheme(), home: BackgroundMonitoringPage(c: c)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('background-monitoring-toggle')));
    await t.pumpAndSettle();
    expect(c.background, false);
    expect(find.text('Monitorizarea în fundal nu a pornit. Reîncearcă.'),
        findsOneWidget);
    expect(
        t
            .widget<SwitchListTile>(
                find.byKey(const Key('background-monitoring-toggle')))
            .value,
        false);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
