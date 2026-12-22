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
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => MpptDevicePicker(controller: mppt, batteryIds: {
              for (final b in battery.batteries) b.id,
              if (battery.connectionTarget != null) battery.connectionTarget!
            }));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([battery, mppt]),
      builder: (context, _) {
        mppt.interval = battery.interval;
        battery.reservedMpptIds = {for (final s in mppt.sessions) s.device.id};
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
            body: ListView(padding: const EdgeInsets.all(20), children: [
              const Text('Energia ta, într-un singur loc.',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              Text(
                  'Conectează bateria, un controler solar sau ambele. Fiecare sursă funcționează independent.',
                  style: TextStyle(
                      fontSize: 13, height: 1.4, color: context.tones.muted)),
              const SizedBox(height: 20),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FilledButton.icon(
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        textStyle: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    onPressed: !battery.ready
                        ? null
                        : battery.connected
                            ? _batteryPage
                            : battery.busy ||
                                    battery.connecting ||
                                    battery.testingConnection
                                ? null
                                : _connectBattery,
                    icon: const Icon(Icons.battery_charging_full),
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
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    onPressed: mppt.ready ? _addMppt : null,
                    icon: const Icon(Icons.solar_power),
                    label: const Text('Adaugă MPPT')),
              ]),
              const SizedBox(height: 20),
              if (!battery.ready || !mppt.ready)
                const LinearProgressIndicator(),
              if (mppt.error.isNotEmpty)
                Text(mppt.error, style: TextStyle(color: context.tones.error)),
              _batteryCard(),
              const SizedBox(height: 12),
              if (mppt.sessions.isEmpty) _emptyMppt(),
              for (final session in mppt.sessions)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _mpptCard(session)),
              const SizedBox(height: 16),
              Text(
                  'Datele MPPT și BMS au sensuri diferite: MPPT raportează ieșirea controlerului, iar BMS curentul net al bateriei.',
                  style: TextStyle(color: context.tones.muted)),
            ]),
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
                          fontSize: 16,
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
                            ? 'Conectată · BMS'
                            : battery.sample == null
                                ? 'Neconectată'
                                : 'Ultima citire · BMS deconectat sau date neactuale',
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
                        _metric('Nivel BMS', '${battery.sample!.soc}%',
                            width: (constraints.maxWidth - 12) / 2),
                        _metric(
                            'Tensiune BMS',
                            mpptValue(battery.sample!.voltage, 'V',
                                decimals: 2),
                            width: (constraints.maxWidth - 12) / 2),
                        _metric(
                            'Curent net BMS',
                            mpptValue(battery.sample!.current, 'A',
                                decimals: 2),
                            width: (constraints.maxWidth - 12) / 2),
                        _metric(
                            'Putere netă BMS',
                            mpptValue(
                                battery.sample!.voltage *
                                    battery.sample!.current,
                                'W'),
                            width: (constraints.maxWidth - 12) / 2),
                      ])),
            ],
            const SizedBox(height: 8),
            Text(
                'Celule, protecții, configurare, control, istoric și monitorizare disponibile în pagina bateriei.',
                style: TextStyle(
                    fontSize: 12, height: 1.4, color: context.tones.muted)),
          ])));
  Widget _emptyMppt() => Card(
      child: Padding(
          padding: const EdgeInsets.all(18),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.solar_power_outlined,
                size: 36, color: context.tones.accentOrange),
            const SizedBox(height: 10),
            Text('Controlere solare MPPT',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
                'SolarLifeBT / Lumiax · ChargerConnect / OLYS · ChargePro / Helios'),
            const SizedBox(height: 8),
            const Text(
                'Compatibilitatea se verifică prin citirea datelor. Nu este necesară o baterie conectată la aplicație.'),
          ])));
  Widget _metric(String title, String value, {double width = 140}) => SizedBox(
      width: width,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(color: context.tones.muted, fontSize: 12)),
        const SizedBox(height: 3),
        Text(value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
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
                    ? 'Pornești consumatorii DC?'
                    : 'Oprești consumatorii DC?'),
                content: Text(
                    'Controler: ${session.device.name}. Confirmă că modelul are borne fizice LOAD pentru consumatori DC. WIN40100-K și WIN60100-K nu au această ieșire. Un registru raportat prin Bluetooth nu confirmă existența bornelor. Starea va fi recitită după comandă.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Anulează')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Are ieșire LOAD · execută'))
                ]));
    if (yes == true) await _run(() => session.switchLoad(enabled));
  }

  Widget _mpptCard(MpptSession session) {
    final saved = session.device, sample = session.sample;
    final linked =
        saved.batteryId != null && saved.batteryId == battery.selected?.id;
    final comparison = EnergyComparison.compare(
        battery: battery.sample,
        batteryFresh: battery.fresh,
        batteryDemo: battery.demo,
        mppt: sample,
        mpptFresh: session.fresh,
        linked: linked,
        port: saved.batteryPort ?? MpptBatteryPort.primary,
        portConfirmed: saved.batteryPort != null);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.solar_power, color: context.tones.accentOrange),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(saved.name,
                        style: Theme.of(context).textTheme.titleLarge)),
                PopupMenuButton<String>(
                    tooltip: 'Opțiuni MPPT',
                    onSelected: (value) {
                      if (value == 'link') unawaited(_link(session));
                      if (value == 'name') unawaited(_rename(session));
                      if (value == 'model') unawaited(_chooseModel(session));
                      if (value == 'report') {
                        unawaited(_run(() => _report(session)));
                      }
                      if (value == 'remove') unawaited(_remove(session));
                    },
                    itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'model',
                              enabled: !saved.autoDetect && !session.busy,
                              child: const Text('Modelul de pe etichetă')),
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
              Text(saved.profileLabel,
                  style: TextStyle(color: context.tones.muted)),
              Text(saved.model?.label ?? 'Model nespecificat'),
              if (saved.loadOutputAbsent)
                const Text('Fără ieșire LOAD pe acest model.'),
              const SizedBox(height: 6),
              Text(
                  session.busy
                      ? 'Citire în curs…'
                      : session.fresh
                          ? 'Conectat · date MPPT'
                          : sample == null
                              ? 'Neconectat'
                              : 'Ultima citire · date neactuale',
                  style: TextStyle(
                      color: session.fresh
                          ? context.tones.accentGreen
                          : context.tones.muted)),
              if (sample != null) ...[
                const SizedBox(height: 16),
                Wrap(spacing: 20, runSpacing: 16, children: [
                  _metric('Producție PV', mpptValue(sample.pvPower, 'W')),
                  _metric('Tensiune PV', mpptValue(sample.pvVoltage, 'V')),
                  _metric(
                      sample.hasAuxiliaryOutput
                          ? 'Curent · port principal'
                          : 'Curent baterie la MPPT',
                      mpptValue(sample.chargeCurrent, 'A', decimals: 2)),
                  _metric(
                      sample.hasAuxiliaryOutput
                          ? 'Tensiune · port principal'
                          : 'Tensiune la MPPT',
                      mpptValue(sample.batteryVoltage, 'V', decimals: 2)),
                  if (sample.batteryChargeTotalWh != null)
                    _metric(
                        'Energie cumulată · port principal',
                        mpptValue(sample.batteryChargeTotalWh, 'Wh',
                            decimals: 0)),
                  if (sample.hasAuxiliaryOutput) ...[
                    _metric(
                        'Curent · port secundar',
                        mpptValue(sample.auxiliaryChargeCurrent, 'A',
                            decimals: 2)),
                    _metric(
                        'Tensiune · port secundar',
                        mpptValue(sample.auxiliaryBatteryVoltage, 'V',
                            decimals: 2)),
                    _metric('Putere · port secundar',
                        mpptValue(sample.auxiliaryOutputPower, 'W')),
                    _metric(
                        'Energie cumulată · port secundar',
                        mpptValue(sample.auxiliaryChargeTotalWh, 'Wh',
                            decimals: 0)),
                  ],
                  if (!saved.loadOutputAbsent && sample.hasLoadTelemetry)
                    _metric('Consumatori DC', mpptValue(sample.loadPower, 'W')),
                  _metric('Producție astăzi',
                      mpptValue(sample.solarTodayWh, 'Wh', decimals: 0)),
                ]),
                const SizedBox(height: 12),
                Text(
                    'Etapă${sample.hasAuxiliaryOutput ? ' · port principal' : ''}: ${sample.stage}'),
                if (!saved.loadOutputAbsent && sample.loadEnabled != null)
                  Text(
                      'Ieșire consumatori DC: ${sample.loadEnabled! ? 'pornită' : 'oprită'}'),
                Text(
                    'Temperatură controler: ${mpptValue(sample.controllerTemperature, '°C')}'),
                if (sample.soc != null)
                  Text(
                      'Nivel estimat de MPPT: ${sample.soc!.toStringAsFixed(0)}%'),
                if (sample.alarms.isNotEmpty)
                  Text(sample.alarms.join(' · '),
                      style: TextStyle(color: context.tones.error)),
                Text(
                    'Citit: ${sample.time.toLocal().toString().split('.').first}',
                    style: TextStyle(color: context.tones.muted, fontSize: 12)),
              ],
              if (saved.batteryId != null) ...[
                const Divider(height: 28),
                Text(linked
                    ? 'Asociat: ${battery.selected!.name}'
                    : 'Asociat cu altă baterie salvată'),
                Text(
                    'Ieșire asociată: ${saved.batteryPort?.label ?? (sample?.hasAuxiliaryOutput == true ? 'Neconfirmată' : 'Port principal')}'),
                if (comparison == null)
                  Text(sample?.hasAuxiliaryOutput == true &&
                          saved.batteryPort == null
                      ? 'Confirmă portul cablat fizic la baterie din „Asociază cu bateria”.'
                      : saved.batteryPort == MpptBatteryPort.auxiliary &&
                              sample != null &&
                              !sample.hasAuxiliaryOutput
                          ? 'Portul secundar nu este raportat de citirea curentă. Verifică portul asociat.'
                          : 'Compararea așteaptă citiri reale, recente și la cel mult 15 s distanță, de la bateria asociată și MPPT.'),
                if (comparison != null) ...[
                  Text(
                      'Diferență de tensiune: ${comparison.voltageDifference.toStringAsFixed(2)} V'),
                  if (comparison.voltageMismatch)
                    Text(
                        'Tensiunile diferă semnificativ. Verifică asocierea și cablurile.',
                        style: TextStyle(color: context.tones.warning)),
                  if (!comparison.voltageMismatch)
                    Text(
                        'Port baterie MPPT: ${comparison.controllerOutputW.toStringAsFixed(1)} W · '
                        'Net baterie: ${comparison.batteryNetW.toStringAsFixed(1)} W'),
                  if (!comparison.voltageMismatch)
                    Text(
                        'Bilanț orientativ al acestei surse: ${comparison.otherBalanceW.toStringAsFixed(1)} W. '
                        'Poate include consumatori, pierderi și alte surse; nu este o măsurare a consumului total.'),
                ],
              ],
              if (session.error.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(session.error,
                        style: TextStyle(color: context.tones.error))),
              if (session.storageError.isNotEmpty)
                Text(session.storageError,
                    style: TextStyle(color: context.tones.warning)),
              if (session.identityStorageError.isNotEmpty)
                Text(session.identityStorageError,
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
                    label: const Text('Parametri')),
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
                          ? 'Oprește consumatorii DC'
                          : 'Pornește consumatorii DC')),
              ]),
            ])));
  }

  Future<void> _chooseModel(MpptSession session) async {
    final family = session.device.family;
    if (session.device.autoDetect || session.busy) return;
    final choice = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
                title: const Text('Modelul de pe etichetă'),
                children: [
                  const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                          'Alege doar modelul scris pe aparat. Familia Bluetooth nu confirmă modelul sau toate funcțiile sale.')),
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, ''),
                      child: const Text('Alt model / nu știu încă')),
                  for (final model
                      in MpptModel.values.where((m) => m.family == family))
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, model.name),
                        child: Text(model.label)),
                ]));
    if (choice == null || !mounted) return;
    await _run(() => mppt.update(
        session,
        session.device.copy(
            model: choice.isEmpty ? null : MpptModel.values.byName(choice),
            clearModel: choice.isEmpty)));
  }

  Future<void> _rename(MpptSession session) async {
    final input = TextEditingController(text: session.device.name);
    final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Redenumește MPPT'),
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
    final choice =
        await showDialog<({String? batteryId, MpptBatteryPort port})>(
            context: context,
            builder: (context) => SimpleDialog(
                    title: const Text('Bateria conectată fizic la acest MPPT'),
                    children: [
                      const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                              'Confirmă bateria și portul MPPT cablate fizic între ele. Tensiuni similare nu dovedesc aceeași instalație.')),
                      SimpleDialogOption(
                          onPressed: () => Navigator.pop(context,
                              (batteryId: null, port: MpptBatteryPort.primary)),
                          child: const Text('Fără asociere')),
                      for (final b
                          in battery.batteries.where((b) => b.id != 'demo'))
                        for (final port in ports)
                          SimpleDialogOption(
                              onPressed: () => Navigator.pop(
                                  context, (batteryId: b.id, port: port)),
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
  String profile = 'auto';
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
            'Verifică Bluetooth și permisiunea Dispozitive din apropiere. $e');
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
      final manual =
          profile == 'auto' ? null : MpptFamily.values.byName(profile);
      final session = await widget.controller.add(SavedMppt(
          result.device.remoteId.str,
          name.isEmpty ? 'Controler MPPT' : name,
          manual ?? inferred ?? MpptFamily.solarLife,
          autoDetect: manual == null));
      await session.start();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => joining = false);
    }
  }

  String _profileDescription(ScanResult result) {
    if (profile != 'auto') {
      return 'Profil ales: ${MpptFamily.values.byName(profile).label}';
    }
    final hint = advertisedMpptFamily(result.advertisementData.advName,
        result.advertisementData.serviceUuids.map((u) => u.toString()));
    return hint == null
        ? 'Automat · verificare la conectare'
        : 'Indiciu: ${hint.label} · verificare la conectare';
  }

  @override
  Widget build(BuildContext context) => SafeArea(
          child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .85,
        child: Padding(
            padding: const EdgeInsets.all(20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const RonicMenuHeader(title: 'Conectează MPPT'),
              const SizedBox(height: 12),
              const Text(
                  'Închide conexiunea din aplicația producătorului. Controlerele acceptă de obicei un singur telefon simultan.'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                  value: profile,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Identificare MPPT'),
                  items: [
                    const DropdownMenuItem(
                        value: 'auto',
                        child: Text('Automat · după serviciile Bluetooth')),
                    for (final f in MpptFamily.values)
                      DropdownMenuItem(
                          value: f.name,
                          child: Text(f.label, overflow: TextOverflow.ellipsis))
                  ],
                  onChanged: joining
                      ? null
                      : (value) => setState(() => profile = value!)),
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
              const Text(
                  'Numele oferă un indiciu; compatibilitatea se confirmă numai după o citire validă.'),
              Expanded(
                  child: results.isEmpty
                      ? const Center(
                          child: Text(
                              'Pornește scanarea cu MPPT-ul alimentat și în apropiere.'))
                      : ListView(children: [
                          for (final r in results)
                            ListTile(
                                leading: const Icon(Icons.bluetooth),
                                title: Text(r.advertisementData.advName.isEmpty
                                    ? 'Dispozitiv fără nume'
                                    : r.advertisementData.advName),
                                subtitle: Text(
                                    '${r.device.remoteId.str} · ${r.rssi} dBm\n${widget.batteryIds.contains(r.device.remoteId.str) ? 'Salvat ca baterie' : _profileDescription(r)}'),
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
            title: 'Istoric · ${widget.device.name}',
            textScaler: MediaQuery.textScalerOf(context)),
        body: FutureBuilder<List<MpptSample>>(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child:
                        Text('Istoricul nu s-a încărcat: ${snapshot.error}'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.data!;
              if (data.isEmpty) {
                return const Center(
                    child: Text(
                        'Nu există încă citiri salvate pentru acest MPPT.'));
              }
              return ListView(padding: const EdgeInsets.all(20), children: [
                Text('Putere PV · ${data.length} citiri',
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
                          '${mpptValue(s.pvPower, 'W')} PV · ${mpptValue(s.chargeCurrent, 'A')} spre bateria principală${s.hasAuxiliaryOutput ? ' · ${mpptValue(s.auxiliaryChargeCurrent, 'A')} spre bateria secundară' : ''}'),
                      subtitle:
                          Text(s.time.toLocal().toString().split('.').first)),
              ]);
            }),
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
