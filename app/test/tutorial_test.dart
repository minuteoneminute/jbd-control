import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/appearance.dart';
import 'package:jbd_companion/branding.dart';
import 'package:jbd_companion/demo_system.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/licenses_page.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/mppt_controller.dart';
import 'package:jbd_companion/tutorial.dart';
import 'package:jbd_companion/palette.dart';
import 'smart_manager_test.dart' show connectedBattery, rootTab;
import 'mppt_controller_test.dart' show MemoryMpptStore;
import 'readability_ui_test.dart' show capture;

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
    LicenseRegistry.reset();
    LicenseRegistry.addLicense(() async* {
      yield const LicenseEntryWithLineBreaks(['Componentă de test'],
          'Copyright exemplu. Mențiuni păstrate integral.');
    });
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({'automaticUpdates': false});
    FlutterSecureStorage.setMockInitialValues({});
    binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(
      () => binding.platformDispatcher.clearAccessibilityFeaturesTestValue());

  Future<void> next(WidgetTester t) async {
    await t.tap(find.byKey(const Key('tutorial-next')));
    await t.pumpAndSettle();
  }

  testWidgets(
      'First launch supports next, Android back and skip; later launches keep the workspace',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.text(appTagline), findsOneWidget);
    expect(find.text('Pasul 1 din 6'), findsOneWidget);
    await next(t);
    expect(find.text('Începe cu bateria'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Pasul 1 din 6'), findsOneWidget);
    await next(t);
    await next(t);
    expect(find.text('Adaugă energia solară'), findsOneWidget);
    await t.tap(find.byKey(const Key('tutorial-skip')));
    await t.pumpAndSettle();
    expect(find.byType(RonicTutorialPage), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(tutorialSeenKey), tutorialVersion);
    expect(b.selected!.id, 'B');
    expect(b.connected, isTrue);
    expect(b.sample!.soc, 99);
    expect(m.sessions, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    expect(find.byType(RonicTutorialPage), findsNothing);
    await rootTab(t, 'Setări');
    await t.tap(find.byKey(const Key('open-tutorial')));
    await t.pumpAndSettle();
    expect(find.text('Pasul 1 din 6'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'The final step opens the complete isolated demo and returns to the real battery',
      (t) async {
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    await t.pumpWidget(JbdApp(controller: b, mpptController: m));
    await t.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await next(t);
    }
    expect(find.text('Pasul 6 din 6'), findsOneWidget);
    await t.tap(find.byKey(const Key('tutorial-demo')));
    await t.pumpAndSettle();
    expect(find.byType(RonicTutorialPage), findsNothing);
    expect(find.byKey(const Key('demo-scenarios')), findsOneWidget);
    expect(find.byType(EnergyFlowDiagram), findsOneWidget);
    expect(b.demo, isFalse);
    expect(b.sample!.soc, 99);
    await t.tap(find.byKey(const Key('exit-demo')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('demo-scenarios')), findsNothing);
    expect(b.selected!.id, 'B');
    expect((await SharedPreferences.getInstance()).getInt(tutorialSeenKey),
        tutorialVersion);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });

  testWidgets(
      'Replaying the guide in demo never changes production preferences or opens another demo',
      (t) async {
    final demo = SystemDemo();
    await demo.initialize(animate: false);
    final appearance = AppearanceSettings(persistent: false);
    final prefs = await SharedPreferences.getInstance();
    final before = {for (final k in prefs.getKeys()) k: prefs.get(k)};
    await t.pumpWidget(JbdApp(
        controller: demo.battery,
        mpptController: demo.solar,
        appearance: appearance,
        demonstration: demo,
        onExitDemo: () {}));
    await t.pumpAndSettle();
    expect(find.byType(RonicTutorialPage), findsNothing);
    await rootTab(t, 'Setări');
    await t.tap(find.byKey(const Key('open-tutorial')));
    await t.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await next(t);
    }
    expect(find.byKey(const Key('tutorial-demo')), findsNothing);
    await next(t);
    expect(find.byType(RonicTutorialPage), findsNothing);
    expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, before);
    expect(demo.snapshot, isNotNull);
    await t.pumpWidget(const SizedBox());
    demo.dispose();
    appearance.dispose();
  });

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets(
        'All six guide steps fit navigation insets and text scaling in ${mode.name}',
        (t) async {
      await t.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final key = GlobalKey();
      for (final scale in [1.0, 2.0]) {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ronicTheme(
                    brightness: mode == ThemeMode.dark
                        ? Brightness.dark
                        : Brightness.light),
                builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(scale),
                        padding: const EdgeInsets.only(bottom: 28),
                        viewPadding: const EdgeInsets.only(bottom: 28)),
                    child: child!),
                home: const RonicTutorialPage())));
        await t.pumpAndSettle();
        for (var i = 0; i < 6; i++) {
          expect(find.text('Pasul ${i + 1} din 6'), findsOneWidget);
          final button = t.getRect(find.byKey(const Key('tutorial-next')));
          expect(button.bottom, lessThanOrEqualTo(540));
          expect(button.top, greaterThan(60));
          expect(t.takeException(), isNull);
          if (scale == 1) {
            await capture(t, key, 'tutorial_${i + 1}_${mode.name}');
            expect(
                t.getRect(find.byKey(const Key('tutorial-description'))).bottom,
                lessThanOrEqualTo(button.top - 8),
                reason:
                    'Guide step ${i + 1} must keep its description above the actions.');
          }
          if (i < 5) await next(t);
        }
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
      'Commercial About presents benefits and keeps full notices in the discreet legal menu',
      (t) async {
    await t.binding.setSurfaceSize(const Size(360, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues(
        {'automaticUpdates': false, tutorialSeenKey: tutorialVersion});
    final b = connectedBattery();
    final m = MpptController(store: MemoryMpptStore());
    await m.initialize();
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
        key: key, child: JbdApp(controller: b, mpptController: m)));
    await t.pumpAndSettle();
    await rootTab(t, 'Setări');
    await t.tap(find.text('Preferințe'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Despre aplicație'));
    await t.pumpAndSettle();
    await t.tap(find.text('Despre aplicație'));
    await t.pumpAndSettle();
    expect(find.text(appTagline), findsOneWidget);
    expect(find.text(appDescription), findsOneWidget);
    expect(find.text('Licențe componente'), findsNothing);
    expect(find.text('Licențe și componente'), findsNothing);
    expect(find.text('Date și confidențialitate'), findsOneWidget);
    await capture(t, key, 'commercial_about_dark');
    await t.tap(find.byKey(const Key('about-options')));
    await t.pumpAndSettle();
    await t.tap(find.text('Informații legale'));
    await t.pumpAndSettle();
    expect(find.byType(RonicLicensesPage), findsOneWidget);
    await t.tap(find.text('Componentă de test'));
    await t.pumpAndSettle();
    expect(find.text('Copyright exemplu. Mențiuni păstrate integral.'),
        findsOneWidget);
    await t.pumpWidget(const SizedBox());
    b.dispose();
    m.dispose();
  });
}
