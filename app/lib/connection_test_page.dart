import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'branding.dart';
import 'controller.dart';
import 'connection_options.dart';
import 'bms_identification.dart';
import 'connection_test.dart';
import 'connection_test_store.dart';
import 'widgets.dart';

class ConnectionTestPage extends StatefulWidget {
  final BmsController c;
  final Future<TestBatteryTarget?> Function(BuildContext) pickBattery;
  final ConnectionTestStore? store;
  final ConnectionTestRunner? runner;
  const ConnectionTestPage(
      {super.key,
      required this.c,
      required this.pickBattery,
      this.store,
      this.runner});
  @override
  State<ConnectionTestPage> createState() => _ConnectionTestPageState();
}

class _ConnectionTestPageState extends State<ConnectionTestPage>
    with WidgetsBindingObserver {
  late final ConnectionTestStore store;
  late final ConnectionTestRunner runner;
  TestBatteryTarget? target;
  ConnectionTestReport? viewed;
  List<ConnectionTestReport> saved = [];
  bool preparing = false,
      connecting = false,
      sharing = false,
      comprehensive = false,
      includeParameters = true;
  bool _leaving = false, _popping = false;
  String error = '';
  String? _reserved;
  Future<void>? _testOperation;
  bool get working => preparing || runner.running;
  ConnectionTestReport? get report => viewed ?? runner.report;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store = widget.store ?? ConnectionTestStore();
    runner = widget.runner ?? ConnectionTestRunner(save: store.save);
    final selected = widget.c.selected;
    if (selected != null && selected.id != 'demo') {
      target = TestBatteryTarget(selected.id, selected.name);
    }
    unawaited(loadReports());
  }

  Future<void> loadReports() async {
    try {
      final values = await store.load();
      if (mounted) setState(() => saved = values);
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Rapoartele locale nu s-au putut încărca: $e');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && working) {
      _leaving = true;
      unawaited(runner.cancel());
    }
  }

  Future<void> startTest() async {
    if (working || target == null || connecting) return;
    final battery = target!;
    setState(() {
      preparing = true;
      viewed = null;
      error = '';
      _leaving = false;
    });
    try {
      await widget.c.prepareConnectionTest(battery.id);
      _reserved = battery.id;
      if (!mounted || _leaving) return;
      await keepScreenOn(true);
      if (!mounted || _leaving) return;
      await runner.start(battery, widget.c.applicationVersion,
          includeParameters: includeParameters, comprehensive: comprehensive);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      await keepScreenOn(false);
      if (_reserved != null) widget.c.finishConnectionTest(_reserved!);
      _reserved = null;
      if (mounted) {
        setState(() => preparing = false);
        await loadReports();
      }
    }
  }

  Future<void> keepScreenOn(bool enabled) async {
    try {
      await const MethodChannel('ro.localbms/monitor')
          .invokeMethod<void>('diagnosticScreenOn', {'enabled': enabled});
    } on MissingPluginException {
      // Other platforms and widget tests have no Android window.
    } on PlatformException {
      // A window failure must not discard the diagnostic report.
    }
  }

  void begin() {
    if (_testOperation != null) return;
    _testOperation = startTest().whenComplete(() => _testOperation = null);
  }

  Future<void> leave() async {
    if (_popping) return;
    _popping = true;
    _leaving = true;
    await runner.cancel();
    await _testOperation;
    if (mounted) Navigator.pop(context);
  }

  Future<void> export() async {
    final current = report;
    if (current == null || working || sharing) return;
    setState(() => sharing = true);
    try {
      final directory = await getTemporaryDirectory();
      final file =
          File('${directory.path}/ronic_test_conectare_${current.id}.json');
      await file.writeAsString(current.encode(), flush: true);
      await Share.shareXFiles([XFile(file.path)],
          text: 'Test conectare baterie RONIC · ${current.target.name}');
    } catch (e) {
      if (mounted) setState(() => error = 'Exportul nu a reușit: $e');
    } finally {
      if (mounted) setState(() => sharing = false);
    }
  }

  Future<void> connectFound() async {
    final current = report, options = report?.successfulOptions;
    if (working || connecting || current == null || options == null) return;
    setState(() {
      connecting = true;
      error = '';
    });
    try {
      await widget.c.connect(current.target.id, current.target.name,
          connectionOptions: options);
      if (!mounted) return;
      if (widget.c.connected && widget.c.selected?.id == current.target.id) {
        Navigator.pop(context, true);
      } else {
        setState(() => error = widget.c.error.isEmpty
            ? 'Așteaptă finalizarea operației curente, apoi reîncearcă.'
            : widget.c.error);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Future<void> _disposeRunner() async {
    await runner.cancel();
    await _testOperation;
    if (_reserved != null) widget.c.finishConnectionTest(_reserved!);
    if (widget.runner == null) runner.dispose();
  }

  @override
  void dispose() {
    _leaving = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeRunner());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([runner, widget.c]),
      builder: (context, _) => PopScope(
          canPop: !working,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              unawaited(leave());
            }
          },
          child: Scaffold(
              appBar: RonicAppBar(
                  title: 'Test conectare baterie',
                  textScaler: MediaQuery.textScalerOf(context)),
              body: SafeArea(
                  top: false,
                  child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                          RonicSpace.page, 12, RonicSpace.page, 28),
                      children: [
                        Text(
                            'Alege bateria de lângă tine. Testul caută identificatorii disponibili, verifică variantele de citire cunoscute și salvează rezultatul, inclusiv la eșec.',
                            style: TextStyle(color: context.tones.muted)),
                        const SizedBox(height: 12),
                        Card(
                            child: ListTile(
                                leading: const Icon(Icons.bluetooth_searching),
                                title: Text(target?.name ??
                                    'Alege bateria pentru test'),
                                subtitle:
                                    Text(target?.id ?? 'Bluetooth, QR sau MAC'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: working || connecting
                                    ? null
                                    : () async {
                                        final selected =
                                            await widget.pickBattery(context);
                                        if (selected != null && mounted) {
                                          setState(() {
                                            target = selected;
                                            viewed = null;
                                            runner.report = null;
                                            error = '';
                                          });
                                        }
                                      })),
                        CheckboxListTile(
                            key: const Key('connection-test-comprehensive'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Diagnostic complet'),
                            subtitle: const Text(
                                'Aproximativ 3–6 minute: variantele cunoscute, reconectare și 12 citiri la minimum 10 secunde. Un singur raport.'),
                            value: comprehensive,
                            onChanged: working || connecting
                                ? null
                                : (v) =>
                                    setState(() => comprehensive = v ?? false)),
                        if (comprehensive)
                          Text(
                              'Ține aplicația deschisă și bateria aproape. Dacă ai încărcător și consumator, le poți folosi normal în timpul citirilor repetate pentru a surprinde ambele sensuri. Testul funcționează și în repaus și arată regimurile neobservate.',
                              style: TextStyle(color: context.tones.muted)),
                        CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                                'Citește și configurația, dacă este acceptată'),
                            subtitle: const Text(
                                'Dacă bateria permite citirea parametrilor. Testul nu modifică setările.'),
                            value: includeParameters,
                            onChanged: working || connecting
                                ? null
                                : (v) => setState(
                                    () => includeParameters = v ?? true)),
                        Text(
                            comprehensive
                                ? 'Testul închide conexiunea curentă. Nu modifică parametri sau MOS-uri. Poți opri oricând; datele citite rămân salvate pe telefon.'
                                : 'Testul închide conexiunea curentă. Maximum 12 încercări, cu oprire automată după citirea validă. Poți opri oricând; raportul rămâne pe telefon.',
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: context.tones.muted)),
                        const SizedBox(height: 14),
                        if (working) ...[
                          const LinearProgressIndicator(),
                          const SizedBox(height: 10),
                          Text(
                              runner.stage.isEmpty
                                  ? 'Pregătesc testul…'
                                  : runner.stage,
                              key: const Key('connection-test-progress')),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                              onPressed: () {
                                _leaving = true;
                                unawaited(runner.cancel());
                              },
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('Oprește testul')),
                        ] else
                          FilledButton.icon(
                              onPressed: target == null ||
                                      connecting ||
                                      widget.c.busy ||
                                      widget.c.connecting
                                  ? null
                                  : begin,
                              icon: const Icon(Icons.science_outlined),
                              label: const Text('Pornește testul')),
                        if (error.isNotEmpty ||
                            runner.storageError.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Notice(
                              icon: Icons.info_outline,
                              color: context.tones.warning,
                              text: [error, runner.storageError]
                                  .where((s) => s.isNotEmpty)
                                  .join('\n')),
                        ],
                        if (report != null) ...[
                          const SizedBox(height: 20),
                          result(report!),
                          if (!working) ...[
                            const SizedBox(height: 12),
                            FilledButton.icon(
                                onPressed:
                                    sharing || connecting ? null : export,
                                icon: const Icon(Icons.ios_share),
                                label: const Text('Exportă raportul testului')),
                            if (report!.successfulOptions != null) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                  onPressed: connecting || sharing
                                      ? null
                                      : connectFound,
                                  icon: const Icon(Icons.bluetooth_connected),
                                  label: Text(connecting
                                      ? 'Se conectează…'
                                      : 'Conectează cu setările găsite')),
                            ],
                            const SizedBox(height: 8),
                            Text(
                                'Raportul JSON conține numele și MAC-ul, serviciile Bluetooth, încercările, răspunsurile și valorile citite. După export îl poți atașa în conversație.',
                                style: TextStyle(
                                    fontSize: RonicType.caption,
                                    color: context.tones.muted)),
                          ],
                        ],
                        const SizedBox(height: 24),
                        section('Teste salvate'),
                        Text(
                            'Ultimele 20 de rapoarte, inclusiv pentru baterii neconectate.',
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: context.tones.muted)),
                        if (saved.isEmpty)
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 14),
                              child: Text('Nu ai încă teste salvate.')),
                        for (final item in saved)
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.description_outlined),
                              title: Text(item.target.name),
                              subtitle: Text(
                                  '${item.statusLabel} · ${dateTime(DateTime.parse(item.data['started']).toLocal())}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: working || connecting
                                  ? null
                                  : () => setState(() {
                                        viewed = item;
                                        target = item.target;
                                        error = '';
                                      })),
                      ])))));

  Widget diagnosticSummary(ConnectionTestReport value) {
    final summary = value.data['observationSummary'] as Map?;
    final flows = summary?['reportedFlowCounts'] as Map? ?? const {};
    final reconnects = value.data['reconnections'] as List? ?? const [];
    final validated =
        reconnects.where((r) => r['status'] == 'telemetryValidated').length;
    final received = summary?['received'] ?? 0;
    final expected = value.data['observationPlan']?['count'] ?? 12;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 12),
      const Text('Diagnostic complet',
          style: TextStyle(fontWeight: FontWeight.w700)),
      Text('Citiri repetate valide: $received/$expected · '
          'erori: ${summary?['failed'] ?? 0}'),
      Text('Reconectări cu citire validă: $validated/${reconnects.length}'),
      for (final entry in const {
        'rest': 'Repaus',
        'charging': 'Încărcare',
        'discharging': 'Descărcare',
      }.entries)
        Text(
            '${entry.value}: ${(flows[entry.key] as int? ?? 0) > 0 ? '${flows[entry.key]} ${flows[entry.key] == 1 ? 'citire' : 'citiri'}' : 'neobservat'}'),
      if (received == 0)
        Text('Nu sunt confirmate citiri repetate. Exportă raportul cu erorile.',
            style: TextStyle(color: context.tones.warning)),
      if (value.data['advertisement'] == null)
        Text(
            'Publicitate Bluetooth necapturată. O poți include alegând '
            'bateria dintr-o scanare nouă înainte de test.',
            style: TextStyle(
                fontSize: RonicType.caption, color: context.tones.muted)),
    ]);
  }

  String identityStatus(Object? status) => switch (status) {
        'reported' => 'Raportat',
        'observed' => 'Confirmat prin citire',
        'notTested' => 'Netestat',
        'notExposed' => 'Câmp neexpus',
        'notReadable' => 'Citire indisponibilă',
        'received' => 'Citit',
        'empty' => 'Răspuns fără valoare',
        'invalid' => 'Format invalid',
        'failed' => 'Citire eșuată',
        'notChecked' => 'Necitit în acest raport',
        _ => 'Neconfirmat',
      };

  Widget identification(ConnectionTestReport value) {
    final inspection = value.inspection;
    final details = inspection.identification;
    final bms = details['bms'] as Map;
    final bluetooth = details['bluetooth'] as Map;
    final confirmed =
        inspection.options.where((o) => o['status'] == 'observed').length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 12),
      const Text('Identificare BMS',
          style: TextStyle(fontWeight: FontWeight.w700)),
      Text('Model BMS: ${bms['model']['value'] ?? 'Neraportat'}'),
      Text('Firmware BMS: ${bms['firmware']['value'] ?? 'Neraportat'}'),
      if (details['bmsModelReported'] != true ||
          details['bmsFirmwareReported'] != true)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Identificarea exactă rămâne neconfirmată pentru câmpurile neraportate. Vezi sursele verificate în detalii.',
                style: TextStyle(
                    color: context.tones.warning,
                    fontSize: RonicType.caption))),
      ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Detalii identificare'),
          children: [
            ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Producător BMS'),
                subtitle: Text(
                    '${bms['manufacturer']['value'] ?? 'Neconfirmat'}\n${bms['manufacturer']['reason']}')),
            ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Hardware BMS'),
                subtitle: Text(
                    '${bms['hardware']['value'] ?? 'Neraportat'}\n${bms['hardware']['reason']}')),
            for (final key in ['model', 'firmware'])
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(key == 'model'
                      ? 'Sursă model BMS'
                      : 'Sursă firmware BMS'),
                  subtitle:
                      Text('${bms[key]['source'] ?? bms[key]['reason']}')),
            Text('${details['note']}',
                style: TextStyle(color: context.tones.muted)),
            for (final field in identityAttributes)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(field.label),
                  subtitle: Text(
                      '${bluetooth[field.key]['value'] ?? identityStatus(bluetooth[field.key]['status'])}\nGATT ${field.service}/${field.uuid} · ${bluetooth[field.key]['reason']}')),
          ]),
      ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Funcții și opțiuni'),
          subtitle: Text(
              '$confirmed confirmate prin citire · ${inspection.options.length - confirmed} neconfirmate sau netestate'),
          children: [
            for (final option in inspection.options)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                      option['status'] == 'observed'
                          ? Icons.check_circle_outline
                          : Icons.help_outline,
                      color: option['status'] == 'observed'
                          ? context.tones.accentGreen
                          : context.tones.muted),
                  title: Text('${option['label']}'),
                  subtitle: Text(
                      '${identityStatus(option['status'])} · ${option['reason']}${option['appSupport'] == 'notImplemented' ? '\nNeimplementat în aplicație pentru acest profil; dotarea bateriei rămâne neconfirmată.' : ''}')),
          ]),
    ]);
  }

  Widget result(ConnectionTestReport value) {
    final sample = value.sample;
    final options = value.successfulOptions;
    final rawCount =
        (value.data['parameters']['raw'] as Map? ?? const {}).length;
    return Card(
        margin: EdgeInsets.zero,
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value.statusLabel,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: RonicType.section)),
              Text('${value.attempts.length} încercări · ${value.target.id}',
                  style: TextStyle(
                      color: context.tones.muted, fontSize: RonicType.caption)),
              if (options != null)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('${options.label} · ${options.modeLabel}')),
              if (sample != null) ...[
                const SizedBox(height: 12),
                Text('Valori citite',
                    style: TextStyle(
                        color: context.tones.accentGreen,
                        fontWeight: FontWeight.w700)),
                Text(
                    '${sample.soc}% · ${sample.voltage.toStringAsFixed(2)} V · ${sample.current.toStringAsFixed(2)} A'),
                Text(
                    '${sample.remaining.toStringAsFixed(1)} / ${sample.capacity.toStringAsFixed(1)} Ah · ${sample.cycles} cicluri'),
                Text(
                    '${sample.cellCount} celule · ${sample.temperatures.length} senzori baterie'),
                if (sample.temperatures.isNotEmpty)
                  Text(
                      'Temperaturi: ${sample.temperatures.map((t) => '${t.toStringAsFixed(1)} °C').join(', ')}'),
                Text(
                    'MOS: încărcare ${sample.chargingEnabled ? 'activ' : 'oprit'}, descărcare ${sample.dischargingEnabled ? 'activ' : 'oprit'}'),
                Text(sample.alarms.isEmpty
                    ? 'Fără protecții active raportate'
                    : sample.alarms.join('\n')),
              ],
              const SizedBox(height: 8),
              Text(rawCount > 0
                  ? '$rawCount registre de configurare citite · ${value.decodedParameters.length} valori decodate'
                  : switch (value.data['parameters']['status']) {
                      'unsupported' =>
                        'Configurația nu este disponibilă prin acest protocol.',
                      'failed' =>
                        'Telemetria a fost citită; configurația nu a putut fi validată.',
                      'notRequested' =>
                        'Citirea configurației nu a fost solicitată.',
                      _ => 'Configurația nu a fost citită.',
                    }),
              if (value.data['mode'] == 'comprehensive')
                diagnosticSummary(value),
              identification(value),
              if (value.data['error'] != null)
                Text('${value.data['error']}',
                    style: TextStyle(color: context.tones.warning)),
              if (value.decodedParameters.isNotEmpty)
                ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Parametrii citiți'),
                    children: [
                      for (final p in value.decodedParameters)
                        ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${p['label']}'),
                            subtitle: Text('${p['value']} ${p['unit']}'))
                    ]),
              Text(
                  'Modificarea parametrilor și comenzile MOS nu sunt testate aici.',
                  style: TextStyle(
                      fontSize: RonicType.caption, color: context.tones.muted)),
              ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Detaliile încercărilor'),
                  children: [
                    for (final attempt in value.attempts)
                      ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                              '${attempt['number']}. ${BatteryConnectionOptions.fromJson(attempt['options'])?.label ?? 'Citire'}'),
                          subtitle: Text(attempt['error']?.toString() ??
                              (attempt['status'] == 'success'
                                  ? 'Răspuns valid'
                                  : 'Citire în curs / întreruptă')))
                  ]),
            ])));
  }
}
