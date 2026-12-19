import 'dart:math';
import 'package:flutter/material.dart';
import 'parameters.dart';
import 'protocol.dart';

const mint = Color(0xff75edbe),
    muted = Color(0xff9aa9ae),
    surface = Color(0xff162329),
    backgroundColor = Color(0xff0c161b);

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
          borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 12)))
      ]));
}

Widget section(String title, {String? trailing}) => Row(children: [
      Expanded(
          child: Text(title,
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.w600))),
      if (trailing != null)
        Text(trailing, style: const TextStyle(color: mint, fontSize: 12))
    ]);
Widget detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(children: [
      Text(label, style: const TextStyle(color: muted, fontSize: 13)),
      const SizedBox(width: 16),
      Expanded(
          child: Text(value,
              textAlign: TextAlign.end, style: const TextStyle(fontSize: 13)))
    ]));
Widget status(String title, bool enabled) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 6),
      Text(enabled ? 'Activ' : 'Oprit',
          style: TextStyle(
              color: enabled ? mint : Colors.orangeAccent,
              fontWeight: FontWeight.w600))
    ]);
Widget metric(
        String label, String value, String unit, IconData icon, double width) =>
    SizedBox(
        width: width,
        child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: mint, size: 19),
                      const SizedBox(height: 15),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('$value $unit',
                              style: const TextStyle(
                                  fontSize: 26, fontWeight: FontWeight.w600))),
                      const SizedBox(height: 5),
                      Text(label,
                          style: const TextStyle(color: muted, fontSize: 11))
                    ]))));
String dateTime(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
String chemistryName(Chemistry v) => switch (v) {
      Chemistry.unknown => 'Nespecificată',
      Chemistry.lifepo4 => 'LiFePO₄',
      Chemistry.lithiumIon => 'Li-ion / NMC'
    };
String estimate(BatterySample s) {
  if (s.current > -.1) return 'Autonomia se estimează în timpul descărcării';
  final hours = s.remaining / s.current.abs();
  if (!hours.isFinite || hours > 999) {
    return 'Consum prea mic pentru o estimare utilă';
  }
  final minutes = (hours * 60).round();
  return '≈ ${minutes ~/ 60} h ${minutes % 60} min la consumul actual';
}

class SocPainter extends CustomPainter {
  final double value;
  SocPainter(this.value);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(8, 8, size.width - 16, size.height - 16);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
        rect, pi * .75, pi * 1.5, false, p..color = const Color(0xff2a3a40));
    canvas.drawArc(
        rect, pi * .75, pi * 1.5 * value.clamp(0, 1), false, p..color = mint);
  }

  @override
  bool shouldRepaint(SocPainter oldDelegate) => oldDelegate.value != value;
}

class TrendPainter extends CustomPainter {
  final List<BatterySample> data;
  final double Function(BatterySample) value;
  TrendPainter(this.data, this.value);
  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final low = data.map(value).reduce(min), high = data.map(value).reduce(max);
    final range = max(high - low, .01),
        start = data.first.time.millisecondsSinceEpoch;
    final duration = max(1, data.last.time.millisecondsSinceEpoch - start);
    for (var i = 0; i < 4; i++) {
      final y = 8 + (size.height - 16) * i / 3;
      canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          Paint()
            ..color = const Color(0xff2a3a40)
            ..strokeWidth = 1);
    }
    final path = Path();
    final step = max(1, (data.length / 500).ceil());
    bool newSegment = true;
    for (var i = 0; i < data.length; i++) {
      if (i > 0 && data[i].time.difference(data[i - 1].time).inSeconds > 65) {
        newSegment = true;
      }
      if (i % step != 0 && i != data.length - 1 && !newSegment) continue;
      final item = data[i];
      final x =
          (item.time.millisecondsSinceEpoch - start) / duration * size.width;
      final y =
          size.height - 8 - (value(item) - low) / range * (size.height - 16);
      if (newSegment) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      newSegment = false;
      canvas.drawCircle(
          Offset(x, y), data.length == 1 ? 4 : 1, Paint()..color = mint);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = mint
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(TrendPainter oldDelegate) => true;
}
