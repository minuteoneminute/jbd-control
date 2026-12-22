import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'palette.dart';
import 'protocol.dart';
import 'system_summary.dart';

/// A battery is a complete system on its own. No solar equipment or guessed
/// external source is drawn until a compatible controller is explicitly linked.
class BatteryFlowDiagram extends StatefulWidget {
  final BatterySample sample;
  final bool fresh;
  final VoidCallback onBatteryTap;
  const BatteryFlowDiagram(
      {super.key,
      required this.sample,
      required this.fresh,
      required this.onBatteryTap});

  @override
  State<BatteryFlowDiagram> createState() => _BatteryFlowDiagramState();
}

class _BatteryFlowDiagramState extends State<BatteryFlowDiagram>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2600));

  void _updateMotion() {
    if (widget.fresh &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.of(context)) {
      if (!motion.isAnimating) motion.repeat();
    } else {
      motion.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  @override
  void didUpdateWidget(covariant BatteryFlowDiagram oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateMotion();
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
      key: const Key('battery-energy-flow'),
      container: true,
      explicitChildNodes: true,
      label: widget.fresh
          ? 'Baterie: ${widget.sample.soc} la sută, '
              '${widget.sample.power.abs().toStringAsFixed(1)} wați, '
              '${_batteryDirection(widget.sample.power)}.'
          : 'Baterie: ultima citire, date neactuale.',
      child: AspectRatio(
          aspectRatio: 320 / 190,
          child: Stack(children: [
            Positioned.fill(
                child: ExcludeSemantics(
                    child: AnimatedBuilder(
                        animation: motion,
                        builder: (context, _) => CustomPaint(
                            painter: _BatteryFlowPainter(
                                widget.sample,
                                widget.fresh,
                                motion.value,
                                context.tones,
                                Theme.of(context).brightness ==
                                    Brightness.dark))))),
            Positioned.fill(
                child: Semantics(
                    button: true,
                    label: 'Deschide bateria',
                    child: InkWell(
                        key: const Key('battery-only-target'),
                        borderRadius: BorderRadius.circular(16),
                        onTap: widget.onBatteryTap))),
          ])));
}

String _batteryDirection(double power) => power > .5
    ? 'Se încarcă'
    : power < -.5
        ? 'Alimentează'
        : 'În repaus';

/// Live wiring illustration. The unmetered consumer branch stays neutral:
/// solar output minus battery net flow is not labelled as measured consumption.
class EnergyFlowDiagram extends StatefulWidget {
  final SystemSnapshot snapshot;
  final int soc;
  final double? panelWatts;
  final double? batteryTemperature, controllerTemperature;
  final VoidCallback? onBatteryTap, onSolarTap;
  const EnergyFlowDiagram(
      {super.key,
      required this.snapshot,
      required this.soc,
      this.panelWatts,
      this.batteryTemperature,
      this.controllerTemperature,
      this.onBatteryTap,
      this.onSolarTap});
  @override
  State<EnergyFlowDiagram> createState() => _EnergyFlowDiagramState();
}

class _EnergyFlowDiagramState extends State<EnergyFlowDiagram>
    with SingleTickerProviderStateMixin {
  late final AnimationController motion = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2600));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate =
        !MediaQuery.disableAnimationsOf(context) && TickerMode.of(context);
    if (animate) {
      motion.repeat();
    } else {
      motion.stop();
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final direction = s.batteryW > .5
        ? 'se încarcă'
        : s.batteryW < -.5
            ? 'se descarcă'
            : 'în repaus';
    return Semantics(
        key: const Key('system-energy-flow'),
        label:
            'Flux de energie. Solar: ${widget.panelWatts?.toStringAsFixed(1) ?? 'necunoscut'} wați. '
            'Controler: ${s.solarW.toStringAsFixed(1)} wați, ${s.solarA.toStringAsFixed(2)} amperi. '
            'Baterie: ${widget.soc} la sută, $direction, ${s.batteryW.abs().toStringAsFixed(1)} wați. '
            'Consumul total nu este măsurat.',
        container: true,
        explicitChildNodes: true,
        child: AspectRatio(
            aspectRatio: 320 / 350,
            child: LayoutBuilder(
                builder: (context, box) => Stack(children: [
                      Positioned.fill(
                          child: ExcludeSemantics(
                              child: AnimatedBuilder(
                                  animation: motion,
                                  builder: (context, _) => CustomPaint(
                                      painter: _EnergyFlowPainter(
                                          s,
                                          widget.soc,
                                          widget.panelWatts,
                                          widget.batteryTemperature,
                                          widget.controllerTemperature,
                                          motion.value,
                                          context.tones,
                                          Theme.of(context).brightness ==
                                              Brightness.dark))))),
                      if (widget.onSolarTap != null)
                        Positioned(
                            left: box.maxWidth * 27 / 320,
                            top: box.maxHeight * 137 / 350,
                            width: box.maxWidth * 96 / 320,
                            height: box.maxHeight * 92 / 350,
                            child: Semantics(
                                button: true,
                                label: 'Deschide controlerul solar',
                                child: InkWell(
                                    key: const Key('flow-solar-target'),
                                    onTap: widget.onSolarTap,
                                    borderRadius: BorderRadius.circular(12),
                                    child: const SizedBox.expand()))),
                      if (widget.onBatteryTap != null)
                        Positioned(
                            left: box.maxWidth * 215 / 320,
                            top: box.maxHeight * 140 / 350,
                            width: box.maxWidth * 78 / 320,
                            height: box.maxHeight * 90 / 350,
                            child: Semantics(
                                button: true,
                                label: 'Deschide bateria',
                                child: InkWell(
                                    key: const Key('flow-battery-target'),
                                    onTap: widget.onBatteryTap,
                                    borderRadius: BorderRadius.circular(12),
                                    child: const SizedBox.expand()))),
                    ]))));
  }
}

class _EnergyFlowPainter extends _FlowPainter {
  final SystemSnapshot snapshot;
  final int soc;
  final double? panelWatts;
  final double? batteryTemperature, controllerTemperature;
  _EnergyFlowPainter(
      this.snapshot,
      this.soc,
      this.panelWatts,
      this.batteryTemperature,
      this.controllerTemperature,
      super.phase,
      super.palette,
      super.dark);

  @override
  void paint(Canvas canvas, Size size) => paintSystem(canvas, size);

  @override
  bool shouldRepaint(covariant _EnergyFlowPainter old) =>
      old.phase != phase ||
      old.snapshot != snapshot ||
      old.soc != soc ||
      old.panelWatts != panelWatts ||
      old.batteryTemperature != batteryTemperature ||
      old.controllerTemperature != controllerTemperature ||
      old.palette != palette;

  void paintSystem(Canvas canvas, Size size) {
    paintConnectedSystem(canvas, size, snapshot, soc, panelWatts,
        batteryTemperature, controllerTemperature);
  }
}

abstract class _FlowPainter extends CustomPainter {
  final double phase;
  final RonicPalette palette;
  final bool dark;
  _FlowPainter(this.phase, this.palette, this.dark);
  Color get ink => palette.text;
  Color get muted => palette.muted;
  final amber = const Color(0xffffb35c);
  final green = const Color(0xff8bd34b);
  final red = const Color(0xffff8c81);

  void text(Canvas c, String text, Offset center,
      {double size = 12,
      Color? color,
      double width = 122,
      FontWeight weight = FontWeight.w500}) {
    final p = TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(
                fontFamily: 'Lato',
                fontSize: size,
                height: 1.15,
                color: color ?? ink,
                fontWeight: weight)),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr)
      ..layout(maxWidth: width);
    p.paint(c, Offset(center.dx - p.width / 2, center.dy - p.height / 2));
  }

  void cable(Canvas c, Path path, Color color,
      {bool flowing = false, bool reverse = false}) {
    c.drawPath(
        path.shift(const Offset(0, 5)),
        Paint()
          ..color = dark ? const Color(0xff080e0c) : const Color(0xffb3bcb0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    c.drawPath(
        path,
        Paint()
          ..color = color.withOpacity(.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round);
    c.drawPath(
        path,
        Paint()
          ..color = color.withOpacity(.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round);
    if (!flowing) return;
    for (final m in path.computeMetrics()) {
      for (var n = 0; n < 4; n++) {
        final t = (phase + n / 4) % 1;
        final at = m.getTangentForOffset(m.length * (reverse ? 1 - t : t));
        if (at != null) {
          c.drawCircle(at.position, 6, Paint()..color = color.withOpacity(.10));
          c.drawCircle(at.position, 2.4, Paint()..color = color);
        }
      }
      final arrow = m.getTangentForOffset(m.length * .55);
      if (arrow != null) {
        final a = arrow.angle + (reverse ? math.pi : 0);
        final tip = arrow.position;
        c.drawPath(
            Path()
              ..moveTo(
                  tip.dx - 5 * math.cos(a - .6), tip.dy - 5 * math.sin(a - .6))
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(
                  tip.dx - 5 * math.cos(a + .6), tip.dy - 5 * math.sin(a + .6)),
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.7
              ..strokeCap = StrokeCap.round);
      }
    }
  }

  void paintConnectedSystem(
      Canvas canvas,
      Size size,
      SystemSnapshot snapshot,
      int soc,
      double? panelWatts,
      double? batteryTemperature,
      double? controllerTemperature) {
    canvas.save();
    canvas.scale(size.width / 320);
    // Quiet background, with no arbitrary gauges or fabricated consumption.
    canvas.drawCircle(
        const Offset(160, 176),
        109,
        Paint()
          ..shader = RadialGradient(colors: [
            green.withOpacity(dark ? .035 : .06),
            green.withOpacity(0)
          ]).createShader(const Rect.fromLTWH(45, 61, 230, 230)));
    final solar = Path()
      ..moveTo(160, 79)
      ..cubicTo(160, 110, 130, 102, 123, 147);
    final controller = Path()
      ..moveTo(75, 229)
      ..cubicTo(75, 255, 118, 255, 170, 255);
    final battery = Path()
      ..moveTo(170, 255)
      ..cubicTo(212, 255, 254, 262, 254, 230);
    final consumers = Path()
      ..moveTo(170, 255)
      ..lineTo(170, 300);
    cable(canvas, solar, amber, flowing: (panelWatts ?? 0) > .5);
    cable(canvas, controller, green, flowing: snapshot.solarW > .5);
    cable(canvas, battery, snapshot.batteryW < -.5 ? red : green,
        flowing: snapshot.batteryW.abs() > .5, reverse: snapshot.batteryW < 0);
    cable(canvas, consumers, muted.withOpacity(.5));
    canvas.drawCircle(
        const Offset(170, 255),
        5,
        Paint()
          ..color = dark ? const Color(0xff18231b) : const Color(0xffe6efdf));
    canvas.drawCircle(const Offset(170, 255), 2.5, Paint()..color = green);

    text(canvas, 'PANOURI SOLARE', const Offset(160, 12),
        size: 10, color: muted, width: 180);
    // Tilted panel, frame, cells and stand.
    final panel = Path()
      ..moveTo(119, 28)
      ..lineTo(200, 28)
      ..lineTo(211, 75)
      ..lineTo(108, 75)
      ..close();
    canvas.drawPath(panel.shift(const Offset(0, 4)),
        Paint()..color = Colors.black.withOpacity(.15));
    canvas.drawPath(
        panel,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xff294354), Color(0xff142832)])
              .createShader(const Rect.fromLTWH(108, 28, 103, 47)));
    canvas.drawPath(
        panel,
        Paint()
          ..color = const Color(0xff739591)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    final grid = Paint()
      ..color = const Color(0xff8ebbb1).withOpacity(.45)
      ..strokeWidth = .8;
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(
          Offset(119 + 81 * i / 4, 28), Offset(108 + 103 * i / 4, 75), grid);
    }
    for (var i = 1; i < 3; i++) {
      final y = 28 + 47 * i / 3;
      final x = 119 - 11 * i / 3;
      canvas.drawLine(Offset(x, y), Offset(200 + 11 * i / 3, y), grid);
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(124, 83, 72, 21), const Radius.circular(9)),
        Paint()..color = palette.surface.withOpacity(.97));
    text(
        canvas,
        panelWatts == null ? '— W' : '${panelWatts.toStringAsFixed(1)} W',
        const Offset(160, 93),
        size: 13,
        color: palette.accentOrange);

    text(canvas, snapshot.sourceCount > 1 ? 'CONTROLERE' : 'CONTROLER',
        const Offset(75, 119),
        size: 10, color: muted);
    final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(27, 137, 96, 92), const Radius.circular(12));
    canvas.drawRRect(body.shift(const Offset(0, 4)),
        Paint()..color = Colors.black.withOpacity(.12));
    canvas.drawRRect(
        body,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? [const Color(0xff37413c), const Color(0xff202c25)]
                      : [const Color(0xffe5e9e3), const Color(0xffbbc8b7)])
              .createShader(const Rect.fromLTWH(27, 137, 96, 92)));
    canvas.drawRRect(
        body,
        Paint()
          ..color = palette.outline.withOpacity(.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    for (var i = 0; i < 7; i++) {
      canvas.drawLine(
          Offset(37 + i * 12, 147),
          Offset(37 + i * 12, 157),
          Paint()
            ..color = muted.withOpacity(.3)
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round);
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(40, 166, 70, 30), const Radius.circular(5)),
        Paint()..color = const Color(0xff0f1d13));
    text(canvas, 'RONIC', const Offset(75, 178),
        size: 11, color: green, weight: FontWeight.w700);
    text(canvas, 'SOLAR', const Offset(75, 188),
        size: 6, color: const Color(0xff90a58a));
    canvas.drawCircle(const Offset(44, 211), 2.5,
        Paint()..color = snapshot.solarW > .5 ? green : muted);
    for (var i = 0; i < 3; i++) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(61 + i * 14, 208, 8, 7),
              const Radius.circular(1.5)),
          Paint()..color = muted.withOpacity(.5));
    }
    text(canvas, '${snapshot.solarW.toStringAsFixed(1)} W',
        const Offset(75, 273),
        size: 14, color: palette.accentGreen);
    text(canvas, '${snapshot.solarA.toStringAsFixed(2)} A livrați',
        const Offset(75, 291),
        size: 10, color: muted);

    text(
        canvas,
        controllerTemperature == null
            ? '— °C'
            : '${controllerTemperature.toStringAsFixed(1)} °C',
        const Offset(75, 309),
        size: 10,
        color: muted);
    text(
        canvas,
        batteryTemperature == null
            ? '— °C'
            : '${batteryTemperature.toStringAsFixed(1)} °C',
        const Offset(254, 309),
        size: 10,
        color: muted);
    text(canvas, 'BATERIE', const Offset(254, 119), size: 10, color: muted);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(229, 132, 12, 8), const Radius.circular(2)),
        Paint()..color = red);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(267, 132, 12, 8), const Radius.circular(2)),
        Paint()..color = muted);
    final batteryBox = RRect.fromRectAndRadius(
        const Rect.fromLTWH(215, 140, 78, 90), const Radius.circular(12));
    canvas.drawRRect(batteryBox.shift(const Offset(0, 4)),
        Paint()..color = Colors.black.withOpacity(.12));
    canvas.drawRRect(
        batteryBox,
        Paint()
          ..color = dark ? const Color(0xff243327) : const Color(0xffe4eedc));
    canvas.drawRRect(
        batteryBox,
        Paint()
          ..color = palette.accentGreen.withOpacity(.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    canvas.save();
    canvas.clipRRect(batteryBox);
    final filled = 84 * soc.clamp(0, 100) / 100;
    canvas.drawRect(
        Rect.fromLTWH(219, 226 - filled, 70, filled),
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [green.withOpacity(.2), green.withOpacity(.04)])
              .createShader(const Rect.fromLTWH(219, 143, 70, 83)));
    canvas.restore();
    text(canvas, '$soc%', const Offset(254, 182),
        size: 23, color: palette.accentGreen, weight: FontWeight.w600);
    text(canvas, 'RONIC', const Offset(254, 213), size: 8, color: muted);
    final batteryColor =
        snapshot.batteryW < -.5 ? palette.accentRed : palette.accentGreen;
    text(canvas, '${snapshot.batteryW.abs().toStringAsFixed(1)} W',
        const Offset(254, 273),
        size: 14, color: batteryColor);
    text(
        canvas,
        snapshot.batteryW > .5
            ? 'Se încarcă'
            : snapshot.batteryW < -.5
                ? 'Alimentează'
                : 'În repaus',
        const Offset(254, 291),
        size: 10,
        color: muted);

    // Consumers have a physical branch but no claimed net reading.
    final home = Path()
      ..moveTo(155, 314)
      ..lineTo(170, 302)
      ..lineTo(185, 314)
      ..moveTo(158, 313)
      ..lineTo(158, 325)
      ..lineTo(182, 325)
      ..lineTo(182, 313)
      ..moveTo(167, 325)
      ..lineTo(167, 317)
      ..lineTo(173, 317)
      ..lineTo(173, 325);
    canvas.drawPath(
        home,
        Paint()
          ..color = muted
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    text(canvas, 'Consumatori', const Offset(170, 341), size: 10, color: muted);
    canvas.restore();
  }
}

class _BatteryFlowPainter extends _FlowPainter {
  final BatterySample sample;
  final bool fresh;
  _BatteryFlowPainter(
      this.sample, this.fresh, super.phase, super.palette, super.dark);

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 320);
    final color = !fresh
        ? muted
        : sample.power < -.5
            ? palette.accentRed
            : palette.accentGreen;
    c.drawCircle(
        const Offset(95, 92),
        85,
        Paint()
          ..shader = RadialGradient(
                  colors: [color.withOpacity(.10), color.withOpacity(0)])
              .createShader(const Rect.fromLTWH(10, 7, 170, 170)));
    final wire = Path()
      ..moveTo(125, 115)
      ..cubicTo(125, 167, 245, 167, 245, 140);
    // The branch represents battery net flow. Its other end deliberately has
    // no device: the battery alone cannot identify a charger or measure loads.
    cable(c, wire, color,
        flowing: fresh && sample.power.abs() > .5, reverse: sample.power > 0);
    text(c, 'BATERIE', const Offset(94, 19), size: 10, color: muted);
    for (final (x, terminalColor) in [(66.0, red), (110.0, muted)]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 32, 13, 9), const Radius.circular(2)),
          Paint()..color = terminalColor);
    }
    final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(47, 41, 96, 95), const Radius.circular(14));
    c.drawRRect(body.shift(const Offset(0, 4)),
        Paint()..color = Colors.black.withOpacity(.12));
    c.drawRRect(
        body,
        Paint()
          ..color = dark ? const Color(0xff243327) : const Color(0xffe4eedc));
    c.save();
    c.clipRRect(body);
    final fill = 87 * sample.soc.clamp(0, 100) / 100;
    c.drawRect(Rect.fromLTWH(51, 132 - fill, 88, fill),
        Paint()..color = color.withOpacity(.12));
    c.restore();
    c.drawRRect(
        body,
        Paint()
          ..color = color.withOpacity(.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    text(c, '${sample.soc}%', const Offset(95, 83),
        size: 28, color: color, weight: FontWeight.w600);
    text(c, 'RONIC', const Offset(95, 118), size: 9, color: muted);
    text(c, fresh ? _batteryDirection(sample.power) : 'Ultima citire',
        const Offset(236, 48),
        size: 12, color: muted, width: 140);
    text(c, '${sample.power.abs().toStringAsFixed(1)} W', const Offset(236, 76),
        size: 23, color: color, width: 140, weight: FontWeight.w600);
    text(c, '${sample.current.abs().toStringAsFixed(2)} A',
        const Offset(236, 101),
        size: 12, color: muted);
    final temperatures = sample.temperatures.where((v) => v.isFinite).toList()
      ..sort();
    text(
        c,
        temperatures.isEmpty
            ? '— °C'
            : '${temperatures.last.toStringAsFixed(1)} °C',
        const Offset(236, 121),
        size: 11,
        color: muted);
    text(c, 'Atinge bateria pentru detalii', const Offset(160, 177),
        size: 10, color: muted, width: 260);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _BatteryFlowPainter old) =>
      old.phase != phase ||
      old.sample != sample ||
      old.fresh != fresh ||
      old.palette != palette;
}
