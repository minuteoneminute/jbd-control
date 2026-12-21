import 'package:flutter/material.dart';
import 'branding.dart';
import 'remote_monitor.dart';
import 'widgets.dart';
import 'battery_time_panel.dart';
import 'platform_support.dart';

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
          body: ListView(padding: const EdgeInsets.all(20), children: [
            const Text(
                'Un telefon gateway rămâne lângă baterii și publică citirile pe serverul tău. Pe telefonul de vizualizare ai acces la starea lor prin internet.'),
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
              section('Acest telefon este gateway'),
              const Text(
                  'Se publică doar bateriile bifate în Panou baterii. Păstrează Bluetooth și internetul active și pornește monitorizarea în fundal din panou.'),
              Text(
                  'Ultima publicare: ${monitor.lastPublished == null ? "încă nu există" : dateTime(monitor.lastPublished!)}'),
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
                  'Vizualizare fără comenzi de scriere. Dacă gateway-ul sau internetul se oprește, citirile rămân afișate ca neactuale.',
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
                        subtitle: Text(
                            '${b.gateway} · ${monitor.recent && b.fresh ? "Citire recentă" : "Date neactuale"}\n${b.id}'),
                        childrenPadding: const EdgeInsets.all(16),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          'Model: ${b.model.isEmpty ? "necomunicat" : b.model}'),
                      if (b.sample != null) ...[
                        Text(
                            '${b.sample!.soc}% · ${b.sample!.voltage.toStringAsFixed(2)} V · ${b.sample!.current.toStringAsFixed(2)} A',
                            style: const TextStyle(fontSize: 20)),
                        Text('Măsurat: ${dateTime(b.sample!.time.toLocal())}'),
                        const SizedBox(height: 12),
                        BatteryTimePanel(
                            sample: b.sample!,
                            fresh: monitor.recent && b.fresh,
                            average: monitor.currentAverageFor(b)),
                        const SizedBox(height: 12),
                        Text(
                            'Firmware: ${b.sample!.firmware} · ${b.sample!.cellCount} celule'),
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
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: RonicAppBar(
          textScaler: MediaQuery.textScalerOf(context),
          title: 'Conexiune la distanță'),
      bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
              padding: const EdgeInsets.all(20),
              child: FilledButton(
                  onPressed: saving ? null : save,
                  child: Text(
                      saving ? 'Se salvează…' : 'Salvează configurația')))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text(
            'Este necesar un server RONIC instalat pentru tine. Folosește cheia de publicare doar pe telefonul rămas lângă baterii și cheia de vizualizare pe celelalte telefoane. Aceste chei sunt separate de parola Service.'),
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
            title: const Text('Publică de pe acest telefon (gateway)'),
            value: publish,
            subtitle: PlatformSupport.androidMonitoring
                ? null
                : const Text(
                    'Leagă bateriile la un gateway Android; iPhone-ul poate vizualiza datele.'),
            onChanged: saving || !PlatformSupport.androidMonitoring
                ? null
                : (v) => setState(() => publish = v)),
        if (publish) ...[
          const Text(
              'La salvare autorizezi trimiterea, la aproximativ 15 secunde, a numelor, adreselor Bluetooth și citirilor bateriilor bifate în Panou baterii. Nu se trimit parola Service sau comenzile BMS.'),
          const SizedBox(height: 12),
          TextField(
              controller: gateway,
              enabled: !saving,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'ID gateway')),
          const SizedBox(height: 12),
          TextField(
              controller: writer,
              enabled: !saving,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration:
                  const InputDecoration(labelText: 'Cheie de publicare')),
        ],
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vizualizează bateriile de pe server'),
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
              child:
                  Text(error, style: TextStyle(color: context.tones.warning))),
      ]));
}
