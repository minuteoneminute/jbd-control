import 'package:flutter/material.dart';
import 'branding.dart';
import 'remote_monitor.dart';
import 'widgets.dart';
import 'battery_time_panel.dart';
import 'connection_view.dart';
import 'product_ui.dart';

class RemotePage extends StatelessWidget {
  final RemoteMonitor monitor;
  const RemotePage({super.key, required this.monitor});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: monitor,
      builder: (context, _) => Scaffold(
          appBar: RonicAppBar(
              textScaler: MediaQuery.textScalerOf(context),
              title: 'Monitorizare la distanță'),
          body: ListView(
              padding: const EdgeInsets.all(RonicSpace.page),
              children: [
                const Text(
                    'Lasă un telefon conectat la internet lângă baterii. Vei putea urmări starea lor de pe alt telefon.'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: !monitor.ready || monitor.working
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    RemoteSettingsPage(monitor: monitor))),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Configurează conexiunea')),
                if (monitor.settings.publish) ...[
                  const SizedBox(height: 16),
                  section('Telefon de monitorizare'),
                  const Text(
                      'Se trimit doar datele bateriilor bifate în Panou baterii. Păstrează Bluetooth și internetul active și pornește monitorizarea în fundal din panou.'),
                  Text(
                      'Ultima trimitere: ${monitor.lastPublished == null ? "încă nu există" : dateTime(monitor.lastPublished!)}'),
                ],
                if (monitor.error.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(monitor.error,
                          style: TextStyle(color: context.tones.warning))),
                if (monitor.settings.view) ...[
                  const SizedBox(height: 20),
                  section('Baterii de pe server'),
                  Text(
                      'Ultima actualizare: ${monitor.lastRead == null ? "încă nu există" : dateTime(monitor.lastRead!)}'),
                  Text(
                      'Poți urmări bateriile de la distanță. Dacă telefonul de monitorizare pierde conexiunea, vei vedea ultimele date disponibile.',
                      style: TextStyle(color: context.tones.muted)),
                  if (monitor.batteries.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                            'Nu există încă baterii publicate pentru această cheie.')),
                  for (final b in monitor.batteries)
                    Card(
                        child: ExpansionTile(
                            title: Text(b.name),
                            subtitle: Text(monitor.recent && b.fresh
                                ? 'Date actualizate'
                                : 'Datele nu sunt actualizate'),
                            childrenPadding: const EdgeInsets.all(16),
                            expandedCrossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                          if (b.sample != null) ...[
                            Text(
                                '${b.sample!.soc}% · ${b.sample!.voltage.toStringAsFixed(2)} V · ${b.sample!.current.toStringAsFixed(2)} A',
                                style: const TextStyle(
                                    fontSize: RonicType.section)),
                            Text(
                                'Măsurat: ${dateTime(b.sample!.time.toLocal())}'),
                            const SizedBox(height: 12),
                            BatteryTimePanel(
                                sample: b.sample!,
                                fresh: monitor.recent && b.fresh,
                                average: monitor.currentAverageFor(b)),
                            const SizedBox(height: 12),
                            Text('${b.sample!.cellCount} celule'),
                            Text(b.sample!.alarms.isEmpty
                                ? 'Fără protecții active în ultima citire.'
                                : b.sample!.alarms.join('\n')),
                            Text(
                                'Temperaturi: ${b.sample!.temperatures.map((t) => '${t.toStringAsFixed(1)} °C').join(' · ')}'),
                            const SizedBox(height: 10),
                            Wrap(spacing: 12, runSpacing: 8, children: [
                              for (var i = 0; i < b.sample!.cells.length; i++)
                                Text(
                                    'C${i + 1}: ${b.sample!.cells[i].toStringAsFixed(3)} V')
                            ]),
                          ] else
                            const Text('Nu există încă o măsurătoare.'),
                          ExpansionTile(
                              title: const Text('Detalii tehnice'),
                              children: [
                                detail('Telefon', b.gateway),
                                detail('Adresă Bluetooth', b.id),
                                detail('Model',
                                    b.model.isEmpty ? 'Neraportat' : b.model),
                                if (b.sample != null)
                                  detail('Firmware', b.sample!.firmware),
                              ]),
                        ])),
                ],
                if (monitor.settings.view || monitor.settings.publish)
                  OutlinedButton.icon(
                      onPressed: monitor.working ? null : monitor.sync,
                      icon: monitor.working
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.sync),
                      label: const Text('Actualizează acum')),
              ])));
}

class RemoteSettingsPage extends StatefulWidget {
  final RemoteMonitor monitor;
  const RemoteSettingsPage({super.key, required this.monitor});
  @override
  State<RemoteSettingsPage> createState() => _RemoteSettingsPageState();
}

class _RemoteSettingsPageState extends State<RemoteSettingsPage> {
  late final TextEditingController endpoint, gateway, writer, viewer;
  late bool publish, view;
  bool saving = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    final s = widget.monitor.settings;
    endpoint = TextEditingController(text: s.endpoint);
    gateway = TextEditingController(text: s.gateway);
    writer = TextEditingController(text: s.writerToken);
    viewer = TextEditingController(text: s.viewerToken);
    publish = s.publish;
    view = s.view;
  }

  @override
  void dispose() {
    for (final c in [endpoint, gateway, writer, viewer]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await widget.monitor.save(RemoteSettings(
          endpoint: endpoint.text.trim(),
          gateway: gateway.text.trim(),
          writerToken: writer.text.trim(),
          viewerToken: viewer.text.trim(),
          publish: publish,
          view: view));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = remoteSettingsMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: RonicAppBar(
          textScaler: MediaQuery.textScalerOf(context),
          title: 'Conexiune la distanță',
          actions: const [
            ContextHelpButton(
                title: 'Despre monitorizarea la distanță',
                text:
                    'Ai nevoie de un serviciu RONIC configurat pentru tine și de un telefon conectat la internet lângă baterii. Cheile de acces sunt separate de parola Service. Bateriile pot fi urmărite de la distanță, dar nu pot fi controlate.')
          ]),
      bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
              padding: const EdgeInsets.all(RonicSpace.page),
              child: FilledButton(
                  onPressed: saving ? null : save,
                  child: Text(
                      saving ? 'Se salvează…' : 'Salvează configurația')))),
      body: ListView(padding: const EdgeInsets.all(RonicSpace.page), children: [
        const Text(
            'Introdu datele serviciului de monitorizare RONIC. Folosește cheia de trimitere pe telefonul de lângă baterii și cheia de vizualizare pe celelalte telefoane.'),
        const SizedBox(height: 20),
        TextField(
            controller: endpoint,
            enabled: !saving,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
                labelText: 'Adresă server HTTPS',
                hintText: 'https://monitor.exemplu.ro')),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Folosește telefonul pentru monitorizare'),
            value: publish,
            onChanged: saving ? null : (v) => setState(() => publish = v)),
        if (publish) ...[
          const Text(
              'La salvare permiți trimiterea, aproximativ la fiecare 15 secunde, a numelor, adreselor Bluetooth și măsurătorilor bateriilor selectate în Panou baterii. Parola Service nu este trimisă. Bateriile nu pot fi controlate de la distanță.'),
          const SizedBox(height: 12),
          TextField(
              controller: gateway,
              enabled: !saving,
              autocorrect: false,
              decoration: const InputDecoration(
                  labelText: 'Identificator telefon',
                  helperText:
                      'Litere, cifre, cratimă sau _; maximum 80 de caractere.')),
          const SizedBox(height: 12),
          TextField(
              controller: writer,
              enabled: !saving,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration:
                  const InputDecoration(labelText: 'Cheie de trimitere')),
        ],
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vezi bateriile de la distanță'),
            value: view,
            onChanged: saving ? null : (v) => setState(() => view = v)),
        if (view)
          TextField(
              controller: viewer,
              enabled: !saving,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration:
                  const InputDecoration(labelText: 'Cheie de vizualizare')),
        if (error.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(error, style: TextStyle(color: context.tones.error))),
      ]));
}
