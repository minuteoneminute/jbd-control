import 'connection_view.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'alerts.dart';
import 'branding.dart';
import 'controller.dart';
import 'daily_statistics.dart';
import 'parameters.dart';
import 'service_intervention.dart';
import 'widgets.dart';
import 'reading_schedule.dart';
import 'battery_notifications.dart';
import 'product_ui.dart';

class AlertSettingsPage extends StatefulWidget {
  final BmsController c;
  final BatteryNotifications? notifications;
  const AlertSettingsPage({super.key, required this.c, this.notifications});
  @override
  State<AlertSettingsPage> createState() => _AlertSettingsPageState();
}

class _AlertSettingsPageState extends State<AlertSettingsPage>
    with WidgetsBindingObserver {
  late final String device;
  late bool enabled, fullCharge;
  late final TextEditingController soc,
      lowTemperature,
      temperature,
      delta,
      lost;
  bool saving = false;
  String error = '';
  late final BatteryNotifications notifications;
  late final String initialForm, batteryName;
  NotificationAccess? access;
  bool testing = false,
      openingSettings = false,
      leaving = false,
      asking = false;
  int accessRevision = 0;
  String notificationMessage = '';
  String get form => jsonEncode([
        enabled,
        fullCharge,
        soc.text,
        lowTemperature.text,
        temperature.text,
        delta.text,
        lost.text
      ]);
  bool get dirty => form != initialForm;
  void changed() {
    if (mounted) setState(() {});
  }

  Future<void> refreshAccess() async {
    final revision = ++accessRevision;
    try {
      final value = await notifications.access();
      if (mounted && revision == accessRevision) setState(() => access = value);
    } catch (_) {
      if (mounted && revision == accessRevision) {
        setState(() => access = NotificationAccess.unavailable);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !testing) {
      unawaited(refreshAccess());
    }
  }

  Future<void> testNotification() async {
    if (testing) return;
    setState(() {
      testing = true;
      notificationMessage = '';
    });
    ++accessRevision;
    try {
      final value = await notifications.access(request: true);
      if (!mounted) return;
      setState(() => access = value);
      if (value == NotificationAccess.allowed) {
        final posted = await notifications.test(device, batteryName);
        if (!mounted) return;
        setState(() {
          if (!posted) access = NotificationAccess.blocked;
          notificationMessage = posted
              ? 'Test trimis. Verifică notificările telefonului.'
              : 'Notificarea nu a fost trimisă. Verifică permisiunea din Android.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          notificationMessage = 'Testul nu a putut fi trimis. Reîncearcă.';
        });
      }
    } finally {
      if (mounted) setState(() => testing = false);
    }
  }

  Future<void> openNotificationSettings() async {
    if (openingSettings) return;
    setState(() => openingSettings = true);
    try {
      await notifications.openSettings();
    } catch (_) {
      if (mounted) {
        setState(() {
          notificationMessage =
              'Deschide setările telefonului → Aplicații → Ronic Smart Manager → Notificări.';
        });
      }
    } finally {
      if (mounted) setState(() => openingSettings = false);
    }
  }

  Future<void> requestLeave() async {
    if (saving || asking || leaving) return;
    asking = true;
    final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Modificări nesalvate'),
                content: const SingleChildScrollView(
                    child: Text(
                        'Ai modificat alertele. Vrei să le salvezi înainte să ieși?')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Continuă editarea')),
                  TextButton(
                      onPressed: () => Navigator.pop(context, 'discard'),
                      child: const Text('Renunță')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, 'save'),
                      child: const Text('Salvează')),
                ]));
    asking = false;
    if (!mounted) return;
    if (choice == 'save') {
      await save();
    } else if (choice == 'discard') {
      setState(() => leaving = true);
      Navigator.pop(context);
    }
  }

  @override
  void initState() {
    super.initState();
    device = widget.c.selected!.id;
    final s = widget.c.alertSettings;
    enabled = s.enabled;
    fullCharge = s.fullCharge;
    soc = TextEditingController(text: '${s.lowSoc}');
    lowTemperature = TextEditingController(text: '${s.lowTemperature}');
    temperature = TextEditingController(text: '${s.highTemperature}');
    delta = TextEditingController(text: '${s.cellDeltaMv}');
    lost = TextEditingController(text: '${s.lostSeconds}');
    batteryName = widget.c.selected!.name;
    initialForm = form;
    for (final field in [soc, lowTemperature, temperature, delta, lost]) {
      field.addListener(changed);
    }
    notifications = widget.notifications ??
        BatteryNotifications(simulated: widget.c.isolated || widget.c.demo);
    WidgetsBinding.instance.addObserver(this);
    unawaited(refreshAccess());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in [soc, lowTemperature, temperature, delta, lost]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = '';
    });
    try {
      if (device != widget.c.selected?.id) {
        throw StateError('Bateria selectată s-a schimbat.');
      }
      double number(TextEditingController c, double min, double max) {
        final v = double.tryParse(c.text.replaceAll(',', '.'));
        if (v == null || !v.isFinite || v < min || v > max) {
          throw ArgumentError('Introdu o valoare între $min și $max.');
        }
        return v;
      }

      await widget.c.setAlertSettings(AlertSettings(
          enabled: enabled,
          fullCharge: fullCharge,
          lowSoc: number(soc, 1, 99).round(),
          lowTemperature: number(lowTemperature, -40, 50),
          highTemperature: number(temperature, 0, 100),
          cellDeltaMv: number(delta, 10, 1000),
          lostSeconds: number(lost, 10, 300).round()));
      if (mounted) {
        setState(() => leaving = true);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: leaving || (!dirty && !saving),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && dirty) unawaited(requestLeave());
      },
      child: Scaffold(
          appBar: RonicAppBar(
              textScaler: MediaQuery.textScalerOf(context), title: 'Alerte'),
          bottomNavigationBar: Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: SafeArea(
                  top: false,
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (error.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Semantics(
                                      liveRegion: true,
                                      child: Text(error,
                                          style: TextStyle(
                                              color: context.tones.warning)))),
                            FilledButton(
                                onPressed: saving ? null : save,
                                child: Text(saving
                                    ? 'Se salvează…'
                                    : 'Salvează alertele')),
                          ])))),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Text(batteryName),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Notificări pentru această baterie'),
                value: enabled,
                onChanged: saving ? null : (v) => setState(() => enabled = v)),
            const Text(
                'Primești notificări cât timp monitorizezi bateria. Cu ecranul închis, activează „Monitorizare în fundal” din Setări aplicație.'),
            const SizedBox(height: 20),
            ActionGroup(children: [
              ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Notificări pe telefon'),
                  subtitle: Text(switch (access) {
                    NotificationAccess.allowed => 'Permise în Android',
                    NotificationAccess.blocked => 'Blocate în Android',
                    NotificationAccess.simulated =>
                      'Testul pe telefon este disponibil în afara modului demo.',
                    NotificationAccess.unavailable =>
                      'Verificarea notificărilor nu este disponibilă.',
                    null => 'Se verifică permisiunea…',
                  })),
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                            key: const Key('test-notification'),
                            onPressed: testing ||
                                    saving ||
                                    access == null ||
                                    access == NotificationAccess.simulated ||
                                    access == NotificationAccess.unavailable
                                ? null
                                : testNotification,
                            icon: const Icon(Icons.notification_add_outlined),
                            label: Text(testing
                                ? 'Se trimite testul…'
                                : 'Testează notificarea')),
                        if (access == NotificationAccess.blocked)
                          TextButton(
                              onPressed: openingSettings
                                  ? null
                                  : openNotificationSettings,
                              child: const Text('Deschide setările Android')),
                        if (notificationMessage.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(notificationMessage)),
                      ])),
            ]),
            const SizedBox(height: 20),
            CheckboxListTile(
                key: const Key('alert-full-charge'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Baterie încărcată la 100%'),
                subtitle:
                    const Text('O notificare când bateria ajunge la 100%.'),
                value: fullCharge,
                onChanged: saving
                    ? null
                    : (v) => setState(() => fullCharge = v ?? false)),
            const SizedBox(height: 20),
            TextField(
                key: const Key('alert-low-soc'),
                controller: soc,
                enabled: !saving,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Procent minim la descărcare',
                    suffixText: '%',
                    helperText: 'Numai în descărcare. Implicit: 20%.',
                    helperMaxLines: 3)),
            const SizedBox(height: 16),
            TextField(
                key: const Key('alert-low-temperature'),
                controller: lowTemperature,
                enabled: !saving,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: const InputDecoration(
                    labelText: 'Temperatură scăzută',
                    suffixText: '°C',
                    helperText: 'Implicit: 5 °C. Interval: −40…50 °C.',
                    helperMaxLines: 3)),
            const SizedBox(height: 20),
            section('Alte alerte'),
            const SizedBox(height: 16),
            for (final f in [
              (temperature, 'Temperatură ridicată (°C) · 0–100'),
              (delta, 'Diferență celule (mV) · 10–1000'),
              (lost, 'Lipsă citiri (secunde) · 10–300')
            ])
              Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: TextField(
                      controller: f.$1,
                      enabled: !saving,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: f.$2))),
            const Align(
                alignment: Alignment.centerRight,
                child: ContextHelpButton(
                    title: 'Cum funcționează alertele',
                    text:
                        'Notificările necesită monitorizarea bateriei. Cu ecranul închis, activează monitorizarea în fundal. Pragul de procent se aplică la sau sub valoarea aleasă, numai în descărcare. Pentru temperatura scăzută se folosește cel mai rece senzor BMS. Condițiile de procent, temperatură și diferență între celule trebuie să persiste 5 secunde. Se trimite o notificare pe episod, cu minimum 10 minute între episoade. Temperatura scăzută se rearmează la 2 °C peste prag; procentul la 3 puncte peste prag. Începerea încărcării închide alerta de procent. Alerta de 100% se aplică în încărcare sau repaus și se rearmează când nivelul scade la 97%. Pentru lipsa citirilor se așteaptă și intervalul de citire plus o marjă. Deconectarea manuală oprește alertele de conexiune.')),
          ])));
}

class DailyStatisticsPage extends StatelessWidget {
  final BmsController c;
  const DailyStatisticsPage({super.key, required this.c});
  @override
  Widget build(BuildContext context) {
    final id = c.selected!.id;
    return Scaffold(
        appBar: RonicAppBar(
            textScaler: MediaQuery.textScalerOf(context),
            title: 'Statistici zilnice'),
        body: FutureBuilder(
            future: c.store.samples(id, limit: 100000),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('${snapshot.error}'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final days = DailyStatistics.calculate(snapshot.data!);
              return ListView(padding: const EdgeInsets.all(20), children: [
                Text(c.selected?.name ?? id,
                    style: const TextStyle(fontSize: 17)),
                const SizedBox(height: 12),
                Text(
                    'Estimări din citiri consecutive, cu maximum ${ReadingSchedule.historyMaxGap.inSeconds} s între ele. Curentul pozitiv înseamnă încărcare. Pauzele mai lungi sunt excluse. Timpul acoperit arată cât din zi a fost observat, fără a garanta precizia contorului BMS.'),
                if (days.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Nu există măsurători salvate.')),
                for (final d in days)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${d.day.day.toString().padLeft(2, '0')}.${d.day.month.toString().padLeft(2, '0')}.${d.day.year}',
                                    style: const TextStyle(fontSize: 17)),
                                const SizedBox(height: 10),
                                Text(
                                    'Încărcare: ${d.chargeWh.toStringAsFixed(1)} Wh · ${d.chargeAh.toStringAsFixed(2)} Ah'),
                                Text(
                                    'Descărcare: ${d.dischargeWh.toStringAsFixed(1)} Wh · ${d.dischargeAh.toStringAsFixed(2)} Ah'),
                                Text(
                                    'Timp acoperit: ${(d.coveredSeconds / 3600).toStringAsFixed(2)} ore · ${d.samples} citiri'),
                                Text(
                                    'Tensiune: ${d.minVoltage?.toStringAsFixed(2)}–${d.maxVoltage?.toStringAsFixed(2)} V'),
                                if (d.minTemperature != null)
                                  Text(
                                      'Temperaturi: ${d.minTemperature!.toStringAsFixed(1)}–${d.maxTemperature!.toStringAsFixed(1)} °C'),
                                if (d.minCell != null)
                                  Text(
                                      'Celule: ${d.minCell!.toStringAsFixed(3)}–${d.maxCell!.toStringAsFixed(3)} V'),
                              ]))),
              ]);
            }));
  }
}

class InterventionsPage extends StatelessWidget {
  final BmsController c;
  const InterventionsPage({super.key, required this.c});
  static String status(ServiceIntervention r) => switch (r.status) {
        'verified' => 'Confirmată prin recitire',
        'failed' => 'Nereușită',
        'uncertain' => 'Scriere neconfirmată',
        _ => 'Începută; rezultat neconfirmat'
      };
  Future<void> export(List<ServiceIntervention> records) async {
    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/ronic_service_${DateTime.now().millisecondsSinceEpoch}.json');
    await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          'application': appName,
          'interventions': records.map((r) => r.toJson()).toList()
        }),
        flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'Fișe Service RONIC');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: RonicAppBar(
          textScaler: MediaQuery.textScalerOf(context),
          title: 'Fișe de intervenție'),
      body: FutureBuilder(
          future: c.store.interventions(c.selected!.id),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('${snapshot.error}'));
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final records = snapshot.data!;
            return ListView(padding: const EdgeInsets.all(20), children: [
              const Text(
                  'Fișele păstrează modificările V12 efectuate de această versiune a aplicației. Nu reprezintă un audit al altor aplicații. Sunt afișate ultimele 500 de fișe ale bateriei.'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                  onPressed: records.isEmpty
                      ? null
                      : () async {
                          try {
                            await export(records);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text('$e')));
                            }
                          }
                        },
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Exportă fișele JSON')),
              if (records.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Nicio intervenție înregistrată.')),
              for (final r in records)
                Card(
                    child: ExpansionTile(
                        title: Text(r.reason),
                        subtitle: Text('${dateTime(r.started)}\n${status(r)}'),
                        childrenPadding: const EdgeInsets.all(16),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text('${r.model} · firmware ${r.firmware}\n${r.device}'),
                      if (r.restoredSnapshotTime != null)
                        Text(
                            'Restaurare copie #${r.restoredSnapshotId} · ${dateTime(r.restoredSnapshotTime!)}'),
                      const SizedBox(height: 10),
                      Text(r.result.isEmpty
                          ? 'Aplicația nu a salvat o confirmare finală. Recitește configurația BMS.'
                          : r.result),
                      const SizedBox(height: 10),
                      const Text('Înainte → cerut → recitit'),
                      for (final p in parameters
                          .where((p) => r.before[p.id] != r.requested[p.id]))
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                                '${p.label}\n${r.formatWord(p.id, r.before[p.id])} → ${r.formatWord(p.id, r.requested[p.id])} → ${r.formatWord(p.id, r.actual?[p.id])}')),
                    ])),
            ]);
          }));
}
