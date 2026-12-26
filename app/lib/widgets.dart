import 'measurement_value.dart';
import 'display_preferences.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'parameters.dart';
import 'palette.dart';
export 'palette.dart';

/// Keep secondary information accessible without making the live view a report.
class InformationGroup extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  const InformationGroup(
      {super.key, required this.title, this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) => Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: RememberedExpansionTile(
          preferenceKey: 'information-group-$title',
          title: Text(title,
              style: const TextStyle(
                  fontSize: RonicType.body, fontWeight: FontWeight.w700)),
          subtitle: subtitle == null
              ? null
              : Text(subtitle!,
                  style: const TextStyle(fontSize: RonicType.caption)),
          children: children));
}

class Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const Notice(
      {super.key, required this.icon, required this.text, required this.color});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: color.withOpacity(.08),
          borderRadius: BorderRadius.circular(RonicShape.control)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: TextStyle(color: color, fontSize: RonicType.body)))
      ]));
}

Widget section(String title, {String? trailing}) => Builder(
    builder: (context) => Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: RonicType.section,
                      fontWeight: FontWeight.w700))),
          if (trailing != null)
            Text(trailing,
                style: TextStyle(
                    color: context.tones.accentGreen,
                    fontSize: RonicType.caption))
        ]));
Widget detail(String label, String value) => Builder(
    builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      color: context.tones.muted, fontSize: RonicType.body))),
          const SizedBox(width: 16),
          Expanded(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      fontSize: RonicType.body,
                      fontFeatures: [FontFeature.tabularFigures()])))
        ])));
Widget status(String title, bool enabled) => Builder(
    builder: (context) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  color: context.tones.muted, fontSize: RonicType.caption)),
          const SizedBox(height: 6),
          Text(enabled ? 'Activ' : 'Oprit',
              style: TextStyle(
                  color: enabled
                      ? context.tones.accentGreen
                      : context.tones.warning,
                  fontWeight: FontWeight.w700))
        ]));
Widget metric(
        String label, String value, String unit, IconData icon, double width,
        {Color? color, Key? key}) =>
    Builder(
        builder: (context) => SizedBox(
            width: width,
            child: Card(
                key: key,
                margin: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(icon,
                                    color: color ?? context.tones.accentGreen,
                                    size: 17),
                                const SizedBox(width: 6),
                                Expanded(
                                    child: Text(label,
                                        style: TextStyle(
                                            color: color ?? context.tones.muted,
                                            fontSize: RonicType.caption,
                                            fontWeight: FontWeight.w700))),
                              ]),
                          const SizedBox(height: 8),
                          FittedBox(
                              fit: BoxFit.scaleDown,
                              child: MeasurementValue(value, unit,
                                  size: RonicType.value, color: color)),
                        ])))));
String dateTime(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
String chemistryName(Chemistry v) => switch (v) {
      Chemistry.unknown => 'Nespecificată',
      Chemistry.lifepo4 => 'LiFePO₄',
      Chemistry.lithiumIon => 'Li-ion / NMC'
    };

class SocPainter extends CustomPainter {
  final double value;
  final Color color, track;
  SocPainter(this.value, {this.color = accentGreen, this.track = outline});
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(8, 8, size.width - 16, size.height - 16);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, pi * .75, pi * 1.5, false, p..color = track);
    canvas.drawArc(
        rect, pi * .75, pi * 1.5 * value.clamp(0, 1), false, p..color = color);
  }

  @override
  bool shouldRepaint(SocPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}
