import 'dart:async';
import 'package:flutter/material.dart';
import 'service_access.dart';
import 'widgets.dart';
import 'branding.dart';

class ServicePage extends StatefulWidget {
  final ServiceAccess service;
  const ServicePage({super.key, required this.service});
  @override
  State<ServicePage> createState() => _ServicePageState();
}

class _ServicePageState extends State<ServicePage> {
  final current = TextEditingController(),
      next = TextEditingController(),
      repeat = TextEditingController();
  bool changing = false;
  String error = '';
  ServiceAccess get service => widget.service;
  @override
  void initState() {
    super.initState();
    unawaited(service.initialize());
  }

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() => error = '');
    try {
      final creating = !service.configured;
      if ((creating || changing) && next.text != repeat.text) {
        throw ArgumentError('Parolele noi nu coincid.');
      }
      await service.authenticate(creating ? next.text : current.text,
          newPassword: changing ? next.text : null);
      current.clear();
      next.clear();
      repeat.clear();
      if (mounted) setState(() => changing = false);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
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
        animation: service,
        builder: (context, _) => PopScope(
            canPop: !service.working,
            child: Scaffold(
              appBar: RonicAppBar(
                  title: 'Mod Service',
                  automaticallyImplyLeading: !service.working),
              body: SafeArea(
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                const Notice(
                    icon: Icons.lock_outline,
                    color: mint,
                    text:
                        'Parola protejează modificarea și restaurarea parametrilor în această aplicație. Este diferită de parola Bluetooth a BMS-ului.'),
                const SizedBox(height: 16),
                if (!service.ready) ...[
                  Text(service.error.isEmpty
                      ? 'Pregătesc modul Service…'
                      : service.error),
                  TextButton(
                      onPressed: service.initialize,
                      child: const Text('Reîncearcă')),
                ] else if (service.unlocked && !changing) ...[
                  const Text('Mod Service deblocat',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  const Text(
                      'Sesiunea durează cel mult 15 minute și se blochează când aplicația trece în fundal. Copiile configurației rămân salvate pe telefon.'),
                  const SizedBox(height: 20),
                  FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Continuă')),
                  OutlinedButton(
                      onPressed: service.lock,
                      child: const Text('Blochează modul Service')),
                  TextButton(
                      onPressed: () => setState(() => changing = true),
                      child: const Text('Schimbă parola')),
                ] else ...[
                  Text(
                      !service.configured
                          ? 'Alege parola Service'
                          : changing
                              ? 'Schimbă parola Service'
                              : 'Deblochează modul Service',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w600)),
                  if (service.configured) field(current, 'Parola curentă'),
                  if (!service.configured || changing) ...[
                    field(next, 'Parolă nouă · minimum 8 caractere'),
                    field(repeat, 'Repetă parola nouă'),
                  ],
                  if (error.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(error,
                            style:
                                const TextStyle(color: Colors.orangeAccent))),
                  const SizedBox(height: 20),
                  FilledButton(
                      onPressed: service.working ? null : submit,
                      child: Text(service.working
                          ? 'Verific…'
                          : !service.configured
                              ? 'Salvează parola și deblochează'
                              : changing
                                  ? 'Salvează parola nouă'
                                  : 'Deblochează')),
                ],
              ])),
            )),
      );
}
