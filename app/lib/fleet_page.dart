import 'package:flutter/material.dart';
import 'branding.dart';
import 'fleet.dart';
import 'widgets.dart';
import 'battery_time_panel.dart';
import 'connection_view.dart';
import 'dashboard_cards.dart';

class FleetPage extends StatelessWidget {
  final FleetController fleet;
  const FleetPage({super.key, required this.fleet});
  Future<void> run(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: fleet,
      builder: (context, _) => Scaffold(
          appBar: RonicAppBar(
              textScaler: MediaQuery.textScalerOf(context),
              title: 'Panou baterii'),
          body: SafeArea(
              top: false,
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  children: [
                    if (fleet.error.isNotEmpty)
                      Text(fleet.error,
                          style: TextStyle(color: context.tones.warning)),
                    const Text(
                        'Alege bateriile pentru monitorizare simultană. Pagina de control preia conexiunea bateriei selectate, iar celelalte continuă să fie citite separat.'),
                    const SizedBox(height: 12),
                    Text(
                        'Maximum ${fleet.maxConnections} conexiuni în această versiune, în funcție de telefon și BMS. Stabilitatea simultană trebuie verificată pe echipamentele reale.',
                        style: TextStyle(color: context.tones.muted)),
                    SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Continuă în fundal'),
                        subtitle: const Text(
                            'Menține monitorizarea cât timp procesul aplicației rulează.'),
                        value: fleet.background,
                        onChanged: (v) =>
                            run(context, () => fleet.setBackground(v))),
                    if (fleet.readings.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                              'Conectează mai întâi bateriile din meniul Bluetooth sau cu scannerul QR.')),
                    for (final r in fleet.readings)
                      Card(
                          child: Column(children: [
                        SwitchListTile(
                            title: Text(r.battery.name),
                            subtitle: Text(
                                '${r.battery.id}\n${connectionCaption(hasBattery: true, connected: r.connected, connecting: r.state.contains("conectează"), reconnecting: r.state.contains("reconectează"), fresh: r.fresh, hasReading: r.sample != null)}'),
                            value: fleet.wanted.contains(r.battery.id),
                            onChanged: (v) => run(context,
                                () => fleet.setMonitoring(r.battery.id, v))),
                        if (r.error.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.all(12),
                              child: ConnectionIssue(
                                  detail: r.error,
                                  connected: r.connected,
                                  retry: fleet.wanted.contains(r.battery.id)
                                      ? () => run(
                                          context,
                                          () =>
                                              fleet.retryReading(r.battery.id))
                                      : null)),
                        if (r.sample != null)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '${r.sample!.soc}% · ${r.sample!.voltage.toStringAsFixed(2)} V · ${r.sample!.current.toStringAsFixed(2)} A',
                                        style: const TextStyle(fontSize: 20)),
                                    Text(
                                        '${r.sample!.power.toStringAsFixed(1)} W · ${r.sample!.cellCount} celule'),
                                    Text(
                                        '${r.fresh ? "Citire recentă" : "Ultima citire, date neactuale"}: ${dateTime(r.sample!.time)}',
                                        style: TextStyle(
                                            color: r.fresh
                                                ? context.tones.accentGreen
                                                : context.tones.warning)),
                                    const SizedBox(height: 12),
                                    if (r.battery.heating.stateFor(r.sample) !=
                                        null) ...[
                                      BatteryHeatingIndicator(
                                          state: r.battery.heating
                                              .stateFor(r.sample)!,
                                          fresh: r.fresh),
                                      const SizedBox(height: 8),
                                    ],
                                    BatteryTimePanel(
                                        sample: r.sample!,
                                        fresh: r.fresh,
                                        average: r.currentAverage),
                                    if (r.sample!.alarms.isNotEmpty)
                                      Text(r.sample!.alarms.join('\n'),
                                          style: TextStyle(
                                              color: context.tones.warning)),
                                  ])),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    textStyle: const TextStyle(fontSize: 14)),
                                onPressed: fleet.primary.busy ||
                                        fleet.primary.connecting
                                    ? null
                                    : () => run(context, () async {
                                          await fleet.primary.connect(
                                              r.battery.id, r.battery.name);
                                          if (context.mounted &&
                                              fleet.primary.connected) {
                                            Navigator.pop(context);
                                          }
                                        }),
                                child: const Text('Deschide bateria',
                                    textAlign: TextAlign.center))),
                      ])),
                    if (fleet.readings.where((r) => r.sample != null).length >
                        1) ...[
                      const SizedBox(height: 20),
                      section('Comparație'),
                      SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(columns: const [
                            DataColumn(label: Text('Baterie')),
                            DataColumn(label: Text('SOC')),
                            DataColumn(label: Text('V')),
                            DataColumn(label: Text('A')),
                            DataColumn(label: Text('Stare'))
                          ], rows: [
                            for (final r in fleet.readings
                                .where((r) => r.sample != null))
                              DataRow(cells: [
                                DataCell(Text(r.battery.name)),
                                DataCell(Text('${r.sample!.soc}%')),
                                DataCell(
                                    Text(r.sample!.voltage.toStringAsFixed(2))),
                                DataCell(
                                    Text(r.sample!.current.toStringAsFixed(2))),
                                DataCell(
                                    Text(r.fresh ? 'Recentă' : 'Neactuală'))
                              ])
                          ])),
                      Text(
                          'Valorile nu sunt însumate: aplicația nu cunoaște legăturile electrice dintre baterii.',
                          style: TextStyle(color: context.tones.muted)),
                    ],
                  ]))));
}
