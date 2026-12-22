import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/battery_time_panel.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/main.dart';
import 'package:jbd_companion/palette.dart';
import 'controller_test.dart' show MemoryStore;
import 'battery_time_test.dart' show sample;

void main() {
  testWidgets('Both time fields explain active, idle and stale readings',
      (tester) async {
    for (final current in [10.0, -12.0, 0.0]) {
      await tester.pumpWidget(MaterialApp(
          theme: ronicTheme(),
          home: Scaffold(
              body: BatteryTimePanel(
                  sample: sample(current: current), fresh: true))));
      expect(find.text('Încărcare la 100%'), findsOneWidget);
      expect(find.text('Descărcare la 0%'), findsOneWidget);
      if (current > 0) {
        expect(find.text('≈ 4 h'), findsOneWidget);
        expect(find.text('Disponibil în timpul descărcării'), findsOneWidget);
      } else if (current < 0) {
        expect(find.text('≈ 5 h'), findsOneWidget);
        expect(find.text('Disponibil în timpul încărcării'), findsOneWidget);
      } else {
        expect(find.text('Repaus sau curent prea mic'), findsNWidgets(2));
      }
    }
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home:
            Scaffold(body: BatteryTimePanel(sample: sample(), fresh: false))));
    expect(find.text('Necesită o citire recentă'), findsNWidgets(2));
    expect(find.text('≈ 4 h'), findsNothing);
  });

  testWidgets('Times fit a small phone with large system text', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!),
        home: Scaffold(
            body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: BatteryTimePanel(sample: sample(), fresh: true)))));
    await tester.pumpAndSettle();
    final charging = tester.getRect(find.byKey(const Key('charging-time')));
    final discharging =
        tester.getRect(find.byKey(const Key('discharging-time')));
    expect(discharging.top, greaterThan(charging.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard shows estimates with RONIC colors on a phone',
      (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await (FontLoader('Lato')
            ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf')))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    for (final current in [10.0, -12.0]) {
      final c = BmsController(store: MemoryStore())
        ..ready = true
        ..connected = true
        ..selected = SavedBattery('AA:BB:CC:DD:EE:FF', 'RONIC · 100 Ah')
        ..sample = sample(current: current);
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
          key: key, child: JbdApp(initialBatteryPage: true, controller: c)));
      await tester.runAsync(() => precacheImage(
          const AssetImage('assets/ronic-logo.png'), key.currentContext!));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Autonomie și încărcare'), 120,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Autonomie și încărcare'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(BatteryTimePanel));
      await tester.pumpAndSettle();
      expect(find.text(current > 0 ? '≈ 4 h' : '≈ 5 h'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await Directory('build/verification').create(recursive: true);
        await File(
                'build/verification/ronic_${current > 0 ? 'charging' : 'discharging'}.png')
            .writeAsBytes(png.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    }
  });
}
