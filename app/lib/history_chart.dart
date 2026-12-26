import 'dart:math';
import 'package:flutter/material.dart';
import 'protocol.dart';
import 'palette.dart';
import 'reading_schedule.dart';

enum HistoryMetric {
  voltage('Tensiune', 'V', 2, .1),
  current('Curent', 'A', 2, 1),
  power('Putere', 'W', 2, 10),
  cellDelta('Diferență celule', 'mV', 1, 10),
  soc('Procent baterie', '%', 0, 100),
  temperature('Temperatură maximă', '°C', 1, 2);

  final String label, unit;
  final int decimals;
  final double minimumRange;
  const HistoryMetric(this.label, this.unit, this.decimals, this.minimumRange);
  double? value(BatterySample s) {
    final double? result = switch (this) {
      voltage => s.voltage,
      current => s.current,
      power => s.power,
      cellDelta => s.cells.isEmpty
          ? null
          : (s.cells.reduce(max) - s.cells.reduce(min)) * 1000,
      soc => s.soc >= 0 && s.soc <= 100 ? s.soc.toDouble() : null,
      temperature => s.temperatures.where((t) => t.isFinite).isEmpty
          ? null
          : s.temperatures.where((t) => t.isFinite).reduce(max),
    };
    return result?.isFinite == true ? result : null;
  }

  String format(double value) =>
      '${(value.abs() < 1e-8 ? 0 : value).toStringAsFixed(decimals)} $unit';
}

class ChartPoint {
  final DateTime time;
  final double value;
  final bool breakBefore;
  const ChartPoint(this.time, this.value, {this.breakBefore = false});
}

List<ChartPoint> historyPoints(List<BatterySample> data, HistoryMetric metric) {
  final result = <ChartPoint>[];
  var missing = true;
  for (final sample in data) {
    final value = metric.value(sample);
    if (value == null) {
      missing = true;
      continue;
    }
    result.add(ChartPoint(sample.time, value,
        breakBefore: missing ||
            (result.isNotEmpty &&
                sample.time.difference(result.last.time) >
                    ReadingSchedule.historyMaxGap)));
    missing = false;
  }
  return result;
}

int nearestChartPoint(List<ChartPoint> points, DateTime target) {
  if (points.isEmpty) return -1;
  var low = 0, high = points.length - 1;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (points[mid].time.isBefore(target)) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  if (low > 0 &&
      target.difference(points[low - 1].time).abs() <=
          points[low].time.difference(target).abs()) return low - 1;
  return low;
}

class ChartBounds {
  final double low, high;
  const ChartBounds(this.low, this.high);
  factory ChartBounds.forPoints(List<ChartPoint> points, HistoryMetric metric) {
    if (metric == HistoryMetric.soc) return const ChartBounds(0, 100);
    final low = points.map((p) => p.value).reduce(min);
    final high = points.map((p) => p.value).reduce(max);
    final span = max(high - low, metric.minimumRange);
    var lower = (low + high - span) / 2 - span * .1;
    var upper = (low + high + span) / 2 + span * .1;
    if (metric == HistoryMetric.cellDelta) {
      lower = 0;
      upper = max(10, upper);
    }
    final rawStep = (upper - lower) / 4;
    final magnitude = pow(10, (log(rawStep) / ln10).floor()).toDouble();
    final normalized = rawStep / magnitude;
    final step = (normalized <= 1
            ? 1
            : normalized <= 2
                ? 2
                : normalized <= 5
                    ? 5
                    : 10) *
        magnitude;
    return ChartBounds(
        (lower / step).floor() * step, (upper / step).ceil() * step);
  }
}

/// Keep extrema and segment boundaries when the history exceeds canvas pixels.
List<ChartPoint> thinChartPoints(List<ChartPoint> points) {
  final stride = max(1, (points.length / 600).ceil());
  final result = <ChartPoint>[];
  for (var start = 0; start < points.length;) {
    var end = min(points.length, start + stride);
    for (var i = start + 1; i < end; i++) {
      if (points[i].breakBefore) {
        end = i;
        break;
      }
    }
    var lo = start, hi = start;
    for (var i = start + 1; i < end; i++) {
      if (points[i].value < points[lo].value) lo = i;
      if (points[i].value > points[hi].value) hi = i;
    }
    final keep = {start, lo, hi, end - 1}.toList()..sort();
    result.addAll(keep.map((i) => points[i]));
    start = end;
  }
  return result;
}

String chartTime(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}.${t.year} '
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

class InteractiveHistoryChart extends StatefulWidget {
  final List<BatterySample> samples;
  final HistoryMetric metric;
  const InteractiveHistoryChart(
      {super.key, required this.samples, required this.metric});
  @override
  State<InteractiveHistoryChart> createState() =>
      _InteractiveHistoryChartState();
}

class _InteractiveHistoryChartState extends State<InteractiveHistoryChart> {
  DateTime? selectedAt;
  @override
  Widget build(BuildContext context) {
    final points = historyPoints(widget.samples, widget.metric);
    if (points.isEmpty) {
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(
              'Nu există citiri pentru ${widget.metric.label.toLowerCase()} în intervalul ales.',
              style: TextStyle(color: context.tones.muted)));
    }
    final index = selectedAt == null
        ? points.length - 1
        : nearestChartPoint(points, selectedAt!);
    final selected = points[index];
    final bounds = ChartBounds.forPoints(points, widget.metric);
    final scaler = MediaQuery.textScalerOf(context);
    void choose(int i) => setState(() => selectedAt = points[i].time);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(widget.metric.format(selected.value),
          key: const Key('chart-selected-value'),
          style: const TextStyle(
              fontSize: RonicType.heading, fontWeight: FontWeight.w700)),
      Text(
          '${selectedAt == null ? 'Ultima citire' : 'Citire selectată'} · ${chartTime(selected.time)}',
          key: const Key('chart-selected-time'),
          style: TextStyle(
              color: context.tones.muted, fontSize: RonicType.caption)),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, box) {
        final axisWidth =
            min(box.maxWidth * .45, scaler.scale(RonicType.caption) * 6);
        void select(Offset offset) {
          final fraction =
              ((offset.dx - axisWidth) / max(1, box.maxWidth - axisWidth - 8))
                  .clamp(0, 1);
          final micros = points.first.time.microsecondsSinceEpoch +
              (points.last.time.difference(points.first.time).inMicroseconds *
                      fraction)
                  .round();
          choose(nearestChartPoint(
              points, DateTime.fromMicrosecondsSinceEpoch(micros)));
        }

        return Semantics(
            label: 'Grafic ${widget.metric.label}',
            child: GestureDetector(
                onTapDown: (d) => select(d.localPosition),
                onHorizontalDragUpdate: (d) => select(d.localPosition),
                child: SizedBox(
                    height: max(220, scaler.scale(130)),
                    width: double.infinity,
                    child: CustomPaint(
                        key: const Key('history-chart'),
                        painter: _HistoryPainter(
                            points: thinChartPoints(points),
                            first: points.first.time,
                            last: points.last.time,
                            bounds: bounds,
                            metric: widget.metric,
                            selected: selected,
                            color: context.tones.accentGreen,
                            grid: context.tones.outline,
                            text: context.tones.muted,
                            labelStyle: Theme.of(context).textTheme.bodySmall!,
                            cursor: context.tones.accentOrange,
                            axisWidth: axisWidth,
                            scaler: scaler)))));
      }),
      Row(children: [
        Expanded(
            child: Text(chartTime(points.first.time),
                style: TextStyle(
                    color: context.tones.muted, fontSize: RonicType.caption))),
        const SizedBox(width: 12),
        Expanded(
            child: Text(chartTime(points.last.time),
                textAlign: TextAlign.end,
                style: TextStyle(
                    color: context.tones.muted, fontSize: RonicType.caption))),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        IconButton(
            tooltip: 'Citirea anterioară',
            onPressed: index > 0 ? () => choose(index - 1) : null,
            icon: const Icon(Icons.chevron_left)),
        Expanded(
            child: Text('${index + 1} / ${points.length} citiri',
                textAlign: TextAlign.center)),
        IconButton(
            tooltip: 'Citirea următoare',
            onPressed:
                index + 1 < points.length ? () => choose(index + 1) : null,
            icon: const Icon(Icons.chevron_right)),
      ]),
      Text(
          'Atinge sau glisează pe grafic pentru ora și valoarea citirii. Întreruperile rămân spații goale.',
          style: TextStyle(
              color: context.tones.muted, fontSize: RonicType.caption)),
      const SizedBox(height: 8),
      Text(
          'Min ${widget.metric.format(points.map((p) => p.value).reduce(min))} · Max ${widget.metric.format(points.map((p) => p.value).reduce(max))}',
          style: TextStyle(
              color: context.tones.muted, fontSize: RonicType.caption)),
    ]);
  }
}

class _HistoryPainter extends CustomPainter {
  final List<ChartPoint> points;
  final DateTime first, last;
  final ChartBounds bounds;
  final HistoryMetric metric;
  final ChartPoint selected;
  final Color color, grid, text, cursor;
  final double axisWidth;
  final TextScaler scaler;
  final TextStyle labelStyle;
  _HistoryPainter(
      {required this.points,
      required this.first,
      required this.last,
      required this.bounds,
      required this.metric,
      required this.selected,
      required this.color,
      required this.grid,
      required this.text,
      required this.cursor,
      required this.axisWidth,
      required this.labelStyle,
      required this.scaler});
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
        axisWidth, 12, max(axisWidth + 1, size.width - 8), size.height - 12);
    final duration = max(1, last.difference(first).inMicroseconds);
    Offset position(ChartPoint p) => Offset(
        rect.left +
            p.time.difference(first).inMicroseconds / duration * rect.width,
        rect.bottom -
            (p.value - bounds.low) / (bounds.high - bounds.low) * rect.height);
    for (var i = 0; i <= 4; i++) {
      final value = bounds.high - (bounds.high - bounds.low) * i / 4;
      final y = rect.top + rect.height * i / 4;
      canvas.drawLine(
          Offset(rect.left, y),
          Offset(rect.right, y),
          Paint()
            ..color = grid.withOpacity(.4)
            ..strokeWidth = 1);
      final label = TextPainter(
          text: TextSpan(
              text: metric.format(value),
              style: labelStyle.copyWith(
                  color: text, fontSize: RonicType.caption)),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          textScaler: scaler,
          maxLines: 2)
        ..layout(maxWidth: axisWidth - 8);
      label.paint(
          canvas,
          Offset(
              axisWidth - 8 - label.width,
              (y - label.height / 2)
                  .clamp(0, max(0, size.height - label.height))));
    }
    canvas.save();
    canvas.clipRect(rect.inflate(3));
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final p = points[i], at = position(p);
      if (i == 0 || p.breakBefore) {
        path.moveTo(at.dx, at.dy);
      } else {
        path.lineTo(at.dx, at.dy);
      }
      if ((i == 0 || p.breakBefore) &&
          (i + 1 == points.length || points[i + 1].breakBefore)) {
        canvas.drawCircle(at, 3, Paint()..color = color);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    final at = position(selected);
    canvas.drawLine(
        Offset(at.dx, rect.top),
        Offset(at.dx, rect.bottom),
        Paint()
          ..color = cursor
          ..strokeWidth = 1);
    canvas.drawCircle(at, 5, Paint()..color = cursor);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HistoryPainter oldDelegate) => true;
}
