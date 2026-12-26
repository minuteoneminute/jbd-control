import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'branding.dart';
import 'controller.dart';
import 'field_check.dart';
import 'product_ui.dart';
import 'widgets.dart';

class FieldCheckPage extends StatefulWidget {
  final BmsController c;
  final FieldCheckStore? store;
  const FieldCheckPage({super.key, required this.c, this.store});
  @override
  State<FieldCheckPage> createState() => _FieldCheckPageState();
}

class _FieldCheckPageState extends State<FieldCheckPage>
    with WidgetsBindingObserver {
  late final c = widget.c;
  late final store =
      widget.store ?? FieldCheckStore(persistent: !c.isolated && !c.demo);
  late final String device, name;
  Map<String, dynamic>? session;
  Future<void> writes = Future.value();
  String error = '';
  String? lastSample;
  bool? lastConnected;
  bool starting = true, exporting = false, saving = false;
  bool get same => c.selected?.id == device;
  @override
  void initState() {
    super.initState();
    device = c.selected!.id;
    name = c.selected!.name;
    WidgetsBinding.instance.addObserver(this);
    c.addListener(observe);
    unawaited(initialize());
  }

  Future<void> initialize() async {
    try {
      final rows = await store.load();
      final existing = rows.where((r) => r['device'] == device).firstOrNull;
      if (!mounted) return;
      setState(() {
        session = existing ?? create();
        starting = false;
      });
      await persist();
      observe();
    } catch (_) {
      if (mounted) {
        setState(() {
          starting = false;
          error =
              'Verificările salvate nu au putut fi încărcate. Revino și reîncearcă.';
        });
      }
    }
  }

  Map<String, dynamic> create() => {
        'schemaVersion': 1,
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'device': device,
        'name': name,
        'application': '$appName ${c.applicationVersion}',
        'started': DateTime.now().toIso8601String(),
        'results': {for (final check in fieldChecks) check.$1: 'pending'},
        'observations': <Map<String, dynamic>>[],
        'resultSource': 'manual',
        'demonstration': c.isolated || c.demo,
        'physicalValidation': 'notPerformedByApplication',
        'manualReportStatus': 'inProgress',
      };
  Future<void> persist() async {
    if (session == null) return;
    final snapshot = jsonDecode(jsonEncode(session)) as Map<String, dynamic>;
    if (mounted) setState(() => saving = true);
    final next = writes.catchError((_) {}).then((_) => store.save(snapshot));
    writes = next;
    try {
      await next;
      if (mounted && identical(writes, next)) setState(() => error = '');
    } catch (_) {
      if (mounted) {
        setState(() => error =
            'Verificarea nu a putut fi salvată. Exportă rezultatele înainte de a închide.');
      }
    } finally {
      if (mounted && identical(writes, next)) setState(() => saving = false);
    }
  }

  void event(String type, [Map<String, dynamic> values = const {}]) {
    if (!mounted || session == null) return;
    final rows = List<Map<String, dynamic>>.from(
        (session!['observations'] as List)
            .map((r) => Map<String, dynamic>.from(r)));
    rows.add(
        {'event': type, 'time': DateTime.now().toIso8601String(), ...values});
    if (rows.length > 100) rows.removeRange(0, rows.length - 100);
    session!['observations'] = rows;
    unawaited(persist());
  }

  void observe() {
    if (session == null || !same) return;
    if (lastConnected != c.connected) {
      lastConnected = c.connected;
      event('connection', {'connected': c.connected});
    }
    final sample = c.sample;
    if (sample == null || sample.time.toIso8601String() == lastSample) return;
    lastSample = sample.time.toIso8601String();
    event('reading', {
      'sampleTime': lastSample,
      'fresh': c.fresh,
      'model': c.model.isEmpty ? null : c.model,
      'firmware': sample.firmware,
      'protocol': sample.sourceProtocol,
      'soc': sample.soc,
      'voltage': sample.voltage,
      'current': sample.current,
      'temperatures': sample.temperatures,
      'cellCount': sample.cellCount,
      'heating': c.heatingState?.name
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      event('lifecycle', {'state': state.name});
  Future<void> change(String id, String? value) async {
    if (!same ||
        session == null ||
        value == null ||
        !fieldResults.containsKey(value)) return;
    final results = Map<String, dynamic>.from(session!['results']);
    results[id] = value;
    setState(() {
      session!['results'] = results;
      session!['manualReportStatus'] = results.values.any((v) => v == 'pending')
          ? 'inProgress'
          : results.values.any((v) => v == 'failed')
              ? 'issuesReported'
              : 'complete';
      session!['updated'] = DateTime.now().toIso8601String();
    });
    await persist();
  }

  Future<void> export() async {
    if (session == null || exporting) return;
    await shareReport(session!);
  }

  Future<void> shareReport(Map<String, dynamic> report) async {
    if (exporting) return;
    final snapshot = jsonDecode(jsonEncode(report));
    setState(() => exporting = true);
    try {
      await writes.catchError((_) {});
      final file = File(
          '${(await getTemporaryDirectory()).path}/ronic_verificare_teren_${snapshot['id']}.json');
      await file.writeAsString(
          const JsonEncoder.withIndent('  ').convert(snapshot),
          flush: true);
      await Share.shareXFiles([XFile(file.path)],
          text: 'Verificare în teren · $name');
    } catch (e) {
      if (mounted) {
        showUserFailure(context, e,
            message: 'Verificarea nu a putut fi exportată. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> history() async {
    try {
      await writes.catchError((_) {});
      final rows =
          (await store.load()).where((r) => r['device'] == device).toList();
      if (!mounted) return;
      await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (context) => SafeArea(
              child: SizedBox(
                  height: MediaQuery.sizeOf(context).height * .8,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    const RonicMenuHeader(title: 'Verificări salvate'),
                    const SizedBox(height: 12),
                    const Text(
                        'Sunt păstrate ultimele 20 de verificări pe acest telefon.'),
                    for (final report in rows)
                      Card(
                          child: ExpansionTile(
                              title: Text(
                                  DateTime.tryParse('${report['started']}') ==
                                          null
                                      ? 'Verificare salvată'
                                      : dateTime(
                                          DateTime.parse(report['started']))),
                              childrenPadding: const EdgeInsets.all(16),
                              children: [
                            for (final check in fieldChecks)
                              detail(
                                  check.$2,
                                  fieldResults[(report['results']
                                          as Map)[check.$1]] ??
                                      'În așteptare'),
                            TextButton.icon(
                                onPressed: () => shareReport(report),
                                icon: const Icon(Icons.ios_share),
                                label:
                                    const Text('Exportă această verificare')),
                          ])),
                  ]))));
    } catch (e) {
      if (mounted) {
        showUserFailure(context, e,
            message: 'Verificările salvate nu au putut fi încărcate.');
      }
    }
  }

  Future<void> newSession() async {
    if (error.isNotEmpty || saving) return;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Începe o verificare nouă?'),
                content: const Text(
                    'Rezultatele actuale rămân salvate în istoricul verificărilor.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Renunță')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Verificare nouă'))
                ]));
    if (accepted != true || !mounted || !same) return;
    await writes.catchError((_) {});
    if (!mounted) return;
    setState(() {
      session = create();
      lastSample = null;
      lastConnected = null;
    });
    await persist();
    observe();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(observe);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final results = Map<String, dynamic>.from(session?['results'] ?? {});
        final completed = results.values.where((v) => v != 'pending').length;
        return Scaffold(
            appBar: RonicAppBar(
                title: 'Verificare în teren',
                textScaler: MediaQuery.textScalerOf(context)),
            body: ListView(
                padding: const EdgeInsets.all(RonicSpace.page),
                children: [
                  Text(name, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  const Text(
                      'Parcurge pașii lângă baterie și confirmă rezultatele. Măsurătorile se salvează automat, separat de răspunsurile tale.'),
                  if (starting) const LinearProgressIndicator(),
                  if (error.isNotEmpty)
                    Notice(
                        icon: Icons.error_outline,
                        text: error,
                        color: context.tones.error),
                  if (error.isNotEmpty)
                    TextButton.icon(
                        onPressed: saving
                            ? null
                            : session == null
                                ? initialize
                                : persist,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reîncearcă salvarea')),
                  if (!same)
                    Notice(
                        icon: Icons.info_outline,
                        text:
                            'Bateria selectată s-a schimbat. Redeschide verificarea pentru bateria curentă.',
                        color: context.tones.warning),
                  if (session != null) ...[
                    const SizedBox(height: 12),
                    Text(
                        '$completed din ${fieldChecks.length} verificări completate'),
                    Text(
                        saving
                            ? 'Se salvează…'
                            : error.isEmpty
                                ? 'Salvat pe acest telefon'
                                : 'Salvarea necesită atenție',
                        style: Theme.of(context).textTheme.bodySmall),
                    for (final check in fieldChecks)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(check.$2,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    const SizedBox(height: 8),
                                    Text(check.$3),
                                    const SizedBox(height: 12),
                                    DropdownButtonFormField<String>(
                                        key: Key('field-result-${check.$1}'),
                                        value: fieldResults
                                                .containsKey(results[check.$1])
                                            ? results[check.$1]
                                            : 'pending',
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                            labelText: 'Rezultat observat'),
                                        items: [
                                          for (final entry
                                              in fieldResults.entries)
                                            DropdownMenuItem(
                                                value: entry.key,
                                                child: Text(entry.value,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis))
                                        ],
                                        onChanged: same
                                            ? (v) => change(check.$1, v)
                                            : null),
                                  ]))),
                    InformationGroup(title: 'Observații automate', children: [
                      Text(
                          '${(session!['observations'] as List).length} observații salvate: măsurători, conexiune și revenirea în aplicație. Sunt păstrate ultimele 100 de observații.'),
                      const Text(
                          'Aceste date nu marchează automat o probă ca reușită.'),
                    ]),
                    const SizedBox(height: 12),
                    const Text(
                        'Exportul include numele și MAC-ul bateriei, versiunea aplicației, rezultatele introduse și observațiile. Îl poți salva sau trimite pentru asistență.'),
                    FilledButton.icon(
                        key: const Key('export-field-check'),
                        onPressed: exporting ? null : export,
                        icon: const Icon(Icons.ios_share),
                        label: Text(exporting
                            ? 'Se pregătește…'
                            : 'Exportă verificarea')),
                    TextButton(
                        onPressed: same && !saving && error.isEmpty
                            ? newSession
                            : null,
                        child: const Text('Verificare nouă')),
                    TextButton(
                        onPressed: history,
                        child: const Text('Verificări salvate')),
                  ],
                ]));
      });
}
