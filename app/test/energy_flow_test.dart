import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/system_summary.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/palette.dart';
import 'monitoring_test.dart' show reading;
import 'package:flutter/services.dart';
import 'readability_ui_test.dart' show capture;

SystemSnapshot flow(double current) {
  final time = DateTime.now().subtract(const Duration(seconds: 1));
  final battery = BatterySample.fromJson(
      {...reading(time, current: current).toJson(), 'voltage': 13.0});
  return SystemSnapshot.combine(
      battery: battery,
      batteryFresh: true,
      demo: false,
      sources: [
        SystemSolarSource(
            'M',
            MpptSample(time: time, batteryVoltage: 13, chargeCurrent: 4),
            true,
            null)
      ])!;
}

void main() {
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
  });
  for (final brightness in Brightness.values) {
    testWidgets(
        'Extra input branch is estimated and readable in ${brightness.name}',
        (t) async {
      await t.binding.setSurfaceSize(const Size(360, 480));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final semantics = t.ensureSemantics();
      final key = GlobalKey();
      final snapshot = flow(12);
      final energy = SystemEnergySession('extra');
      for (final seconds in [0, 3, 6]) {
        energy.add(SystemSnapshot.simulated(
            time: snapshot.time.add(Duration(seconds: seconds)),
            solarW: snapshot.solarW,
            solarA: snapshot.solarA,
            batteryW: snapshot.batteryW,
            batteryA: snapshot.batteryA));
      }
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ronicTheme(brightness: brightness),
              home: Scaffold(
                  body: MediaQuery(
                      data: const MediaQueryData(disableAnimations: true),
                      child: Center(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: EnergyFlowDiagram(
                                  snapshot: snapshot,
                                  additionalInput: energy.additionalInput,
                                  soc: 78,
                                  panelWatts: 60))))))));
      await t.pumpAndSettle();
      expect(
          find.bySemanticsLabel(RegExp(
              '.*Aport suplimentar estimat: 104.0 wați, 8.00 amperi.*Sursa nu este identificată.*')),
          findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*AC-DC.*')), findsNothing);
      expect(t.takeException(), isNull);
      await capture(t, key, 'extra_input_${brightness.name}');
      await t.pumpWidget(const SizedBox());
      semantics.dispose();
    });
  }
  testWidgets(
      'Battery-only flow opens battery details and stops on stale readings',
      (t) async {
    final semantics = t.ensureSemantics();
    final sample = reading(DateTime.now(), current: -2);
    var taps = 0;
    Widget page(bool fresh) => MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: BatteryFlowDiagram(
                sample: sample, fresh: fresh, onBatteryTap: () => taps++)));
    await t.pumpWidget(page(true));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.hasRunningAnimations, true);
    expect(find.bySemanticsLabel(RegExp('Baterie:.*Alimentează.*')),
        findsOneWidget);
    expect(find.byKey(const Key('flow-solar-target')), findsNothing);
    await t.tap(find.byKey(const Key('battery-only-target')));
    expect(taps, 1);
    await t.pumpWidget(page(false));
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, false);
    expect(find.bySemanticsLabel('Baterie: ultima citire, date neactuale.'),
        findsOneWidget);
    await t.pumpWidget(page(true));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.hasRunningAnimations, true);
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
    semantics.dispose();
  });
  testWidgets(
      'Graphic exposes charge direction and device targets without fabricating consumption',
      (t) async {
    final semantics = t.ensureSemantics();
    var batteryTaps = 0, solarTaps = 0;
    await t.pumpWidget(MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: EnergyFlowDiagram(
                    snapshot: flow(-2),
                    soc: 80,
                    onBatteryTap: () => batteryTaps++,
                    onSolarTap: () => solarTaps++)))));
    await t.pumpAndSettle();
    expect(
        find.bySemanticsLabel(
            RegExp('.*se descarcă.*Consumul total nu este măsurat.*')),
        findsOneWidget);
    await t.tap(find.byKey(const Key('flow-battery-target')));
    await t.tap(find.byKey(const Key('flow-solar-target')));
    expect(batteryTaps, 1);
    expect(solarTaps, 1);
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, false);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    semantics.dispose();
  });
  testWidgets('Motion stops for reduced motion and offscreen ticker modes',
      (t) async {
    final snapshot = flow(2);
    Widget page({required bool reduce, required bool active}) => MaterialApp(
        theme: ronicTheme(),
        home: Scaffold(
            body: MediaQuery(
                data: MediaQueryData(disableAnimations: reduce),
                child: TickerMode(
                    enabled: active,
                    child: EnergyFlowDiagram(
                        snapshot: snapshot, soc: 80, panelWatts: 60)))));
    await t.pumpWidget(page(reduce: false, active: true));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.hasRunningAnimations, true);
    await t.pumpWidget(page(reduce: true, active: true));
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, false);
    await t.pumpWidget(page(reduce: false, active: false));
    await t.pumpAndSettle();
    expect(t.hasRunningAnimations, false);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
