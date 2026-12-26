import 'palette.dart';
import 'measurement_value.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'protocol.dart';
import 'system_summary.dart';

/// A battery is a complete system on its own. No solar equipment or guessed
/// external source is drawn until a compatible controller is explicitly linked.
class BatteryFlowDiagram extends StatefulWidget {
  final BatterySample sample;
  final bool fresh;
  final bool reconnect;
  final bool showHint, showSoc;
  final VoidCallback onBatteryTap;
  const BatteryFlowDiagram(
      {super.key,
      required this.sample,
      required this.fresh,
      this.reconnect = false,
      this.showHint = true,
      this.showSoc = false,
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
        widget.sample.power.abs() > .5 &&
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
          : 'Baterie: datele nu sunt actualizate.',
      child: LayoutBuilder(builder: (context, box) {
        // The guide embeds a non-interactive preview in a fixed-height slot.
        // The dashboard keeps natural height and honours enlarged text.
        final preview = box.hasBoundedHeight;
        final stacked = !preview &&
            (box.maxWidth < 260 ||
                MediaQuery.textScalerOf(context).scale(12) > 17);
        final color = !widget.fresh
            ? context.tones.muted
            : widget.sample.power < -.5
                ? context.tones.accentRed
                : context.tones.accentGreen;
        final temperatures = widget.sample.temperatures
            .where((v) => v.isFinite)
            .toList()
          ..sort();
        final picture = SizedBox(
            height: 164,
            width: stacked ? 170 : null,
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
                                Brightness.dark)))));
        final values = Column(
            crossAxisAlignment:
                stacked ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.showSoc) ...[
                MeasurementValue('${widget.sample.soc}', '%',
                    size: RonicType.hero),
                const SizedBox(height: 6),
              ],
              Text(
                  widget.fresh
                      ? _batteryDirection(widget.sample.power)
                      : 'Ultima citire',
                  style: TextStyle(
                      fontSize: RonicType.caption, color: context.tones.muted)),
              const SizedBox(height: 5),
              MeasurementValue(
                  widget.sample.power.abs().toStringAsFixed(1), 'W',
                  color: color),
              const SizedBox(height: 5),
              MeasurementValue(
                  widget.sample.current.abs().toStringAsFixed(2), 'A',
                  size: 16, color: color),
              Text('${widget.sample.voltage.toStringAsFixed(2)} V',
                  style: TextStyle(
                      fontSize: RonicType.caption, color: context.tones.muted)),
              const SizedBox(height: 6),
              Text(
                  temperatures.isEmpty
                      ? '— °C'
                      : '${temperatures.last.toStringAsFixed(1)} °C',
                  style: TextStyle(
                      fontSize: RonicType.caption, color: context.tones.muted)),
            ]);
        final content = Semantics(
            button: true,
            label:
                widget.reconnect ? 'Reconectează bateria' : 'Deschide bateria',
            child: InkWell(
                key: const Key('battery-only-target'),
                borderRadius: BorderRadius.circular(RonicShape.card),
                onTap: widget.onBatteryTap,
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (stacked) ...[picture, values] else
                        Row(children: [
                          Expanded(child: picture),
                          const SizedBox(width: 14),
                          Expanded(child: values)
                        ]),
                      if (widget.showHint) ...[
                        const SizedBox(height: 4),
                        Text(
                            widget.reconnect
                                ? 'Atinge pentru reconectare'
                                : 'Atinge bateria pentru detalii',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: context.tones.muted)),
                      ],
                    ]))));
        return preview
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: 320, child: content))
            : content;
      }));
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
  final AdditionalInputEstimate? additionalInput;
  final int soc;
  final double? panelWatts;
  final double? batteryTemperature, controllerTemperature;
  final VoidCallback? onBatteryTap, onSolarTap, onPanelTap;
  const EnergyFlowDiagram(
      {super.key,
      required this.snapshot,
      this.additionalInput,
      required this.soc,
      this.panelWatts,
      this.batteryTemperature,
      this.controllerTemperature,
      this.onBatteryTap,
      this.onSolarTap,
      this.onPanelTap});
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
            'Flux de energie. ${s.hasSolarInput ? 'Solar: ${widget.panelWatts?.toStringAsFixed(1) ?? 'necunoscut'} wați. ' : 'DC-DC. '}'
            'Controler: ${s.solarW.toStringAsFixed(1)} wați, ${s.solarA.toStringAsFixed(2)} amperi. '
            'Baterie: ${widget.soc} la sută, $direction, ${s.batteryW.abs().toStringAsFixed(1)} wați. '
            '${widget.additionalInput == null ? '' : 'Aport suplimentar estimat: ${widget.additionalInput!.watts.toStringAsFixed(1)} wați, ${widget.additionalInput!.amps.toStringAsFixed(2)} amperi. Sursa nu este identificată. '}'
            'Consumul total nu este măsurat.',
        container: true,
        explicitChildNodes: true,
        child: AspectRatio(
            aspectRatio: 320 / 248,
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
                                          widget.additionalInput,
                                          motion.value,
                                          context.tones,
                                          Theme.of(context).brightness ==
                                              Brightness.dark))))),
                      if (widget.onPanelTap != null)
                        Positioned(
                            left: box.maxWidth * 116 / 320,
                            top: box.maxHeight * 4 / 248,
                            width: box.maxWidth * 92 / 320,
                            height: box.maxHeight * 56 / 248,
                            child: Semantics(
                                button: true,
                                label: 'Configurează panourile',
                                child: InkWell(
                                    key: const Key('flow-panel-target'),
                                    onTap: widget.onPanelTap,
                                    borderRadius: BorderRadius.circular(8),
                                    child: const SizedBox.expand()))),
                      if (widget.onSolarTap != null)
                        Positioned(
                            left: box.maxWidth * 30 / 320,
                            top: box.maxHeight * 95 / 248,
                            width: box.maxWidth * 80 / 320,
                            height: box.maxHeight * 64 / 248,
                            child: Semantics(
                                button: true,
                                label: 'Deschide controlerul solar',
                                child: InkWell(
                                    key: const Key('flow-solar-target'),
                                    onTap: widget.onSolarTap,
                                    borderRadius: BorderRadius.circular(
                                        RonicShape.control),
                                    child: const SizedBox.expand()))),
                      if (widget.onBatteryTap != null)
                        Positioned(
                            left: box.maxWidth * 224 / 320,
                            top: box.maxHeight * 90 / 248,
                            width: box.maxWidth * 80 / 320,
                            height: box.maxHeight * 80 / 248,
                            child: Semantics(
                                button: true,
                                label: 'Deschide bateria',
                                child: InkWell(
                                    key: const Key('flow-battery-target'),
                                    onTap: widget.onBatteryTap,
                                    borderRadius: BorderRadius.circular(
                                        RonicShape.control),
                                    child: const SizedBox.expand()))),
                    ]))));
  }
}

class _EnergyFlowPainter extends _FlowPainter {
  final SystemSnapshot snapshot;
  final AdditionalInputEstimate? additionalInput;
  final int soc;
  final double? panelWatts;
  final double? batteryTemperature, controllerTemperature;
  _EnergyFlowPainter(
      this.snapshot,
      this.soc,
      this.panelWatts,
      this.batteryTemperature,
      this.controllerTemperature,
      this.additionalInput,
      super.phase,
      super.palette,
      super.dark);

  @override
  void paint(Canvas canvas, Size size) => paintSystem(canvas, size);

  @override
  bool shouldRepaint(covariant _EnergyFlowPainter old) =>
      old.additionalInput != additionalInput ||
      old.phase != phase ||
      old.snapshot != snapshot ||
      old.soc != soc ||
      old.panelWatts != panelWatts ||
      old.batteryTemperature != batteryTemperature ||
      old.controllerTemperature != controllerTemperature ||
      old.palette != palette;

  void paintSystem(Canvas canvas, Size size) {
    paintConnectedSystem(canvas, size, snapshot, soc, panelWatts,
        batteryTemperature, controllerTemperature, additionalInput);
  }
}

abstract class _FlowPainter extends CustomPainter {
  final double phase;
  final RonicPalette palette;
  final bool dark;
  _FlowPainter(this.phase, this.palette, this.dark);
  Color get ink => palette.text;
  Color get muted => palette.muted;
  Color get amber => palette.accentOrange;
  Color get green => palette.accentGreen;
  Color get red => palette.accentRed;

  void text(Canvas c, String text, Offset center,
      {double size = 12,
      Color? color,
      double width = 122,
      FontWeight weight = FontWeight.w700}) {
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
        path.shift(const Offset(0, 1.5)),
        Paint()
          ..color = Colors.black.withOpacity(dark ? .22 : .10)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round);
    c.drawPath(
        path,
        Paint()
          ..color = dark ? const Color(0xff303c37) : const Color(0xffb7c1ba)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    c.drawPath(
        path,
        Paint()
          ..color = color.withOpacity(.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round);
    if (!flowing) return;
    for (final m in path.computeMetrics()) {
      for (var n = 0; n < 2; n++) {
        final progress = (phase + n / 2) % 1;
        final at = m.length * (reverse ? 1 - progress : progress);
        c.drawPath(
            m.extractPath(math.max(0, at - 9), math.min(m.length, at + 3)),
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.8
              ..strokeCap = StrokeCap.round);
      }
      final arrow = m.getTangentForOffset(m.length * .55);
      if (arrow != null) {
        final a = arrow.angle + (reverse ? math.pi : 0);
        final tip = arrow.position;
        c.drawPath(
            Path()
              ..moveTo(
                  tip.dx - 4 * math.cos(a - .6), tip.dy - 4 * math.sin(a - .6))
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(
                  tip.dx - 4 * math.cos(a + .6), tip.dy - 4 * math.sin(a + .6)),
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.3
              ..strokeCap = StrokeCap.round);
      }
    }
  }

  Offset positiveTerminal(Rect box) =>
      Offset(box.left + box.width * .26, box.top + box.height * 16 / 104);
  Offset negativeTerminal(Rect box) =>
      Offset(box.left + box.width * .74, box.top + box.height * 16 / 104);

  /// One piece of device artwork is shared by the standalone and paired views.
  /// Only the segment rail represents SoC; case shading is purely decorative.
  void batteryCase(Canvas c, Rect box, int soc,
      {required bool fresh, bool charging = false}) {
    c.save();
    c.translate(box.left, box.top);
    c.scale(box.width / 100, box.height / 104);
    final level = fresh ? const Color(0xff9cdd63) : const Color(0xffa3ada6);
    c.drawOval(
        const Rect.fromLTWH(5, 95, 92, 7),
        Paint()
          ..color = Colors.black.withOpacity(dark ? .22 : .12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    for (final x in [20.0, 70.0]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 92, 13, 7), const Radius.circular(2)),
          Paint()..color = const Color(0xff1a2420));
    }
    // Rear handle and lid: a small perspective offset gives the case depth.
    final handle = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(RRect.fromRectAndRadius(
          const Rect.fromLTWH(36, 5, 29, 17), const Radius.circular(5)))
      ..addRRect(RRect.fromRectAndRadius(
          const Rect.fromLTWH(41, 9, 19, 9), const Radius.circular(2)));
    c.drawPath(handle, Paint()..color = const Color(0xff5d6b64));
    c.drawPath(
        Path()
          ..moveTo(88, 28)
          ..lineTo(96, 18)
          ..lineTo(96, 86)
          ..lineTo(88, 96)
          ..close(),
        Paint()
          ..shader = const LinearGradient(
                  colors: [Color(0xff293631), Color(0xff14201b)])
              .createShader(const Rect.fromLTWH(88, 18, 8, 78)));
    final lid = Path()
      ..moveTo(8, 28)
      ..lineTo(18, 18)
      ..lineTo(96, 18)
      ..lineTo(88, 28)
      ..close();
    c.drawPath(
        lid,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xff738079), Color(0xff46584e)])
              .createShader(const Rect.fromLTWH(8, 18, 88, 10)));
    c.drawPath(
        lid,
        Paint()
          ..color = const Color(0xff9aa79d).withOpacity(.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7);
    final front = RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, 28, 80, 68), const Radius.circular(8));
    c.drawRRect(
        front,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xff42534a),
                Color(0xff27362e),
                Color(0xff202d26)
              ]).createShader(const Rect.fromLTWH(8, 28, 80, 68)));
    c.drawRRect(
        front,
        Paint()
          ..color = const Color(0xff91a28e).withOpacity(.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8);
    c.drawLine(
        const Offset(11, 40),
        const Offset(85, 40),
        Paint()
          ..color = const Color(0xffa4b69c).withOpacity(.16)
          ..strokeWidth = .7);
    text(c, 'RONIC', const Offset(48, 36),
        size: 7.5, color: const Color(0xffb9c9b0), weight: FontWeight.w700);
    final screen = RRect.fromRectAndRadius(
        const Rect.fromLTWH(17, 46, 62, 31), const Radius.circular(5));
    c.drawRRect(
        screen,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xff0a1710), Color(0xff13251a)])
              .createShader(const Rect.fromLTWH(17, 46, 62, 31)));
    c.drawRRect(
        screen,
        Paint()
          ..color = const Color(0xff70806a).withOpacity(.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6);
    text(c, '${soc.clamp(0, 100)}%', const Offset(48, 62),
        size: 24, color: level, width: 60, weight: FontWeight.w700);
    // A partially filled final segment keeps 1%, 99% and 100% distinct.
    for (var i = 0; i < 10; i++) {
      final segment = Rect.fromLTWH(20 + i * 5.7, 82, 4.1, 3);
      final shape = RRect.fromRectAndRadius(segment, const Radius.circular(.8));
      c.drawRRect(shape, Paint()..color = const Color(0xff0e1c14));
      final fraction = (soc.clamp(0, 100) / 10 - i).clamp(0.0, 1.0);
      if (fraction > 0) {
        c.save();
        c.clipRRect(shape);
        c.drawRect(
            Rect.fromLTWH(segment.left, segment.top, segment.width * fraction,
                segment.height),
            Paint()..color = level);
        c.restore();
      }
    }
    text(c, 'ENERGY', const Offset(48, 91),
        size: 4.8, color: const Color(0xff94a58d));
    if (charging && fresh) {
      c.drawPath(
          Path()
            ..moveTo(83, 49)
            ..lineTo(79, 56)
            ..lineTo(82, 56)
            ..lineTo(79, 63)
            ..lineTo(85, 54)
            ..lineTo(82, 54)
            ..close(),
          Paint()..color = level);
    }
    for (final p in [
      const Offset(13, 34),
      const Offset(83, 34),
      const Offset(13, 91),
      const Offset(83, 91)
    ]) {
      c.drawCircle(p, 1.1, Paint()..color = const Color(0xff819184));
      c.drawLine(
          p - const Offset(.6, 0),
          p + const Offset(.6, 0),
          Paint()
            ..color = const Color(0xff26372c)
            ..strokeWidth = .65);
    }
    // Insulated red/black bases with metal studs and polarity markings.
    for (final (x, color, polarity) in [
      (26.0, const Color(0xffd75a4c), '+'),
      (74.0, const Color(0xff202a25), '−')
    ]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, 19), width: 15, height: 7),
              const Radius.circular(2)),
          Paint()..color = color);
      c.drawOval(Rect.fromCenter(center: Offset(x, 16), width: 12, height: 5),
          Paint()..color = color);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x - 2.4, 10, 4.8, 7), const Radius.circular(1)),
          Paint()..color = const Color(0xffb7c0b9));
      c.drawOval(Rect.fromCenter(center: Offset(x, 10), width: 4.8, height: 2),
          Paint()..color = const Color(0xffe0e5df));
      text(c, polarity, Offset(x + 11, 23),
          size: 7, color: const Color(0xffc7d1c4));
    }
    c.restore();
  }

  void solarPanel(Canvas c, Rect rect) {
    c.save();
    c.translate(rect.left, rect.top);
    c.scale(rect.width / 100, rect.height / 50);
    final face = Path()
      ..moveTo(13, 1)
      ..lineTo(87, 1)
      ..lineTo(99, 45)
      ..lineTo(1, 45)
      ..close();
    c.drawPath(face.shift(const Offset(0, 3)),
        Paint()..color = const Color(0xff263a40));
    c.drawPath(
        face,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xffb4c8ca),
                Color(0xff506e75),
                Color(0xff91a9ac)
              ]).createShader(const Rect.fromLTWH(0, 0, 100, 45)));
    Offset point(double u, double v) =>
        Offset(15 - v * 11 + u * (70 + v * 22), 3 + v * 39);
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 5; col++) {
        final x = col / 5, y = row / 3;
        final p = Path()
          ..moveTo(point(x + .012, y + .018).dx, point(x + .012, y + .018).dy);
        for (final v in [
          point(x + .188, y + .018),
          point(x + .188, y + .315),
          point(x + .012, y + .315)
        ]) {
          p.lineTo(v.dx, v.dy);
        }
        p.close();
        c.drawPath(
            p,
            Paint()
              ..shader = const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xff24506c), Color(0xff102b40)])
                  .createShader(const Rect.fromLTWH(0, 0, 100, 45)));
      }
    }
    c.save();
    c.clipPath(face);
    c.drawPath(
        Path()
          ..moveTo(19, 0)
          ..lineTo(40, 0)
          ..lineTo(74, 45)
          ..lineTo(52, 45)
          ..close(),
        Paint()..color = const Color(0xffd0edfa).withOpacity(.10));
    c.drawLine(
        const Offset(5, 44),
        const Offset(97, 44),
        Paint()
          ..color = const Color(0xffd4e4e6)
          ..strokeWidth = .7);
    c.restore();
    c.drawLine(
        const Offset(22, 48),
        const Offset(78, 48),
        Paint()
          ..color = muted.withOpacity(.4)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
    c.restore();
  }

  void controllerCase(Canvas c, Rect rect, double watts) {
    c.save();
    c.translate(rect.left, rect.top);
    c.scale(rect.width / 100, rect.height / 80);
    c.drawOval(
        const Rect.fromLTWH(3, 70, 96, 10),
        Paint()
          ..color = Colors.black.withOpacity(.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    final back = RRect.fromRectAndRadius(
        const Rect.fromLTWH(4, 0, 92, 70), const Radius.circular(7));
    c.drawRRect(
        back,
        Paint()
          ..shader = const LinearGradient(
                  colors: [Color(0xff64716e), Color(0xff25332e)])
              .createShader(const Rect.fromLTWH(4, 0, 92, 70)));
    for (var i = 0; i < 12; i++) {
      c.drawLine(
          Offset(10 + i * 7, 4),
          Offset(10 + i * 7, 19),
          Paint()
            ..color = const Color(0xff101f1a)
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round);
      c.drawLine(
          Offset(11 + i * 7, 4),
          Offset(11 + i * 7, 17),
          Paint()
            ..color = const Color(0xff9aaba3).withOpacity(.4)
            ..strokeWidth = .7);
    }
    final front = RRect.fromRectAndRadius(
        const Rect.fromLTWH(7, 18, 86, 51), const Radius.circular(7));
    c.drawRRect(
        front,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xff4a5a50),
                Color(0xff25372c),
                Color(0xff19291f)
              ]).createShader(const Rect.fromLTWH(7, 18, 86, 51)));
    c.drawRRect(
        front,
        Paint()
          ..color = const Color(0xff9caf9e).withOpacity(.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7);
    text(c, 'RONIC', const Offset(49, 26),
        size: 6, color: const Color(0xffc1cdb9), weight: FontWeight.w700);
    c.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(20, 33, 59, 23), const Radius.circular(4)),
        Paint()..color = const Color(0xff0a1b11));
    c.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(20, 33, 59, 23), const Radius.circular(4)),
        Paint()
          ..color = const Color(0xff728668).withOpacity(.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6);
    text(c, watts < .5 ? 'VEGHE' : '${watts.toStringAsFixed(0)} W',
        const Offset(49, 45),
        size: watts < .5 ? 10 : 14,
        color: const Color(0xff9cdd63),
        weight: FontWeight.w700,
        width: 55);
    c.drawCircle(
        const Offset(84, 27),
        1.8,
        Paint()
          ..color =
              watts > .5 ? const Color(0xff9cdd63) : const Color(0xff78847b));
    for (var i = 0; i < 3; i++) {
      c.drawCircle(Offset(39 + i * 11, 62), 2.4,
          Paint()..color = const Color(0xff758378));
      c.drawCircle(Offset(39 + i * 11, 61.6), 1.5,
          Paint()..color = const Color(0xffa4b09f));
    }
    for (final x in [12.0, 88.0]) {
      c.drawCircle(
          Offset(x, 23), 1.3, Paint()..color = const Color(0xff97a697));
      c.drawCircle(
          Offset(x, 64), 1.3, Paint()..color = const Color(0xff97a697));
    }
    c.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(26, 69, 49, 8), const Radius.circular(2)),
        Paint()..color = const Color(0xff19251f));
    for (var i = 0; i < 6; i++) {
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(28 + i * 7.5, 70, 5.5, 6),
              const Radius.circular(.7)),
          Paint()
            ..color =
                i.isEven ? const Color(0xffb46651) : const Color(0xff4b5c51));
      c.drawCircle(Offset(30.7 + i * 7.5, 72.2), .9,
          Paint()..color = const Color(0xffd2d3bb));
    }
    c.restore();
  }

  void paintConnectedSystem(
      Canvas canvas,
      Size size,
      SystemSnapshot snapshot,
      int soc,
      double? panelWatts,
      double? batteryTemperature,
      double? controllerTemperature,
      AdditionalInputEstimate? additionalInput) {
    canvas.save();
    canvas.scale(size.width / 320);
    canvas.drawCircle(
        const Offset(165, 133),
        108,
        Paint()
          ..shader = RadialGradient(
                  colors: [green.withOpacity(.045), green.withOpacity(0)])
              .createShader(const Rect.fromLTWH(57, 25, 216, 216)));
    final solar = Path()
      ..moveTo(160, 48)
      ..cubicTo(160, 87, 105, 70, 105, 104);
    final output = Path()
      ..moveTo(70, 159)
      ..cubicTo(70, 180, 125, 180, 167, 180);
    const batteryBox = Rect.fromLTWH(224, 90, 80, 80);
    final positive = positiveTerminal(batteryBox);
    final negative = negativeTerminal(batteryBox);
    final batteryWire = Path()
      ..moveTo(167, 180)
      ..cubicTo(202, 180, 218, 185, 218, 150)
      ..cubicTo(218, 120, 228, 101, positive.dx, positive.dy);
    final returnWire = Path()
      ..moveTo(167, 186)
      ..cubicTo(201, 186, 222, 193, 222, 154)
      ..cubicTo(222, 109, 224, 91, 254, 91)
      ..cubicTo(270, 91, 279, 94, negative.dx, negative.dy);
    cable(canvas, returnWire, muted.withOpacity(.4));
    if (snapshot.hasSolarInput) {
      cable(canvas, solar, amber, flowing: (panelWatts ?? 0) > .5);
    }
    cable(canvas, output, green, flowing: snapshot.solarW > .5);
    cable(canvas, batteryWire, snapshot.batteryW < -.5 ? red : green,
        flowing: snapshot.batteryW.abs() > .5, reverse: snapshot.batteryW < 0);
    cable(
        canvas,
        Path()
          ..moveTo(167, 180)
          ..lineTo(167, 209),
        muted.withOpacity(.45));
    canvas.drawCircle(const Offset(167, 180), 3, Paint()..color = green);
    if (snapshot.hasSolarInput) {
      text(canvas, 'PANOURI', const Offset(160, 7), size: 9, color: muted);
      solarPanel(canvas, const Rect.fromLTWH(126, 16, 68, 32));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(124, 52, 72, 20), const Radius.circular(8)),
          Paint()..color = palette.surface);
      text(
          canvas,
          panelWatts == null ? '— W' : '${panelWatts.toStringAsFixed(1)} W',
          const Offset(160, 62),
          size: 12,
          color: palette.accentOrange);
    }
    if (additionalInput != null) {
      final extraColor =
          dark ? const Color(0xff8bc9ff) : const Color(0xff155c97);
      cable(
          canvas,
          Path()
            ..moveTo(74, 34)
            ..cubicTo(119, 34, 117, 130, 125, 156)
            ..quadraticBezierTo(130, 175, 167, 180),
          extraColor,
          flowing: true);
      text(canvas, 'ALTĂ SURSĂ', const Offset(54, 7), size: 9, color: muted);
      final box = RRect.fromRectAndRadius(
          const Rect.fromLTWH(34, 20, 40, 26), const Radius.circular(5));
      canvas.drawRRect(box, Paint()..color = palette.surface);
      canvas.drawRRect(
          box,
          Paint()
            ..color = extraColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4);
      canvas.drawPath(
          Path()
            ..moveTo(56, 24)
            ..lineTo(49, 34)
            ..lineTo(55, 34)
            ..lineTo(52, 42)
            ..lineTo(61, 31)
            ..lineTo(55, 31),
          Paint()
            ..color = extraColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
      text(canvas, '≈ ${additionalInput.watts.toStringAsFixed(0)} W',
          const Offset(54, 57),
          size: 11, color: extraColor);
      text(canvas, '≈ ${additionalInput.amps.toStringAsFixed(1)} A',
          const Offset(54, 71),
          size: 9, color: muted);
    }
    text(
        canvas,
        snapshot.sourceCount > 1
            ? 'CONTROLERE'
            : snapshot.hasDcDc
                ? (snapshot.hasSolarInput ? 'HIBRID' : 'DC-DC')
                : 'CONTROLER',
        const Offset(70, 83),
        size: 9,
        color: muted);
    controllerCase(
        canvas, const Rect.fromLTWH(30, 95, 80, 64), snapshot.solarW);
    text(canvas, 'BATERIE', const Offset(264, 83), size: 9, color: muted);
    batteryCase(canvas, batteryBox, soc,
        fresh: true, charging: snapshot.batteryW > .5);
    text(canvas, '${snapshot.solarW.toStringAsFixed(1)} W',
        const Offset(70, 198),
        size: 13, color: palette.accentGreen);
    text(canvas, '${snapshot.solarA.toStringAsFixed(2)} A',
        const Offset(70, 215),
        size: 10, color: muted);
    text(
        canvas,
        controllerTemperature == null
            ? '— °C'
            : '${controllerTemperature.toStringAsFixed(1)} °C',
        const Offset(70, 231),
        size: 10,
        color: muted);
    text(canvas, '${snapshot.batteryW.abs().toStringAsFixed(1)} W',
        const Offset(264, 198),
        size: 13,
        color:
            snapshot.batteryW < -.5 ? palette.accentRed : palette.accentGreen);
    text(canvas, _batteryDirection(snapshot.batteryW), const Offset(264, 215),
        size: 10, color: muted);
    text(
        canvas,
        batteryTemperature == null
            ? '— °C'
            : '${batteryTemperature.toStringAsFixed(1)} °C',
        const Offset(264, 231),
        size: 10,
        color: muted);
    final home = Path()
      ..moveTo(155, 218)
      ..lineTo(167, 208)
      ..lineTo(179, 218)
      ..moveTo(157, 217)
      ..lineTo(157, 227)
      ..lineTo(177, 227)
      ..lineTo(177, 217);
    canvas.drawPath(
        home,
        Paint()
          ..color = muted
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeJoin = StrokeJoin.round);
    text(canvas, 'Consumatori', const Offset(167, 240), size: 8, color: muted);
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
    final scale = math.min(size.width / 168, size.height / 174);
    c.translate(
        (size.width - 168 * scale) / 2, (size.height - 174 * scale) / 2);
    c.scale(scale);
    final color = !fresh
        ? muted
        : sample.power < -.5
            ? palette.accentRed
            : palette.accentGreen;
    c.drawCircle(
        const Offset(84, 88),
        80,
        Paint()
          ..shader = RadialGradient(colors: [
            color.withOpacity(fresh && sample.power.abs() > .5
                ? .08 + .03 * (1 + math.sin(phase * math.pi * 2)) / 2
                : .06),
            color.withOpacity(0)
          ]).createShader(const Rect.fromLTWH(4, 8, 160, 160)));
    // Same case, terminals, display and SoC rail as the system/demo artwork.
    // A standalone battery does not imply a known external source or load.
    batteryCase(c, const Rect.fromLTWH(6, 4, 156, 162.24), sample.soc,
        fresh: fresh, charging: fresh && sample.power > .5);

    c.restore();
  }

  @override
  bool shouldRepaint(covariant _BatteryFlowPainter old) =>
      old.phase != phase ||
      old.sample != sample ||
      old.fresh != fresh ||
      old.palette != palette;
}
