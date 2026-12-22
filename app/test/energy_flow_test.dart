import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/energy_flow.dart';
import 'package:jbd_companion/mppt_models.dart';
import 'package:jbd_companion/system_summary.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/palette.dart';
import 'monitoring_test.dart' show reading;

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
