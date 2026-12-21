import 'package:flutter/material.dart';
import 'protocol.dart';
import 'widgets.dart';

enum BatteryFlow {
  charging,
  discharging,
  idle;

  static BatteryFlow fromCurrent(double current) => current > .1
      ? charging
      : current < -.1
          ? discharging
          : idle;

  String get label => switch (this) {
        charging => 'Încărcare',
        discharging => 'Descărcare',
        idle => 'Repaus',
      };

  Color color(BuildContext context, {required bool fresh}) => !fresh
      ? context.tones.muted
      : switch (this) {
          charging => context.tones.accentGreen,
          discharging => context.tones.accentRed,
          idle => context.tones.muted,
        };
}

bool dashboardNeedsSingleColumn(BuildContext context, double width) =>
    width < 240 || MediaQuery.textScalerOf(context).scale(12) > 20;

class BatteryChargeSummary extends StatelessWidget {
  final BatterySample sample;
  final bool fresh;
  const BatteryChargeSummary(
      {super.key, required this.sample, required this.fresh});

  @override
  Widget build(BuildContext context) {
    final flow = BatteryFlow.fromCurrent(sample.current);
    final color = flow.color(context, fresh: fresh);
    return Card(
        key: const Key('battery-charge-summary'),
        margin: const EdgeInsets.only(top: 8, bottom: 10),
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LayoutBuilder(builder: (context, box) {
                final percentage = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Nivel baterie',
                          style: TextStyle(
                              color: context.tones.muted, fontSize: 11)),
                      Text('${sample.soc}%',
                          style: const TextStyle(
                              fontSize: 32, fontWeight: FontWeight.w700)),
                    ]);
                final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(flow.label,
                          style: TextStyle(
                              color: color,
                              fontSize: 13,
                              fontWeight: FontWeight.w600)),
                      Text(
                          '${sample.remaining.toStringAsFixed(1)} / ${sample.capacity.toStringAsFixed(1)} Ah',
                          style: TextStyle(
                              color: context.tones.muted, fontSize: 12)),
                    ]);
                if (dashboardNeedsSingleColumn(context, box.maxWidth)) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        percentage,
                        const SizedBox(height: 4),
                        details
                      ]);
                }
                return Row(children: [
                  Expanded(child: percentage),
                  const SizedBox(width: 12),
                  Expanded(child: details),
                ]);
              }),
              const SizedBox(height: 8),
              ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                      value: (sample.soc / 100).clamp(0, 1),
                      minHeight: 5,
                      color: fresh
                          ? context.tones.accentGreen
                          : context.tones.muted)),
            ])));
  }
}

class BatteryElectricalPanel extends StatelessWidget {
  final BatterySample sample;
  final bool fresh;
  const BatteryElectricalPanel(
      {super.key, required this.sample, required this.fresh});

  @override
  Widget build(BuildContext context) {
    final flow = BatteryFlow.fromCurrent(sample.current);
    final suffix = switch (flow) {
      BatteryFlow.charging => 'încărcare',
      BatteryFlow.discharging => 'descărcare',
      BatteryFlow.idle => '· repaus',
    };
    final color = flow.color(context, fresh: fresh);
    return LayoutBuilder(builder: (context, box) {
      final current = metric(
          'Curent $suffix',
          sample.current.abs().toStringAsFixed(2),
          'A',
          Icons.swap_vert_rounded,
          double.infinity,
          color: color,
          key: const Key('battery-current'));
      final power = metric(
          'Putere $suffix',
          sample.power.abs().toStringAsFixed(1),
          'W',
          Icons.electric_bolt,
          double.infinity,
          color: color,
          key: const Key('battery-power'));
      if (dashboardNeedsSingleColumn(context, box.maxWidth)) {
        return Column(children: [current, const SizedBox(height: 10), power]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: current),
        const SizedBox(width: 10),
        Expanded(child: power),
      ]);
    });
  }
}
