import 'app_feedback.dart';
import 'notification_links.dart';
import 'notification_page.dart';
import 'battery_organization.dart';
import 'connection_view.dart' show friendlyBmsError, isConnectionProblem;
import 'product_ui.dart';
import 'measurement_value.dart';
import 'display_preferences.dart';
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
import 'mppt_identification.dart';
import 'controller_scan.dart';
import 'mppt_store.dart';
import 'mppt_settings_page.dart';
import 'palette.dart';
import 'screens.dart';
import 'system_summary.dart';
import 'reading_schedule.dart';
import 'manager_navigation.dart';
import 'energy_flow.dart';
import 'demo_system.dart';
import 'mppt_catalog.dart';
import 'solar_setup_page.dart';
import 'solar_configuration.dart';
import 'widgets.dart' show InformationGroup;

String solarDisplayName(String name) =>
    RegExp(r'olys|lumiax|solarlife|chargepro|helios|chargerconnect|win[0-9]|ms[0-9]',
                caseSensitive: false)
            .hasMatch(name)
        ? 'Controler solar'
        : name;

String mpptValue(double? value, String unit, {int decimals = 1}) =>
    value == null ? '— $unit' : '${value.toStringAsFixed(decimals)} $unit';

String controllerConnectionLabel(MpptSession session) {
  if (session.device.manual) return 'Configurat · fără date live';
  if (session.fresh) return 'Conectat';
  if (session.connected) return 'Conectat · aștept citirea';
  if (session.busy) return 'Se conectează…';
  return session.enabled ? 'Reconectare…' : 'Deconectat';
}

class SmartManagerHome extends StatefulWidget {
  final BmsController? battery;
  final MpptController? mppt;
  final SystemDemo? demonstration;
  final VoidCallback? onExploreDemo, onExitDemo, onTutorial;
  final VoidCallback? onBatteryInformation;
  final VoidCallback? onAlerts;
  final ValueChanged<ManagerBatterySection>? onBatterySection;
  final NotificationLinks? notificationLinks;
  final Widget Function(BmsController battery, VoidCallback onManager)
      batteryPage;
  const SmartManagerHome(
      {super.key,
      this.battery,
      this.mppt,
      this.demonstration,
      this.onExploreDemo,
      this.onExitDemo,
      this.onTutorial,
      this.onBatteryInformation,
      this.onAlerts,
      this.onBatterySection,
      this.notificationLinks,
      required this.batteryPage});
  @override
  State<SmartManagerHome> createState() => _SmartManagerHomeState();
}

class _SmartManagerHomeState extends State<SmartManagerHome> {
  late final BmsController battery = widget.battery ?? BmsController();
  late final MpptController mppt = widget.mppt ?? MpptController();
  late final NotificationLinks links =
      widget.notificationLinks ?? NotificationLinks();
  bool _linkScheduled = false;
  final _batterySearchController = TextEditingController();
  String _batterySearch = '', _batteryLocation = 'all';
  void _notificationChanged() {
    if (!mounted ||
        !battery.ready ||
        links.pending == null ||
        _linkScheduled ||
        battery.isolated ||
        widget.demonstration != null) return;
    _linkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _linkScheduled = false;
      if (!mounted || !battery.ready) return;
      final target = links.pending;
      if (target == null) return;
      final navigator = Navigator.of(context);
      final home = ModalRoute.of(context);
      final confirmClosingScreens = home?.isCurrent != true;
      navigator.push(MaterialPageRoute<void>(
          settings: RouteSettings(
              name: 'battery-alert/${target.device}/${target.kind}'),
          builder: (_) => BatteryNotificationPage(
              c: battery,
              target: target,
              confirmClosingScreens: confirmClosingScreens,
              onViewBattery: home == null
                  ? null
                  : () {
                      if (!mounted || battery.selected?.id != target.device) {
                        return;
                      }
                      navigator.popUntil((route) => route == home);
                      _batteryInformation();
                    })));
      unawaited(links.handled(target));
      _notificationChanged();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void initState() {
    super.initState();

    if (!mppt.ready) unawaited(mppt.initialize());
    if (!battery.isolated && widget.demonstration == null) {
      links.addListener(_notificationChanged);
      battery.addListener(_notificationChanged);
      unawaited(links.start());
    }
  }

  @override
  void dispose() {
    _batterySearchController.dispose();
    links.removeListener(_notificationChanged);
    battery.removeListener(_notificationChanged);
    if (widget.notificationLinks == null) links.dispose();
    feedback.dispose();
    if (widget.battery == null) battery.dispose();
    if (widget.mppt == null) mppt.dispose();
    super.dispose();
  }

  List<MpptSession> get _sessions =>
      widget.demonstration?.hasSolar == false ? [] : mppt.sessions;

  final feedback = AppFeedback();
  SystemEnergySession? _systemEnergy;
  int _tab = 0;
  bool _batteryOpen = false;
  String _workspaceTitle = 'Baterie';
  MpptSession? _solarOpen;
  static const _titles = ['Sistem', 'Dispozitive', 'Istoric', 'Setări'];
  void _showBattery(ManagerBatterySection section) {
    if (widget.onBatterySection != null) {
      widget.onBatterySection!(section);
    } else {
      widget.onBatteryInformation?.call();
    }
    setState(() {
      _workspaceTitle = section.title;
      _batteryOpen = true;
      _solarOpen = null;
    });
  }

  void _batteryInformation() => _showBattery(ManagerBatterySection.information);
  void _closeDevice() => setState(() {
        _batteryOpen = false;
        _solarOpen = null;
      });
  void _selectTab(int index) => setState(() {
        _tab = index;
        _batteryOpen = false;
        _solarOpen = null;
      });

  void _demoOptions() {
    final demo = widget.demonstration;
    if (demo == null) return;
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: AnimatedBuilder(
                animation: demo,
                builder: (context, _) => SingleChildScrollView(
                    padding: const EdgeInsets.all(RonicSpace.page),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Expanded(
                                child: Text('Explorează sistemul',
                                    style: TextStyle(
                                        fontSize: RonicType.section,
                                        fontWeight: FontWeight.w700))),
                            IconButton(
                                tooltip: 'Închide',
                                onPressed: () => Navigator.pop(context),
                                icon: const Icon(Icons.close)),
                          ]),
                          const Text(
                              'Date și comenzi simulate. Dispozitivele tale rămân separate.',
                              style: TextStyle(fontSize: RonicType.caption)),
                          const SizedBox(height: 16),
                          const Text('Dispozitive',
                              style: TextStyle(
                                  fontSize: RonicType.caption,
                                  fontWeight: FontWeight.w700)),
                          Wrap(spacing: 6, children: [
                            for (final layout in DemoLayout.values)
                              ChoiceChip(
                                  label: Text(layout.label),
                                  selected: demo.layout == layout,
                                  onSelected: demo.changing
                                      ? null
                                      : (_) => demo.choose(layout: layout))
                          ]),
                          const SizedBox(height: 10),
                          const Text('Scenariu',
                              style: TextStyle(
                                  fontSize: RonicType.caption,
                                  fontWeight: FontWeight.w700)),
                          Wrap(spacing: 6, children: [
                            for (final scenario in DemoScenario.values)
                              ChoiceChip(
                                  label: Text(scenario.label),
                                  selected: demo.scenario == scenario,
                                  onSelected: demo.changing
                                      ? null
                                      : (_) => demo.choose(scenario: scenario))
                          ]),
                          Text(demo.scenario.description,
                              style:
                                  const TextStyle(fontSize: RonicType.caption)),
                          const SizedBox(height: 16),
                          const Text(
                              'Atinge bateria sau controlerul din grafică pentru detalii. '
                              'În Istoric găsești graficele pentru 24 de ore; în Setări, '
                              'alertele, rapoartele și monitorizarea. '
                              'Configurarea avansată folosește parola demo 000000.',
                              style: TextStyle(fontSize: RonicType.caption)),
                          const SizedBox(height: 12),
                          TextButton.icon(
                              key: const Key('demo-catalog'),
                              onPressed: () {
                                Navigator.pop(context);
                                unawaited(_addMppt());
                              },
                              icon: const Icon(Icons.view_list_outlined),
                              label: const Text(
                                  'Explorează catalogul controlerelor')),
                          SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Explorează'))),
                        ])))));
  }

  Future<void> _connectBattery() async {
    if (widget.demonstration != null) {
      _demoOptions();
      return;
    }
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.tones.surface,
        builder: (sheetContext) => DeviceSheet(
            c: battery,
            onExploreDemo: widget.onExploreDemo == null
                ? null
                : () {
                    Navigator.pop(sheetContext);
                    widget.onExploreDemo!();
                  }));
  }

  bool get _showReconnect =>
      !battery.isolated &&
      !battery.connected &&
      battery.reconnectTarget != null;

  void _openOrReconnectBattery() {
    if (_showReconnect) {
      if (battery.canReconnect) unawaited(_run(battery.reconnectLastBattery));
    } else {
      _batteryInformation();
    }
  }

  String get _batteryConnectionLabel {
    if (battery.reconnecting) return 'Reconectare…';
    if (battery.connecting) return 'Se conectează…';
    if (battery.demo && !_showReconnect) {
      return widget.demonstration != null ? 'Simulare' : 'DEMO';
    }
    if (!battery.connected) return 'Deconectată';
    return battery.fresh ? 'Conectată' : 'Conectată · aștept citirea';
  }

  Widget _standaloneBatteryCard() {
    final fresh =
        battery.fresh && (!battery.demo || widget.demonstration != null);
    final target = _showReconnect ? battery.reconnectTarget : battery.selected;
    final name = target?.name ?? 'Baterie';
    final reading = _showReconnect && battery.selected?.id != target?.id
        ? null
        : battery.sample;
    return Card(
        key: const Key('battery-summary'),
        margin: const EdgeInsets.only(top: 6, bottom: 2),
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                      key: Key(_showReconnect
                          ? 'quick-reconnect-name'
                          : 'battery-card-name'),
                      onTap: _showReconnect && !battery.canReconnect
                          ? null
                          : _openOrReconnectBattery,
                      borderRadius: BorderRadius.circular(RonicShape.control),
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name,
                                        style: const TextStyle(
                                            fontSize: RonicType.section,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 4),
                                    Text(_batteryConnectionLabel,
                                        key: const Key(
                                            'battery-connection-status'),
                                        style: TextStyle(
                                            fontSize: RonicType.caption,
                                            color: fresh
                                                ? context.tones.accentGreen
                                                : context.tones.muted)),
                                  ])))),
                  if (reading != null) ...[
                    const SizedBox(height: 10),
                    Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 400),
                            child: BatteryFlowDiagram(
                                showSoc: true,
                                showHint: false,
                                reconnect: _showReconnect,
                                sample: reading,
                                fresh: fresh,
                                onBatteryTap: _openOrReconnectBattery))),
                  ] else
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text('Conectează bateria pentru prima citire.',
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: context.tones.muted))),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                      key: Key(_showReconnect
                          ? 'quick-reconnect-battery'
                          : 'open-battery'),
                      onPressed: _showReconnect
                          ? battery.canReconnect
                              ? _openOrReconnectBattery
                              : null
                          : _batteryInformation,
                      icon: battery.connecting || battery.reconnecting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(
                              _showReconnect
                                  ? Icons.bluetooth_connected
                                  : Icons.battery_std,
                              size: 18),
                      label: Text(battery.reconnecting
                          ? 'Reconectare…'
                          : battery.connecting
                              ? 'Se conectează…'
                              : _showReconnect
                                  ? 'Reconectează bateria'
                                  : 'Deschide bateria')),
                  if (_showReconnect)
                    TextButton(
                        onPressed:
                            battery.connecting ? null : _batteryInformation,
                        child: const Text('Vezi ultima citire și detaliile')),
                ])));
  }

  Future<void> _addMppt() async {
    if (widget.demonstration != null) {
      final setup = await Navigator.push<MpptSetup>(
          context,
          MaterialPageRoute(
              builder: (_) => const MpptCatalogPage(demonstration: true)));
      if (!mounted || setup == null) return;
      await _run(() async {
        final session = await mppt.add(SavedMppt(
            'manual-${DateTime.now().microsecondsSinceEpoch}',
            'Controler',
            setup.model?.family ?? MpptFamily.solarLife,
            manual: true,
            catalogId: setup.catalogId,
            model: setup.model,
            specifications: setup.specifications));
        if (mounted) _openSolar(session);
      });
      return;
    }
    final session = await showModalBottomSheet<MpptSession>(
        context: context,
        isScrollControlled: true,
        builder: (_) => MpptDevicePicker(controller: mppt, batteryIds: {
              for (final b in battery.batteries) b.id,
              if (battery.connectionTarget != null) battery.connectionTarget!
            }));
    if (!mounted || session == null || !session.fresh) return;
    await chooseConnectedMpptModel(context, mppt, session);
    if (!mounted) return;
    if (battery.selected != null &&
        !battery.demo &&
        session.device.batteryId == null) {
      await _link(session);
    }
    if (mounted) _openSolar(session);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: Listenable.merge([
        battery,
        mppt,
        feedback,
        if (widget.demonstration != null) widget.demonstration!
      ]),
      builder: (context, _) {
        mppt.interval = battery.interval;
        battery.reservedMpptIds = {for (final s in _sessions) s.device.id};
        final associated = _sessions
            .where((s) =>
                s.device.batteryId != null &&
                s.device.batteryId == battery.selected?.id)
            .toList();
        final system = widget.demonstration != null
            ? widget.demonstration!.snapshot
            : associated.every((s) => s.sample != null)
                ? SystemSnapshot.combine(
                    battery: battery.sample,
                    batteryFresh: battery.fresh,
                    demo: battery.demo,
                    sources: [
                        for (final s in associated)
                          SystemSolarSource(s.device.id, s.sample!, s.fresh,
                              s.device.batteryPort,
                              kind: s.kind)
                      ])
                : null;
        final identity = widget.demonstration != null
            ? 'demo'
            : '${battery.selected?.id}:${(associated.map((s) => '${s.device.id}/${s.device.batteryPort}/${s.kind}').toList()..sort()).join(',')}';
        if (_systemEnergy?.identity != identity) {
          _systemEnergy =
              widget.demonstration?.energy ?? SystemEnergySession(identity);
        }
        if (system == null) {
          _systemEnergy?.pause();
        } else {
          _systemEnergy!.add(system,
              maxGap: ReadingSchedule.connectionGrace(battery.interval));
        }
        final problems = feedback.visible(_passiveProblems());
        return AppFeedbackScope(
            feedback: feedback,
            child: PopScope(
                canPop: widget.demonstration == null &&
                    !_batteryOpen &&
                    _solarOpen == null &&
                    _tab == 0,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) {
                    if (_batteryOpen || _solarOpen != null) {
                      _closeDevice();
                    } else if (_tab != 0) {
                      _selectTab(0);
                    } else {
                      widget.onExitDemo?.call();
                    }
                  }
                },
                child: Scaffold(
                  appBar: RonicAppBar(
                      title: _batteryOpen
                          ? _workspaceTitle
                          : _solarOpen != null
                              ? solarDisplayName(_solarOpen!.device.name)
                              : _titles[_tab],
                      textScaler: MediaQuery.textScalerOf(context),
                      leading: _batteryOpen || _solarOpen != null
                          ? IconButton(
                              tooltip: 'Înapoi',
                              onPressed: _closeDevice,
                              icon: const Icon(Icons.arrow_back))
                          : null,
                      actions: widget.demonstration == null
                          ? null
                          : [
                              IconButton(
                                  key: const Key('demo-scenarios'),
                                  tooltip: 'Scenarii demo',
                                  onPressed: _demoOptions,
                                  icon: const Icon(Icons.tune, size: 20)),
                              IconButton(
                                  key: const Key('exit-demo'),
                                  tooltip: 'Ieși din demo',
                                  onPressed: widget.onExitDemo,
                                  icon: const Icon(Icons.close, size: 20)),
                              const SizedBox(width: 4)
                            ]),
                  body: SafeArea(
                      top: false,
                      child: LayoutBuilder(
                          builder: (context, box) => Column(children: [
                                if (problems.isNotEmpty)
                                  ConstrainedBox(
                                      constraints: BoxConstraints(
                                          maxHeight: box.maxHeight * .4),
                                      child: SingleChildScrollView(
                                          key: const Key('attention-scroll'),
                                          child: AttentionPanel(
                                              deviceSettingsEnabled: !battery
                                                      .isolated &&
                                                  widget.demonstration == null,
                                              retryLabel: battery.connected
                                                  ? 'Recitește starea'
                                                  : 'Reconectează',
                                              problems: problems,
                                              onDismiss: () => feedback
                                                  .dismiss(problems.first),
                                              retry: battery.selected != null &&
                                                      !battery.busy &&
                                                      !battery.connecting
                                                  ? () =>
                                                      _run(battery.retryReading)
                                                  : null))),
                                Expanded(
                                    child: DefaultTextStyle.merge(
                                        style: const TextStyle(
                                            fontSize: RonicType.caption,
                                            height: 1.4),
                                        child: IndexedStack(
                                            index: _batteryOpen
                                                ? 1
                                                : _solarOpen != null
                                                    ? 2
                                                    : 0,
                                            children: [
                                              IndexedStack(
                                                  index: _tab,
                                                  children: [
                                                    TickerMode(
                                                        enabled:
                                                            !_batteryOpen &&
                                                                _solarOpen ==
                                                                    null &&
                                                                _tab == 0,
                                                        child: _systemHome(
                                                            system,
                                                            associated)),
                                                    _devicesPage(),
                                                    _historyPage(),
                                                    _settingsPage(),
                                                  ]),
                                              widget.batteryPage(
                                                  battery, () => _selectTab(0)),
                                              if (_solarOpen != null)
                                                SingleChildScrollView(
                                                    key: PageStorageKey(
                                                        'solar-detail-${_solarOpen!.device.id}'),
                                                    padding:
                                                        const EdgeInsets.all(
                                                            12),
                                                    child:
                                                        _mpptCard(_solarOpen!))
                                              else
                                                const SizedBox(),
                                            ]))),
                              ]))),
                  bottomNavigationBar: NavigationBar(
                      height: MediaQuery.textScalerOf(context)
                                  .scale(RonicType.caption) >
                              16
                          ? 48 +
                              MediaQuery.textScalerOf(context)
                                      .scale(RonicType.caption) *
                                  2.5
                          : 60,
                      selectedIndex: _tab,
                      onDestinationSelected: _selectTab,
                      destinations: const [
                        NavigationDestination(
                            icon: Icon(Icons.hub_outlined),
                            selectedIcon: Icon(Icons.hub),
                            label: 'Sistem'),
                        NavigationDestination(
                            icon: Icon(Icons.devices_other_outlined),
                            selectedIcon: Icon(Icons.devices_other),
                            label: 'Dispozitive'),
                        NavigationDestination(
                            icon: Icon(Icons.insights_outlined),
                            selectedIcon: Icon(Icons.insights),
                            label: 'Istoric'),
                        NavigationDestination(
                            icon: Icon(Icons.tune_outlined),
                            selectedIcon: Icon(Icons.tune),
                            label: 'Setări'),
                      ]),
                )));
      });

  List<AppProblem> _passiveProblems() {
    final source = battery.selected?.id ?? 'battery';
    final result = <AppProblem>[];
    if (battery.error.isNotEmpty) {
      result.add(AppProblem(
          source: source,
          detail: battery.error,
          summary:
              friendlyBmsError(battery.error, connected: battery.connected),
          dismissible: true,
          connection: isConnectionProblem(battery.error,
              connected: battery.connected)));
    }
    if (battery.storageError.isNotEmpty) {
      result.add(AppProblem(
          source: 'storage-$source',
          detail: battery.storageError,
          summary: 'Istoricul nu a putut fi salvat pe telefon.',
          warning: true));
    }
    final alarms = battery.sample?.alarms ?? const <String>[];
    if (alarms.isNotEmpty) {
      result.add(AppProblem(
          source: 'protection-$source',
          detail: alarms.join('\n'),
          summary: battery.fresh
              ? 'Protecție activă: ${alarms.first}'
              : 'Alerte din ultima citire',
          warning: true));
    }
    if (battery.fresh && battery.alertSettings.enabled) {
      for (final alert in battery.activeAlerts) {
        if (alert.kind == 'fullCharge' || alert.kind == 'connection') continue;
        result.add(AppProblem(
            source: 'alert-$source-${alert.kind}',
            detail: alert.message,
            summary: alert.message,
            warning: true));
      }
    }
    for (final session in _sessions) {
      if (session.error.isNotEmpty) {
        result.add(AppProblem(
            source: session.device.id,
            detail: session.error,
            summary:
                '${solarDisplayName(session.device.name)}: ${friendlyBmsError(session.error, connected: session.connected).replaceAll('Bateria', 'Controlerul').replaceAll('bateriei', 'controlerului').replaceAll('bateria', 'controlerul')}',
            dismissible: true));
      }
      if (session.sample?.alarms.isNotEmpty == true) {
        result.add(AppProblem(
            source: 'protection-${session.device.id}',
            detail: session.sample!.alarms.join('\n'),
            summary: session.fresh
                ? 'Alertă controler: ${session.sample!.alarms.first}'
                : 'Alerte din ultima citire a controlerului',
            warning: true));
      }
      if (session.identityStorageError.isNotEmpty) {
        result.add(AppProblem(
            source: 'identity-${session.device.id}',
            detail: session.identityStorageError,
            summary: 'Dispozitivul nu a putut fi salvat pe telefon.',
            warning: true));
      }
      if (session.storageError.isNotEmpty) {
        result.add(AppProblem(
            source: 'storage-${session.device.id}',
            detail: session.storageError,
            summary: 'Istoricul controlerului nu a putut fi salvat.',
            warning: true));
      }
    }
    return result;
  }

  Widget _list(String name, List<Widget> children) => ListView(
      key: PageStorageKey('manager-$name'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: children);
  Widget _heading(String text, {String? subtitle}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text,
            style: const TextStyle(
                fontSize: RonicType.section,
                height: 1.15,
                fontWeight: FontWeight.w700)),
        if (subtitle != null) ...[
          const SizedBox(height: 5),
          Text(subtitle,
              style: TextStyle(
                  fontSize: RonicType.caption, color: context.tones.muted))
        ],
      ]));
  Widget _entry(
          String title, String subtitle, IconData icon, VoidCallback action,
          {bool enabled = true, String? disabledReason}) =>
      ActionRow(
          title: title,
          subtitle: subtitle,
          icon: icon,
          onTap: action,
          disabledReason: disabledReason,
          enabled: enabled);

  Widget _systemHome(SystemSnapshot? system, List<MpptSession> associated) =>
      _list('system', [
        _heading(
            system != null
                ? 'Sistemul tău'
                : battery.sample != null
                    ? 'Bateria ta'
                    : 'Energia ta, într-un singur loc.',
            subtitle: system != null
                ? null
                : battery.sample != null
                    ? null
                    : 'Începe prin conectarea bateriei.'),
        if (!battery.ready || !mppt.ready) const LinearProgressIndicator(),
        if (system != null) ...[
          _systemCard(system, associated),
          _batteryInfoCard(),
          for (final session in associated) _solarInfoCard(session),
          _energyCard(),
        ] else ...[
          if (battery.sample != null ||
              battery.selected != null ||
              _showReconnect)
            _standaloneBatteryCard(),
          if (_sessions.isEmpty &&
              battery.sample == null &&
              battery.selected == null)
            _welcome(),
        ],
        // Independent controllers never disappear behind a linked system.
        for (final session in _sessions)
          if (system == null || !associated.contains(session))
            _solarInfoCard(session),
        if (battery.selected != null && _sessions.isEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: mppt.ready ? _addMppt : null,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Adaugă controler')),
        ],
        if (system == null && battery.selected != null && _sessions.isNotEmpty)
          Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 12),
              child: Text('Datele dispozitivelor sunt afișate separat.',
                  style: TextStyle(
                      fontSize: RonicType.caption,
                      color: context.tones.muted))),
      ]);
  Widget _welcome() {
    final compact = MediaQuery.sizeOf(context).height < 640 ||
        MediaQuery.textScalerOf(context).scale(RonicType.body) > 20;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(RonicSpace.page),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!compact) ...[
                Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        color: context.tones.accentGreen.withOpacity(.10),
                        borderRadius: BorderRadius.circular(RonicShape.card)),
                    child: Icon(Icons.energy_savings_leaf_outlined,
                        size: 36, color: context.tones.accentGreen)),
                const SizedBox(height: RonicSpace.page),
              ],
              const Text('Construiește-ți sistemul',
                  style: TextStyle(
                      fontSize: RonicType.section,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('Vezi starea bateriei și energia disponibilă.',
                  style: TextStyle(
                      fontSize: RonicType.body,
                      height: 1.5,
                      color: context.tones.muted)),
              const SizedBox(height: 18),
              FilledButton.icon(
                  onPressed: battery.ready ? _connectBattery : null,
                  icon: const Icon(Icons.bluetooth_searching),
                  label: const Text('Conectează bateria')),
              if (widget.onExploreDemo != null && widget.demonstration == null)
                TextButton.icon(
                    key: const Key('explore-demo'),
                    onPressed: widget.onExploreDemo,
                    icon: const Icon(Icons.play_circle_outline, size: 18),
                    label: const Text('Explorează modul demo')),
            ])));
  }

  Widget _devicesPage() {
    final saved = {
      for (final saved in battery.batteries) saved.id: saved,
      if (battery.selected != null) battery.selected!.id: battery.selected!,
    }.values.toList();
    final locations = saved
        .map((b) => b.location)
        .where((v) => v.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final showSearch = saved.length > 1;
    final showLocationFilter =
        showSearch && saved.map((b) => b.location).toSet().length > 1;
    final validFilter = _batteryLocation == 'none' ||
            _batteryLocation == 'all' ||
            locations.any((v) => 'loc:$v' == _batteryLocation)
        ? _batteryLocation
        : 'all';
    final filter = showLocationFilter ? validFilter : 'all';
    final visible = organizedBatteries(saved,
        query: showSearch ? _batterySearch : '', location: filter);
    return _list('devices', [
      LayoutBuilder(builder: (context, box) {
        final twoColumns = box.maxWidth >=
            2 *
                    (MediaQuery.textScalerOf(context).scale(RonicType.body) *
                            5 +
                        64) +
                10;
        final width = twoColumns ? (box.maxWidth - 10) / 2 : box.maxWidth;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          SizedBox(
              width: width,
              child: OutlinedButton.icon(
                  onPressed: battery.ready ? _connectBattery : null,
                  icon: const Icon(Icons.battery_charging_full, size: 18),
                  label: const Text('Baterie'))),
          SizedBox(
              width: width,
              child: OutlinedButton.icon(
                  key: const Key('add-controller'),
                  onPressed: mppt.ready ? _addMppt : null,
                  icon: const Icon(Icons.solar_power_outlined, size: 18),
                  label: const Text('Controler'))),
        ]);
      }),
      const SizedBox(height: 16),
      if (showSearch) ...[
        TextField(
            key: const Key('battery-search'),
            controller: _batterySearchController,
            onChanged: (v) => setState(() => _batterySearch = v),
            decoration: InputDecoration(
                labelText: 'Caută bateria',
                hintText: 'Nume, locație sau MAC',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _batterySearch.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Șterge căutarea',
                        onPressed: () {
                          _batterySearchController.clear();
                          setState(() => _batterySearch = '');
                        },
                        icon: const Icon(Icons.close)))),
        if (showLocationFilter) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
              key: const Key('battery-location-filter'),
              value: filter,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Locație'),
              items: [
                const DropdownMenuItem(
                    value: 'all', child: Text('Toate locațiile')),
                const DropdownMenuItem(
                    value: 'none', child: Text('Fără locație')),
                for (final location in locations)
                  DropdownMenuItem(
                      value: 'loc:$location',
                      child: Text(location,
                          maxLines: 1, overflow: TextOverflow.ellipsis))
              ],
              onChanged: (v) => setState(() => _batteryLocation = v ?? 'all')),
        ],
        const SizedBox(height: 8),
        if (visible.isEmpty)
          const EmptyStateCard(
              icon: Icons.search_off,
              title: 'Nicio baterie găsită',
              message: 'Schimbă numele căutat sau locația aleasă.'),
      ],
      for (final saved in visible) _savedBatteryCard(saved),
      for (final session in _sessions) _solarEntry(session),
      if (battery.selected == null &&
          battery.batteries.isEmpty &&
          _sessions.isEmpty)
        const EmptyStateCard(
            icon: Icons.devices_other_outlined,
            title: 'Adaugă primul dispozitiv',
            message: 'Alege Baterie sau Controler pentru a începe conectarea.'),
    ]);
  }

  Widget _solarEntry(MpptSession session) => _entry(
      solarDisplayName(session.device.name),
      controllerConnectionLabel(session),
      Icons.solar_power_outlined,
      () => _openSolar(session));
  void _openSolar(MpptSession session) => setState(() {
        _batteryOpen = false;
        _solarOpen = session;
      });

  Widget _historyPage() => _list('history', [
        ActionGroup(children: [
          _entry('Baterie', 'Grafice și jurnal', Icons.battery_std_outlined,
              () => _showBattery(ManagerBatterySection.history),
              enabled: battery.selected != null,
              disabledReason:
                  'Adaugă sau selectează o baterie pentru a vedea istoricul.'),
          for (final session in _sessions)
            _entry(
                solarDisplayName(session.device.name),
                'Graficele controlerului',
                Icons.solar_power_outlined,
                () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => MpptHistoryPage(
                            device: session.device, store: mppt.store)))),
        ]),
        ActionGroup(children: [
          _entry(
              'Rapoarte și export',
              'PDF, CSV și statistici',
              Icons.folder_open_outlined,
              () => _showBattery(ManagerBatterySection.reports),
              enabled: battery.selected != null,
              disabledReason:
                  'Selectează o baterie pentru rapoarte și export.'),
        ]),
      ]);

  Widget _settingsPage() => _list('settings', [
        if (widget.onTutorial != null ||
            (widget.demonstration == null && widget.onExploreDemo != null))
          Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                const Spacer(),
                if (widget.onTutorial != null)
                  IconButton(
                      key: const Key('open-tutorial'),
                      tooltip: 'Ghidul aplicației',
                      onPressed: widget.onTutorial,
                      icon: const Icon(Icons.help_outline, size: 21)),
                if (widget.demonstration == null &&
                    widget.onExploreDemo != null)
                  TextButton.icon(
                      key: const Key('explore-demo-settings'),
                      onPressed: widget.onExploreDemo,
                      icon: const Icon(Icons.play_circle_outline, size: 18),
                      label: const Text('Demo')),
              ]))
        else
          const SizedBox.shrink(),
        ActionGroup(children: [
          _entry(
              'Preferințe',
              'Aspect, actualizări și conexiune',
              Icons.palette_outlined,
              () => _showBattery(ManagerBatterySection.preferences)),
          _entry(
              'Alerte baterie',
              battery.selected?.name ?? 'Selectează o baterie',
              Icons.notifications_none,
              widget.onAlerts ?? () {},
              enabled: battery.selected != null && widget.onAlerts != null,
              disabledReason:
                  'Selectează o baterie pentru a configura alertele.'),
          _entry(
              'Monitorizare',
              'Mai multe baterii și acces la distanță',
              Icons.monitor_heart_outlined,
              () => _showBattery(ManagerBatterySection.monitoring)),
        ]),
        ActionGroup(children: [
          _entry(
              'Asistență',
              'Diagnostic și teste de conectare',
              Icons.support_agent_outlined,
              () => _showBattery(ManagerBatterySection.support)),
        ]),
      ]);
  Widget _savedBatteryCard(SavedBattery saved) {
    final selected = battery.selected?.id == saved.id;
    final open = selected && (battery.connected || battery.isolated);
    final pending = battery.connectionTarget == saved.id && battery.connecting;
    final available = battery.ready &&
        !battery.busy &&
        !battery.connecting &&
        !battery.testingConnection;
    Future<void> activate() async {
      if (open) {
        _batteryInformation();
      } else if (available && !battery.isolated) {
        await _run(selected && battery.reconnectTarget?.id == saved.id
            ? battery.reconnectLastBattery
            : () => battery.connect(saved.id, saved.name));
        if (mounted &&
            _tab == 1 &&
            !_batteryOpen &&
            _solarOpen == null &&
            battery.selected?.id == saved.id &&
            battery.connected) {
          _batteryInformation();
        }
      }
    }

    final label = open
        ? 'Deschide'
        : pending
            ? 'Se conectează…'
            : selected
                ? 'Reconectează'
                : 'Conectează';
    return Card(
        key: Key('saved-battery-${saved.id}'),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(
                        saved.favorite ? Icons.star_rounded : Icons.battery_std,
                        size: 20,
                        color: saved.favorite
                            ? context.tones.accentGreen
                            : context.tones.muted),
                    const SizedBox(width: 10),
                    Expanded(
                        child: InkWell(
                            onTap: open || available ? activate : null,
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(saved.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                      Text(
                                          selected
                                              ? _batteryConnectionLabel
                                              : 'Salvată',
                                          style: TextStyle(
                                              fontSize: RonicType.caption,
                                              color: context.tones.muted)),
                                      if (saved.location.isNotEmpty)
                                        Text(saved.location,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall),
                                    ])))),
                    IconButton(
                        key: Key('battery-details-${saved.id}'),
                        tooltip: 'Detalii baterie',
                        icon: const Icon(Icons.info_outline, size: 20),
                        onPressed: () =>
                            showBatteryDetails(context, battery, saved)),
                  ]),
                  Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                          key: Key('battery-connect-${saved.id}'),
                          onPressed: open || available && !battery.isolated
                              ? activate
                              : null,
                          icon: Icon(
                              open ? Icons.chevron_right : Icons.bluetooth,
                              size: 18),
                          label: Text(label))),
                ])));
  }

  Widget _systemCard(SystemSnapshot snapshot, List<MpptSession> associated) {
    final solarSources = associated.where((s) => s.kind.hasSolar).toList();
    final temperatures =
        battery.sample!.temperatures.where((v) => v.isFinite).toList()..sort();
    final controllerTemperatures = [
      for (final s in associated)
        if (s.sample?.controllerTemperature != null)
          s.sample!.controllerTemperature!
    ]..sort();
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: Row(children: [
                    Icon(Icons.circle,
                        size: 6, color: context.tones.accentGreen),
                    const SizedBox(width: 7),
                    const Expanded(
                        child: Text('Flux de energie',
                            style: TextStyle(
                                fontSize: RonicType.body,
                                fontWeight: FontWeight.w700))),
                    Text(widget.demonstration == null ? 'Acum' : 'Simulare',
                        style: TextStyle(
                            fontSize: RonicType.caption,
                            color: context.tones.muted)),
                  ])),
              Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: EnergyFlowDiagram(
                          onPanelTap: snapshot.hasSolarInput
                              ? () => _choosePanels(solarSources)
                              : null,
                          onBatteryTap: _batteryInformation,
                          onSolarTap: () => associated.length == 1
                              ? _openSolar(associated.single)
                              : _selectTab(1),
                          snapshot: snapshot,
                          additionalInput: _systemEnergy?.additionalInput,
                          soc: battery.sample!.soc,
                          batteryTemperature: temperatures.lastOrNull,
                          controllerTemperature:
                              controllerTemperatures.length == associated.length
                                  ? controllerTemperatures.last
                                  : null,
                          panelWatts: solarSources.isNotEmpty &&
                                  solarSources
                                      .every((s) => s.sample?.pvPower != null)
                              ? solarSources.fold<double>(
                                  0, (v, s) => v + s.sample!.pvPower!)
                              : null))),
              if (_systemEnergy?.additionalInput != null)
                Align(
                    alignment: Alignment.centerLeft,
                    child: Tooltip(
                        message:
                            'Diferență estimată între curentul net al bateriei și ieșirile controlerelor asociate. Poate proveni din AC-DC, DC-DC sau altă sursă. Aportul real poate fi mai mare dacă există consumatori. Sursa exactă nu este măsurată.',
                        triggerMode: TooltipTriggerMode.tap,
                        child: Text('Aport suplimentar estimat · detalii ⓘ',
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: context.tones.muted)))),
              if (snapshot.hasSolarInput) _panelStrip(solarSources),
            ])));
  }

  Future<void> _openPanels(MpptSession session) async {
    await Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                SolarEquipmentPage(session: session, controller: mppt)));
  }

  Future<void> _choosePanels(List<MpptSession> sessions) async {
    if (sessions.length == 1) {
      await _openPanels(sessions.single);
      return;
    }
    final selected = await showModalBottomSheet<MpptSession>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              const ListTile(title: Text('Alege panourile')),
              for (var i = 0; i < sessions.length; i++)
                ListTile(
                    title: Text('Panouri · controler ${i + 1}'),
                    subtitle: Text(sessions[i].device.panels?.summary ??
                        'Configurează panourile'),
                    onTap: () => Navigator.pop(context, sessions[i])),
            ])));
    if (mounted && selected != null) await _openPanels(selected);
  }

  Widget _panelStrip(List<MpptSession> sessions) {
    final configured = sessions.every((s) => s.device.panels != null);
    final watts = sessions.fold<double>(
        0, (v, s) => v + (s.device.panels?.totalWatts ?? 0));
    return InkWell(
        key: const Key('system-panels'),
        onTap: () => _choosePanels(sessions),
        borderRadius: BorderRadius.circular(RonicShape.control),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(children: [
              Icon(Icons.solar_power_outlined,
                  size: 17, color: context.tones.accentOrange),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(
                      configured
                          ? 'Panouri · ${equipmentNumber(watts)} Wp instalați'
                          : 'Configurează panourile',
                      style: const TextStyle(fontSize: RonicType.caption))),
              const Icon(Icons.chevron_right, size: 17),
            ])));
  }

  Widget _deviceInfoCard(
      {required Key key,
      required String name,
      required String status,
      required IconData icon,
      required Color color,
      required VoidCallback onTap,
      required List<(String, String)> metrics,
      String? warning}) {
    final inlineStatus = MediaQuery.sizeOf(context).width >= 320 &&
        MediaQuery.textScalerOf(context).scale(12) <= 14 &&
        status.length <= 16;
    return Card(
      key: key,
      margin: const EdgeInsets.only(top: 6, bottom: 2),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(icon, size: 18, color: color),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: RonicType.body,
                                    fontWeight: FontWeight.w700))),
                        if (inlineStatus) ...[
                          const SizedBox(width: 8),
                          Text(status,
                              style: TextStyle(
                                  fontSize: RonicType.caption,
                                  color: status.startsWith('Conectat')
                                      ? context.tones.accentGreen
                                      : context.tones.muted)),
                        ],
                        const SizedBox(width: 8),
                        Icon(Icons.chevron_right,
                            size: 18, color: context.tones.muted),
                      ]),
                      if (metrics.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Wrap(spacing: 10, runSpacing: 4, children: [
                          for (final m in metrics)
                            Tooltip(
                                message: m.$1,
                                child: Semantics(
                                    label: m.$1,
                                    child: Text(m.$2,
                                        style: TextStyle(
                                            fontSize: RonicType.caption,
                                            color: context.tones.muted)))),
                        ]),
                      ],
                      if (!inlineStatus) ...[
                        const SizedBox(height: 6),
                        Text(status,
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: status.startsWith('Conectat')
                                    ? context.tones.accentGreen
                                    : context.tones.muted)),
                      ],
                      if (warning != null) ...[
                        const SizedBox(height: 6),
                        Text(warning,
                            style: TextStyle(
                                fontSize: RonicType.caption,
                                color: context.tones.warning)),
                      ],
                    ]),
              ))),
    );
  }

  Widget _batteryInfoCard() {
    final s = battery.sample!;
    final temperatures = s.temperatures.where((v) => v.isFinite).toList()
      ..sort();
    return _deviceInfoCard(
      key: const Key('battery-summary'),
      name: battery.selected?.name ?? 'Baterie',
      status: _batteryConnectionLabel,
      icon: Icons.battery_std,
      color: context.tones.accentGreen,
      onTap: _openOrReconnectBattery,
      metrics: [
        ('Nivel', '${s.soc}%'),
        (
          s.power < -.5 ? 'Din baterie' : 'Spre baterie',
          mpptValue(s.power.abs(), 'W')
        ),
        ('Temperatura bateriei', mpptValue(temperatures.lastOrNull, '°C')),
      ],
    );
  }

  Widget _solarInfoCard(MpptSession session) {
    final s = session.sample;
    final secondary = session.device.batteryPort == MpptBatteryPort.auxiliary;
    // Never present a different output as the one feeding this battery.
    final outputW = secondary ? s?.auxiliaryOutputPower : s?.outputPower;
    return _deviceInfoCard(
      key: ValueKey('solar-summary-${session.device.id}'),
      name: solarDisplayName(session.device.name),
      status: controllerConnectionLabel(session),
      icon: Icons.solar_power_outlined,
      color: context.tones.accentOrange,
      onTap: () => _openSolar(session),
      metrics: s == null
          ? []
          : [
              if (session.kind.hasSolar)
                ('Din panouri', 'Solar ${mpptValue(s.pvPower, 'W')}'),
              ('Putere livrată', 'Livrat ${mpptValue(outputW, 'W')}'),
              (
                'Temperatură controler',
                mpptValue(s.controllerTemperature, '°C')
              ),
            ],
      warning: s?.alarms.isNotEmpty == true
          ? 'Controlerul semnalează o alertă.'
          : null,
    );
  }

  Widget _energyCard() {
    final energy = _systemEnergy!;
    final solar = energy.observed == Duration.zero
        ? '— Wh'
        : mpptValue(energy.solarWh, 'Wh');
    final stored = energy.observed == Duration.zero
        ? '— Wh'
        : mpptValue(energy.batteryInWh, 'Wh');
    return Card(
        margin: const EdgeInsets.only(top: 6),
        child: RememberedExpansionTile(
          key: const PageStorageKey('system-session-energy'),
          preferenceKey: 'system-session-energy',
          title: Text(
              widget.demonstration == null
                  ? 'Energie în perioada conectată'
                  : 'Energie simulată · 24 de ore',
              style: const TextStyle(
                  fontSize: RonicType.caption, fontWeight: FontWeight.w700)),
          subtitle: Text('Controlere $solar · Baterie $stored',
              style: const TextStyle(fontSize: RonicType.caption)),
          children: [
            _metrics([
              ('Livrat de controlere', solar),
              ('Intrat în baterie', stored),
              (
                'Încărcare acumulată',
                energy.observed == Duration.zero
                    ? '— Ah'
                    : mpptValue(energy.batteryInAh, 'Ah', decimals: 2)
              ),
            ], compact: true),
            const SizedBox(height: 10),
            Text(
                'Estimări din citirile disponibile. Energia bateriei poate include și alte surse.',
                style: TextStyle(
                    fontSize: RonicType.caption,
                    height: 1.35,
                    color: context.tones.muted)),
          ],
        ));
  }

  Widget _metrics(List<(String, String)> items, {bool compact = false}) =>
      LayoutBuilder(
          builder: (context, constraints) =>
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final item in items)
                  _metric(item.$1, item.$2,
                      width: (constraints.maxWidth - 12) / 2, compact: compact)
              ]));

  Widget _metric(String title, String value,
          {double width = 140, bool compact = false}) =>
      SizedBox(
          width: width,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(
                    color: context.tones.muted, fontSize: RonicType.caption)),
            const SizedBox(height: 3),
            MeasurementValue.formatted(value, size: compact ? 15 : 17),
          ]));
  Future<void> _run(Future<void> Function() task) async {
    final source = _solarOpen?.device.id ?? battery.selected?.id ?? 'battery';
    feedback.clearOperation();
    try {
      await task();
    } catch (e) {
      if (mounted) {
        feedback.report(AppProblem.operation('$e',
            source: source,
            connected: _solarOpen?.connected ?? battery.connected));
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
                      child: const Text('Renunță')),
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
                            fontSize: RonicType.section,
                            fontWeight: FontWeight.w700))),
                PopupMenuButton<String>(
                    tooltip: 'Opțiuni controler',
                    onSelected: (value) {
                      if (value == 'link') unawaited(_link(session));
                      if (value == 'name') unawaited(_rename(session));
                      if (value == 'model') {
                        unawaited(
                            chooseConnectedMpptModel(context, mppt, session));
                      }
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
                              value: 'model',
                              child: Text('Alege / schimbă modelul')),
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
              Text(controllerConnectionLabel(session),
                  style: TextStyle(
                      color: session.fresh
                          ? context.tones.accentGreen
                          : context.tones.muted)),
              if (session.kind != ControllerKind.solar)
                Text(session.kind.label,
                    style: const TextStyle(fontSize: RonicType.caption)),
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.solar_power_outlined),
                  title: Text(
                      session.kind == ControllerKind.dcDc
                          ? 'Datele echipamentului'
                          : saved.panels?.summary ?? 'Configurează panourile',
                      style: const TextStyle(fontSize: RonicType.body)),
                  subtitle: Text(
                      saved.specifications?.name ??
                          'Panouri și datele controlerului',
                      style: const TextStyle(fontSize: RonicType.caption)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openPanels(session)),
              if (sample != null) ...[
                const SizedBox(height: 16),
                _metrics([
                  if (session.kind.hasSolar)
                    ('Din panouri', mpptValue(sample.pvPower, 'W')),
                  (
                    'Spre baterie',
                    mpptValue(
                        saved.batteryPort == MpptBatteryPort.auxiliary
                            ? sample.auxiliaryOutputPower
                            : sample.outputPower,
                        'W')
                  ),
                  (
                    'Curent încărcare',
                    mpptValue(
                        saved.batteryPort == MpptBatteryPort.auxiliary
                            ? sample.auxiliaryChargeCurrent
                            : sample.chargeCurrent,
                        'A',
                        decimals: 2)
                  ),
                  (
                    'Temperatură controler',
                    mpptValue(sample.controllerTemperature, '°C')
                  ),
                ], compact: true),
                const SizedBox(height: 10),
                if (session.kind.hasSolar)
                  InformationGroup(title: 'Panouri solare', children: [
                    _metrics([
                      (
                        'Tensiune panouri',
                        mpptValue(sample.pvVoltage, 'V', decimals: 2)
                      ),
                      (
                        'Curent panouri',
                        mpptValue(sample.pvCurrent, 'A', decimals: 2)
                      ),
                    ], compact: true),
                  ]),
                InformationGroup(title: 'Baterie și ieșiri', children: [
                  _metrics([
                    (
                      sample.hasAuxiliaryOutput
                          ? 'Tensiune principală'
                          : 'Tensiune baterie',
                      mpptValue(sample.batteryVoltage, 'V', decimals: 2)
                    ),
                    ('Ieșire principală', mpptValue(sample.outputPower, 'W')),
                    (
                      'Curent principal',
                      mpptValue(sample.chargeCurrent, 'A', decimals: 2)
                    ),
                    (
                      'Temperatură baterie',
                      mpptValue(sample.batteryTemperature, '°C')
                    ),
                    if (sample.raw['starterVoltage'] is num)
                      (
                        'Baterie de pornire',
                        mpptValue(
                            (sample.raw['starterVoltage'] as num).toDouble(),
                            'V',
                            decimals: 2)
                      ),
                    ('Încărcare', sample.stage),
                    if (sample.hasAuxiliaryOutput) ...[
                      (
                        'Tensiune a doua ieșire',
                        mpptValue(sample.auxiliaryBatteryVoltage, 'V',
                            decimals: 2)
                      ),
                      (
                        'A doua ieșire',
                        mpptValue(sample.auxiliaryOutputPower, 'W')
                      ),
                      (
                        'Curent a doua ieșire',
                        mpptValue(sample.auxiliaryChargeCurrent, 'A',
                            decimals: 2)
                      ),
                    ],
                  ], compact: true),
                ]),
                if ([
                  sample.solarTodayWh,
                  sample.solarTotalWh,
                  sample.batteryChargeTotalWh,
                  sample.auxiliaryChargeTotalWh
                ].any((v) => v != null))
                  InformationGroup(title: 'Energie', children: [
                    _metrics([
                      if (sample.solarTodayWh != null)
                        (
                          'Producție astăzi',
                          mpptValue(sample.solarTodayWh, 'Wh', decimals: 0)
                        ),
                      if (sample.solarTotalWh != null)
                        (
                          'Producție totală',
                          mpptValue(sample.solarTotalWh, 'Wh', decimals: 0)
                        ),
                      if (sample.batteryChargeTotalWh != null)
                        (
                          'Energie livrată · total',
                          mpptValue(sample.batteryChargeTotalWh, 'Wh',
                              decimals: 0)
                        ),
                      if (sample.auxiliaryChargeTotalWh != null)
                        (
                          'Energie a doua ieșire · total',
                          mpptValue(sample.auxiliaryChargeTotalWh, 'Wh',
                              decimals: 0)
                        ),
                    ], compact: true),
                  ]),
                if (!saved.loadOutputAbsent && sample.hasLoadTelemetry)
                  InformationGroup(title: 'Consumatori', children: [
                    _metrics([
                      ('Putere consumatori', mpptValue(sample.loadPower, 'W')),
                      (
                        'Tensiune consumatori',
                        mpptValue(sample.loadVoltage, 'V', decimals: 2)
                      ),
                      (
                        'Curent consumatori',
                        mpptValue(sample.loadCurrent, 'A', decimals: 2)
                      ),
                      if (sample.loadTodayWh != null)
                        ('Consum astăzi', mpptValue(sample.loadTodayWh, 'Wh')),
                      if (sample.loadTotalWh != null)
                        ('Consum total', mpptValue(sample.loadTotalWh, 'Wh')),
                    ], compact: true),
                  ]),
                const SizedBox(height: 10),
                InformationGroup(title: 'Detalii tehnice controler', children: [
                  ActionRow(
                      title: 'Identificator Bluetooth',
                      subtitle: saved.id,
                      icon: Icons.bluetooth),
                  ActionRow(
                      title: 'Ultima citire',
                      subtitle:
                          sample.time.toLocal().toString().split('.').first,
                      icon: Icons.schedule),
                  ActionRow(
                      title: 'Profil de comunicare',
                      subtitle: saved.family.name,
                      icon: Icons.memory_outlined),
                ]),
              ],
              if (saved.batteryId != null) ...[
                const SizedBox(height: 10),
                Text(
                    linked
                        ? 'Asociat cu bateria ta'
                        : 'Asociat cu altă baterie',
                    style: TextStyle(
                        fontSize: RonicType.caption,
                        color: context.tones.muted)),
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
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (!saved.manual)
                  FilledButton.tonal(
                      onPressed: session.busy
                          ? null
                          : () => _run(
                              session.enabled ? session.stop : session.start),
                      child: Text(
                          session.enabled ? 'Deconectează' : 'Conectează')),
                if (session.enabled)
                  TextButton.icon(
                      onPressed: session.busy
                          ? null
                          : () => _run(() => session.tick(force: true)),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizează')),
                if (!saved.manual)
                  TextButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  MpptSettingsPage(session: session))),
                      icon: const Icon(Icons.settings),
                      label: const Text('Setări')),
                if (!saved.manual)
                  TextButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                              builder: (_) => MpptHistoryPage(
                                  device: saved, store: mppt.store))),
                      icon: const Icon(Icons.show_chart),
                      label: const Text('Istoric')),
                if (!saved.manual &&
                    !saved.autoDetect &&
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
                      child: const Text('Renunță')),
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
                      child: const Text('Renunță')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Elimină'))
                ]));
    if (yes == true) {
      await _run(() async {
        await mppt.remove(session);
        if (mounted && identical(_solarOpen, session)) {
          setState(() => _solarOpen = null);
        }
      });
    }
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
  bool scanning = false, joining = false, searched = false;
  DateTime? scanStarted;
  @override
  void initState() {
    super.initState();
    subscription = FlutterBluePlus.onScanResults.listen((value) {
      if (!mounted || !scanning || joining || scanStarted == null) {
        return;
      }
      setState(() => results =
          value.where((r) => !r.timeStamp.isBefore(scanStarted!)).toList());
    }, onError: (Object _) {
      if (mounted) {
        setState(() => error = 'Căutarea Bluetooth s-a întrerupt. Reîncearcă.');
      }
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
      searched = true;
      scanStarted = null;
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
      await FlutterBluePlus.stopScan();
      if (!mounted) return;
      scanStarted = DateTime.now();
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

  Future<void> discardUnconfirmed(
      MpptSession? session, bool previouslySaved) async {
    if (previouslySaved || session == null || !session.device.autoDetect) {
      return;
    }
    try {
      await widget.controller.remove(session);
    } catch (_) {
      // Removal rolls back on a persistence failure; never drop existing data.
    }
  }

  Future<void> connect(ScanResult result) async {
    if (!result.advertisementData.connectable ||
        widget.batteryIds.any((id) =>
            id.toUpperCase() == result.device.remoteId.str.toUpperCase())) {
      return;
    }
    final previouslySaved = widget.controller.sessions.any((s) =>
        s.device.id.toUpperCase() == result.device.remoteId.str.toUpperCase());
    MpptSession? attempt;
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
          'Controler',
          inferred ?? MpptFamily.solarLife,
          autoDetect: true));
      attempt = session;
      await session.start();
      if (!session.fresh) {
        final message = controllerConnectionMessage(session.diagnostic);
        await session.stop();
        await discardUnconfirmed(session, previouslySaved);
        if (mounted) setState(() => error = message);
        return;
      }
      if (mounted) Navigator.pop(context, session);
    } catch (e) {
      await discardUnconfirmed(attempt, previouslySaved);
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
            padding: const EdgeInsets.all(RonicSpace.page),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const RonicMenuHeader(title: 'Conectează controlerul'),
              const SizedBox(height: 12),
              const Text(
                  'Pornește controlerul și ține telefonul aproape. Alegi modelul după conectare.'),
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
                  child: ControllerScanResults(
                      results: results,
                      batteryIds: widget.batteryIds,
                      knownNames: {
                        for (final session in widget.controller.sessions)
                          if (!session.device.autoDetect &&
                              !session.device.manual)
                            session.device.id:
                                solarDisplayName(session.device.name)
                      },
                      scanning: scanning,
                      searched: searched,
                      busy: joining,
                      onConnect: connect)),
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
  int hours = 24;
  late Future<List<MpptSample>> history =
      widget.store.history(widget.device.id, limit: 100000);
  Future<void> changePeriod() async {
    final chosen = await chooseHistoryPeriod(context, hours);
    if (!mounted || chosen == null) return;
    setState(() => hours = chosen);
    rememberDisplayChoice(context, 'controller.history.hours', chosen);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: RonicAppBar(
            title: 'Istoric controler',
            textScaler: MediaQuery.textScalerOf(context)),
        body: SafeArea(
            child: FutureBuilder<List<MpptSample>>(
                future: history,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ListView(
                        padding: const EdgeInsets.all(RonicSpace.page),
                        children: [
                          EmptyStateCard(
                              icon: Icons.error_outline,
                              title: 'Istoric indisponibil',
                              message:
                                  'Citirile salvate pe telefon nu au putut fi încărcate.',
                              actionLabel: 'Reîncearcă',
                              onAction: () => setState(() {
                                    history = widget.store.history(
                                        widget.device.id,
                                        limit: 100000);
                                  }))
                        ]);
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final all = snapshot.data!;
                  final preferences = DisplayPreferencesScope.maybeOf(context);
                  hours = preferences?.integer('controller.history.hours',
                          hours, [1, 24, 168, 720]) ??
                      hours;
                  final cutoff =
                      DateTime.now().subtract(Duration(hours: hours));
                  final data =
                      all.where((s) => !s.time.isBefore(cutoff)).toList();
                  final output = widget.device.specifications?.kind ==
                          ControllerKind.dcDc ||
                      all.isNotEmpty &&
                          reportedControllerKind({
                                'family': widget.device.family.name,
                                'deviceType': all.last.raw['deviceType']
                              }) ==
                              ControllerKind.dcDc;
                  return ListView(
                      key: PageStorageKey(
                          'controller-history-${widget.device.id}'),
                      padding: const EdgeInsets.all(RonicSpace.page),
                      children: [
                        Wrap(spacing: 8, runSpacing: 4, children: [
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
                                  rememberDisplayChoice(
                                      context, 'controller.history.hours', h);
                                }),
                        ]),
                        const SizedBox(height: 12),
                        if (data.isEmpty)
                          EmptyStateCard(
                              icon: Icons.show_chart,
                              title: all.isEmpty
                                  ? 'Nu există încă măsurători'
                                  : 'Nu există măsurători în perioada aleasă',
                              message: all.isEmpty
                                  ? 'Conectează controlerul din pagina Dispozitive pentru a începe înregistrarea.'
                                  : 'Alege o altă perioadă pentru a vedea citirile salvate.',
                              actionLabel:
                                  all.isEmpty ? 'Înapoi' : 'Schimbă perioada',
                              onAction: all.isEmpty
                                  ? () => Navigator.maybePop(context)
                                  : changePeriod),
                        if (data.isNotEmpty)
                          Text(
                              output
                                  ? 'Putere livrată bateriei'
                                  : 'Putere solară',
                              style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 12),
                        if (data.isNotEmpty)
                          SizedBox(
                              height: 200,
                              child: Semantics(
                                  label: output
                                      ? 'Putere livrată către baterie în wați'
                                      : 'Putere solară în wați',
                                  child: CustomPaint(
                                      painter: _MpptPowerPainter(
                                          data, context.tones.accentOrange,
                                          output: output)))),
                        const Align(
                            alignment: Alignment.centerRight,
                            child: ContextHelpButton(
                                title: 'Despre istoricul controlerului',
                                text:
                                    'Grafic local. Sunt afișate numai citirile salvate, iar golurile dintre conexiuni nu sunt completate. Exportul CSV include toate citirile disponibile.')),
                        TextButton.icon(
                            onPressed: all.isEmpty
                                ? null
                                : () async {
                                    try {
                                      final all = await widget.store.history(
                                          widget.device.id,
                                          limit: 100000);
                                      final dir = await getTemporaryDirectory();
                                      final file = File(
                                          '${dir.path}/ronic_mppt_istoric_${DateTime.now().millisecondsSinceEpoch}.csv');
                                      await file
                                          .writeAsString(mpptHistoryCsv(all));
                                      await Share.shareXFiles(
                                          [XFile(file.path)],
                                          text: 'Istoric controler · $appName');
                                    } catch (e) {
                                      if (context.mounted) {
                                        await showAppProblems(context, [
                                          AppProblem.operation('$e',
                                              source: solarDisplayName(
                                                  widget.device.name))
                                        ]);
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.download),
                            label: const Text('Exportă tot istoricul CSV')),
                        for (final s in data.reversed.take(100))
                          ListTile(
                              title: Text(output
                                  ? '${mpptValue(s.outputPower, 'W')} · ${mpptValue(s.chargeCurrent, 'A')} spre baterie'
                                  : '${mpptValue(s.pvPower, 'W')} solar · ${mpptValue(s.chargeCurrent, 'A')} spre bateria principală${s.hasAuxiliaryOutput ? ' · ${mpptValue(s.auxiliaryChargeCurrent, 'A')} spre bateria secundară' : ''}'),
                              subtitle: Text(s.time
                                  .toLocal()
                                  .toString()
                                  .split('.')
                                  .first)),
                      ]);
                })),
      );
}

class _MpptPowerPainter extends CustomPainter {
  final List<MpptSample> data;
  final Color color;
  final bool output;
  _MpptPowerPainter(this.data, this.color, {this.output = false});
  double? value(MpptSample sample) =>
      output ? sample.outputPower : sample.pvPower;
  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;
    final start = data.first.time.millisecondsSinceEpoch;
    final span = data.last.time.millisecondsSinceEpoch - start;
    if (span <= 0) return;
    final maximum =
        data.fold<double>(1, (a, s) => (value(s) ?? 0) > a ? value(s)! : a);
    final path = Path();
    MpptSample? previous;
    for (final s in data) {
      if (value(s) == null || !value(s)!.isFinite) {
        previous = null;
        continue;
      }
      final x = (s.time.millisecondsSinceEpoch - start) / span * size.width;
      final y = size.height - value(s)! / maximum * (size.height - 8);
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
      oldDelegate.data != data ||
      oldDelegate.color != color ||
      oldDelegate.output != output;
}
