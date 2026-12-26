import 'product_ui.dart';
import 'dart:math';
import 'package:flutter/material.dart';
import 'parameters.dart';
import 'protocol.dart';
import 'widgets.dart';

class CellVoltageScale {
  final double low, high;
  const CellVoltageScale(this.low, this.high);
  factory CellVoltageScale.forChemistry(Chemistry chemistry) =>
      switch (chemistry) {
        Chemistry.lifepo4 => const CellVoltageScale(2, 3.8),
        Chemistry.lithiumIon => const CellVoltageScale(2.5, 4.3),
        Chemistry.unknown => const CellVoltageScale(0, 5),
      };
  double fraction(double voltage) => voltage.isFinite
      ? ((voltage - low) / (high - low)).clamp(0, 1).toDouble()
      : 0;
}

enum CellFilter { all, extremes, balancing }

class CellsOverview extends StatefulWidget {
  final BatterySample sample;
  final Chemistry chemistry;
  final bool fresh;
  const CellsOverview(
      {super.key,
      required this.sample,
      required this.chemistry,
      required this.fresh});
  @override
  State<CellsOverview> createState() => _CellsOverviewState();
}

class _CellsOverviewState extends State<CellsOverview> {
  CellFilter filter = CellFilter.all;
  @override
  Widget build(BuildContext context) {
    final s = widget.sample;
    final finite = s.cells.where((v) => v.isFinite).toList();
    if (finite.isEmpty) {
      return const Center(
          child: Text('Nu există tensiuni valide pentru celule.'));
    }
    final low = finite.reduce(min),
        high = finite.reduce(max),
        equal = low == high;
    final scale = CellVoltageScale.forChemistry(widget.chemistry);
    bool balancing(int i) => s.balance & (1 << i) != 0;
    final balanced =
        List.generate(s.cells.length, (i) => i).where(balancing).length;
    final indices = List.generate(s.cells.length, (i) => i)
        .where((i) => switch (filter) {
              CellFilter.all => true,
              CellFilter.extremes => s.cells[i] == low || s.cells[i] == high,
              CellFilter.balancing => balancing(i),
            })
        .toList();
    String numbers(double value) => [
          for (var i = 0; i < s.cells.length; i++)
            if (s.cells[i] == value) 'C${i + 1}'
        ].join(', ');
    return ListView(
        key: const PageStorageKey('cell-overview'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          Row(children: [
            Expanded(child: section('${s.cellCount} celule')),
            ContextHelpButton(
                title: 'Despre celule și scară',
                text:
                    'Scară comună: ${scale.low.toStringAsFixed(1)}–${scale.high.toStringAsFixed(1)} V. '
                    'Toate barele folosesc aceeași scară pentru a compara corect celulele. '
                    'Aceasta este o scară vizuală; pragurile de protecție se găsesc în parametrii bateriei.'),
          ]),
          const SizedBox(height: 8),
          Text(
              '${((high - low) * 1000).toStringAsFixed(0)} mV diferență · ${s.sourceProtocol == 'jbd' ? '$balanced în balansare' : 'balansare neraportată'}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
              equal
                  ? 'Toate tensiunile celulelor sunt egale.'
                  : 'Min ${low.toStringAsFixed(3)} V · ${numbers(low)}\nMax ${high.toStringAsFixed(3)} V · ${numbers(high)}',
              style: TextStyle(
                  color: context.tones.muted, fontSize: RonicType.body)),
          if (!widget.fresh)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Notice(
                    icon: Icons.history,
                    text: 'Ultimele valori salvate. Citirea nu este actuală.',
                    color: context.tones.warning)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final entry in {
              CellFilter.all: 'Toate',
              CellFilter.extremes: 'Min / Max',
              if (s.sourceProtocol == 'jbd') CellFilter.balancing: 'Balansare'
            }.entries)
              ChoiceChip(
                  label: Text(entry.value),
                  selected: filter == entry.key,
                  onSelected: (_) => setState(() => filter = entry.key)),
          ]),
          const SizedBox(height: 8),
          const SizedBox(height: 12),
          if (indices.isEmpty)
            const Padding(
                padding: EdgeInsets.all(RonicSpace.page),
                child: Text('Nicio celulă nu este raportată în balansare.')),
          LayoutBuilder(builder: (context, box) {
            final large = MediaQuery.textScalerOf(context).scale(14) > 18;
            final count = large
                ? (box.maxWidth < 240 ? 1 : 2)
                : box.maxWidth >= 500
                    ? 6
                    : box.maxWidth >= 330
                        ? 4
                        : 3;
            final width = (box.maxWidth - (count - 1) * 8) / count;
            return Wrap(spacing: 8, runSpacing: 8, children: [
              for (final i in indices)
                SizedBox(
                    width: width,
                    child: _CellTile(
                        index: i,
                        value: s.cells[i],
                        minimum: !equal && s.cells[i] == low,
                        maximum: !equal && s.cells[i] == high,
                        balancing: balancing(i),
                        scale: scale)),
            ]);
          }),
          const SizedBox(height: 8),
          InformationGroup(
              title: 'Senzori de temperatură',
              subtitle:
                  '${s.temperatures.length} ${s.temperatures.length == 1 ? 'senzor' : 'senzori'}',
              children: [
                if (s.temperatures.isEmpty)
                  Text('Bateria nu transmite date de temperatură.',
                      style: TextStyle(color: context.tones.muted)),
                for (var i = 0; i < s.temperatures.length; i++)
                  detail('Senzor ${i + 1}',
                      '${s.temperatures[i].toStringAsFixed(1)} °C'),
              ]),
        ]);
  }
}

class _CellTile extends StatelessWidget {
  final int index;
  final double value;
  final bool minimum, maximum, balancing;
  final CellVoltageScale scale;
  const _CellTile(
      {required this.index,
      required this.value,
      required this.minimum,
      required this.maximum,
      required this.balancing,
      required this.scale});
  @override
  Widget build(BuildContext context) {
    final accent =
        minimum ? context.tones.accentOrange : context.tones.accentGreen;
    final labels = [
      if (minimum) 'Min',
      if (maximum) 'Max',
      if (balancing) 'Bal.'
    ];
    return Semantics(
        container: true,
        label:
            'Celula ${index + 1}: ${value.isFinite ? value.toStringAsFixed(3) : "necunoscut"} volți. '
            '${minimum ? "Minimă. " : ""}${maximum ? "Maximă. " : ""}${balancing ? "Balansare activă." : ""}',
        child: ExcludeSemantics(
            child: Container(
                key: ValueKey('cell-$index'),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: context.tones.surface,
                    border: Border.all(
                        color: minimum || maximum || balancing
                            ? accent
                            : context.tones.outline.withOpacity(.4)),
                    borderRadius: BorderRadius.circular(RonicShape.control)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(
                                'C${(index + 1).toString().padLeft(2, '0')}',
                                style: TextStyle(
                                    color: context.tones.muted,
                                    fontSize: RonicType.caption))),
                        if (balancing)
                          Icon(Icons.balance,
                              size: 16, color: context.tones.accentGreen)
                      ]),
                      const SizedBox(height: 6),
                      Text(
                          value.isFinite
                              ? '${value.toStringAsFixed(3)} V'
                              : '—',
                          style: const TextStyle(
                              fontSize: RonicType.section,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                          value: scale.fraction(value),
                          minHeight: 4,
                          color: accent,
                          backgroundColor:
                              context.tones.outline.withOpacity(.2)),
                      const SizedBox(height: 6),
                      Text(labels.isEmpty ? ' ' : labels.join(' · '),
                          style: TextStyle(
                              color: accent, fontSize: RonicType.caption)),
                      if (value.isFinite &&
                          (value < scale.low || value > scale.high))
                        Text('În afara scării',
                            style: TextStyle(
                                color: context.tones.muted,
                                fontSize: RonicType.caption)),
                    ]))));
  }
}
