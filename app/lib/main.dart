import 'app_feedback.dart';
import 'product_ui.dart';
import 'display_preferences.dart';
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
import 'dashboard_cards.dart';
import 'appearance.dart';
import 'cells_view.dart';
import 'connection_view.dart';
import 'battery_name.dart';
import 'bestway_protocol.dart';
import 'background_monitoring.dart';
import 'connection_help.dart';
import 'field_check_page.dart';
import 'reading_schedule.dart';
import 'heating.dart';
import 'connection_test.dart';
import 'connection_test_page.dart';
import 'smart_manager.dart';
import 'manager_navigation.dart';
import 'mppt_controller.dart';
import 'demo_system.dart';
import 'tutorial.dart';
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
  final GlobalKey<NavigatorState>? navigatorKey;
  final BmsController? controller;
  final AppearanceSettings? appearance;
  final bool initialBatteryPage;
  final MpptController? mpptController;
  final SystemDemo? demonstration;
  final VoidCallback? onExitDemo;
  final bool autoTutorial;
  const JbdApp(
      {super.key,
      this.navigatorKey,
      this.controller,
      this.appearance,
      this.initialBatteryPage = false,
      this.mpptController,
      this.demonstration,
      this.onExitDemo,
      this.autoTutorial = true});
  @override
  State<JbdApp> createState() => _JbdAppState();
}

class _JbdAppState extends State<JbdApp> {
  late final AppearanceSettings appearance;
  late final DisplayPreferences displayPreferences;
  final _batteryWorkspaceKey = GlobalKey<_HomePageState>();
  @override
  void initState() {
    super.initState();
    appearance = widget.appearance ?? AppearanceSettings();
    unawaited(appearance.initialize());
    displayPreferences = DisplayPreferences(
        persistent: widget.demonstration == null &&
            widget.controller?.isolated != true);
    unawaited(displayPreferences.initialize());
  }

  @override
  void dispose() {
    if (widget.appearance == null) appearance.dispose();
    displayPreferences.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: appearance,
      builder: (context, _) => MaterialApp(
          navigatorKey: widget.navigatorKey,
          title: appName,
          debugShowCheckedModeBanner: false,
          theme: ronicTheme(brightness: Brightness.light),
          darkTheme: ronicTheme(),
          themeMode: appearance.mode,
          builder: (context, child) => DisplayPreferencesScope(
              preferences: displayPreferences,
              child: widget.demonstration == null
                  ? child!
                  : ColoredBox(
                      color: context.tones.backgroundColor,
                      child: SafeArea(
                          bottom: false,
                          child: Column(children: [
                            Container(
                                width: double.infinity,
                                color:
                                    context.tones.accentOrange.withOpacity(.10),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                child: Text(
                                    'MOD DEMO · Date și comenzi simulate',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontFamily: 'Lato',
                                        fontSize: RonicType.caption,
                                        color: context.tones.accentOrange,
                                        decoration: TextDecoration.none))),
                            Expanded(child: child!),
                          ])))),
          home: widget.initialBatteryPage
              ? HomePage(controller: widget.controller, appearance: appearance)
              : Builder(builder: _manager)));

  void _exploreDemo(BuildContext context) => Navigator.push<void>(context,
      MaterialPageRoute<void>(builder: (_) => const DemoManagerPage()));

  void _tutorial(BuildContext context) => unawaited(openRonicTutorial(context,
      remember: widget.demonstration == null,
      onDemo:
          widget.demonstration == null ? () => _exploreDemo(context) : null));

  Widget _manager(BuildContext managerContext) => TutorialGate(
      enabled: widget.autoTutorial && widget.demonstration == null,
      onDemo: () => _exploreDemo(managerContext),
      child: SmartManagerHome(
          battery: widget.controller,
          mppt: widget.mpptController,
          demonstration: widget.demonstration,
          onExitDemo: widget.onExitDemo,
          onExploreDemo: () => _exploreDemo(managerContext),
          onTutorial: () => _tutorial(managerContext),
          onAlerts: () => _batteryWorkspaceKey.currentState?.openAlerts(),
          onBatterySection: (section) =>
              _batteryWorkspaceKey.currentState?.showSection(section),
          batteryPage: (battery, onManager) => HomePage(
              key: _batteryWorkspaceKey,
              embedded: true,
              controller: battery,
              onExploreDemo: () => _exploreDemo(managerContext),
              onTutorial: () => _tutorial(managerContext),
              appearance: appearance,
              onManager: onManager)));
}

class DemoManagerPage extends StatefulWidget {
  const DemoManagerPage({super.key});
  @override
  State<DemoManagerPage> createState() => _DemoManagerPageState();
}

class _DemoManagerPageState extends State<DemoManagerPage> {
  final demoNavigator = GlobalKey<NavigatorState>();
  bool handlingBack = false;
  final demo = SystemDemo();
  final appearance = AppearanceSettings(persistent: false);
  bool ready = false;
  String? error;
  @override
  void initState() {
    super.initState();
    demo.initialize().then((_) {
      if (mounted) setState(() => ready = true);
    }).catchError((Object e) {
      if (mounted) setState(() => error = '$e');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ready) {
      appearance.mode = Theme.of(context).brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light;
    }
  }

  @override
  void dispose() {
    demo.dispose();
    appearance.dispose();
    super.dispose();
  }

  // Android back is delivered to the outer application first. Let the demo's
  // own navigator handle forms, dialogs and workspaces before leaving it.
  Future<void> _back() async {
    if (handlingBack) return;
    handlingBack = true;
    try {
      final handled =
          await (demoNavigator.currentState?.maybePop() ?? Future.value(false));
      if (!handled && mounted) Navigator.of(context).pop();
    } finally {
      handlingBack = false;
    }
  }

  @override
  Widget build(BuildContext context) => ready
      ? PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_back());
          },
          child: JbdApp(
              navigatorKey: demoNavigator,
              controller: demo.battery,
              mpptController: demo.solar,
              appearance: appearance,
              demonstration: demo,
              onExitDemo: () => Navigator.of(context).pop()))
      : Scaffold(
          appBar: RonicAppBar(
              textScaler: MediaQuery.textScalerOf(context), title: 'Mod demo'),
          body: Center(
              child: error == null
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(RonicSpace.page),
                      child: EmptyStateCard(
                          icon: Icons.error_outline,
                          title: 'Modul demo nu a pornit',
                          message:
                              'Revino la ecranul anterior și încearcă din nou.',
                          actionLabel: 'Detalii tehnice',
                          onAction: () =>
                              showDiagnosticDetails(context, '$error')))));
}

class HomePage extends StatefulWidget {
  final BmsController? controller;
  final AppearanceSettings appearance;
  final VoidCallback? onManager;
  final VoidCallback? onExploreDemo;
  final VoidCallback? onTutorial;
  final bool embedded;
  const HomePage(
      {super.key,
      this.controller,
      required this.appearance,
      this.onManager,
      this.onExploreDemo,
      this.onTutorial,
      this.embedded = false});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final BmsController c;
  late final FleetController fleet;
  late final RemoteMonitor remote;
  late final AppUpdater updater;
  final localFeedback = AppFeedback();
  ManagerBatterySection _section = ManagerBatterySection.information;
  void showSection(ManagerBatterySection section) {
    setState(() {
      _section = section;
      tab = switch (section) {
        ManagerBatterySection.cells || ManagerBatterySection.history => 1,
        ManagerBatterySection.settings => 2,
        ManagerBatterySection.information => 0,
        _ => 3,
      };
      if (section == ManagerBatterySection.history) cellsTab = 1;
    });
  }

  Widget _embeddedBody() {
    if (!c.ready) return const Center(child: CircularProgressIndicator());
    final isDevice = [
      ManagerBatterySection.information,
      ManagerBatterySection.cells,
      ManagerBatterySection.settings,
      ManagerBatterySection.commands
    ].contains(_section);
    final caption = connectionCaption(
        hasBattery: c.selected != null,
        connected: c.connected,
        connecting: c.connecting,
        reconnecting: c.reconnecting,
        fresh: c.fresh,
        hasReading: c.sample != null,
        demo: c.demo);
    return Column(children: [
      if (isDevice)
        Padding(
            padding: const EdgeInsets.fromLTRB(
                RonicSpace.page, 10, RonicSpace.page, 4),
            child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(spacing: 12, runSpacing: 4, children: [
                  Text(c.selected?.name ?? 'Baterie',
                      style: const TextStyle(
                          fontSize: RonicType.body,
                          fontWeight: FontWeight.w700)),
                  Text(caption,
                      style: TextStyle(
                          fontSize: RonicType.caption,
                          color: c.fresh
                              ? context.tones.accentGreen
                              : context.tones.muted)),
                ]))),
      if (isDevice)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: LayoutBuilder(builder: (context, box) {
              final sections = [
                ManagerBatterySection.information,
                ManagerBatterySection.cells,
                ManagerBatterySection.settings,
                ManagerBatterySection.commands
              ];
              final columns =
                  MediaQuery.textScalerOf(context).scale(11) > 15 ? 2 : 4;
              return Wrap(spacing: 6, runSpacing: 0, children: [
                for (final section in sections)
                  SizedBox(
                      width: (box.maxWidth - (columns - 1) * 6) / columns,
                      child: ChoiceChip(
                        showCheckmark: false,
                        padding: EdgeInsets.zero,
                        labelPadding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        label: Text(
                            switch (section) {
                              ManagerBatterySection.information => 'Informații',
                              ManagerBatterySection.settings => 'Configurare',
                              ManagerBatterySection.commands => 'Comenzi',
                              _ => 'Celule',
                            },
                            style:
                                const TextStyle(fontSize: RonicType.caption)),
                        selected: section == _section,
                        onSelected: (_) => showSection(section),
                      )),
              ]);
            })),
      if (c.demo && !c.isolated)
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('DEMO · date simulate',
                style: TextStyle(fontSize: RonicType.caption))),
      Expanded(
          child: switch (_section) {
        ManagerBatterySection.information => overview(),
        ManagerBatterySection.cells => cellPage(),
        ManagerBatterySection.settings => configuration(),
        ManagerBatterySection.commands => commandsPage(),
        ManagerBatterySection.history => HistoryPage(
            key: ValueKey('history:${c.selected?.id}'),
            c: c,
            export: () => export(),
            active: true),
        ManagerBatterySection.preferences => appSettings(),
        ManagerBatterySection.monitoring => monitoring(),
        ManagerBatterySection.reports => reportsPage(),
        ManagerBatterySection.support => supportPage(),
      }),
    ]);
  }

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
    } else {
      widget.onManager?.call();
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
    remote = c.isolated ? DemoRemoteMonitor(fleet) : RemoteMonitor(fleet);
    unawaited(remote.initialize());
    updater = c.isolated ? DemoAppUpdater() : AppUpdater();
    updater.addListener(_versionChanged);
    unawaited(updater.initialize());
    if (!c.ready) unawaited(c.initialize());
  }

  @override
  void dispose() {
    localFeedback.dispose();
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

  List<AppProblem> get legacyProblems => localFeedback.visible([
        if (c.error.isNotEmpty)
          AppProblem(
              source: c.selected?.id ?? 'battery',
              detail: c.error,
              summary: friendlyBmsError(c.error, connected: c.connected),
              connection: true,
              dismissible: true),
        if (c.storageError.isNotEmpty)
          AppProblem(
              source: 'storage',
              detail: c.storageError,
              summary: 'Istoricul nu a putut fi salvat pe telefon.',
              warning: true),
      ]);

  void message(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> reportFailure(Object error) async {
    if (!mounted) return;
    final feedback = AppFeedbackScope.maybeOf(context) ?? localFeedback;
    final problem = AppProblem.operation('$error',
        source: c.selected?.id ?? 'battery', connected: c.connected);
    if (ModalRoute.of(context)?.isCurrent != false) {
      feedback.report(problem);
    } else {
      await showAppProblems(context, [problem]);
      if (mounted) feedback.dismiss(problem);
    }
  }

  Future<void> run(Future<void> Function() operation, {String? success}) async {
    (AppFeedbackScope.maybeOf(context) ?? localFeedback).clearOperation();
    try {
      await operation();
      if (success != null) message(success);
    } catch (e) {
      await reportFailure(e);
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
                        child: const Text('Renunță')),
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
        await Share.shareXFiles([XFile(file.path)],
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
                title: const Text('Trimite raportul bateriei'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      '${c.selected!.name}\nModel: ${c.model.isEmpty ? "necomunicat" : c.model}\nFirmware: ${c.sample?.firmware ?? "necunoscut"}'),
                  const SizedBox(height: 12),
                  const Text(
                      'Raportul include numele și ID-ul Bluetooth al bateriei, modelul, firmware-ul, celulele, temperaturile, alarmele, serviciile Bluetooth și jurnalul recent. Nu include parole sau istoricul complet.'),
                  if (c.connected && !c.monitoringOnly)
                    CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Include configurația bateriei'),
                        subtitle: const Text(
                            'Opțional. Unele baterii pot întrerupe conexiunea la această citire. Setările nu sunt modificate.'),
                        value: includeParameters,
                        onChanged: (value) => setDialogState(
                            () => includeParameters = value ?? false)),
                  const SizedBox(height: 12),
                  Text(c.connected
                      ? 'Datele bateriei sunt actualizate înainte de export. Apoi poți salva raportul sau îl poți trimite pentru asistență.'
                      : 'Bateria este deconectată. Raportul va conține numai ultimele date disponibile.'),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Renunță')),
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
        await Share.shareXFiles([XFile(file.path)],
            text: 'Raport baterie RONIC · ${battery.name}');
      });

  void devices() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.tones.surface,
      builder: (sheetContext) => DeviceSheet(
          c: c,
          onExploreDemo: widget.onExploreDemo == null
              ? null
              : () {
                  Navigator.pop(sheetContext);
                  widget.onExploreDemo!();
                }));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation:
          Listenable.merge([c, updater, widget.appearance, localFeedback]),
      builder: (context, _) => widget.embedded
          ? _embeddedBody()
          : PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) previousTab();
              },
              child: Scaffold(
                appBar: RonicAppBar(
                    textScaler: MediaQuery.textScalerOf(context),
                    title: appName,
                    leading:
                        tabHistory.length > 1 || (tab == 1 && cellsTab == 1)
                            ? IconButton(
                                tooltip: 'Înapoi',
                                onPressed: previousTab,
                                icon: const Icon(Icons.arrow_back))
                            : null,
                    actions: [
                      if (widget.onManager != null)
                        IconButton(
                            tooltip: 'Panou energie',
                            onPressed: widget.onManager,
                            icon: const Icon(Icons.home_outlined)),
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
                              ConnectionHeader(
                                  controller: c,
                                  onSelect: devices,
                                  onReconnect: c.canReconnect
                                      ? () => run(c.reconnectLastBattery)
                                      : null),
                              if (c.demo ||
                                  c.storageError.isNotEmpty ||
                                  updater.available ||
                                  legacyProblems.isNotEmpty)
                                ConstrainedBox(
                                    constraints: BoxConstraints(
                                        maxHeight:
                                            min(120, box.maxHeight * .25)),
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
                                      if (legacyProblems.isNotEmpty)
                                        AttentionPanel(
                                            deviceSettingsEnabled:
                                                !c.isolated && !c.demo,
                                            problems: legacyProblems,
                                            onDismiss: () => localFeedback
                                                .dismiss(legacyProblems.first),
                                            retry: c.selected != null &&
                                                    !c.busy &&
                                                    !c.connecting
                                                ? () => run(c.retryReading)
                                                : null),
                                      if (updater.available)
                                        Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                                20, 0, 20, 8),
                                            child: Row(children: [
                                              Expanded(
                                                  child: Text(
                                                      'Actualizare ${updater.release!.name} disponibilă',
                                                      style: TextStyle(
                                                          color: context.tones
                                                              .accentGreen,
                                                          fontSize: RonicType
                                                              .caption))),
                                              TextButton(
                                                  onPressed: () {
                                                    selectTab(3);
                                                    unawaited(
                                                        openControlSection(
                                                            'Setări aplicație',
                                                            appSettings));
                                                  },
                                                  child: const Text('Vezi'))
                                            ])),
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
                            color: context.tones.accentGreen, size: 44)),
                    const SizedBox(height: 25),
                  ],
                  Text(title,
                      style: const TextStyle(
                          fontSize: RonicType.heading,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  Text(text,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: context.tones.muted,
                          fontSize: RonicType.body)),
                  SizedBox(height: compact ? 18 : 28),
                  FilledButton.icon(
                      onPressed: devices,
                      icon: const Icon(Icons.bluetooth_searching),
                      label: const Text('Conectează bateria')),
                  const SizedBox(height: 10),
                  TextButton(
                      onPressed: c.connecting || c.busy
                          ? null
                          : widget.onExploreDemo ??
                              () => run(() => c.connect(
                                  'demo', 'Baterie demonstrativă',
                                  simulated: true)),
                      child: const Text('Explorează modul demo')),
                  SizedBox(height: compact ? 6 : 14),
                  Text('Local · Fără cont · Date pe telefon',
                      style: TextStyle(
                          fontSize: RonicType.caption,
                          color: context.tones.muted)),
                ])));
      });

  Widget overview() {
    final s = c.sample;
    if (s == null) return empty();
    return RefreshIndicator(
        onRefresh: c.poll,
        child: ListView(
            key: PageStorageKey('battery-overview-${c.selected?.id}'),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              if (!c.fresh)
                Notice(
                    icon: Icons.history,
                    text:
                        'Ultima citire: ${dateTime(s.time)}. Valorile nu sunt în timp real.',
                    color: context.tones.warning),
              BatteryChargeSummary(
                  sample: s, fresh: c.fresh, heating: c.heatingState),
              BatteryElectricalPanel(sample: s, fresh: c.fresh),
              const SizedBox(height: 8),
              Card(
                  key: const Key('battery-voltage'),
                  margin: EdgeInsets.zero,
                  child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Icon(Icons.electric_bolt,
                            size: 17, color: context.tones.muted),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text('Tensiune',
                                style: TextStyle(
                                    color: context.tones.muted,
                                    fontSize: RonicType.body))),
                        const SizedBox(width: 8),
                        Flexible(
                            child: Text('${s.voltage.toStringAsFixed(2)} V',
                                style: const TextStyle(
                                    fontSize: RonicType.section,
                                    fontWeight: FontWeight.w700))),
                      ]))),
              const SizedBox(height: 8),
              if (!widget.embedded && s.alarms.isNotEmpty)
                Notice(
                    icon: Icons.warning_amber_rounded,
                    text: s.alarms.join('\n'),
                    color: context.tones.warning),
              const SizedBox(height: 4),
              InformationGroup(
                  title: 'Autonomie și încărcare',
                  subtitle: 'Estimări din curentul recent',
                  children: [
                    BatteryTimePanel(
                        sample: s, fresh: c.fresh, average: c.currentAverage)
                  ]),
              InformationGroup(
                  title: 'Detalii tehnice',
                  subtitle:
                      '${s.cycles} ${s.cycles == 1 ? 'ciclu' : 'cicluri'} · ${s.cellCount} celule',
                  children: [
                    detail('Model', c.model.isEmpty ? 'Neraportat' : c.model),
                    detail('MAC Bluetooth', c.selected?.id ?? '—'),
                    detail(
                        'Protocol',
                        s.sourceProtocol == 'jbd'
                            ? 'JBD'
                            : c.isBestway
                                ? 'Bestway'
                                : s.sourceProtocol),
                    if (c.isBestway) ...[
                      if (s.mosTemperatures.isNotEmpty)
                        detail(
                            'Temperaturi MOS',
                            s.mosTemperatures
                                .map((t) => '${t.toStringAsFixed(1)} °C')
                                .join(' · ')),
                      detail('Capacitate rămasă BMS',
                          '${s.remaining.toStringAsFixed(1)} Ah'),
                      detail('Capacitate configurată BMS',
                          '${s.capacity.toStringAsFixed(1)} Ah'),
                      if (BestwayProtocol.knownUnit(c.selected?.id ?? ''))
                        detail('Declarată de proprietar', '200 Ah'),
                      const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                              'Capacitatea configurată de BMS nu este capacitatea reală măsurată. Procentul și estimările folosesc datele BMS, fără corectarea automată la valoarea declarată.')),
                      detail('Hardware',
                          '${(c.protocolDiagnostic['identity'] as Map?)?['hardware'] ?? 'Neraportat'}'),
                    ],
                    detail('Cicluri', '${s.cycles}'),
                    detail('Configurație', '${s.cellCount} celule în serie'),
                    detail('Firmware',
                        s.firmware.trim().isEmpty ? 'Neraportat' : s.firmware),
                    detail('Citire', dateTime(s.time)),
                  ]),
            ]));
  }

  Widget cellsAndHistory() => Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(
                RonicSpace.page, 0, RonicSpace.page, 12),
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
              onConnect: devices,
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

  Future<void> explainDischargeStop() => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
              title: const Text('Bateria se încarcă'),
              content: const SingleChildScrollView(
                  child: Text(DischargeStopBlocked.message)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Am înțeles'))
              ]));

  Future<void> toggleMos(bool charge, bool discharge) async {
    final s = c.sample;
    if (s == null) return;
    if (!discharge && c.dischargeStopBlocked) {
      await explainDischargeStop();
      return;
    }
    if (await confirm(
        'Confirmă comanda',
        'Încărcare: ${s.chargingEnabled ? 'permisă' : 'oprită'} → ${charge ? 'permisă' : 'oprită'}\n'
            'Descărcare: ${s.dischargingEnabled ? 'permisă' : 'oprită'} → ${discharge ? 'permisă' : 'oprită'}\n\n'
            '${!discharge ? 'Oprirea descărcării poate întrerupe alimentarea echipamentelor conectate.\n\n' : ''}'
            'Protecțiile bateriei rămân active. După comandă, aplicația verifică starea transmisă de baterie.')) {
      if (!mounted) return;
      (AppFeedbackScope.maybeOf(context) ?? localFeedback).clearOperation();
      try {
        await c.setMos(charge, discharge);
        message('Comanda a fost confirmată de baterie.');
      } on DischargeStopBlocked {
        if (mounted) await explainDischargeStop();
      } catch (e) {
        await reportFailure(e);
      }
    }
  }

  Widget menuList(List<Widget> children) => ListView(
      key: PageStorageKey('battery-menu-${c.selected?.id}-${_section.name}'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: children);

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
      ActionGroup(children: [
        ActionRow(
            title: title,
            subtitle: subtitle,
            icon: icon,
            onTap: () => openControlSection(title, body))
      ]);

  Future<void> openConnectionTest() async {
    if (c.isolated) {
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Conexiune demonstrativă'),
                  content: const Text(
                      'Bateria și controlerul sunt simulate local. '
                      'Scanarea și testele Bluetooth se folosesc după ieșirea din demo.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Închide'))
                  ]));
      return;
    }
    final connected = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => ConnectionTestPage(
                c: c,
                pickBattery: (pageContext) =>
                    showModalBottomSheet<TestBatteryTarget>(
                        context: pageContext,
                        isScrollControlled: true,
                        backgroundColor: pageContext.tones.surface,
                        builder: (_) =>
                            DeviceSheet(c: c, selectionOnly: true)))));
    if (connected == true && mounted) {
      if (widget.embedded) {
        showSection(ManagerBatterySection.information);
        widget.onManager?.call();
      } else {
        selectTab(0);
      }
    }
  }

  void openAlerts() {
    if (c.selected == null) return;
    Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => AlertSettingsPage(c: c)));
  }

  Widget supportPage() => menuList([
        ActionGroup(children: [
          ActionRow(
              title: 'Ajutor pentru conectare',
              subtitle: 'Bluetooth, permisiuni și scanarea etichetei',
              icon: Icons.help_outline,
              onTap: () => showConnectionHelp(context,
                  deviceSettingsEnabled: !c.isolated && !c.demo)),
          ActionRow(
              title: 'Verificare în teren',
              subtitle: 'Probe lângă baterie și exportul rezultatelor',
              icon: Icons.fact_check_outlined,
              enabled: c.selected != null,
              disabledReason: 'Selectează o baterie pentru verificare.',
              onTap: c.selected == null
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => FieldCheckPage(c: c)))),
          ActionRow(
              title: 'Test conectare baterie',
              subtitle: 'Verifică legătura și salvează un raport',
              icon: Icons.bluetooth_searching,
              onTap: openConnectionTest),
          ActionRow(
              title: 'Trimite raportul bateriei',
              subtitle: 'Identificare și diagnostic pentru asistență',
              icon: Icons.description_outlined,
              enabled: c.selected != null && !c.busy && !c.connecting,
              disabledReason: c.selected == null
                  ? 'Selectează o baterie pentru a genera raportul.'
                  : 'Așteaptă finalizarea conexiunii sau operației curente.',
              onTap: sendBmsReport),
        ]),
      ]);

  Widget settings() => menuList([
        section('Controlul bateriei'),
        const SizedBox(height: 12),
        controlEntry(
            'Comenzi baterie',
            'Permite sau oprește încărcarea și descărcarea',
            Icons.power_settings_new,
            commandsPage),
        Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                leading: Icon(Icons.notifications_active_outlined,
                    color: context.tones.accentGreen),
                title: const Text('Alerte'),
                subtitle: Text(c.selected == null
                    ? 'Selectează o baterie pentru configurare'
                    : 'Procent, încărcare la 100%, temperaturi și conexiune'),
                trailing: const Icon(Icons.chevron_right),
                enabled: c.selected != null,
                onTap: c.selected == null
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => AlertSettingsPage(c: c))))),
        controlEntry('Monitorizare', 'Mai multe baterii și acces la distanță',
            Icons.monitor_heart_outlined, monitoring),
        controlEntry(
            'Rapoarte și date',
            'Rapoarte, măsurători salvate și intervenții',
            Icons.folder_outlined,
            reportsPage),
        Card(
            margin: const EdgeInsets.only(top: 12),
            child: ListTile(
                leading: const Icon(Icons.science_outlined),
                title: const Text('Test conectare baterie'),
                subtitle: const Text(
                    'Încercări de citire și rapoarte salvate pentru export'),
                trailing: const Icon(Icons.chevron_right),
                onTap: openConnectionTest)),
        controlEntry(
            'Setări aplicație',
            'Conexiune Bluetooth, actualizări și preferințe',
            Icons.settings_outlined,
            appSettings),
      ]);

  Widget commandsPage() {
    final s = c.sample;
    return menuList([
      Row(children: [
        Expanded(child: section('Controlul bateriei')),
        const ContextHelpButton(
            title: 'Despre comenzile bateriei',
            text:
                'Permisă înseamnă că bateria permite încărcarea sau descărcarea. Curentul arată dacă se încarcă ori alimentează echipamentele în acel moment. După o comandă, aplicația recitește starea pentru confirmare.'),
      ]),
      if (c.monitoringOnly && !c.isBestway)
        Notice(
            color: context.tones.accentGreen,
            icon: Icons.info_outline,
            text:
                'Această baterie poate fi monitorizată. Controlul încărcării, al descărcării și modificarea parametrilor nu sunt disponibile.'),
      const SizedBox(height: 8),
      if (!c.monitoringOnly || c.isBestway)
        Text(
            c.mosUnavailableReason ??
                'Comenzile sunt disponibile când bateria transmite date actuale.',
            style: TextStyle(
                color: context.tones.muted, fontSize: RonicType.caption)),
      const SizedBox(height: 12),
      Card(
          margin: EdgeInsets.zero,
          child: Column(children: [
            SwitchListTile(
                title: Text(s == null || (c.monitoringOnly && !c.isBestway)
                    ? 'Încărcare'
                    : s.chargingEnabled
                        ? 'Oprește încărcarea'
                        : 'Pornește încărcarea'),
                subtitle: Text(s == null
                    ? 'Necunoscută'
                    : s.chargingEnabled
                        ? 'Permisă'
                        : 'Oprită'),
                value: s?.chargingEnabled ?? false,
                onChanged: c.canSwitchMos
                    ? (v) => toggleMos(v, s!.dischargingEnabled)
                    : null),
            SwitchListTile(
                title: Text(s == null || (c.monitoringOnly && !c.isBestway)
                    ? 'Descărcare'
                    : s.dischargingEnabled
                        ? 'Oprește descărcarea'
                        : 'Pornește descărcarea'),
                subtitle: Text(s == null
                    ? 'Necunoscută'
                    : s.dischargingEnabled
                        ? 'Permisă'
                        : 'Oprită'),
                value: s?.dischargingEnabled ?? false,
                onChanged: c.canSwitchMos
                    ? (v) => toggleMos(s!.chargingEnabled, v)
                    : null)
          ])),
    ]);
  }

  Widget configuration() => menuList([
        Row(children: [
          Expanded(child: section('Configurația bateriei')),
          const ContextHelpButton(
              title: 'Despre configurare și Service',
              text:
                  'Parametrii se pot citi fără parolă. Modificarea și restaurarea lor necesită deblocarea Service. Chimia și afișarea încălzirii sunt preferințe locale, separate pentru fiecare baterie.'),
        ]),
        const SizedBox(height: 12),
        Card(
            child: ListTile(
                leading: Icon(Icons.edit_outlined, color: context.tones.muted),
                title: const Text('Redenumește bateria'),
                subtitle: Text(c.selected?.name ?? 'Selectează o baterie'),
                trailing: const Icon(Icons.chevron_right),
                onTap: c.selected == null
                    ? null
                    : () => showBatteryRename(context, c, c.selected!))),
        const SizedBox(height: 8),
        if (c.monitoringOnly)
          Notice(
              color: context.tones.muted,
              icon: Icons.bluetooth,
              text: c.isBestway
                  ? 'Bestway: citire și comenzi MOS după verificarea identității. Parametrii Service nu sunt disponibili.'
                  : 'Pentru această baterie este disponibilă monitorizarea.'),
        const SizedBox(height: 12),
        if (!c.monitoringOnly)
          Card(
              child: ListTile(
                  leading: Icon(
                      c.service.unlocked ? Icons.lock_open : Icons.lock_outline,
                      color: context.tones.muted),
                  title: const Text('Mod Service'),
                  subtitle: Text(c.service.unlocked
                      ? 'Deblocat · modificare și restaurare parametri'
                      : 'Blocat · parametri disponibili pentru citire'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => ServicePage(c: c))))),
        if (widget.embedded)
          ActionGroup(children: [
            ActionRow(
                title: 'Fișe de intervenție Service',
                icon: Icons.assignment_outlined,
                enabled: c.selected != null,
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => InterventionsPage(c: c))))
          ]),
        Card(
            margin: const EdgeInsets.only(top: 12),
            child: Column(children: [
              ListTile(
                  leading: Icon(Icons.tune_rounded, color: context.tones.muted),
                  title: Text(widget.embedded
                      ? 'Parametrii bateriei'
                      : 'Parametrii bateriei'),
                  subtitle: Text(c.controlUnavailableReason ??
                      'Citire fără parolă · modificări în Mod Service'),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: c.canControl,
                  onTap: !c.canControl
                      ? null
                      : () => run(() async {
                            final device = c.selected?.id;
                            await c.readParameters();
                            if (mounted &&
                                tab == 2 &&
                                c.selected?.id == device) {
                              await Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      builder: (_) => ParameterPage(
                                          c: c,
                                          onService: () => Navigator.push(
                                              context,
                                              MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      ServicePage(c: c))))));
                            }
                          })),
              ListTile(
                  leading: Icon(Icons.battery_std_rounded,
                      color: context.tones.muted),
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
              if (!c.monitoringOnly)
                ListTile(
                    leading: Icon(Icons.local_fire_department_outlined,
                        color: context.tones.accentOrange),
                    title: const Text('Încălzire baterie'),
                    subtitle: Text(c.selected?.heating.mode.label ??
                        'Selectează o baterie'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: c.selected == null ? null : configureHeating),
            ])),
      ]);

  Future<void> configureHeating() async {
    final battery = c.selected;
    if (battery == null) return;
    final chosen = await showDialog<HeatingMode>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Încălzire baterie'),
                scrollable: true,
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final mode in HeatingMode.values)
                    RadioListTile<HeatingMode>(
                        contentPadding: EdgeInsets.zero,
                        title: Text(mode.label),
                        subtitle: Text(switch (mode) {
                          HeatingMode.automatic =>
                            'Apare după prima activare detectată.',
                          HeatingMode.present =>
                            'Afișează indicatorul. Până la prima activare raportată, starea este indisponibilă.',
                          HeatingMode.absent =>
                            'Ascunde complet indicatorul pentru această baterie.',
                        }),
                        value: mode,
                        groupValue: battery.heating.mode,
                        onChanged: (value) => Navigator.pop(context, value)),
                  const SizedBox(height: 8),
                  const Text(
                      'Opțiunea stabilește afișarea pentru această baterie. Nu pornește încălzirea și nu modifică setările bateriei.'),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Închide')),
                ]));
    if (chosen != null && mounted) {
      await run(() => c.setHeatingMode(chosen, battery: battery));
    }
  }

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
              if (!widget.embedded) ...[
                ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('Trimite raportul bateriei'),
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
              ],
              ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: const Text('Raport PDF RONIC'),
                  subtitle: Text(c.sample == null
                      ? 'Conectează bateria și așteaptă o citire pentru a genera raportul.'
                      : 'Ultima citire, identificare Bluetooth și fișe Service'),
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
              if (!widget.embedded) ...[
                ListTile(
                    leading: const Icon(Icons.assignment_outlined),
                    title: const Text('Fișe de intervenție Service'),
                    enabled: c.selected != null,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => InterventionsPage(c: c)))),
              ],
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
        ActionGroup(children: [
          ActionRow(
              title: 'Actualizări',
              icon: Icons.system_update_outlined,
              onTap: () => openControlSection('Actualizări',
                  () => menuList([UpdateCard(updater: updater)]))),
          ActionRow(
              title: 'Conexiune și citiri',
              icon: Icons.bluetooth_outlined,
              onTap: () => openControlSection(
                  'Conexiune și citiri', connectionPreferences)),
          ActionRow(
              title: 'Despre aplicație',
              icon: Icons.info_outline,
              onTap: () => openControlSection('Despre aplicație', aboutPage)),
        ]),
      ]);

  Widget connectionPreferences() => menuList([
        Card(
            margin: const EdgeInsets.only(top: 12),
            child: Column(children: [
              ListTile(
                  title: const Text('Interval de citire'),
                  subtitle: const Text(
                      'Minimum și implicit: 10 s. Alertele urmează ritmul citirilor.'),
                  trailing: DropdownButton<int>(
                      value: c.interval,
                      underline: const SizedBox(),
                      items: ReadingSchedule.intervals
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
              BackgroundMonitoringLink(c: c),
            ])),
      ]);

  Widget aboutPage() => menuList([
        const SizedBox(height: 12),
        const Center(child: RonicLogo(width: 160, height: 60)),
        const SizedBox(height: 16),
        Row(children: [
          const Expanded(
              child: Text(appName,
                  style: TextStyle(
                      fontSize: RonicType.section,
                      fontWeight: FontWeight.w700))),
          PopupMenuButton<String>(
              key: const Key('about-options'),
              tooltip: 'Mai multe informații',
              icon: const Icon(Icons.more_horiz),
              itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'legal', child: Text('Informații legale'))
                  ],
              onSelected: (_) => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) =>
                          RonicLicensesPage(version: updater.installedName)))),
        ]),
        const SizedBox(height: 8),
        Text(appTagline,
            style: TextStyle(
                fontSize: RonicType.heading,
                fontWeight: FontWeight.w700,
                color: context.tones.accentGreen)),
        const SizedBox(height: 12),
        Text(appDescription,
            style: TextStyle(
                fontSize: RonicType.body,
                height: 1.5,
                color: context.tones.muted)),
        if (widget.onTutorial != null) ...[
          const SizedBox(height: 14),
          Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                  onPressed: widget.onTutorial,
                  icon: const Icon(Icons.explore_outlined, size: 18),
                  label: const Text('Descoperă aplicația'))),
        ],
        const SizedBox(height: 16),
        Text('Versiunea ${updater.installedName}',
            style: TextStyle(
                fontSize: RonicType.caption, color: context.tones.muted)),
        const SizedBox(height: 14),
        const InformationGroup(title: 'Date și confidențialitate', children: [
          Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                  'Citirile sunt păstrate pe telefon. Monitorizarea la distanță '
                  'folosește internetul după configurare și activare. Internetul este folosit și pentru actualizări. '
                  'Istoricul bateriilor păstrează până la 30 de zile, în limita a 100.000 de citiri. '
                  'Funcțiile disponibile depind de dispozitiv și de versiunea lui.',
                  style: TextStyle(fontSize: RonicType.caption, height: 1.4))),
        ]),
      ]);
}
