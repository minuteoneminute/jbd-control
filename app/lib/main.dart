import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'controller.dart';
import 'parameters.dart';
import 'storage.dart';
import 'screens.dart';
import 'widgets.dart';
import 'updates.dart';
import 'update_card.dart';
import 'service_page.dart';
import 'branding.dart';
import 'licenses_page.dart';
import 'monitoring_pages.dart';
import 'pdf_report.dart';
import 'daily_statistics.dart';
import 'fleet.dart';
import 'fleet_page.dart';
import 'remote_monitor.dart';
import 'remote_page.dart';
import 'battery_time_panel.dart';
import 'appearance.dart';
import 'cells_view.dart';
import 'connection_view.dart';
import 'platform_support.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        ['Lato'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  FlutterBluePlus.setLogLevel(LogLevel.none);
  runApp(const JbdApp());
}

class JbdApp extends StatefulWidget {
  final BmsController? controller;
  final AppearanceSettings? appearance;
  const JbdApp({super.key, this.controller, this.appearance});
  @override
  State<JbdApp> createState() => _JbdAppState();
}

class _JbdAppState extends State<JbdApp> {
  late final AppearanceSettings appearance;
  @override
  void initState() {
    super.initState();
    appearance = widget.appearance ?? AppearanceSettings();
    unawaited(appearance.initialize());
  }

  @override
  void dispose() {
    if (widget.appearance == null) appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: appearance,
      builder: (context, _) => MaterialApp(
          title: appName,
          debugShowCheckedModeBanner: false,
          theme: ronicTheme(brightness: Brightness.light),
          darkTheme: ronicTheme(),
          themeMode: appearance.mode,
          home:
              HomePage(controller: widget.controller, appearance: appearance)));
}

class HomePage extends StatefulWidget {
  final BmsController? controller;
  final AppearanceSettings appearance;
  const HomePage({super.key, this.controller, required this.appearance});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final BmsController c;
  late final FleetController fleet;
  late final RemoteMonitor remote;
  late final AppUpdater updater;
  int tab = 0;
  int cellsTab = 0;
  final tabHistory = <int>[0];
  void selectTab(int value) {
    if (value == tab) return;
    setState(() {
      tabHistory.add(value);
      if (tabHistory.length > 20) tabHistory.removeAt(1);
      tab = value;
    });
  }

  void previousTab() {
    if (tab == 1 && cellsTab == 1) {
      setState(() => cellsTab = 0);
      return;
    }
    if (tabHistory.length > 1) {
      setState(() {
        tabHistory.removeLast();
        tab = tabHistory.last;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) c.service.lock();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c = widget.controller ?? BmsController();
    fleet = FleetController(c);
    remote = RemoteMonitor(fleet);
    unawaited(remote.initialize());
    updater = AppUpdater();
    updater.addListener(_versionChanged);
    unawaited(updater.initialize());
    if (!c.ready) unawaited(c.initialize());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    remote.dispose();
    fleet.dispose();
    if (widget.controller == null) c.dispose();
    updater.removeListener(_versionChanged);
    updater.dispose();
    super.dispose();
  }

  void _versionChanged() {
    c.applicationVersion = updater.installedName;
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> run(Future<void> Function() operation, {String? success}) async {
    try {
      await operation();
      if (success != null) message(success);
    } catch (e) {
      message('$e');
    }
  }

  Future<bool> confirm(String title, String text,
          {String action = 'Confirmă'}) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: Text(title),
                  content: SingleChildScrollView(child: Text(text)),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Anulează')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(action))
                  ])) ??
      false;
  Future<void> export({bool diagnostic = false}) => run(() async {
        final id = c.selected?.id;
        if (id == null) return;
        final content = diagnostic
            ? await c.report()
            : samplesCsv(id, await c.store.samples(id, limit: 100000));
        final dir = await getTemporaryDirectory();
        final file = File(
            '${dir.path}/jbd_${diagnostic ? 'diagnostic' : 'istoric'}_${DateTime.now().millisecondsSinceEpoch}.${diagnostic ? 'json' : 'csv'}');
        await file.writeAsString(content, flush: true);
        if (!mounted) return;
        await Share.shareXFiles([XFile(file.path)],
            sharePositionOrigin: sharePosition(context),
            text: diagnostic ? 'Diagnostic $appName' : 'Istoric $appName');
      });
  Future<void> sendBmsReport() async {
    var includeParameters = false;
    final id = c.selected?.id;
    if (id == null) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
                title: const Text('Trimite raportul BMS'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      '${c.selected!.name}\nModel: ${c.model.isEmpty ? "necomunicat" : c.model}\nFirmware: ${c.sample?.firmware ?? "necunoscut"}'),
                  const SizedBox(height: 12),
                  const Text(
                      'Raportul include numele și ID-ul Bluetooth al bateriei, modelul, firmware-ul, celulele, temperaturile, alarmele, serviciile Bluetooth și jurnalul recent. Nu include parole sau istoricul complet.'),
                  if (c.connected)
                    CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Include citirea configurației V12'),
                        subtitle: const Text(
                            'Opțional. Dacă nu este acceptată, citirea poate întrerupe conexiunea. Nu modifică setările BMS.'),
                        value: includeParameters,
                        onChanged: (value) => setDialogState(
                            () => includeParameters = value ?? false)),
                  const SizedBox(height: 12),
                  Text(c.connected
                      ? 'Se citesc din nou datele BMS, apoi alegi unde trimiți fișierul JSON. Pentru analiză, atașează-l în conversația ChatGPT.'
                      : 'Bateria este deconectată. Raportul va conține numai ultimele date disponibile.'),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Anulează')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Generează și partajează')),
                ],
              )),
    );
    if (accepted != true || !mounted || c.selected?.id != id) return;
    await run(() async {
      await c.collectBmsReport(includeParameters: includeParameters);
      if (!mounted || c.selected?.id != id) return;
      await export(diagnostic: true);
    });
  }

  Future<void> exportPdf() => run(() async {
        final battery = c.selected, sample = c.sample;
        if (battery == null || sample == null) return;
        final model = c.model, connected = c.connected, demo = c.demo;
        final values = await c.store.samples(battery.id, limit: 100000);
        final records = await c.store.interventions(battery.id);
        final bytes = await BatteryPdfReport(
                device: battery.id,
                name: battery.name,
                model: model,
                version: updater.installedName,
                sample: sample,
                connected: connected,
                demo: demo,
                days: DailyStatistics.calculate(values),
                interventions: records)
            .generate();
        final dir = await getTemporaryDirectory();
        final file = File(
            '${dir.path}/ronic_raport_${DateTime.now().millisecondsSinceEpoch}.pdf');
        await file.writeAsBytes(bytes, flush: true);
        if (!mounted) return;
        await Share.shareXFiles([XFile(file.path)],
            sharePositionOrigin: sharePosition(context),
            text: 'Raport baterie RONIC · ${battery.name}');
      });

  void devices() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tones.surface,
      builder: (_) => DeviceSheet(c: c));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([c, updater, widget.appearance]),
      builder: (context, _) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) previousTab();
          },
          child: Scaffold(
            appBar: RonicAppBar(
                textScaler: MediaQuery.textScalerOf(context),
                title: appName,
                leading: tabHistory.length > 1 || (tab == 1 && cellsTab == 1)
                    ? IconButton(
                        tooltip: 'Înapoi',
                        onPressed: previousTab,
                        icon: const Icon(Icons.arrow_back))
                    : null,
                actions: [
                  IconButton(
                      tooltip: 'Bateriile mele',
                      onPressed: c.ready ? devices : null,
                      icon: const Icon(Icons.bluetooth_rounded)),
                  const SizedBox(width: 12)
                ]),
            body: !c.ready
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(
                    builder: (context, box) => Column(children: [
                          ConnectionHeader(controller: c, onSelect: devices),
                          if (c.demo ||
                              c.storageError.isNotEmpty ||
                              updater.available ||
                              c.error.isNotEmpty)
                            ConstrainedBox(
                                constraints: BoxConstraints(
                                    maxHeight: min(120, box.maxHeight * .25)),
                                child: SingleChildScrollView(
                                    child: Column(children: [
                                  if (c.demo)
                                    Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            20, 0, 20, 8),
                                        child: Notice(
                                            icon: Icons.science_outlined,
                                            text:
                                                'MOD DEMO · Date simulate, fără conexiune la baterie.',
                                            color: context.tones.warning)),
                                  if (c.storageError.isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            20, 0, 20, 8),
                                        child: ConnectionIssue(
                                            detail: c.storageError,
                                            summary:
                                                'Istoricul nu s-a putut salva.',
                                            connected: c.connected,
                                            export: c.selected == null
                                                ? null
                                                : () =>
                                                    export(diagnostic: true))),
                                  if (updater.available)
                                    Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            20, 0, 20, 8),
                                        child: Row(children: [
                                          Expanded(
                                              child: Text(
                                                  'Actualizare ${updater.release!.name} disponibilă',
                                                  style: TextStyle(
                                                      color: context
                                                          .tones.accentGreen,
                                                      fontSize: 12))),
                                          TextButton(
                                              onPressed: () {
                                                selectTab(3);
                                                unawaited(openControlSection(
                                                    'Setări aplicație',
                                                    appSettings));
                                              },
                                              child: const Text('Vezi'))
                                        ])),
                                  if (c.error.isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            20, 0, 20, 8),
                                        child: ConnectionIssue(
                                            detail: c.error,
                                            connected: c.connected,
                                            retry: c.selected == null ||
                                                    c.busy ||
                                                    c.connecting
                                                ? null
                                                : () => run(c.retryReading),
                                            export: c.selected == null
                                                ? null
                                                : () =>
                                                    export(diagnostic: true))),
                                ]))),
                          Expanded(
                              child: IndexedStack(index: tab, children: [
                            overview(),
                            cellsAndHistory(),
                            configuration(),
                            settings()
                          ])),
                        ])),
            bottomNavigationBar: NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: selectTab,
                destinations: const [
                  NavigationDestination(
                      icon: Icon(Icons.space_dashboard_outlined),
                      selectedIcon: Icon(Icons.space_dashboard),
                      label: 'Baterie'),
                  NavigationDestination(
                      icon: Icon(Icons.grid_view_rounded), label: 'Celule'),
                  NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings),
                      label: 'Config'),
                  NavigationDestination(
                      icon: Icon(Icons.tune_rounded), label: 'Control')
                ]),
          )));

  Widget empty(
          {String title = 'Energia ta, sub control.',
          String text =
              'Conectează bateria ta RONIC ENERGY prin Bluetooth pentru a vedea nivelul de încărcare, celulele și alarmele.'}) =>
      LayoutBuilder(builder: (context, box) {
        final compact = box.maxHeight < 440;
        return Center(
            child: SingleChildScrollView(
                padding: EdgeInsets.all(compact ? 20 : 28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!compact) ...[
                    Container(
                        padding: const EdgeInsets.all(27),
                        decoration: BoxDecoration(
                            color: context.tones.surface,
                            shape: BoxShape.circle),
                        child: Icon(Icons.battery_charging_full_rounded,
                            color: context.tones.accentGreen, size: 64)),
                    const SizedBox(height: 25),
                  ],
                  Text(title,
                      style: TextStyle(
                          fontSize: compact ? 26 : 31,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  Text(text,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: context.tones.muted,
                          fontSize: compact ? 13 : 14)),
                  SizedBox(height: compact ? 18 : 28),
                  FilledButton.icon(
                      onPressed: devices,
                      icon: const Icon(Icons.bluetooth_searching),
                      label: const Text('Conectează bateria')),
                  const SizedBox(height: 10),
                  TextButton(
                      onPressed: c.connecting || c.busy
                          ? null
                          : () => run(() => c.connect(
                              'demo', 'Baterie demonstrativă',
                              simulated: true)),
                      child: const Text('Explorează modul demo')),
                  SizedBox(height: compact ? 6 : 14),
                  Text('Local · Fără cont · Date pe telefon',
                      style:
                          TextStyle(fontSize: 12, color: context.tones.muted)),
                ])));
      });

  Widget overview() {
    final s = c.sample;
    if (s == null) return empty();
    return RefreshIndicator(
        onRefresh: c.poll,
        child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              if (!c.fresh)
                Notice(
                    icon: Icons.history,
                    text:
                        'Ultima citire: ${dateTime(s.time)}. Valorile nu sunt în timp real.',
                    color: context.tones.warning),
              Card(
                  margin: const EdgeInsets.only(top: 12, bottom: 14),
                  child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(children: [
                        Row(children: [
                          Expanded(
                              child: Text('ENERGIE DISPONIBILĂ',
                                  style: TextStyle(
                                      color: context.tones.muted,
                                      fontSize: 11,
                                      letterSpacing: 1.6))),
                          Icon(
                              s.current > .1
                                  ? Icons.south_west
                                  : s.current < -.1
                                      ? Icons.north_east
                                      : Icons.pause,
                              color: s.current < -.1
                                  ? context.tones.accentOrange
                                  : context.tones.accentGreen,
                              size: 17),
                          const SizedBox(width: 4),
                          Flexible(
                              child: Text(
                                  s.current > .1
                                      ? 'Încărcare'
                                      : s.current < -.1
                                          ? 'Consum'
                                          : 'Repaus',
                                  style: const TextStyle(fontSize: 12)))
                        ]),
                        const SizedBox(height: 20),
                        if (MediaQuery.textScalerOf(context).scale(14) > 18)
                          Column(children: [
                            Text('${s.soc}%',
                                style: const TextStyle(
                                    fontSize: 36, fontWeight: FontWeight.w700)),
                            Text(
                                '${s.remaining.toStringAsFixed(1)} / ${s.capacity.toStringAsFixed(1)} Ah',
                                style: TextStyle(
                                    color: context.tones.muted, fontSize: 13)),
                          ])
                        else
                          SizedBox(
                              width: 190,
                              height: 190,
                              child: CustomPaint(
                                  painter: SocPainter(s.soc / 100,
                                      color: context.tones.accentGreen,
                                      track: context.tones.outline),
                                  child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text('${s.soc}%',
                                            style: const TextStyle(
                                                fontSize: 52,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -2)),
                                        Text(
                                            '${s.remaining.toStringAsFixed(1)} / ${s.capacity.toStringAsFixed(1)} Ah',
                                            style: TextStyle(
                                                color: context.tones.muted,
                                                fontSize: 13))
                                      ]))),
                      ]))),
              BatteryTimePanel(
                  sample: s, fresh: c.fresh, average: c.currentAverage),
              const SizedBox(height: 16),
              LayoutBuilder(
                  builder: (context, box) =>
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        metric(
                            'Tensiune',
                            s.voltage.toStringAsFixed(2),
                            'V',
                            Icons.electric_bolt,
                            (MediaQuery.textScalerOf(context).scale(14) > 18
                                ? box.maxWidth
                                : (box.maxWidth - 10) / 2)),
                        metric(
                            'Curent',
                            s.current.toStringAsFixed(2),
                            'A',
                            Icons.swap_vert_rounded,
                            (MediaQuery.textScalerOf(context).scale(14) > 18
                                ? box.maxWidth
                                : (box.maxWidth - 10) / 2)),
                        metric(
                            'Putere',
                            s.power.abs().toStringAsFixed(0),
                            'W',
                            Icons.speed_rounded,
                            (MediaQuery.textScalerOf(context).scale(14) > 18
                                ? box.maxWidth
                                : (box.maxWidth - 10) / 2)),
                        metric(
                            'Temperatură maximă',
                            s.temperatures.isEmpty
                                ? '—'
                                : s.temperatures.reduce(max).toStringAsFixed(1),
                            '°C',
                            Icons.thermostat_rounded,
                            (MediaQuery.textScalerOf(context).scale(14) > 18
                                ? box.maxWidth
                                : (box.maxWidth - 10) / 2))
                      ])),
              const SizedBox(height: 22),
              section('Stare și protecții'),
              Card(
                  margin: const EdgeInsets.only(top: 10),
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(children: [
                        Row(children: [
                          Expanded(
                              child:
                                  status('MOS încărcare', s.chargingEnabled)),
                          Expanded(
                              child: status(
                                  'MOS descărcare', s.dischargingEnabled))
                        ]),
                        const Divider(height: 30),
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                  s.alarms.isEmpty
                                      ? Icons.check_circle_outline
                                      : Icons.warning_amber_rounded,
                                  color: s.alarms.isEmpty
                                      ? context.tones.accentGreen
                                      : context.tones.warning,
                                  size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(
                                      s.alarms.isEmpty
                                          ? 'Nicio protecție activă raportată de BMS'
                                          : s.alarms.join('\n'),
                                      style: const TextStyle(fontSize: 13)))
                            ]),
                      ]))),
              const SizedBox(height: 14),
              detail('Cicluri', '${s.cycles}'),
              detail('Configurație', '${s.cellCount} celule în serie'),
              detail('Firmware', s.firmware),
              detail('Citire', dateTime(s.time)),
            ]));
  }

  Widget cellsAndHistory() => Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                    showSelectedIcon:
                        MediaQuery.textScalerOf(context).scale(14) <= 18,
                    segments: [
                      ButtonSegment(
                          value: 0,
                          label: const Text('Celule'),
                          icon: MediaQuery.textScalerOf(context).scale(14) > 18
                              ? null
                              : const Icon(Icons.grid_view_rounded)),
                      ButtonSegment(
                          value: 1,
                          label: const Text('Istoric'),
                          icon: MediaQuery.textScalerOf(context).scale(14) > 18
                              ? null
                              : const Icon(Icons.show_chart_rounded)),
                    ],
                    selected: {cellsTab},
                    onSelectionChanged: (value) =>
                        setState(() => cellsTab = value.single)))),
        Expanded(
            child: IndexedStack(index: cellsTab, children: [
          cellPage(),
          HistoryPage(
              key: ValueKey('history:${c.selected?.id}'),
              c: c,
              export: () => export(),
              active: tab == 1 && cellsTab == 1),
        ])),
      ]);

  Widget cellPage() {
    final s = c.sample;
    if (s == null || s.cells.isEmpty) {
      return empty(
          title: 'Fiecare celulă contează.',
          text:
              'După conectare, aici apar tensiunile individuale și balansarea raportată de baterie.');
    }
    return CellsOverview(
        key: ValueKey('cells:${c.selected?.id}'),
        sample: s,
        chemistry: c.chemistry,
        fresh: c.fresh);
  }

  Future<void> toggleMos(bool charge, bool discharge) async {
    final s = c.sample;
    if (s == null) return;
    if (await confirm(
        'Modifică starea MOS',
        'Încărcare: ${s.chargingEnabled ? 'activă' : 'oprită'} → ${charge ? 'permisă' : 'oprită'}\n'
            'Descărcare: ${s.dischargingEnabled ? 'activă' : 'oprită'} → ${discharge ? 'permisă' : 'oprită'}\n\n'
            '${!discharge ? 'Oprirea descărcării poate întrerupe alimentarea echipamentelor conectate.\n\n' : ''}'
            'BMS păstrează controlul protecțiilor. Starea va fi recitită după comandă.')) {
      await run(() => c.setMos(charge, discharge),
          success: 'Starea MOS a fost confirmată de BMS.');
    }
  }

  Widget menuList(List<Widget> children) => ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 25), children: children);

  Future<void> openControlSection(String title, Widget Function() body) =>
      Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
              builder: (_) => AnimatedBuilder(
                  animation: Listenable.merge([c, updater, widget.appearance]),
                  builder: (context, _) => Scaffold(
                      appBar: RonicAppBar(
                          textScaler: MediaQuery.textScalerOf(context),
                          title: title),
                      body: SafeArea(top: false, child: body())))));

  Widget controlEntry(String title, String subtitle, IconData icon,
          Widget Function() body) =>
      Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              leading: Icon(icon, color: context.tones.accentGreen),
              title: Text(title),
              subtitle: Text(subtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => unawaited(openControlSection(title, body))));

  Widget settings() => menuList([
        section('Controlul bateriei'),
        const SizedBox(height: 12),
        controlEntry(
            'Comenzi baterie',
            'Permite sau oprește încărcarea și descărcarea',
            Icons.power_settings_new,
            commandsPage),
        controlEntry(
            'Monitorizare',
            'Alerte, mai multe baterii și acces la distanță',
            Icons.monitor_heart_outlined,
            monitoring),
        controlEntry(
            'Rapoarte și date',
            'PDF, diagnostic BMS, CSV, statistici și intervenții',
            Icons.folder_outlined,
            reportsPage),
        controlEntry(
            'Setări aplicație',
            'Conexiune Bluetooth, actualizări și preferințe',
            Icons.settings_outlined,
            appSettings),
      ]);

  Widget commandsPage() {
    final s = c.sample;
    return menuList([
      section('Controlul bateriei'),
      const SizedBox(height: 8),
      Text(
          'Comenzile sunt disponibile doar cu o citire recentă. Eticheta arată acțiunea, iar comutatorul arată starea raportată de BMS.',
          style: TextStyle(color: context.tones.muted, fontSize: 12)),
      const SizedBox(height: 12),
      Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            SwitchListTile(
                title: Text(s == null
                    ? 'Încărcare'
                    : s.chargingEnabled
                        ? 'Oprește încărcarea'
                        : 'Pornește încărcarea'),
                subtitle: Text(s == null
                    ? 'Necunoscută'
                    : s.chargingEnabled
                        ? 'MOS activ'
                        : 'MOS oprit'),
                value: s?.chargingEnabled ?? false,
                onChanged: c.canControl
                    ? (v) => toggleMos(v, s!.dischargingEnabled)
                    : null),
            SwitchListTile(
                title: Text(s == null
                    ? 'Descărcare'
                    : s.dischargingEnabled
                        ? 'Oprește descărcarea'
                        : 'Pornește descărcarea'),
                subtitle: Text(s == null
                    ? 'Necunoscută'
                    : s.dischargingEnabled
                        ? 'MOS activ'
                        : 'MOS oprit'),
                value: s?.dischargingEnabled ?? false,
                onChanged: c.canControl
                    ? (v) => toggleMos(s!.chargingEnabled, v)
                    : null)
          ])),
    ]);
  }

  Widget configuration() => menuList([
        section('Configurația bateriei'),
        const SizedBox(height: 8),
        Text(
            'Citire fără parolă. Modificarea și restaurarea parametrilor necesită deblocarea Service.',
            style: TextStyle(color: context.tones.muted, fontSize: 12)),
        const SizedBox(height: 12),
        Card(
            child: ListTile(
                leading: Icon(
                    c.service.unlocked ? Icons.lock_open : Icons.lock_outline,
                    color: context.tones.accentGreen),
                title: const Text('Mod Service'),
                subtitle: Text(c.service.unlocked
                    ? 'Deblocat · modificare și restaurare parametri'
                    : 'Blocat · parametri disponibili pentru citire'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => ServicePage(service: c.service))))),
        Card(
            margin: const EdgeInsets.only(top: 12),
            child: Column(children: [
              ListTile(
                  leading: Icon(Icons.tune_rounded,
                      color: context.tones.accentGreen),
                  title: const Text('Parametri și protecții V12'),
                  subtitle: const Text(
                      'Citire, modificări și verificare după salvare'),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: c.canControl,
                  onTap: () => run(() async {
                        final device = c.selected?.id;
                        await c.readParameters();
                        if (mounted && tab == 2 && c.selected?.id == device) {
                          await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => ParameterPage(c: c)));
                        }
                      })),
              ListTile(
                  leading: Icon(Icons.memory_rounded,
                      color: context.tones.accentGreen),
                  title: const Text('Model'),
                  subtitle: Text(
                      c.model.isEmpty ? 'Va fi citit la conectare' : c.model)),
              ListTile(
                  leading: Icon(Icons.battery_std_rounded,
                      color: context.tones.accentGreen),
                  title: const Text('Chimia bateriei'),
                  subtitle: Text(chemistryName(c.chemistry)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: c.selected == null
                      ? null
                      : () async {
                          final value = await showDialog<Chemistry>(
                              context: context,
                              builder: (context) => SimpleDialog(
                                  title: const Text(
                                      'Chimia din specificația bateriei'),
                                  children: Chemistry.values
                                      .map((v) => SimpleDialogOption(
                                          onPressed: () =>
                                              Navigator.pop(context, v),
                                          child: Padding(
                                              padding: const EdgeInsets.all(8),
                                              child: Text(chemistryName(v)))))
                                      .toList()));
                          if (value != null) await c.setChemistry(value);
                        }),
            ])),
      ]);

  Widget monitoring() => menuList([
        Card(
            child: Column(children: [
          ListTile(
              leading: const Icon(Icons.battery_charging_full),
              title: const Text('Panou cu mai multe baterii'),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => FleetPage(fleet: fleet)))),
          ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Alerte aplicație'),
              subtitle: PlatformSupport.androidMonitoring
                  ? null
                  : const Text('Notificările iOS sunt în pregătire'),
              enabled: c.selected != null && PlatformSupport.androidMonitoring,
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => AlertSettingsPage(c: c)))),
          ListTile(
              leading: const Icon(Icons.cloud_outlined),
              title: const Text('Monitorizare la distanță'),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => RemotePage(monitor: remote)))),
        ])),
      ]);

  Widget reportsPage() => menuList([
        Card(
            margin: const EdgeInsets.only(top: 12),
            child: Column(children: [
              ListTile(
                  leading: const Icon(Icons.ios_share_rounded),
                  title: const Text('Exportă istoricul CSV'),
                  subtitle: const Text('Măsurători, celule și temperaturi'),
                  enabled: c.selected != null,
                  onTap: () => export()),
              ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Trimite raportul BMS'),
                  subtitle: const Text(
                      'Identificare, funcții confirmate și diagnostic'),
                  enabled: c.selected != null && !c.busy && !c.connecting,
                  onTap: sendBmsReport),
              if (c.busy &&
                  c.reportCollection == 'Citire pentru raport în curs…')
                const ListTile(
                    leading: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                    title: Text('Citesc informațiile pentru raport…')),
              ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: const Text('Raport PDF RONIC'),
                  subtitle: const Text(
                      'Ultima citire, identificare Bluetooth și fișe Service'),
                  enabled: c.selected != null && c.sample != null,
                  onTap: exportPdf),
              ListTile(
                  leading: const Icon(Icons.bar_chart),
                  title: const Text('Statistici zilnice'),
                  enabled: c.selected != null,
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => DailyStatisticsPage(c: c)))),
              ListTile(
                  leading: const Icon(Icons.assignment_outlined),
                  title: const Text('Fișe de intervenție Service'),
                  enabled: c.selected != null,
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => InterventionsPage(c: c)))),
              ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Șterge istoricul acestei baterii'),
                  enabled: c.selected != null,
                  onTap: () async {
                    if (await confirm('Șterge istoricul?',
                        'Măsurătorile și jurnalul pentru ${c.selected!.name} vor fi șterse de pe telefon.',
                        action: 'Șterge')) await run(c.clearHistory);
                  }),
            ])),
      ]);

  Widget appSettings() => menuList([
        Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: DropdownButtonFormField<ThemeMode>(
                    value: widget.appearance.mode,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Temă'),
                    items: const [
                      DropdownMenuItem(
                          value: ThemeMode.dark, child: Text('Întunecat')),
                      DropdownMenuItem(
                          value: ThemeMode.light, child: Text('Luminos')),
                      DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text('Automat · după telefon')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        unawaited(run(() => widget.appearance.setMode(value)));
                      }
                    }))),
        UpdateCard(updater: updater),
        Card(
            margin: const EdgeInsets.only(top: 12),
            child: Column(children: [
              ListTile(
                  title: const Text('Interval de citire'),
                  subtitle:
                      const Text('Istoricul se salvează la minimum 10 secunde'),
                  trailing: DropdownButton<int>(
                      value: c.interval,
                      underline: const SizedBox(),
                      items: [2, 3, 5, 10, 30]
                          .map((v) =>
                              DropdownMenuItem(value: v, child: Text('$v s')))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          unawaited(c.preferences(pollInterval: v));
                        }
                      })),
              SwitchListTile(
                  title: const Text('Reconectare automată'),
                  subtitle: const Text('După pierderea unei conexiuni active'),
                  value: c.autoReconnect,
                  onChanged: (v) => run(() => c.preferences(reconnect: v))),
              SwitchListTile(
                  title: const Text('Monitorizare în fundal'),
                  subtitle: Text(PlatformSupport.androidMonitoring
                      ? 'Notificare persistentă în timpul conexiunii. Oprirea forțată închide monitorizarea.'
                      : 'Pe iOS, monitorizarea necesită momentan aplicația deschisă.'),
                  value: c.background,
                  onChanged: PlatformSupport.androidMonitoring
                      ? (v) => run(() => c.preferences(keepBackground: v))
                      : null),
              ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Redenumește bateria'),
                  enabled: c.selected != null,
                  onTap: () async {
                    final input = TextEditingController(text: c.selected?.name);
                    final value = await showDialog<String>(
                        context: context,
                        builder: (context) => AlertDialog(
                                title: const Text('Numele bateriei'),
                                content: TextField(
                                    controller: input,
                                    maxLength: 48,
                                    autofocus: true),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Anulează')),
                                  FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, input.text),
                                      child: const Text('Salvează'))
                                ]));
                    if (value != null) await c.rename(value);
                  }),
            ])),
        const SizedBox(height: 18),
        const Center(child: RonicLogo(width: 180, height: 68)),
        const SizedBox(height: 12),
        Text(
            '$appName ${updater.installedName}\nDate locale implicit. Internet pentru actualizări GitHub și, numai după configurare și activare, pentru monitorizare pe serverul tău. Istoricul local este păstrat până la 30 de zile, în limita a 100.000 de citiri pentru toate bateriile. Compatibilitatea depinde de modulul și firmware-ul JBD.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.tones.muted, fontSize: 11)),
        TextButton(
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) =>
                        RonicLicensesPage(version: updater.installedName))),
            child: const Text('Licențe componente')),
      ]);
}
