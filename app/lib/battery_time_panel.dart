import 'product_ui.dart';
import 'package:flutter/material.dart';
import 'battery_time.dart';
import 'palette.dart';
import 'protocol.dart';
import 'current_average.dart';

class BatteryTimePanel extends StatelessWidget {
  final BatterySample sample;
  final bool fresh;
  final CurrentAverage? average;
  const BatteryTimePanel(
      {super.key, required this.sample, required this.fresh, this.average});

  @override
  Widget build(BuildContext context) {
    final times =
        BatteryTimes.calculate(sample, fresh: fresh, average: average);
    final tiles = [
      _TimeTile(
          estimate: times.charging,
          charging: true,
          color: context.tones.accentGreen,
          brand: ronicGreen),
      _TimeTile(
          estimate: times.discharging,
          charging: false,
          color: context.tones.accentRed,
          brand: context.tones.accentRed),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      tiles.first,
      const SizedBox(height: 8),
      tiles.last,
      const SizedBox(height: 8),
      const Align(
          alignment: Alignment.centerRight,
          child: ContextHelpButton(
              title: 'Despre estimările de timp',
              text:
                  'Estimări din curentul recent și capacitatea raportată de baterie. '
                  'Încărcarea finală, consumul și protecțiile pot modifica durata.')),
    ]);
  }
}

class _TimeTile extends StatelessWidget {
  final BatteryTimeEstimate estimate;
  final bool charging;
  final Color color, brand;
  const _TimeTile(
      {required this.estimate,
      required this.charging,
      required this.color,
      required this.brand});
  @override
  Widget build(BuildContext context) => Container(
      key: Key(charging ? 'charging-time' : 'discharging-time'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
          color: context.tones.surface,
          border: Border.all(color: context.tones.outline.withOpacity(.3)),
          borderRadius: BorderRadius.circular(RonicShape.card)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(charging ? Icons.battery_charging_full : Icons.battery_std_rounded,
            color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: double.infinity,
              child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(charging ? 'Încărcare la 100%' : 'Descărcare la 0%',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: RonicType.caption)),
                    Text(estimate.label,
                        style: TextStyle(
                            color: color,
                            fontSize: RonicType.section,
                            fontWeight: FontWeight.w700)),
                  ])),
          const SizedBox(height: 3),
          Text(estimate.explanation(charging: charging),
              style: TextStyle(
                  color: context.tones.muted, fontSize: RonicType.caption)),
        ])),
      ]));
}
