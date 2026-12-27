import 'package:flutter/material.dart';
import 'protocol.dart';
import 'widgets.dart';
import 'heating.dart';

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
  final HeatingState? heating;
  const BatteryChargeSummary(
      {super.key, required this.sample, required this.fresh, this.heating});

  @override
  Widget build(BuildContext context) {
    final temperatures =
        sample.temperatures.where((value) => value.isFinite).toList();
    final temperature = temperatures.isEmpty
        ? '—'
        : temperatures.reduce((a, b) => a > b ? a : b).toStringAsFixed(1);
    return Card(
        key: const Key('battery-charge-summary'),
        margin: const EdgeInsets.only(top: 8, bottom: 10),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LayoutBuilder(builder: (context, box) {
                final stacked =
                    dashboardNeedsSingleColumn(context, box.maxWidth);
                final percentage = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${sample.soc}%',
                          style: const TextStyle(
                              fontSize: RonicType.value,
                              height: 1.1,
                              fontWeight: FontWeight.w700)),
                      Text(
                          '${sample.remaining.toStringAsFixed(1)} / ${sample.capacity.toStringAsFixed(1)} Ah',
                          style: TextStyle(
                              color: context.tones.muted,
                              fontSize: RonicType.caption,
                              height: 1.2)),
                      if (sample.sourceProtocol == 'bestway')
                        Text('Rămas / configurat BMS',
                            style: TextStyle(
                                color: context.tones.muted,
                                fontSize: RonicType.caption)),
                    ]);
                final thermometer = ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: stacked ? box.maxWidth : box.maxWidth * .45),
                    child: Tooltip(
                        message: fresh
                            ? 'Temperatura bateriei · cel mai cald senzor'
                            : 'Temperatura bateriei la ultima citire · cel mai cald senzor',
                        child: Semantics(
                            label: temperatures.isEmpty
                                ? 'Temperatură indisponibilă'
                                : 'Temperatura bateriei${fresh ? '' : ' la ultima citire'}: $temperature grade Celsius',
                            child: ExcludeSemantics(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.thermostat_rounded,
                                            size: 17,
                                            color: context.tones.muted),
                                        const SizedBox(width: 4),
                                        Flexible(
                                            child: Text('$temperature °C',
                                                key: const Key(
                                                    'battery-temperature'),
                                                style: TextStyle(
                                                    color: fresh
                                                        ? null
                                                        : context.tones.muted,
                                                    fontSize: RonicType.section,
                                                    height: 1.2,
                                                    fontWeight:
                                                        FontWeight.w700))),
                                      ]),
                                  Text('Temperatură',
                                      style: TextStyle(
                                          color: context.tones.muted,
                                          fontSize: RonicType.caption,
                                          height: 1.2)),
                                ])))));
                if (stacked) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        percentage,
                        const SizedBox(height: 8),
                        thermometer
                      ]);
                }
                return Row(children: [
                  Expanded(child: percentage),
                  const SizedBox(width: 12),
                  thermometer,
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
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, box) {
                final charge = _MosIndicator(
                    key: const Key('battery-charge-mos'),
                    label: 'Încărcare',
                    enabled: sample.chargingEnabled,
                    fresh: fresh);
                final discharge = _MosIndicator(
                    key: const Key('battery-discharge-mos'),
                    label: 'Descărcare',
                    enabled: sample.dischargingEnabled,
                    fresh: fresh);
                if (dashboardNeedsSingleColumn(context, box.maxWidth)) {
                  return Column(
                      children: [charge, const SizedBox(height: 8), discharge]);
                }
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: charge),
                      const SizedBox(width: 12),
                      Expanded(child: discharge),
                    ]);
              }),
              if (heating != null) ...[
                const SizedBox(height: 8),
                BatteryHeatingIndicator(state: heating!, fresh: fresh),
              ],
            ])));
  }
}

class BatteryHeatingIndicator extends StatelessWidget {
  final HeatingState state;
  final bool fresh;
  const BatteryHeatingIndicator(
      {super.key, required this.state, required this.fresh});

  @override
  Widget build(BuildContext context) {
    final status = switch (state) {
      HeatingState.active => 'Activă',
      HeatingState.inactive => 'Oprită',
      HeatingState.unavailable => 'Stare indisponibilă',
    };
    final label = !fresh && state != HeatingState.unavailable
        ? 'Încălzire · Ultima citire: ${status.toLowerCase()}'
        : 'Încălzire · $status';
    final color = fresh && state == HeatingState.active
        ? context.tones.accentOrange
        : context.tones.muted;
    return Tooltip(
        message: state == HeatingState.unavailable
            ? 'Baterie marcată cu încălzire. Raportarea stării nu a fost încă observată de aplicație.'
            : 'Starea încălzirii transmisă de baterie${fresh ? '' : ' la ultima citire; datele nu sunt actualizate'}.',
        child: Semantics(
            label: label,
            child: ExcludeSemantics(
                child: Row(
                    key: const Key('battery-heating'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Icon(Icons.local_fire_department_outlined,
                      size: 17, color: color),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text(label,
                          style: TextStyle(
                              color: color,
                              fontSize: RonicType.caption,
                              height: 1.2,
                              fontWeight: FontWeight.w700))),
                ]))));
  }
}

class _MosIndicator extends StatelessWidget {
  final String label;
  final bool enabled, fresh;
  const _MosIndicator(
      {super.key,
      required this.label,
      required this.enabled,
      required this.fresh});

  @override
  Widget build(BuildContext context) {
    final state = enabled ? 'Permisă' : 'Oprită';
    final color = !fresh
        ? context.tones.muted
        : enabled
            ? context.tones.accentGreen
            : context.tones.muted;
    final description =
        '$label${fresh ? '' : ' la ultima citire'}: ${state.toLowerCase()}';
    return Tooltip(
        message: description,
        child: Semantics(
            label: description,
            child: ExcludeSemantics(
                child: Row(children: [
              Icon(enabled ? Icons.check_circle_outline : Icons.block,
                  size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(label,
                        style: TextStyle(
                            color: color,
                            fontSize: RonicType.caption,
                            height: 1.2,
                            fontWeight: FontWeight.w700)),
                    Text(state,
                        style: TextStyle(
                            color: color,
                            fontSize: RonicType.caption,
                            height: 1.2)),
                  ])),
            ]))));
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
