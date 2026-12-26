import 'package:flutter/material.dart';
import 'app_feedback.dart';
import 'branding.dart';
import 'fleet.dart';
import 'widgets.dart';
import 'battery_time_panel.dart';
import 'connection_view.dart';
import 'dashboard_cards.dart';
import 'display_preferences.dart';
import 'product_ui.dart';

class FleetPage extends StatefulWidget {
  final FleetController fleet;
  const FleetPage({super.key, required this.fleet});
  @override
  State<FleetPage> createState() => _FleetPageState();
}

class _FleetPageState extends State<FleetPage> {
  final feedback = AppFeedback();
  final pending = <String>{};
  FleetController get fleet => widget.fleet;
  @override
  void dispose() {
    feedback.dispose();
    super.dispose();
  }

  Future<void> run(String source, Future<void> Function() action) async {
    if (pending.contains(source)) return;
    setState(() => pending.add(source));
    feedback.clearOperation();
    try {
      await action();
    } catch (e) {
      if (mounted) {
        final name = fleet.readings
                .where((r) => r.battery.id == source)
                .firstOrNull
                ?.battery
                .name ??
            source;
        feedback.report(AppProblem(
            source: source,
            detail: '$e',
            summary: '$name: ${friendlyBmsError('$e', connected: false)}',
            connection: fleet.wanted.contains(source),
            dismissible: true));
      }
    } finally {
      if (mounted) setState(() => pending.remove(source));
    }
  }

  List<AppProblem> problems(List<FleetReading> readings) => feedback.visible([
        if (fleet.error.isNotEmpty)
          AppProblem.operation(fleet.error, source: 'Monitorizare'),
        for (final r in readings) ...[
          if (r.error.isNotEmpty)
            AppProblem(
                source: r.battery.id,
                detail: r.error,
                summary:
                    '${r.battery.name}: ${friendlyBmsError(r.error, connected: r.connected)}',
                dismissible: true,
                connection: true),
          if (r.sample?.alarms.isNotEmpty == true)
            AppProblem(
                source: '${r.battery.id}:protection',
                detail: r.sample!.alarms.join('\n'),
                summary: '${r.battery.name}: protecție raportată de baterie.',
                warning: true),
        ]
      ]);

  String status(FleetReading r) {
    if (r.connected) {
      return r.fresh ? 'Conectată' : 'Conectată · aștept citirea';
    }
    if (fleet.primary.connectionTarget == r.battery.id &&
        fleet.primary.connecting) {
      return 'Se conectează…';
    }
    if (fleet.wanted.contains(r.battery.id)) return 'Reconectare…';
    return 'Deconectată';
  }

  Widget batteryCard(FleetReading r) {
    final sample = r.sample;
    final working = pending.contains(r.battery.id);
    final blocked = working || fleet.primary.busy || fleet.primary.connecting;
    return Card(
        key: ValueKey('fleet-${r.battery.id}'),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SwitchListTile(
              title: Text(r.battery.name),
              subtitle: Text(status(r)),
              value: fleet.wanted.contains(r.battery.id),
              onChanged: working
                  ? null
                  : (v) => run(r.battery.id,
                      () => fleet.setMonitoring(r.battery.id, v))),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (sample != null) ...[
                      Text('${sample.soc}%',
                          style: TextStyle(
                              fontSize: RonicType.hero,
                              fontWeight: FontWeight.w700,
                              color: r.fresh
                                  ? Theme.of(context).colorScheme.onSurface
                                  : context.tones.muted)),
                      const SizedBox(height: 8),
                      Semantics(
                          label: 'Nivel baterie ${sample.soc} la sută',
                          child: LinearProgressIndicator(
                              value: sample.soc.clamp(0, 100) / 100,
                              color: r.fresh
                                  ? context.tones.accentGreen
                                  : context.tones.muted)),
                      if (!r.fresh)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text('Ultima citire salvată',
                                style: TextStyle(color: context.tones.muted))),
                    ] else
                      Text('Nu există încă o citire pentru această baterie.',
                          style: TextStyle(color: context.tones.muted)),
                    const SizedBox(height: 12),
                    if (blocked)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                              'Așteaptă finalizarea conexiunii sau operației curente.',
                              style: TextStyle(
                                  color: context.tones.muted,
                                  fontSize: RonicType.caption))),
                    OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            textStyle: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontSize: RonicType.body)),
                        onPressed: blocked
                            ? null
                            : () => run(r.battery.id, () async {
                                  await fleet.primary
                                      .connect(r.battery.id, r.battery.name);
                                  if (mounted && fleet.primary.connected) {
                                    Navigator.pop(context);
                                  }
                                }),
                        child: const Text('Deschide bateria',
                            textAlign: TextAlign.center)),
                  ])),
          RememberedExpansionTile(
              key: ValueKey('fleet-details-${r.battery.id}'),
              preferenceKey: 'fleet.details.${r.battery.id}',
              title: const Text('Detalii'),
              children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          detail('MAC', r.battery.id),
                          if (r.model.isNotEmpty) detail('Model', r.model),
                          if (sample != null) ...[
                            detail('Tensiune',
                                '${sample.voltage.toStringAsFixed(2)} V'),
                            detail(
                                sample.current > .1
                                    ? 'Curent încărcare'
                                    : sample.current < -.1
                                        ? 'Curent descărcare'
                                        : 'Curent',
                                '${sample.current.abs().toStringAsFixed(2)} A'),
                            detail(
                                sample.current > .1
                                    ? 'Putere încărcare'
                                    : sample.current < -.1
                                        ? 'Putere descărcare'
                                        : 'Putere',
                                '${sample.power.abs().toStringAsFixed(1)} W'),
                            detail('Celule', '${sample.cellCount}'),
                            detail('Citire salvată', dateTime(sample.time)),
                            if (r.battery.heating.stateFor(sample) != null)
                              BatteryHeatingIndicator(
                                  state: r.battery.heating.stateFor(sample)!,
                                  fresh: r.fresh),
                            BatteryTimePanel(
                                sample: sample,
                                fresh: r.fresh,
                                average: r.currentAverage),
                          ],
                        ]))
              ]),
        ]));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([fleet, feedback]),
      builder: (context, _) {
        final readings = fleet.readings;
        final visible = problems(readings);
        final first = visible.firstOrNull;
        final retry = first != null &&
                first.connection &&
                !pending.contains(first.source) &&
                (fleet.wanted.contains(first.source) ||
                    fleet.primary.connectionTarget == first.source)
            ? first
            : null;
        return Scaffold(
            appBar: RonicAppBar(
                textScaler: MediaQuery.textScalerOf(context),
                title: 'Panou baterii',
                actions: [
                  ContextHelpButton(
                      title: 'Despre monitorizarea bateriilor',
                      text:
                          'Activează comutatorul unei baterii pentru monitorizare simultană. Poți monitoriza până la ${fleet.maxConnections} baterii, în funcție de telefon și BMS. „Deschide bateria” preia conexiunea pentru control. Celelalte baterii continuă să fie citite separat. Monitorizarea în fundal funcționează cât timp procesul aplicației rulează.')
                ]),
            body: SafeArea(
                top: false,
                child: Column(children: [
                  if (visible.isNotEmpty)
                    AttentionPanel(
                        deviceSettingsEnabled: !fleet.primary.isolated,
                        problems: visible,
                        onDismiss: () => feedback.dismiss(visible.first),
                        retry: retry == null
                            ? null
                            : () => run(retry.source,
                                () => fleet.retryReading(retry.source)),
                        retryLabel: 'Recitește starea'),
                  Expanded(
                      child: ListView(
                          key: const PageStorageKey('fleet-batteries'),
                          padding: const EdgeInsets.fromLTRB(
                              RonicSpace.page, 12, RonicSpace.page, 24),
                          children: [
                        ActionGroup(children: [
                          SwitchListTile(
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              title: const Text('Continuă în fundal'),
                              subtitle:
                                  const Text('Monitorizare cu ecranul închis'),
                              value: fleet.background,
                              onChanged: pending.contains('Monitorizare')
                                  ? null
                                  : (v) => run('Monitorizare',
                                      () => fleet.setBackground(v)))
                        ]),
                        if (readings.isEmpty)
                          EmptyStateCard(
                              icon: Icons.battery_unknown_outlined,
                              title: 'Nicio baterie salvată',
                              message:
                                  'Adaugă o baterie prin Bluetooth sau QR din pagina Dispozitive.',
                              actionLabel: 'Înapoi',
                              onAction: () => Navigator.maybePop(context)),
                        for (final r in readings) batteryCard(r),
                        if (readings.where((r) => r.sample != null).length > 1)
                          InformationGroup(
                              title: 'Compară bateriile',
                              children: [
                                SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: DataTable(columns: const [
                                      DataColumn(label: Text('Baterie')),
                                      DataColumn(label: Text('Procent')),
                                      DataColumn(label: Text('V')),
                                      DataColumn(label: Text('A')),
                                      DataColumn(label: Text('Stare'))
                                    ], rows: [
                                      for (final r in readings
                                          .where((r) => r.sample != null))
                                        DataRow(cells: [
                                          DataCell(Text(r.battery.name)),
                                          DataCell(Text('${r.sample!.soc}%')),
                                          DataCell(Text(r.sample!.voltage
                                              .toStringAsFixed(2))),
                                          DataCell(Text(r.sample!.current
                                              .toStringAsFixed(2))),
                                          DataCell(Text(r.fresh
                                              ? 'Actuală'
                                              : 'Ultima citire'))
                                        ])
                                    ])),
                                Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                        'Valorile nu sunt însumate: aplicația nu cunoaște legăturile electrice dintre baterii.',
                                        style: TextStyle(
                                            color: context.tones.muted))),
                              ]),
                      ])),
                ])));
      });
}
