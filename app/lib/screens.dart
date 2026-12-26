import 'product_ui.dart';
import 'connection_view.dart';
import 'display_preferences.dart';
import 'dart:async';
import 'dart:math';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'controller.dart';
import 'parameters.dart';
import 'protocol.dart';
import 'widgets.dart';
import 'battery_qr.dart';
import 'qr_scanner.dart';
import 'config_snapshot.dart';
import 'branding.dart';
import 'connection_test.dart';
import 'history_chart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class DeviceSheet extends StatefulWidget {
  final BmsController c;
  final bool selectionOnly;
  final VoidCallback? onExploreDemo;
  const DeviceSheet(
      {super.key,
      required this.c,
      this.selectionOnly = false,
      this.onExploreDemo});
  @override
  State<DeviceSheet> createState() => _DeviceSheetState();
}

class _DeviceSheetState extends State<DeviceSheet> {
  bool scanning = false;
  String error = '';
  List<ScanResult> results = [];
  StreamSubscription<List<ScanResult>>? subscription;
  StreamSubscription<bool>? scanState;
  String? targetMac;
  DateTime? targetScanStarted;
  bool joining = false;
  bool openingQr = false;
  bool matchingQr = false;
  bool get locked => c.busy || c.connecting || joining;
  BmsController get c => widget.c;
  @override
  void initState() {
    super.initState();
    if (c.isolated) return;
    subscription = FlutterBluePlus.onScanResults.listen((r) {
      if (mounted) setState(() => results = r);
      tryQrMatch();
    }, onError: (Object e) {
      if (mounted) setState(() => error = 'Eroare la scanarea Bluetooth: $e');
    });
    scanState = FlutterBluePlus.isScanning.listen((v) {
      if (mounted) {
        setState(() {
          final wasScanning = scanning;
          scanning = v;
          if (v) error = '';
          if (wasScanning &&
              !v &&
              targetMac != null &&
              targetScanStarted != null &&
              !joining &&
              !matchingQr) {
            error =
                'Bateria $targetMac nu a fost găsită. Apropie telefonul, verifică dacă bateria este pornită și închide conexiunea din alte aplicații. Poți reîncerca sau scana alt cod.';
          }
          if (wasScanning && !v && !joining && !matchingQr) {
            targetScanStarted = null;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    unawaited(subscription?.cancel());
    unawaited(scanState?.cancel());
    if (!c.isolated) unawaited(FlutterBluePlus.stopScan());
    super.dispose();
  }

  bool tryQrMatch() {
    final target = targetMac;
    final started = targetScanStarted;
    if (!mounted ||
        target == null ||
        started == null ||
        openingQr ||
        joining ||
        matchingQr) return false;
    final now = DateTime.now();
    final match = results
        .where((v) =>
            normalizeBatteryMac(v.device.remoteId.str) == target &&
            !v.timeStamp.isBefore(started) &&
            now.difference(v.timeStamp) <= const Duration(seconds: 12))
        .firstOrNull;
    if (match == null) return false;
    final saved = c.batteries
        .where((b) => normalizeBatteryMac(b.id) == target)
        .firstOrNull;
    unawaited(connectQrMatch(
        target,
        saved?.name ??
            (match.advertisementData.advName.isEmpty
                ? 'Baterie $target'
                : match.advertisementData.advName)));
    return true;
  }

  Future<void> scan({bool preparingQr = false}) async {
    if (c.isolated) return;
    setState(() {
      error = '';
      results = [];
    });
    try {
      if (!await FlutterBluePlus.isSupported) {
        throw StateError('Dispozitivul nu are Bluetooth LE.');
      }
      if (await FlutterBluePlus.adapterState.first !=
          BluetoothAdapterState.on) {
        await FlutterBluePlus.turnOn();
      }
      await FlutterBluePlus.startScan(
          withRemoteIds: targetMac == null ? const [] : [targetMac!],
          timeout: Duration(seconds: preparingQr ? 30 : 12),
          continuousUpdates: preparingQr,
          androidUsesFineLocation: false);
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'Scanarea nu a pornit. Verifică Bluetooth și permisiunea Dispozitive din apropiere. $e');
      }
    }
  }

  Future<void> connect(String id, String name, {bool demo = false}) async {
    if (locked || !mounted) return;
    setState(() => joining = true);
    try {
      await FlutterBluePlus.stopScan();
    } catch (e) {
      if (mounted) {
        setState(() {
          joining = false;
          error = 'Nu am putut opri scanarea: $e';
        });
      }
      return;
    }
    if (!mounted) return;
    final scanned =
        results.where((r) => r.device.remoteId.str == id).firstOrNull;
    Navigator.pop(
        context,
        widget.selectionOnly
            ? scanned == null
                ? TestBatteryTarget(id, name)
                : TestBatteryTarget.fromScan(scanned, name)
            : null);
    if (!widget.selectionOnly) unawaited(c.connect(id, name, simulated: demo));
  }

  Future<void> connectQrMatch(String id, String name) async {
    final scanStarted = targetScanStarted;
    matchingQr = true;
    try {
      // A polling read on the currently connected battery may still be active.
      // Keep the exact match instead of losing its one-time scan advertisement.
      for (var i = 0; i < 100 && (c.busy || c.connecting); i++) {
        if (!mounted || targetMac != id || targetScanStarted != scanStarted) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (mounted && targetMac == id && targetScanStarted == scanStarted) {
        await connect(id, name);
      }
    } finally {
      matchingQr = false;
    }
  }

  Future<void> scanQr() async {
    if (openingQr || locked) return;
    final preparingStarted = DateTime.now();
    setState(() {
      openingQr = true;
      targetMac = null;
      targetScanStarted = null;
    });
    String? mac;
    try {
      // Discover while the user aims the camera. Only a fresh advertisement
      // whose exact address matches the finished QR can trigger a connection.
      await scan(preparingQr: true);
      if (!mounted) return;
      mac = await Navigator.push<String>(
          context, MaterialPageRoute(builder: (_) => const BatteryQrScanner()));
    } catch (e) {
      if (mounted) setState(() => error = 'Scannerul nu a pornit: $e');
    } finally {
      if (mounted) setState(() => openingQr = false);
    }
    if (!mounted) return;
    if (mac == null) {
      try {
        await FlutterBluePlus.stopScan();
      } catch (e) {
        if (mounted) {
          setState(() => error = 'Nu am putut opri scanarea Bluetooth: $e');
        }
      }
      return;
    }
    if (!widget.selectionOnly &&
        c.connected &&
        normalizeBatteryMac(c.selected?.id ?? '') == mac) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      targetMac = mac;
      targetScanStarted = preparingStarted;
      error = '';
    });
    if (tryQrMatch() || FlutterBluePlus.isScanningNow) return;
    setState(() => targetScanStarted = DateTime.now());
    await scan();
  }

  Widget _demoPicker(BuildContext context) => SafeArea(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Dispozitive demonstrative',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            const Text(
                'Datele și comenzile sunt simulate. Nu se scanează dispozitive reale.'),
            const SizedBox(height: 12),
            FilledButton(
                onPressed: () async {
                  await c.connect('demo', 'Bateria mea', simulated: true);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Conectează bateria demo')),
          ])));

  @override
  Widget build(BuildContext context) =>
      c.isolated ? _demoPicker(context) : _productionPicker(context);

  Widget _productionPicker(BuildContext context) => SafeArea(
      child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .82,
          child: AnimatedBuilder(
              animation: c,
              builder: (context, _) => Column(children: [
                    Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 16),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                            color: context.tones.muted,
                            borderRadius: BorderRadius.circular(4))),
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: RonicMenuHeader(
                            title: widget.selectionOnly
                                ? 'Alege bateria pentru test'
                                : 'Bateriile mele',
                            trailing: IconButton(
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.close)))),
                    if (!widget.selectionOnly && (c.connected || c.connecting))
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 22),
                          child: OutlinedButton.icon(
                              onPressed: () => c.disconnect(),
                              icon: const Icon(Icons.bluetooth_disabled),
                              label: Text(c.connecting
                                  ? 'Anulează conectarea'
                                  : 'Deconectează ${c.selected?.name ?? ''}'))),
                    Expanded(
                        child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                          for (final b in c.batteries)
                            Card(
                                child: ListTile(
                                    leading: Icon(Icons.battery_std,
                                        color: context.tones.accentGreen),
                                    title: Text(b.name),
                                    subtitle: Text(b.id),
                                    onTap: c.busy || c.connecting
                                        ? null
                                        : () => connect(b.id, b.name),
                                    trailing: widget.selectionOnly
                                        ? const Icon(Icons.chevron_right)
                                        : PopupMenuButton<String>(
                                            tooltip: 'Opțiuni baterie',
                                            onSelected: (v) async {
                                              if (v == 'history') {
                                                await c.selectSaved(b);
                                                if (context.mounted) {
                                                  Navigator.pop(context);
                                                }
                                              } else if (v == 'forget') {
                                                await c.forget(b);
                                              }
                                            },
                                            itemBuilder: (_) => [
                                                  PopupMenuItem(
                                                      value: 'history',
                                                      enabled: !c.busy &&
                                                          !c.connecting,
                                                      child: const Text(
                                                          'Vezi istoricul local')),
                                                  PopupMenuItem(
                                                      value: 'forget',
                                                      enabled: !c.busy &&
                                                          !c.connecting,
                                                      child: const Text(
                                                          'Elimină din listă'))
                                                ]))),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                              onPressed: locked || openingQr ? null : scanQr,
                              icon: const Icon(Icons.qr_code_scanner),
                              label: const Text('Scanează QR-ul bateriei')),
                          const SizedBox(height: 14),
                          if (targetMac != null)
                            Card(
                                child: ListTile(
                                    leading: const Icon(Icons.qr_code),
                                    title: Text('Bateria din QR: $targetMac'),
                                    subtitle: Text(scanning
                                        ? 'Caut această adresă prin Bluetooth…'
                                        : 'Caută numai bateria de pe etichetă.'),
                                    trailing: IconButton(
                                        tooltip: 'Arată toate bateriile',
                                        onPressed: locked
                                            ? null
                                            : () async {
                                                if (mounted) {
                                                  setState(() {
                                                    targetMac = null;
                                                    targetScanStarted = null;
                                                    error = '';
                                                    results = [];
                                                  });
                                                }
                                                await FlutterBluePlus
                                                    .stopScan();
                                              },
                                        icon: const Icon(Icons.close)))),
                          FilledButton.icon(
                              onPressed: locked || openingQr
                                  ? null
                                  : scanning
                                      ? () {
                                          targetScanStarted = null;
                                          unawaited(FlutterBluePlus.stopScan());
                                        }
                                      : () {
                                          targetScanStarted = DateTime.now();
                                          unawaited(scan());
                                        },
                              icon: Icon(scanning
                                  ? Icons.stop_rounded
                                  : Icons.bluetooth_searching),
                              label: Text(scanning
                                  ? 'Oprește scanarea'
                                  : targetMac == null
                                      ? 'Caută baterii prin Bluetooth'
                                      : 'Reîncearcă bateria din QR')),
                          if (scanning)
                            const Padding(
                                padding: EdgeInsets.all(16),
                                child: LinearProgressIndicator()),
                          if (error.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Notice(
                                    icon: Icons.info_outline,
                                    text: error,
                                    color: context.tones.warning)),
                          const SizedBox(height: 12),
                          Text(
                              'Închide conexiunea din alte aplicații înainte de conectare. Lista poate include și alte dispozitive Bluetooth.',
                              style: TextStyle(
                                  color: context.tones.muted, fontSize: 12)),
                          const SizedBox(height: 14),
                          for (final r in results.where((r) =>
                              (targetMac == null ||
                                  normalizeBatteryMac(r.device.remoteId.str) ==
                                      targetMac) &&
                              !c.batteries
                                  .any((b) => b.id == r.device.remoteId.str)))
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.bluetooth),
                                title: Text(r.advertisementData.advName.isEmpty
                                    ? r.device.platformName.isEmpty
                                        ? 'Dispozitiv fără nume'
                                        : r.device.platformName
                                    : r.advertisementData.advName),
                                subtitle: Text(
                                    '${r.device.remoteId.str} · ${r.rssi} dBm'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: c.connecting || c.busy
                                    ? null
                                    : widget.onExploreDemo ??
                                        () => connect(
                                            r.device.remoteId.str,
                                            r.advertisementData.advName.isEmpty
                                                ? 'Baterie ${r.device.remoteId.str.substring(max(0, r.device.remoteId.str.length - 5))}'
                                                : r.advertisementData.advName)),
                          if (!scanning && results.isEmpty)
                            Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text('Pornește scanarea lângă baterie.',
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(color: context.tones.muted))),
                          if (!widget.selectionOnly) const Divider(),
                          if (!widget.selectionOnly)
                            TextButton.icon(
                                onPressed: c.busy || c.connecting
                                    ? null
                                    : () => connect(
                                        'demo', 'Baterie demonstrativă',
                                        demo: true),
                                icon: const Icon(Icons.science_outlined),
                                label: const Text('Explorează modul demo')),
                        ])),
                  ]))));
}

class HistoryPage extends StatefulWidget {
  final BmsController c;
  final VoidCallback export;
  final bool active;
  final VoidCallback? onConnect;
  const HistoryPage(
      {super.key,
      required this.c,
      required this.export,
      this.active = true,
      this.onConnect});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  @override
  void initState() {
    super.initState();
    if (widget.c.isolated) metricIndex = HistoryMetric.power.index;
    if (widget.active) scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant HistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) scheduleLoad();
  }

  void scheduleLoad() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !loading) unawaited(load());
      });
  int metricIndex = 0, hours = 24;
  List<BatterySample>? loaded;
  String? loadedDevice;
  int loadedRevision = -1;
  bool loading = false;
  String loadError = '';
  Future<void> changePeriod() async {
    final chosen = await chooseHistoryPeriod(context, hours);
    if (!mounted || chosen == null) return;
    setState(() => hours = chosen);
    rememberDisplayChoice(context, 'battery.history.hours', chosen);
  }

  Future<void> load() async {
    if (loading) return;
    final id = widget.c.selected?.id;
    final revision = widget.c.historyRevision;
    if (id == null) return;
    setState(() {
      loading = true;
      loadError = '';
    });
    try {
      final values = await widget.c.store.samples(id, limit: 100000);
      if (mounted &&
          widget.c.selected?.id == id &&
          widget.c.historyRevision == revision) {
        setState(() {
          loaded = values;
          loadedDevice = id;
          loadedRevision = revision;
        });
      }
    } catch (e) {
      if (mounted && widget.c.selected?.id == id) {
        setState(() =>
            loadError = 'Istoricul nu a putut fi încărcat de pe telefon.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final preferences = DisplayPreferencesScope.maybeOf(context);
    hours = preferences
            ?.integer('battery.history.hours', hours, [1, 24, 168, 720]) ??
        hours;
    metricIndex = preferences?.integer('battery.history.metric', metricIndex,
            List.generate(HistoryMetric.values.length, (index) => index)) ??
        metricIndex;
    final cutoff = DateTime.now().subtract(Duration(hours: hours));
    final all = <int, BatterySample>{
      for (final s in <BatterySample>[
        ...(loadedDevice == c.selected?.id &&
                loadedRevision == c.historyRevision
            ? loaded ?? <BatterySample>[]
            : <BatterySample>[]),
        ...c.history
      ])
        s.time.millisecondsSinceEpoch: s
    }.values.toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    final data = all.where((s) => s.time.isAfter(cutoff)).toList();
    final metric = HistoryMetric.values[metricIndex];
    return ListView(
        key: PageStorageKey('battery-history-${c.selected?.id}'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 25),
        children: [
          Row(children: [
            Expanded(
                child: section('Istoricul bateriei',
                    trailing: '${data.length} citiri')),
            const ContextHelpButton(
                title: 'Despre înregistrarea istoricului',
                text:
                    'Se înregistrează cât timp aplicația comunică cu bateria. Întreruperile nu sunt completate cu date inventate. Exportul include citirile salvate pe telefon.'),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final h in [1, 24, 168, 720])
              ChoiceChip(
                  label: Text(h == 1
                      ? '1 oră'
                      : h == 24
                          ? '24 ore'
                          : h == 168
                              ? '7 zile'
                              : '30 zile'),
                  selected: hours == h,
                  onSelected: (_) {
                    setState(() => hours = h);
                    rememberDisplayChoice(context, 'battery.history.hours', h);
                    unawaited(load());
                  })
          ]),
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
              value: metricIndex,
              isExpanded: true,
              items: HistoryMetric.values
                  .asMap()
                  .entries
                  .map((e) => DropdownMenuItem(
                      value: e.key,
                      child: Text('${e.value.label} (${e.value.unit})',
                          maxLines: 1, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) {
                setState(() => metricIndex = v ?? 0);
                rememberDisplayChoice(
                    context, 'battery.history.metric', metricIndex);
              }),
          if (loadError.isNotEmpty)
            EmptyStateCard(
                icon: Icons.error_outline,
                title: 'Istoric indisponibil',
                message: loadError,
                actionLabel: 'Reîncearcă',
                onAction: loading ? null : load),
          if (loading && all.isEmpty) const LinearProgressIndicator(),
          if (!loading && loadError.isEmpty && data.isEmpty)
            EmptyStateCard(
                icon: Icons.show_chart,
                title: c.selected == null
                    ? 'Alege o baterie'
                    : all.isEmpty
                        ? 'Nu există încă măsurători'
                        : 'Nu există măsurători în perioada aleasă',
                message: c.selected == null || (!c.connected && all.isEmpty)
                    ? 'Conectează bateria pentru a începe înregistrarea istoricului.'
                    : all.isEmpty
                        ? 'Măsurătorile se salvează cât timp aplicația comunică cu bateria.'
                        : 'Alege o altă perioadă pentru a vedea citirile salvate.',
                actionLabel:
                    all.isNotEmpty ? 'Schimbă perioada' : 'Conectează bateria',
                onAction: all.isNotEmpty
                    ? changePeriod
                    : !c.connected
                        ? widget.onConnect
                        : null),
          if (data.isNotEmpty)
            Card(
                margin: const EdgeInsets.only(top: 16, bottom: 12),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: InteractiveHistoryChart(
                        key: ValueKey('${c.selected?.id}:${metric.name}'),
                        samples: data,
                        metric: metric))),
          Row(children: [
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: c.selected == null || loading ? null : load,
                    icon: const Icon(Icons.refresh),
                    label:
                        Text(loading ? 'Se încarcă…' : 'Încarcă istoricul'))),
            const SizedBox(width: 10),
            IconButton(
                tooltip: 'Exportă CSV',
                onPressed: c.selected == null ? null : widget.export,
                icon: const Icon(Icons.ios_share))
          ]),
          const SizedBox(height: 10),
          const SizedBox(height: 22),
          section('Jurnal de evenimente'),
          const SizedBox(height: 10),
          if (c.events.isEmpty)
            Text('Niciun eveniment înregistrat.',
                style: TextStyle(color: context.tones.muted)),
          for (final e in c.events.take(40))
            Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Icon(Icons.circle,
                              size: 7, color: context.tones.accentGreen)),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(e['message'] as String,
                                style: const TextStyle(fontSize: 13)),
                            Text(
                                dateTime(DateTime.fromMillisecondsSinceEpoch(
                                    e['time'] as int)),
                                style: TextStyle(
                                    color: context.tones.muted, fontSize: 11))
                          ])),
                    ])),
        ]);
  }
}

class ParameterPage extends StatefulWidget {
  final BmsController c;
  final bool serviceMode;
  final Future<void> Function()? onService;
  final VoidCallback? onLock, onChangePassword;
  const ParameterPage(
      {super.key,
      required this.c,
      this.serviceMode = false,
      this.onService,
      this.onLock,
      this.onChangePassword});
  @override
  State<ParameterPage> createState() => _ParameterPageState();
}

class _ParameterPageState extends State<ParameterPage> {
  final fields = <int, TextEditingController>{};
  final interventionReason = TextEditingController();
  bool acknowledged = false, saving = false;
  String error = '';
  late final String batteryId;
  late final String batteryName;
  late final bool large;
  ConfigSnapshot? restoring;
  BmsController get c => widget.c;
  bool get sameBattery => c.selected?.id == batteryId;
  bool get sameUnits => c.sample != null && (c.sample!.fet & 128 != 0) == large;
  bool get editable =>
      widget.serviceMode &&
      c.service.unlocked &&
      sameBattery &&
      sameUnits &&
      c.fresh &&
      !c.monitoringOnly &&
      !saving &&
      c.chemistry != Chemistry.unknown;
  @override
  void initState() {
    super.initState();
    batteryId = c.selected!.id;
    batteryName = c.selected!.name;
    large = c.sample!.fet & 128 != 0;
    for (final p in parameters) {
      fields[p.id] = TextEditingController(
          text: p
              .decode(c.parameterValues[p.id]!, largeUnits: large)
              .toStringAsFixed(p.decimals));
    }
  }

  void syncFields() {
    for (final p in parameters) {
      fields[p.id]!.text = p
          .decode(c.parameterValues[p.id]!, largeUnits: large)
          .toStringAsFixed(p.decimals);
    }
    restoring = null;
    acknowledged = false;
    error = '';
  }

  Future<void> openService() async {
    await widget.onService?.call();
    if (mounted && sameBattery && c.parameterValues.length == 32) {
      setState(syncFields);
    }
  }

  Future<void> reload() async {
    try {
      if (c.selected?.id != batteryId) {
        throw StateError(
            'Bateria selectată s-a schimbat. Redeschide parametrii.');
      }
      await c.readParameters();
      if (!mounted) return;
      if (!sameBattery) {
        throw StateError(
            'Bateria selectată s-a schimbat. Redeschide parametrii.');
      }
      setState(syncFields);
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    }
  }

  Future<void> copies() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      final saved = await c.store.configs(batteryId);
      if (!mounted) return;
      final chosen = await showModalBottomSheet<ConfigSnapshot>(
          context: context,
          isScrollControlled: true,
          builder: (context) => AnimatedBuilder(
              animation: c,
              builder: (context, _) => SafeArea(
                  child: SizedBox(
                      height: MediaQuery.sizeOf(context).height * .75,
                      child: Column(children: [
                        const Padding(
                            padding: EdgeInsets.all(20),
                            child:
                                RonicMenuHeader(title: 'Copii configurație')),
                        const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                                'Configurația inițială este prima citire salvată pe acest telefon. Nu este o resetare garantată la valorile din fabrică. Restaurarea include parametrii editabili.')),
                        TextButton.icon(
                            icon: const Icon(Icons.ios_share),
                            label: const Text('Exportă copiile'),
                            onPressed: saved.isEmpty
                                ? null
                                : () async {
                                    try {
                                      final dir = await getTemporaryDirectory();
                                      final file = File(
                                          '${dir.path}/ronic_config_${DateTime.now().millisecondsSinceEpoch}.json');
                                      await file.writeAsString(
                                          const JsonEncoder.withIndent('  ')
                                              .convert({
                                            'schemaVersion': 1,
                                            'application': appName,
                                            'snapshots': saved
                                                .map((s) => s.toJson())
                                                .toList()
                                          }),
                                          flush: true);
                                      await Share.shareXFiles(
                                          [XFile(file.path)],
                                          text: 'Copii configurație $appName');
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                                SnackBar(content: Text('$e')));
                                      }
                                    }
                                  }),
                        if (!widget.serviceMode || !c.service.unlocked)
                          Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                  'Deschide modul Service pentru restaurare.',
                                  style:
                                      TextStyle(color: context.tones.warning))),
                        Expanded(
                            child: saved.isEmpty
                                ? const Center(
                                    child: Text(
                                        'Nu există încă o configurație salvată.'))
                                : ListView(children: [
                                    for (final snapshot in saved)
                                      ListTile(
                                          leading: Icon(
                                              snapshot.kind == 'initial'
                                                  ? Icons.flag_outlined
                                                  : Icons.history),
                                          title: Text(snapshot.kind == 'initial'
                                              ? 'Configurație inițială'
                                              : 'Înainte de modificare'),
                                          subtitle: Text(
                                              '${dateTime(snapshot.time)}\n${snapshot.model} · ${snapshot.cellCount} celule'),
                                          trailing: const Icon(Icons.restore),
                                          enabled: widget.serviceMode &&
                                              c.service.unlocked &&
                                              sameBattery &&
                                              sameUnits &&
                                              !saving,
                                          onTap: () =>
                                              Navigator.pop(context, snapshot)),
                                  ])),
                      ])))));
      if (chosen == null || !mounted) return;
      final values = c.restorationValues(chosen);
      setState(() {
        for (final p in parameters) {
          fields[p.id]!.text = p
              .decode(values[p.id]!, largeUnits: large)
              .toStringAsFixed(p.decimals);
        }
        restoring = chosen;
        acknowledged = false;
        error = '';
      });
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    }
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    interventionReason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => error = '');
    try {
      c.service.requireUnlocked();
      if (!widget.serviceMode) {
        throw StateError('Deschide modul Service pentru modificări.');
      }
      if (!sameBattery || !sameUnits || c.parameterValues.length != 32) {
        throw StateError(
            'Recitește configurația curentă înainte de modificare.');
      }
      final next = Map<int, int>.of(c.parameterValues), changes = <String>[];
      for (final p in parameters) {
        final number =
            double.tryParse(fields[p.id]!.text.trim().replaceAll(',', '.'));
        if (number == null) throw ArgumentError('Valoare invalidă: ${p.label}');
        next[p.id] = p.encode(number, largeUnits: large);
        if (next[p.id] != c.parameterValues[p.id]) {
          changes.add(
              '${p.label}: ${p.decode(c.parameterValues[p.id]!, largeUnits: large).toStringAsFixed(p.decimals)} → ${p.decode(next[p.id]!, largeUnits: large).toStringAsFixed(p.decimals)} ${p.unit}');
        }
      }
      validateParameters(next, c.chemistry, c.sample!,
          preservedValues: restoring?.values ?? c.parameterValues);
      if (changes.isEmpty) {
        setState(() => error = 'Nu există modificări de salvat.');
        return;
      }
      if (interventionReason.text.trim().isEmpty) {
        throw ArgumentError('Completează motivul intervenției.');
      }
      final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Confirmă modificările'),
                  content: SingleChildScrollView(
                      child: Text(
                          '${changes.join('\n\n')}\n\nDacă legătura se întrerupe, unele valori pot fi deja modificate. Recitește configurația înainte să continui.')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Anulează')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Scrie în BMS'))
                  ]));
      if (accepted != true || !mounted) return;
      setState(() => saving = true);
      await c.saveParameters(next,
          restoreFrom: restoring, reason: interventionReason.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Parametrii au fost salvați și confirmați prin recitire.')));
        setState(() {
          syncFields();
          interventionReason.clear();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: c,
      builder: (context, _) => PopScope(
            canPop: !saving,
            child: Scaffold(
                appBar: RonicAppBar(
                    textScaler: MediaQuery.textScalerOf(context),
                    title: widget.serviceMode
                        ? 'Mod Service'
                        : 'Parametrii bateriei',
                    automaticallyImplyLeading: !saving,
                    actions: [
                      IconButton(
                          tooltip: 'Recitește configurația',
                          onPressed: saving || !c.canControl || !sameBattery
                              ? null
                              : reload,
                          icon: const Icon(Icons.refresh)),
                      IconButton(
                          tooltip: 'Copii și restaurare',
                          onPressed: saving || !sameBattery ? null : copies,
                          icon: const Icon(Icons.restore)),
                    ]),
                bottomNavigationBar: Material(
                    color: context.tones.surface,
                    child: SafeArea(
                        top: false,
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                            child: saveButton()))),
                body: SafeArea(
                    bottom: false,
                    child:
                        ListView(padding: const EdgeInsets.all(20), children: [
                      Text(batteryName,
                          style: Theme.of(context).textTheme.titleMedium),
                      if (widget.serviceMode)
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.lock_open,
                                color: context.tones.accentGreen),
                            title: const Text('Service deblocat'),
                            trailing: const ContextHelpButton(
                                title: 'Sesiunea Service',
                                text:
                                    'Sesiunea durează cel mult 15 minute și se blochează când aplicația trece în fundal. Pragurile trebuie să respecte specificația celulelor și a bateriei. Salvarea creează o copie a configurației și verifică valorile prin recitire.'))
                      else
                        const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Parametri în mod citire')),
                      if (widget.serviceMode) ...[
                        Wrap(spacing: 12, children: [
                          TextButton.icon(
                              onPressed: saving ? null : widget.onLock,
                              icon: const Icon(Icons.lock_outline),
                              label: const Text('Blochează Service')),
                          TextButton(
                              onPressed:
                                  saving ? null : widget.onChangePassword,
                              child: const Text('Schimbă parola')),
                        ]),
                        const SizedBox(height: 12),
                      ],
                      if (!sameBattery)
                        Notice(
                            icon: Icons.info_outline,
                            color: context.tones.warning,
                            text:
                                'Bateria selectată s-a schimbat. Redeschide parametrii pentru a continua.')
                      else if (!sameUnits)
                        Notice(
                            icon: Icons.info_outline,
                            color: context.tones.warning,
                            text:
                                'Unitățile raportate de BMS s-au schimbat. Redeschide parametrii pentru a continua.')
                      else if (widget.serviceMode &&
                          (!c.fresh ||
                              c.monitoringOnly ||
                              c.testingConnection ||
                              c.connecting ||
                              (c.sample?.fet ?? 0) & 0x40 != 0))
                        Notice(
                            icon: Icons.info_outline,
                            color: context.tones.warning,
                            text: c.controlUnavailableReason ??
                                'Așteaptă o citire recentă a bateriei.'),
                      if (restoring != null)
                        Notice(
                            icon: Icons.restore,
                            color: context.tones.warning,
                            text:
                                'Copia din ${dateTime(restoring!.time)} este încărcată în formular. Revizuiește diferențele și confirmă pentru a o scrie în BMS.'),
                      Text(
                          'Profil: ${chemistryName(c.chemistry)} · ${c.sample?.cellCount ?? 0} celule',
                          style: TextStyle(color: context.tones.muted)),
                      if (c.chemistry == Chemistry.unknown)
                        Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                                'Selectează chimia bateriei din pagina Config pentru a permite modificări.',
                                style:
                                    TextStyle(color: context.tones.warning))),
                      const SizedBox(height: 20),
                      for (final p in parameters)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: TextField(
                                controller: fields[p.id],
                                enabled: editable,
                                onChanged: (_) {
                                  if (restoring != null) {
                                    setState(() => restoring = null);
                                  }
                                },
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true, signed: true),
                                decoration: InputDecoration(
                                    labelText: p.label, suffixText: p.unit))),
                      if (widget.serviceMode) ...[
                        TextField(
                            controller: interventionReason,
                            enabled: editable,
                            maxLength: 1000,
                            minLines: 1,
                            maxLines: 3,
                            decoration: const InputDecoration(
                                labelText: 'Motivul intervenției Service',
                                hintText:
                                    'De exemplu: configurare conform fișei bateriei')),
                        CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: acknowledged,
                            onChanged: !editable
                                ? null
                                : (v) =>
                                    setState(() => acknowledged = v ?? false),
                            title: const Text(
                                'Am verificat valorile în specificația bateriei.',
                                style: TextStyle(fontSize: 13))),
                      ],
                      if (error.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Notice(
                                icon: Icons.warning_amber,
                                text: error,
                                color: context.tones.warning)),
                    ]))),
          ));
  Widget saveButton() => SizedBox(
      key: const Key('parameter-save-button'),
      width: double.infinity,
      child: !widget.serviceMode
          ? FilledButton.icon(
              onPressed:
                  sameBattery && widget.onService != null ? openService : null,
              icon: const Icon(Icons.lock_outline),
              label: const Text('Modifică în Service'))
          : FilledButton.icon(
              onPressed: saving ||
                      !c.service.unlocked ||
                      !sameBattery ||
                      !sameUnits ||
                      c.parameterValues.length != 32 ||
                      !acknowledged ||
                      !c.canControl ||
                      c.chemistry == Chemistry.unknown
                  ? null
                  : save,
              icon: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: Text(saving
                  ? 'Se scrie și se verifică…'
                  : restoring != null
                      ? 'Revizuiește restaurarea'
                      : 'Revizuiește modificările')));
}
