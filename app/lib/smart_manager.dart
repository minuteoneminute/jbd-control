import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'branding.dart';
import 'controller.dart';
import 'mppt_controller.dart';
import 'mppt_models.dart';
import 'mppt_store.dart';
import 'mppt_settings_page.dart';
import 'palette.dart';
import 'screens.dart';
import 'system_summary.dart';
import 'reading_schedule.dart';

String solarDisplayName(String name) =>
    RegExp(r'olys|lumiax|solarlife|chargepro|helios|chargerconnect|win[0-9]|ms[0-9]',
                caseSensitive: false)
            .hasMatch(name)
        ? 'Controler solar'
        : name;

String mpptValue(double? value, String unit, {int decimals = 1}) =>
    value == null ? '— $unit' : '${value.toStringAsFixed(decimals)} $unit';

class SmartManagerHome extends StatefulWidget {
  final BmsController? battery;
  final MpptController? mppt;
  final Widget Function(BmsController battery, VoidCallback onManager)
      batteryPage;
  const SmartManagerHome(
      {super.key, this.battery, this.mppt, required this.batteryPage});
  @override
  State<SmartManagerHome> createState() => _SmartManagerHomeState();
}

class _SmartManagerHomeState extends State<SmartManagerHome> {
  late final BmsController battery = widget.battery ?? BmsController();
  late final MpptController mppt = widget.mppt ?? MpptController();
  @override
  void initState() {
    super.initState();

    if (!mppt.ready) unawaited(mppt.initialize());
  }

  @override
  void dispose() {
    if (widget.battery == null) battery.dispose();
    if (widget.mppt == null) mppt.dispose();
    super.dispose();
  }

  SystemEnergySession? _systemEnergy;
  bool _batteryOpen = false;
  void _batteryPage() => setState(() => _batteryOpen = true);
  Future<void> _connectBattery() async {
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.tones.surface,
        builder: (_) => DeviceSheet(c: battery));
  }

  Future<void> _addMppt() async {
    final existing = {for (final s in mppt.sessions) s.device.id};
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => MpptDevicePicker(controller: mppt, batteryIds: {
              for (final b in battery.batteries) b.id,
              if (battery.connectionTarget != null) battery.connectionTarget!
            }));
    if (!mounted || battery.selected == null || battery.demo) return;
    for (final s in mppt.sessions.where((s) =>
        !existing.contains(s.device.id) &&
        s.fresh &&
        s.device.batteryId == null)) {
      await _link(s);
      if (!mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([battery, mppt]),
      builder: (context, _) {
        mppt.interval = battery.interval;
        battery.reservedMpptIds = {for (final s in mppt.sessions) s.device.id};
        final associated = mppt.sessions
            .where((s) =>
                s.device.batteryId != null &&
                s.device.batteryId == battery.selected?.id)
            .toList();
        final system = associated.every((s) => s.sample != null)
            ? SystemSnapshot.combine(
                battery: battery.sample,
                batteryFresh: battery.fresh,
                demo: battery.demo,
                sources: [
                    for (final s in associated)
                      SystemSolarSource(
                          s.device.id, s.sample!, s.fresh, s.device.batteryPort)
                  ])
            : null;
        final identity =
            '${battery.selected?.id}:${(associated.map((s) => '${s.device.id}/${s.device.batteryPort}').toList()..sort()).join(',')}';
        if (_systemEnergy?.identity != identity) {
          _systemEnergy = SystemEnergySession(identity);
        }
        if (system == null) {
          _systemEnergy?.pause();
        } else {
          _systemEnergy!.add(system,
              maxGap: ReadingSchedule.connectionGrace(battery.interval));
        }
        return IndexedStack(index: _batteryOpen ? 1 : 0, children: [
          Scaffold(
            appBar: RonicAppBar(
                title: appName,
                textScaler: MediaQuery.textScalerOf(context),
                actions: [
                  IconButton(
                      onPressed: _batteryPage,
                      tooltip: 'Funcții baterie și setări',
                      icon: const Icon(Icons.tune))
                ]),
            body: SafeArea(
                top: false,
                child: DefaultTextStyle.merge(
                    style: const TextStyle(fontSize: 12, height: 1.35),
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: [
                          if (battery.sample == null &&
                              mppt.sessions.isEmpty) ...[
                            const Text('Energia ta, într-un singur loc.',
                                style: TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 8),
                            Text('Bateria și energia solară, la îndemână.',
                                style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: context.tones.muted)),
                            const SizedBox(height: 20),
                          ],
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(44),
                                        textStyle: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600)),
                                    onPressed: !battery.ready
                                        ? null
                                        : battery.connected
                                            ? _batteryPage
                                            : battery.busy ||
                                                    battery.connecting ||
                                                    battery.testingConnection
                                                ? null
                                                : _connectBattery,
                                    icon:
                                        const Icon(Icons.battery_charging_full),
                                    label: Text(battery.connecting
                                        ? 'Se conectează…'
                                        : battery.connected
                                            ? 'Deschide bateria'
                                            : 'Conectează bateria')),
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(44),
                                        textStyle: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600)),
                                    onPressed: mppt.ready ? _addMppt : null,
                                    icon: const Icon(Icons.solar_power),
                                    label:
                                        const Text('Adaugă controler solar')),
                              ]),
                          const SizedBox(height: 20),
                          if (!battery.ready || !mppt.ready)
                            const LinearProgressIndicator(),
                          if (mppt.error.isNotEmpty)
                            Text(mppt.error,
                                style: TextStyle(color: context.tones.error)),
                          if (system != null)
                            _systemCard(system)
                          else if (battery.selected != null ||
                              battery.sample != null ||
                              mppt.sessions.isEmpty)
                            _batteryCard(),
                          const SizedBox(height: 12),
                          if (mppt.sessions.isEmpty) _emptyMppt(),
                          for (final session in mppt.sessions)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: system != null &&
                                        associated.contains(session)
                                    ? Card(
                                        child: ExpansionTile(
                                            title: const Text('Controler solar',
                                                style: TextStyle(fontSize: 14)),
                                            subtitle: const Text(
                                                'Conectat la sistem',
                                                style: TextStyle(fontSize: 11)),
                                            children: [_mpptCard(session)]))
                                    : _mpptCard(session)),
                        ]))),
          ),
          widget.batteryPage(
              battery, () => setState(() => _batteryOpen = false))
        ]);
      });
  Widget _batteryCard() => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.battery_std, color: context.tones.accentGreen),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(battery.selected?.name ?? 'Baterie',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w600))),
              IconButton(
                  onPressed: _batteryPage,
                  tooltip: 'Deschide toate funcțiile bateriei',
                  icon: const Icon(Icons.arrow_forward))
            ]),
            Text(
                battery.connecting
                    ? 'Conectare baterie în curs…'
                    : battery.demo
                        ? 'DEMO · date simulate'
                        : battery.fresh
                            ? 'Conectată'
                            : battery.sample == null
                                ? 'Neconectată'
                                : 'Deconectată · ultima citire',
                style: TextStyle(
                    fontSize: 12,
                    color: battery.fresh && !battery.demo
                        ? context.tones.accentGreen
                        : context.tones.muted)),
            if (battery.error.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(battery.error,
                      style: TextStyle(color: context.tones.error))),
            if (battery.sample != null) ...[
              const SizedBox(height: 12),
              LayoutBuilder(
                  builder: (context, constraints) =>
                      Wrap(spacing: 12, runSpacing: 12, children: [
                        _metric('Nivel baterie', '${battery.sample!.soc}%',
                            width: (constraints.maxWidth - 12) / 2),
                        _metric(
                            'Tensiune',
                            mpptValue(battery.sample!.voltage, 'V',
                                decimals: 2),
                            width: (constraints.maxWidth - 12) / 2),
                        _metric(
                            'Curent baterie',
                            mpptValue(battery.sample!.current, 'A',
                                decimals: 2),
                            width: (constraints.maxWidth - 12) / 2),
                        _metric(
                            'Putere baterie',
                            mpptValue(
                                battery.sample!.voltage *
                                    battery.sample!.current,
                                'W'),
                            width: (constraints.maxWidth - 12) / 2),
                      ])),
            ],
          ])));
  Widget _emptyMppt() => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(Icons.solar_power_outlined,
                size: 24, color: context.tones.accentOrange),
            const SizedBox(width: 12),
            const Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Energie solară',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  SizedBox(height: 4),
                  Text('Adaugă un controler pentru a vedea producția.',
                      style: TextStyle(fontSize: 12)),
                ])),
          ])));

  Widget _systemCard(SystemSnapshot snapshot) {
    final sample = battery.sample!;
    final energy = _systemEnergy!;
    final charging = sample.current > 0.05;
    final discharging = sample.current < -0.05;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.energy_savings_leaf_outlined,
                    size: 22, color: context.tones.accentGreen),
                const SizedBox(width: 8),
                const Expanded(
                    child: Text('Sistemul tău',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600))),
                IconButton(
                    onPressed: _batteryPage,
                    tooltip: 'Detalii baterie',
                    icon: const Icon(Icons.arrow_forward, size: 20))
              ]),
              Text(
                  charging
                      ? 'Bateria se încarcă'
                      : discharging
                          ? 'Bateria alimentează sistemul'
                          : 'Bateria este în repaus',
                  style: TextStyle(
                      fontSize: 12, color: context.tones.accentGreen)),
              const SizedBox(height: 14),
              _metrics([
                ('Din solar', mpptValue(snapshot.solarW, 'W')),
                ('Curent solar', mpptValue(snapshot.solarA, 'A', decimals: 2)),
                ('Nivel baterie', '${sample.soc}%'),
                (
                  'Tensiune baterie',
                  mpptValue(sample.voltage, 'V', decimals: 2)
                ),
                (
                  discharging ? 'Din baterie' : 'Spre baterie',
                  mpptValue(snapshot.batteryW.abs(), 'W')
                ),
                (
                  'Curent baterie',
                  mpptValue(snapshot.batteryA.abs(), 'A', decimals: 2)
                ),
              ]),
              if (sample.temperatures.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                        'Baterie · ${mpptValue(sample.temperatures.first, '°C')}',
                        style: TextStyle(
                            fontSize: 11, color: context.tones.muted))),
              if (sample.protections != 0)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        'Bateria semnalează o alertă. Deschide detaliile.',
                        style: TextStyle(
                            fontSize: 12, color: context.tones.warning))),
              const Divider(height: 24),
              const Text('În perioada conectată',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
              const SizedBox(height: 10),
              _metrics([
                (
                  'Livrat de solar',
                  energy.observed == Duration.zero
                      ? '— Wh'
                      : mpptValue(energy.solarWh, 'Wh')
                ),
                (
                  'Intrat în baterie',
                  energy.observed == Duration.zero
                      ? '— Wh'
                      : mpptValue(energy.batteryInWh, 'Wh')
                ),
                (
                  'Încărcare acumulată',
                  energy.observed == Duration.zero
                      ? '— Ah'
                      : mpptValue(energy.batteryInAh, 'Ah', decimals: 2)
                ),
              ]),
              const SizedBox(height: 8),
              Text(
                  'Estimări din citirile disponibile. Energia bateriei poate include și alte surse.',
                  style: TextStyle(
                      fontSize: 11, height: 1.35, color: context.tones.muted)),
              const SizedBox(height: 8),
              TextButton(
                  onPressed: _batteryPage, child: const Text('Vezi bateria')),
            ])));
  }

  Widget _metrics(List<(String, String)> items) => LayoutBuilder(
      builder: (context, constraints) =>
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final item in items)
              _metric(item.$1, item.$2, width: (constraints.maxWidth - 12) / 2)
          ]));

  Widget _metric(String title, String value, {double width = 140}) => SizedBox(
      width: width,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: context.tones.muted, fontSize: 12)),
        const SizedBox(height: 3),
        Text(value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
      ]));
  Future<void> _run(Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _switchLoad(MpptSession session) async {
    final enabled = !(session.sample?.loadEnabled ?? false);
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(enabled
                    ? 'Pornești consumatorii?'
                    : 'Oprești consumatorii?'),
                content: const Text(
                    'Confirmă că aparatul are o ieșire pentru consumatori și că vrei să o comuți.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Anulează')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Confirmă'))
                ]));
    if (yes == true) await _run(() => session.switchLoad(enabled));
  }

  Widget _mpptCard(MpptSession session) {
    final saved = session.device, sample = session.sample;
    final linked =
        saved.batteryId != null && saved.batteryId == battery.selected?.id;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.solar_power, color: context.tones.accentOrange),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(solarDisplayName(saved.name),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w500))),
                PopupMenuButton<String>(
                    tooltip: 'Opțiuni controler',
                    onSelected: (value) {
                      if (value == 'link') unawaited(_link(session));
                      if (value == 'name') unawaited(_rename(session));
                      if (value == 'report') {
                        unawaited(_run(() => _report(session)));
                      }
                      if (value == 'remove') unawaited(_remove(session));
                    },
                    itemBuilder: (_) => [
                          const PopupMenuItem(
                              value: 'link',
                              child: Text('Asociază cu bateria')),
                          const PopupMenuItem(
                              value: 'name', child: Text('Redenumește')),
                          const PopupMenuItem(
                              value: 'report',
                              child: Text('Exportă diagnostic')),
                          const PopupMenuItem(
                              value: 'remove',
                              child: Text('Elimină dispozitivul')),
                        ]),
              ]),
              const SizedBox(height: 6),
              Text(
                  session.busy
                      ? 'Citire în curs…'
                      : session.fresh
                          ? 'Conectat'
                          : sample == null
                              ? 'Neconectat'
                              : 'Ultima citire · date neactuale',
                  style: TextStyle(
                      color: session.fresh
                          ? context.tones.accentGreen
                          : context.tones.muted)),
              if (sample != null) ...[
                const SizedBox(height: 16),
                _metrics([
                  ('Din panouri', mpptValue(sample.pvPower, 'W')),
                  ('Spre baterie', mpptValue(sample.outputPower, 'W')),
                  (
                    'Curent încărcare',
                    mpptValue(sample.chargeCurrent, 'A', decimals: 2)
                  ),
                  (
                    'Tensiune baterie',
                    mpptValue(sample.batteryVoltage, 'V', decimals: 2)
                  ),
                  if (sample.solarTodayWh != null)
                    (
                      'Producție astăzi',
                      mpptValue(sample.solarTodayWh, 'Wh', decimals: 0)
                    ),
                  if (sample.batteryChargeTotalWh != null)
                    (
                      'Energie livrată · total',
                      mpptValue(sample.batteryChargeTotalWh, 'Wh', decimals: 0)
                    ),
                  if (sample.hasAuxiliaryOutput) ...[
                    (
                      'A doua ieșire',
                      mpptValue(sample.auxiliaryOutputPower, 'W')
                    ),
                    (
                      'Curent a doua ieșire',
                      mpptValue(sample.auxiliaryChargeCurrent, 'A', decimals: 2)
                    ),
                    if (sample.auxiliaryChargeTotalWh != null)
                      (
                        'Energie a doua ieșire · total',
                        mpptValue(sample.auxiliaryChargeTotalWh, 'Wh',
                            decimals: 0)
                      ),
                  ],
                  if (!saved.loadOutputAbsent && sample.hasLoadTelemetry)
                    ('Consumatori', mpptValue(sample.loadPower, 'W')),
                ]),
                const SizedBox(height: 10),
                if (sample.alarms.isNotEmpty)
                  Text(sample.alarms.join(' · '),
                      style: TextStyle(color: context.tones.error)),
                Text(
                    'Citit: ${sample.time.toLocal().toString().split('.').first}',
                    style: TextStyle(color: context.tones.muted, fontSize: 12)),
              ],
              if (saved.batteryId != null) ...[
                const SizedBox(height: 10),
                Text(
                    linked
                        ? 'Asociat cu bateria ta'
                        : 'Asociat cu altă baterie',
                    style: TextStyle(fontSize: 11, color: context.tones.muted)),
                if (sample?.hasAuxiliaryOutput == true &&
                    saved.batteryPort == null)
                  const Text('Alege ieșirea conectată la baterie din opțiuni.'),
                if (linked && (!session.fresh || !battery.fresh))
                  const Text(
                      'Conectează ambele dispozitive pentru panoul comun.'),
                if (linked &&
                    session.fresh &&
                    battery.fresh &&
                    SystemSnapshot.combine(
                            battery: battery.sample,
                            batteryFresh: battery.fresh,
                            demo: battery.demo,
                            sources: sample == null
                                ? []
                                : [
                                    SystemSolarSource(saved.id, sample,
                                        session.fresh, saved.batteryPort)
                                  ]) ==
                        null)
                  const Text('Aștept citiri compatibile pentru panoul comun.'),
              ] else if (battery.selected != null && !battery.demo) ...[
                const SizedBox(height: 8),
                TextButton(
                    onPressed: () => _link(session),
                    child: const Text('Folosește împreună cu bateria')),
              ],
              if (session.error.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('Conexiunea s-a întrerupt. Reîncearcă.',
                        style: TextStyle(color: context.tones.error))),
              if (session.storageError.isNotEmpty)
                Text('Istoricul nu a putut fi salvat.',
                    style: TextStyle(color: context.tones.warning)),
              if (session.identityStorageError.isNotEmpty)
                Text('Dispozitivul nu a putut fi salvat.',
                    style: TextStyle(color: context.tones.warning)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonal(
                    onPressed: session.busy
                        ? null
                        : () => _run(
                            session.enabled ? session.stop : session.start),
                    child:
                        Text(session.enabled ? 'Deconectează' : 'Conectează')),
                if (session.enabled)
                  TextButton.icon(
                      onPressed: session.busy
                          ? null
                          : () => _run(() => session.tick(force: true)),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizează')),
                TextButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) =>
                                MpptSettingsPage(session: session))),
                    icon: const Icon(Icons.settings),
                    label: const Text('Setări')),
                TextButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => MpptHistoryPage(
                                device: saved, store: mppt.store))),
                    icon: const Icon(Icons.show_chart),
                    label: const Text('Istoric')),
                if (!saved.autoDetect &&
                    !saved.loadOutputAbsent &&
                    saved.family == MpptFamily.solarLife)
                  TextButton.icon(
                      onPressed: session.canSwitchLoad
                          ? () => _switchLoad(session)
                          : null,
                      icon: const Icon(Icons.power_settings_new),
                      label: Text(sample?.loadEnabled == true
                          ? 'Oprește consumatorii'
                          : 'Pornește consumatorii')),
              ]),
            ])));
  }

  Future<void> _rename(MpptSession session) async {
    final input =
        TextEditingController(text: solarDisplayName(session.device.name));
    final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Redenumește controlerul'),
                content: TextField(
                    controller: input,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Nume local')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Anulează')),
                  FilledButton(
                      onPressed: () {
                        if (input.text.trim().isNotEmpty) {
                          Navigator.pop(context, input.text.trim());
                        }
                      },
                      child: const Text('Salvează'))
                ]));
    // The dialog may still animate out while the controller is in use.
    if (name != null) {
      await _run(() => mppt.update(session, session.device.copy(name: name)));
    }
  }

  Future<void> _link(MpptSession session) async {
    final ports = [
      MpptBatteryPort.primary,
      if (session.sample?.hasAuxiliaryOutput == true) MpptBatteryPort.auxiliary
    ];
    final choice = await showDialog<
            ({String? batteryId, MpptBatteryPort port})>(
        context: context,
        builder: (context) =>
            SimpleDialog(title: const Text('Folosește cu bateria'), children: [
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'Alege bateria legată prin cablu la acest controler. Datele lor vor apărea împreună.')),
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(context,
                      (batteryId: null, port: MpptBatteryPort.primary)),
                  child: const Text('Fără asociere')),
              for (final b in battery.batteries.where((b) => b.id != 'demo'))
                for (final port in ports)
                  SimpleDialogOption(
                      onPressed: () =>
                          Navigator.pop(context, (batteryId: b.id, port: port)),
                      child: Text(ports.length == 1
                          ? b.name
                          : '${b.name} · ${port.label}')),
            ]));
    if (choice != null) {
      await _run(() => mppt.update(
          session,
          session.device.copy(
              batteryId: choice.batteryId,
              batteryPort: choice.port,
              unlink: choice.batteryId == null)));
    }
  }

  Future<void> _remove(MpptSession session) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text('Elimini ${session.device.name}?'),
                content: const Text(
                    'Conexiunea se închide. Istoricul local rămâne păstrat.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Anulează')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Elimină'))
                ]));
    if (yes == true) await _run(() => mppt.remove(session));
  }

  Future<void> _report(MpptSession session) async {
    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/ronic_mppt_${DateTime.now().millisecondsSinceEpoch}.json');
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert({
      'device': session.device.toJson(),
      'sample': session.sample?.toJson(),
      'fresh': session.fresh,
      'error': session.error,
      'identityStorageError': session.identityStorageError,
      'settings': session.settings?.toJson(),
      'settingsError': session.settingsError,
      'diagnostic': session.diagnostic,
    }));
    await Share.shareXFiles([XFile(file.path)],
        text: 'Diagnostic MPPT · $appName');
  }
}

class MpptDevicePicker extends StatefulWidget {
  final MpptController controller;
  final Set<String> batteryIds;
  const MpptDevicePicker(
      {super.key, required this.controller, required this.batteryIds});
  @override
  State<MpptDevicePicker> createState() => _MpptDevicePickerState();
}

class _MpptDevicePickerState extends State<MpptDevicePicker> {
  List<ScanResult> results = [];
  StreamSubscription<List<ScanResult>>? subscription;
  String error = '';
  bool scanning = false, joining = false;
  @override
  void initState() {
    super.initState();
    subscription = FlutterBluePlus.onScanResults.listen((value) {
      if (mounted) setState(() => results = value);
    });
  }

  @override
  void dispose() {
    unawaited(subscription?.cancel());
    unawaited(FlutterBluePlus.stopScan());
    super.dispose();
  }

  Future<void> scan() async {
    setState(() {
      error = '';
      scanning = true;
      results = [];
    });
    try {
      if (!await FlutterBluePlus.isSupported) {
        throw StateError('Bluetooth LE indisponibil.');
      }
      if (await FlutterBluePlus.adapterState.first !=
          BluetoothAdapterState.on) {
        await FlutterBluePlus.turnOn();
      }
      await FlutterBluePlus.startScan(
          timeout: const Duration(seconds: 15), androidUsesFineLocation: false);
      await FlutterBluePlus.isScanning.where((value) => !value).first;
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'Verifică Bluetooth și permisiunea Dispozitive din apropiere.');
      }
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> connect(ScanResult result) async {
    setState(() {
      joining = true;
      error = '';
    });
    try {
      await FlutterBluePlus.stopScan();
      final name = result.advertisementData.advName.isEmpty
          ? result.device.platformName
          : result.advertisementData.advName;
      final inferred = advertisedMpptFamily(
          name, result.advertisementData.serviceUuids.map((u) => u.toString()));
      final session = await widget.controller.add(SavedMppt(
          result.device.remoteId.str,
          'Controler solar',
          inferred ?? MpptFamily.solarLife,
          autoDetect: true));
      await session.start();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Conectarea nu a reușit. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => joining = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
          child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: Padding(
            padding: const EdgeInsets.all(20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const RonicMenuHeader(title: 'Adaugă controler solar'),
              const SizedBox(height: 12),
              const Text('Pornește controlerul și ține telefonul aproape.'),
              const SizedBox(height: 12),
              FilledButton.icon(
                  onPressed: joining || scanning ? null : scan,
                  icon: const Icon(Icons.bluetooth_searching),
                  label: Text(
                      scanning ? 'Caut dispozitive…' : 'Caută prin Bluetooth')),
              if (scanning || joining) const LinearProgressIndicator(),
              if (error.isNotEmpty)
                Text(error, style: TextStyle(color: context.tones.error)),
              const SizedBox(height: 8),
              const Text('Alege dispozitivul pe care vrei să îl conectezi.'),
              Expanded(
                  child: results.isEmpty
                      ? const Center(
                          child: Text(
                              'Apasă pe căutare pentru a găsi controlerul.'))
                      : ListView(children: [
                          for (final r in results)
                            ListTile(
                                leading: const Icon(Icons.bluetooth),
                                title: Text(
                                    'Controler solar ${results.indexOf(r) + 1}'),
                                subtitle: Text(widget.batteryIds
                                        .contains(r.device.remoteId.str)
                                    ? 'Salvat ca baterie'
                                    : 'Bluetooth · în apropiere'),
                                enabled: !joining &&
                                    !widget.batteryIds
                                        .contains(r.device.remoteId.str),
                                onTap: () => connect(r)),
                        ])),
            ])),
      ));
}

class MpptHistoryPage extends StatefulWidget {
  final SavedMppt device;
  final MpptStore store;
  const MpptHistoryPage({super.key, required this.device, required this.store});
  @override
  State<MpptHistoryPage> createState() => _MpptHistoryPageState();
}

class _MpptHistoryPageState extends State<MpptHistoryPage> {
  late final Future<List<MpptSample>> history =
      widget.store.history(widget.device.id, limit: 5000);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: RonicAppBar(
            title: 'Istoric solar',
            textScaler: MediaQuery.textScalerOf(context)),
        body: SafeArea(
            child: FutureBuilder<List<MpptSample>>(
                future: history,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                        child: Text(
                            'Istoricul nu s-a încărcat: ${snapshot.error}'));
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final data = snapshot.data!;
                  if (data.isEmpty) {
                    return const Center(
                        child:
                            Text('Istoricul va apărea după primele citiri.'));
                  }
                  return ListView(padding: const EdgeInsets.all(20), children: [
                    Text('Energie solară',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    SizedBox(
                        height: 200,
                        child: CustomPaint(
                            painter: _MpptPowerPainter(
                                data, context.tones.accentOrange))),
                    const Text(
                        'Grafic local · golurile dintre conexiuni nu sunt completate.'),
                    TextButton.icon(
                        onPressed: () async {
                          try {
                            final all = await widget.store
                                .history(widget.device.id, limit: 100000);
                            final dir = await getTemporaryDirectory();
                            final file = File(
                                '${dir.path}/ronic_mppt_istoric_${DateTime.now().millisecondsSinceEpoch}.csv');
                            await file.writeAsString(mpptHistoryCsv(all));
                            await Share.shareXFiles([XFile(file.path)],
                                text: 'Istoric MPPT · $appName');
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text('$e')));
                            }
                          }
                        },
                        icon: const Icon(Icons.download),
                        label: const Text('Exportă tot istoricul CSV')),
                    for (final s in data.reversed.take(100))
                      ListTile(
                          title: Text(
                              '${mpptValue(s.pvPower, 'W')} solar · ${mpptValue(s.chargeCurrent, 'A')} spre bateria principală${s.hasAuxiliaryOutput ? ' · ${mpptValue(s.auxiliaryChargeCurrent, 'A')} spre bateria secundară' : ''}'),
                          subtitle: Text(
                              s.time.toLocal().toString().split('.').first)),
                  ]);
                })),
      );
}

class _MpptPowerPainter extends CustomPainter {
  final List<MpptSample> data;
  final Color color;
  _MpptPowerPainter(this.data, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;
    final start = data.first.time.millisecondsSinceEpoch;
    final span = data.last.time.millisecondsSinceEpoch - start;
    if (span <= 0) return;
    final maximum =
        data.fold<double>(1, (a, s) => (s.pvPower ?? 0) > a ? s.pvPower! : a);
    final path = Path();
    MpptSample? previous;
    for (final s in data) {
      if (s.pvPower == null) {
        previous = null;
        continue;
      }
      final x = (s.time.millisecondsSinceEpoch - start) / span * size.width;
      final y = size.height - s.pvPower! / maximum * (size.height - 8);
      if (previous == null ||
          s.time.difference(previous.time).inSeconds > 210) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      previous = s;
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(_MpptPowerPainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.color != color;
}
