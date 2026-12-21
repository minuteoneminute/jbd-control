import 'branding.dart';
import 'package:flutter/material.dart';
import 'updates.dart';
import 'widgets.dart';
import 'platform_support.dart';

class UpdateCard extends StatelessWidget {
  final AppUpdater updater;
  const UpdateCard({super.key, required this.updater});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: updater,
      builder: (context, _) => !updater.supported
          ? Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(PlatformSupport.ios
                      ? '$appName ${updater.installedName}\nActualizările iOS vor fi distribuite prin TestFlight sau App Store.'
                      : 'Actualizările din aplicație sunt disponibile pe Android.')))
          : Card(
              margin: const EdgeInsets.only(top: 12),
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$appName ${updater.installedName}',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600)),
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Verifică automat actualizările'),
                            subtitle: const Text(
                                'GitHub Releases, cel mult o dată la 8 ore'),
                            value: updater.automatic,
                            onChanged: updater.setAutomatic),
                        if (updater.status.isNotEmpty)
                          Text(updater.status,
                              style: TextStyle(
                                  color: context.tones.muted, fontSize: 12)),
                        if (updater.error.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(updater.error,
                                  style: TextStyle(
                                      color: context.tones.warning,
                                      fontSize: 12))),
                        if (updater.available)
                          Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                  'Versiune nouă: ${updater.release!.name}\n${updater.release!.notes}',
                                  style: const TextStyle(fontSize: 12))),
                        if (updater.downloading)
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: LinearProgressIndicator(
                                  value: updater.progress)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          OutlinedButton.icon(
                              onPressed: updater.checking || updater.downloading
                                  ? null
                                  : () => updater.check(force: true),
                              icon: const Icon(Icons.refresh),
                              label: Text(updater.checking
                                  ? 'Verific…'
                                  : 'Verifică acum')),
                          if (updater.available && !updater.downloading)
                            FilledButton.icon(
                                onPressed: () async {
                                  try {
                                    if (!updater.downloaded) {
                                      await updater.download();
                                    }
                                    if (updater.downloaded) {
                                      await updater.install();
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                              SnackBar(content: Text('$e')));
                                    }
                                  }
                                },
                                icon: const Icon(Icons.system_update),
                                label: Text(updater.downloaded
                                    ? 'Instalează'
                                    : 'Actualizează')),
                          if (updater.downloading)
                            TextButton(
                                onPressed: updater.cancel,
                                child: const Text('Anulează descărcarea')),
                        ]),
                        const SizedBox(height: 8),
                        Text(
                            'Android îți cere confirmarea instalării. Actualizarea repornește aplicația și întrerupe temporar monitorizarea.',
                            style: TextStyle(
                                color: context.tones.muted, fontSize: 11)),
                      ])),
            ));
}
