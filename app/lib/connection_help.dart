import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'branding.dart';
import 'product_ui.dart';
import 'widgets.dart';

String connectionHelpMessage(String detail) {
  final s = detail.toLowerCase();
  if (s.contains('camer') || s.contains('camera')) {
    return 'Camera nu poate fi folosită. Poți introduce MAC-ul manual.';
  }
  if (s.contains('nu a fost găsită') || s.contains('not found')) {
    return 'Bateria nu a fost găsită. Apropie telefonul și reîncearcă.';
  }
  if (s.contains('permisi') || s.contains('permission')) {
    return 'Verifică permisiunea pentru dispozitivele din apropiere.';
  }
  return 'Conectarea nu a reușit. Verifică Bluetooth și reîncearcă lângă baterie.';
}

Future<void> showConnectionHelp(BuildContext context,
    {String detail = '',
    bool deviceSettingsEnabled = false,
    Future<void> Function()? retry}) async {
  final again = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => ConnectionHelpPage(
              detail: detail,
              deviceSettingsEnabled: deviceSettingsEnabled,
              canRetry: retry != null)));
  if (again == true && context.mounted && retry != null) await retry();
}

class ConnectionHelpPage extends StatelessWidget {
  final String detail;
  final bool deviceSettingsEnabled, canRetry;
  const ConnectionHelpPage(
      {super.key,
      this.detail = '',
      this.deviceSettingsEnabled = false,
      this.canRetry = false});
  Future<void> settings(BuildContext context, String method) async {
    try {
      await const MethodChannel('ro.localbms/monitor')
          .invokeMethod<void>(method);
    } catch (_) {
      if (context.mounted) {
        showUserFailure(context,
            StateError('Setările telefonului nu au putut fi deschise.'),
            message:
                'Deschide setările telefonului și verifică Bluetooth și permisiunile aplicației.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: RonicAppBar(
          title: 'Ajutor pentru conectare',
          textScaler: MediaQuery.textScalerOf(context)),
      bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.all(RonicSpace.page),
          child: FilledButton(
              key: const Key('connection-help-close'),
              onPressed: () => Navigator.pop(context, canRetry),
              child: Text(canRetry ? 'Revino și reîncearcă' : 'Am înțeles'))),
      body: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
              key: const Key('connection-help-steps'),
              padding: const EdgeInsets.all(RonicSpace.page),
              children: [
                const Text('Urmează pașii în ordine, apoi reîncearcă.'),
                const SizedBox(height: 12),
                for (final step in const [
                  (
                    '1. Bluetooth și permisiuni',
                    'Activează Bluetooth și permite accesul aplicației la dispozitivele din apropiere. Pe telefoanele mai vechi, Android poate cere și locația pentru scanare.'
                  ),
                  (
                    '2. Apropie telefonul de baterie',
                    'Verifică dacă bateria este pornită. Încearcă scanarea lângă baterie, fără obstacole între ea și telefon.'
                  ),
                  (
                    '3. Închide cealaltă aplicație',
                    'Închide conexiunea din Xiaoxiang sau din altă aplicație care folosește bateria. Unele baterii acceptă un singur telefon conectat.'
                  ),
                  (
                    '4. QR sau MAC manual',
                    'Încadrează un singur cod QR al bateriei, cu lumină bună. Dacă eticheta nu poate fi citită, folosește MAC manual din scanner.'
                  ),
                  (
                    '5. Încearcă din nou',
                    'Repornește scanarea și alege bateria după numele sau MAC-ul ei. Dacă problema continuă, folosește Test conectare baterie din Asistență și exportă raportul.'
                  ),
                ])
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(step.$1,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 8),
                                Text(step.$2),
                              ]))),
                if (deviceSettingsEnabled && Platform.isAndroid) ...[
                  OutlinedButton.icon(
                      onPressed: () =>
                          settings(context, 'openBluetoothSettings'),
                      icon: const Icon(Icons.bluetooth),
                      label: const Text('Setări Bluetooth')),
                  const SizedBox(height: RonicSpace.small),
                  OutlinedButton.icon(
                      onPressed: () => settings(context, 'openAppSettings'),
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Permisiunile aplicației')),
                ],
                if (detail.isNotEmpty)
                  InformationGroup(title: 'Detalii tehnice', children: [
                    SelectableText(detail,
                        key: const PageStorageKey('connection-help-detail'))
                  ]),
              ])));
}
