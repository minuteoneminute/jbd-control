import 'connection_view.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'service_access.dart';
import 'controller.dart';
import 'parameter_page.dart';
import 'widgets.dart';
import 'branding.dart';

class ServicePage extends StatefulWidget {
  final BmsController c;
  final bool changePassword;
  const ServicePage({super.key, required this.c, this.changePassword = false});
  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  final current = TextEditingController(),
      next = TextEditingController(),
      repeat = TextEditingController();
  bool loading = false, parametersReady = false;
  late final String? batteryId;
  String error = '';
  BmsController get c => widget.c;
  ServiceAccess get service => c.service;
  bool get changing => widget.changePassword;
  @override
  void initState() {
    super.initState();
    batteryId = c.selected?.id;
    unawaited(prepare());
  }

  Future<void> prepare() async {
    await service.initialize();
    if (mounted && service.unlocked && !changing) await loadParameters();
  }

  Future<void> loadParameters() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = '';
      parametersReady = false;
    });
    try {
      if (batteryId == null || c.selected?.id != batteryId) {
        throw StateError(
            'Bateria selectată s-a schimbat. Redeschide modul Service.');
      }
      if (!c.canControl) {
        throw StateError(c.controlUnavailableReason ??
            'Conectează bateria pentru a citi parametrii.');
      }
      await c.readParameters();
      if (c.selected?.id != batteryId) {
        throw StateError(
            'Bateria selectată s-a schimbat. Redeschide modul Service.');
      }
      if (mounted) setState(() => parametersReady = true);
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void lock() {
    setState(() => parametersReady = false);
    service.lock();
  }

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      error = '';
      parametersReady = false;
    });
    try {
      if (changing && next.text != repeat.text) {
        throw ArgumentError('Parolele noi nu coincid.');
      }
      await service.authenticate(current.text,
          newPassword: changing ? next.text : null);
      if (!mounted) return;
      current.clear();
      next.clear();
      repeat.clear();
      FocusScope.of(context).unfocus();
      if (changing) {
        Navigator.pop(context);
      } else {
        await loadParameters();
      }
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    }
  }

  Widget field(TextEditingController controller, String label) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TextField(
          controller: controller,
          enabled: !service.working,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: label)));
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([c, service]),
        builder: (context, _) {
          if (service.unlocked && !changing && parametersReady) {
            return ParameterPage(
                c: c,
                serviceMode: true,
                onLock: lock,
                onChangePassword: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) =>
                            ServicePage(c: c, changePassword: true))));
          }
          return PopScope(
              canPop: !service.working,
              child: Scaffold(
                appBar: RonicAppBar(
                    textScaler: MediaQuery.textScalerOf(context),
                    title: changing ? 'Schimbă parola Service' : 'Mod Service',
                    automaticallyImplyLeading: !service.working),
                body: SafeArea(
                    child: ListView(
                        padding: const EdgeInsets.all(RonicSpace.page),
                        children: [
                      Notice(
                          icon: Icons.lock_outline,
                          color: context.tones.accentGreen,
                          text:
                              'Parola este necesară pentru modificarea parametrilor și revenirea la valorile salvate. Este diferită de parola Bluetooth a bateriei.'),
                      const SizedBox(height: 16),
                      if (!service.ready) ...[
                        Text(service.error.isEmpty
                            ? 'Pregătesc modul Service…'
                            : service.error),
                        TextButton(
                            onPressed: service.initialize,
                            child: const Text('Reîncearcă')),
                      ] else if (service.unlocked && !changing) ...[
                        Text(
                            c.selected?.id == batteryId
                                ? c.selected?.name ?? 'Baterie'
                                : 'Bateria selectată s-a schimbat',
                            style: const TextStyle(
                                fontSize: RonicType.section,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        if (loading) ...[
                          const LinearProgressIndicator(),
                          const SizedBox(height: 12),
                          const Text('Citesc parametrii bateriei…'),
                        ] else ...[
                          Text(error.isNotEmpty
                              ? error
                              : 'Conectează bateria pentru a citi parametrii.'),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                              onPressed:
                                  c.canControl && c.selected?.id == batteryId
                                      ? loadParameters
                                      : null,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Recitește parametrii')),
                        ],
                        const SizedBox(height: 20),
                        OutlinedButton(
                            onPressed: lock,
                            child: const Text('Blochează modul Service')),
                      ] else ...[
                        Text(
                            changing
                                ? 'Schimbă parola Service'
                                : 'Deblochează modul Service',
                            style: const TextStyle(
                                fontSize: RonicType.section,
                                fontWeight: FontWeight.w700)),
                        field(current, 'Parola Service'),
                        if (changing) ...[
                          field(next, 'Parolă nouă · minimum 6 caractere'),
                          field(repeat, 'Repetă parola nouă'),
                        ],
                        if (error.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: Text(error,
                                  style:
                                      TextStyle(color: context.tones.error))),
                        const SizedBox(height: 20),
                        FilledButton(
                            onPressed: service.working ? null : submit,
                            child: Text(service.working
                                ? 'Se verifică…'
                                : changing
                                    ? 'Salvează parola nouă'
                                    : 'Deblochează')),
                      ],
                    ])),
              ));
        },
      );
}
