import 'package:flutter/material.dart';
import 'palette.dart';

/// Native, scalable text: stable digit widths with a quieter unit.
class MeasurementValue extends StatelessWidget {
  final String value, unit;
  final double size;
  final Color? color;
  const MeasurementValue(this.value, this.unit,
      {super.key, this.size = 24, this.color});

  factory MeasurementValue.formatted(String text,
      {double size = 24, Color? color}) {
    final separator = text.lastIndexOf(' ');
    const units = {'V', 'A', 'W', 'Wh', 'kWh', 'Ah', '°C'};
    if (separator > 0 && units.contains(text.substring(separator + 1))) {
      return MeasurementValue(
          text.substring(0, separator), text.substring(separator + 1),
          size: size, color: color);
    }
    return MeasurementValue(text, '', size: size, color: color);
  }

  @override
  Widget build(BuildContext context) => Text.rich(
      TextSpan(children: [
        TextSpan(text: value),
        TextSpan(
            text: unit.isEmpty ? '' : '${unit == '%' ? '' : ' '}$unit',
            style: TextStyle(
                fontSize: (size * .68).clamp(12, size),
                color: context.tones.muted)),
      ]),
      style: TextStyle(
          fontSize: size,
          height: 1.15,
          color: color ?? context.tones.text,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()]));
}
