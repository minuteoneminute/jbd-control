import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/fleet_page.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/remote_monitor.dart';
import 'package:jbd_companion/remote_page.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;

void main() {
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  testWidgets(
      'Fleet control button scrolls fully above Android navigation with enlarged text',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    final c = BmsController(store: MemoryStore());
    await c.initialize();
    final battery = SavedBattery('A5:C2:39:5C:4A:86', 'RONIC 12314SDSG_001');
    c.batteries.add(battery);
    c.selected = battery;
    c.sample = reading(DateTime.now());
    c.connected = true;
    final fleet = FleetController(c, automatic: false);
    try {
      for (final (width, height, scale, bottom) in [
        (320.0, 568.0, 1.0, 24.0),
        (360.0, 640.0, 1.4, 48.0),
        (320.0, 568.0, 2.0, 48.0),
      ]) {
        tester.view.physicalSize = Size(width, height);
        tester.view.viewPadding = FakeViewPadding(bottom: bottom);
        tester.view.padding = FakeViewPadding(bottom: bottom);
        await tester.pumpWidget(MaterialApp(
            theme: ronicTheme(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: FleetPage(fleet: fleet)));
        await tester.pumpAndSettle();
        final button = find.widgetWithText(OutlinedButton, 'Deschide bateria');
        await tester.scrollUntilVisible(button, 180);
        await tester.pumpAndSettle();
        final rect = tester.getRect(button);
        final viewport = tester.getRect(find.byType(ListView));
        expect(viewport.bottom, lessThanOrEqualTo(height - bottom));
        expect(rect.top, greaterThanOrEqualTo(viewport.top));
        expect(rect.bottom, lessThanOrEqualTo(height - bottom - 24));
        expect(rect.height, greaterThanOrEqualTo(48));
        if (scale == 1) expect(rect.height, 48);
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    } finally {
      await tester.pumpWidget(const SizedBox());
      fleet.dispose();
      c.dispose();
    }
  });

  testWidgets(
      'Monitoring pages fit a 320x568 phone and keep form buttons above Android inset',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    await tester.runAsync(() async {
      await (FontLoader('Lato')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    final store = MemoryStore();
    final c = BmsController(store: store);
    await c.initialize();
    final battery =
        SavedBattery('AA:BB:CC:DD:EE:FF', 'RONIC baterie lungă de test');
    c.batteries.add(battery);
    c.selected = battery;
    c.sample = reading(DateTime.now());
    await store.add(battery.id, c.sample!);
    final fleet = FleetController(c, automatic: false);
    final remote = RemoteMonitor(fleet)..ready = true;
    try {
      final pages = <Widget>[
        AlertSettingsPage(c: c),
        DailyStatisticsPage(c: c),
        InterventionsPage(c: c),
        FleetPage(fleet: fleet),
        RemotePage(monitor: remote),
        RemoteSettingsPage(monitor: remote),
      ];
      for (var i = 0; i < pages.length; i++) {
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            theme: ThemeData.dark(useMaterial3: true).copyWith(
                textTheme:
                    ThemeData.dark().textTheme.apply(fontFamily: 'Lato')),
            home: RepaintBoundary(key: key, child: pages[i])));
        await tester.runAsync(() => precacheImage(
            const AssetImage('assets/ronic-logo.png'), key.currentContext!));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Monitoring page $i');
        if (i == 0 || i == 5) {
          final button = find.byType(FilledButton);
          expect(
              tester.getRect(button).bottom, lessThanOrEqualTo(568 - 24 - 16));
        }
        if (i == 3) {
          final button =
              find.widgetWithText(OutlinedButton, 'Deschide bateria');
          await tester.scrollUntilVisible(button, 180);
          await tester.pumpAndSettle();
          expect(
              tester.getRect(button).bottom, lessThanOrEqualTo(568 - 24 - 24));
        }
        if (i == 0 || i == 3 || i == 5) {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final png =
                (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await Directory('build/verification').create(recursive: true);
            await File('build/verification/monitoring_page_$i.png')
                .writeAsBytes(png.buffer.asUint8List());
            image.dispose();
          });
        }
      }
      await tester.pumpWidget(const SizedBox());
    } finally {
      remote.dispose();
      fleet.dispose();
      c.dispose();
    }
  });
}
