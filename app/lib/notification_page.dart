import 'package:flutter/material.dart';
import 'branding.dart';
import 'controller.dart';
import 'notification_links.dart';
import 'protocol.dart';
import 'product_ui.dart';
import 'widgets.dart';
import 'connection_help.dart';

class BatteryNotificationPage extends StatefulWidget {
  final BmsController c;
  final BatteryNotificationTarget target;
  final VoidCallback? onViewBattery;
  final bool confirmClosingScreens;
  const BatteryNotificationPage(
      {super.key,
      required this.c,
      required this.target,
      this.onViewBattery,
      this.confirmClosingScreens = false});
  @override
  State<BatteryNotificationPage> createState() =>
      _BatteryNotificationPageState();
}

class _BatteryNotificationPageState extends State<BatteryNotificationPage> {
  BatterySample? saved;
  bool loading = true, connecting = false, viewing = false;
  String loadError = '';
  SavedBattery? get battery =>
      widget.c.batteries.where((b) => b.id == widget.target.device).firstOrNull;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await widget.c.store.samples(widget.target.device, limit: 1);
      if (mounted) setState(() => saved = rows.lastOrNull);
    } catch (_) {
      if (mounted) {
        setState(
            () => loadError = 'Ultima măsurătoare nu a putut fi încărcată.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> connect() async {
    await connectBattery();
  }

  Future<bool> connectBattery() async {
    final b = battery, c = widget.c;
    if (b == null ||
        connecting ||
        c.busy ||
        c.connecting ||
        c.testingConnection ||
        c.isolated) return false;
    if (c.selected?.id != b.id && c.service.unlocked) return false;
    if (c.connected && c.selected?.id != b.id) {
      final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  scrollable: true,
                  title: const Text('Schimbă bateria conectată?'),
                  content: Text(
                      'Conexiunea cu ${c.selected?.name ?? "bateria curentă"} va fi înlocuită cu ${b.name}.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Renunță')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Conectează'))
                  ]));
      if (accepted != true ||
          !mounted ||
          c.busy ||
          c.connecting ||
          c.testingConnection ||
          c.service.unlocked ||
          ModalRoute.of(context)?.isCurrent != true) return false;
    }
    setState(() => connecting = true);
    try {
      await c.connect(b.id, b.name, connectionOptions: b.connectionOptions);
      return c.connected && c.selected?.id == b.id;
    } catch (e) {
      if (mounted) showUserFailure(context, e);
      return false;
    } finally {
      if (mounted) setState(() => connecting = false);
    }
  }

  Future<void> viewBattery() async {
    final c = widget.c, b = battery;
    if (b == null ||
        viewing ||
        connecting ||
        !c.ready ||
        c.busy ||
        c.connecting ||
        c.testingConnection ||
        c.isolated ||
        (c.selected?.id != b.id && c.service.unlocked) ||
        widget.onViewBattery == null) return;
    setState(() => viewing = true);
    try {
      if (widget.confirmClosingScreens) {
        final accepted = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                    scrollable: true,
                    title: const Text('Revii la pagina bateriei?'),
                    content: const Text(
                        'Ecranele deschise vor fi închise. Modificările nesalvate se vor pierde.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Renunță')),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Deschide bateria'))
                    ]));
        if (accepted != true) return;
      }
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          c.busy ||
          c.connecting ||
          c.testingConnection ||
          (c.selected?.id != b.id && c.service.unlocked)) return;
      if (c.selected?.id != b.id) {
        if (c.connected) {
          if (!await connectBattery()) return;
        } else {
          await c.selectSaved(b);
        }
      }
      if (!mounted ||
          ModalRoute.of(context)?.isCurrent != true ||
          c.selected?.id != b.id ||
          c.busy ||
          c.connecting ||
          c.testingConnection) return;
      widget.onViewBattery!();
    } catch (e) {
      if (mounted) {
        showUserFailure(context, e,
            message: 'Bateria nu a putut fi deschisă. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => viewing = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: widget.c,
      builder: (context, _) {
        final c = widget.c, target = widget.target;
        final selected = c.selected?.id == target.device;
        final sample = selected ? c.sample ?? saved : saved;
        final fresh = selected && c.fresh;
        final current = selected
            ? c.activeAlerts.where((a) => a.kind == target.kind).firstOrNull
            : null;
        final blocked = c.selected?.id != target.device && c.service.unlocked;
        return Scaffold(
            appBar: RonicAppBar(
                textScaler: MediaQuery.textScalerOf(context),
                title: target.kind == 'test'
                    ? 'Test notificare'
                    : 'Alertă baterie'),
            body: ListView(
                padding: const EdgeInsets.all(RonicSpace.page),
                children: [
                  Text(battery?.name ?? 'Baterie eliminată',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Notice(
                      icon: target.kind == 'test'
                          ? Icons.notifications_outlined
                          : Icons.info_outline,
                      color: target.kind == 'test'
                          ? context.tones.accentGreen
                          : context.tones.warning,
                      text: target.message),
                  const SizedBox(height: 8),
                  Text('Primită: ${dateTime(target.time.toLocal())}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 16),
                  Text(fresh ? 'Starea de acum' : 'Ultima măsurătoare salvată',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (loading) const LinearProgressIndicator(),
                  if (loadError.isNotEmpty) Text(loadError),
                  if (sample != null) ...[
                    detail('Nivel baterie', '${sample.soc}%'),
                    detail(
                        'Tensiune', '${sample.voltage.toStringAsFixed(2)} V'),
                    if (sample.temperatures.isNotEmpty)
                      detail(
                          'Temperaturi',
                          sample.temperatures
                              .map((t) => '${t.toStringAsFixed(1)} °C')
                              .join(' · ')),
                  ] else if (!loading)
                    const Text('Nu există încă o măsurătoare salvată.'),
                  const SizedBox(height: 12),
                  Text(target.kind == 'test'
                      ? 'Aceasta este o notificare de test, fără o alarmă reală.'
                      : current != null && fresh
                          ? 'Condiția este încă raportată de aplicație.'
                          : 'Starea bateriei se poate schimba după primirea notificării.'),
                  if (battery == null)
                    const Text(
                        'Bateria nu mai este în lista salvată. Notificarea rămâne o înregistrare a momentului respectiv.')
                  else ...[
                    if (widget.onViewBattery != null) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                          key: const Key('notification-view'),
                          onPressed: c.ready &&
                                  !c.busy &&
                                  !c.connecting &&
                                  !c.testingConnection &&
                                  !c.isolated &&
                                  !blocked &&
                                  !connecting &&
                                  !viewing
                              ? viewBattery
                              : null,
                          icon: const Icon(Icons.battery_std),
                          label:
                              Text(viewing ? 'Se deschide…' : 'Vezi bateria')),
                    ],
                    if (!fresh) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                          key: const Key('notification-connect'),
                          onPressed: c.ready &&
                                  !c.busy &&
                                  !c.connecting &&
                                  !c.testingConnection &&
                                  !c.isolated &&
                                  !blocked &&
                                  !connecting &&
                                  !viewing
                              ? connect
                              : null,
                          icon: const Icon(Icons.bluetooth_connected),
                          label: Text(connecting
                              ? 'Se conectează…'
                              : 'Conectează această baterie')),
                      TextButton(
                          onPressed: connecting || viewing
                              ? null
                              : () => showConnectionHelp(context,
                                  detail: selected ? c.error : '',
                                  deviceSettingsEnabled: !c.isolated,
                                  retry: blocked ? null : connect),
                          child: const Text('Ajutor conectare')),
                      if (blocked)
                        const Text(
                            'Închide modul Service înainte de a schimba bateria.'),
                    ],
                  ],
                  InformationGroup(title: 'Detalii tehnice', children: [
                    detail('Bluetooth', target.device),
                    detail('Tip alertă', target.kind)
                  ]),
                ]));
      });
}
