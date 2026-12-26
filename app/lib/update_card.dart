import 'branding.dart';
import 'package:flutter/material.dart';
import 'updates.dart';
import 'widgets.dart';
import 'connection_view.dart';
import 'product_ui.dart';

class UpdateCard extends StatelessWidget {
  final AppUpdater updater;
  const UpdateCard({super.key, required this.updater});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: updater,
      builder: (context, _) => Card(
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$appName ${updater.installedName}',
                          style: const TextStyle(
                              fontSize: RonicType.body,
                              fontWeight: FontWeight.w700)),
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Verifică automat actualizările'),
                          subtitle: const Text('Verificare la fiecare 8 ore'),
                          value: updater.automatic,
                          onChanged: updater.setAutomatic),
                      if (updater.status.isNotEmpty)
                        Text(updater.status,
                            style: TextStyle(
                                color: context.tones.muted,
                                fontSize: RonicType.caption)),
                      if (updater.error.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Notice(
                                      icon: Icons.error_outline,
                                      text: updateErrorMessage(updater.error),
                                      color: context.tones.error),
                                  TextButton(
                                      onPressed: () => showDiagnosticDetails(
                                          context, updater.error),
                                      child: const Text('Detalii tehnice')),
                                ])),
                      if (updater.available)
                        Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                                'Versiune nouă: ${updater.release!.name}\n${updater.release!.notes}',
                                style: const TextStyle(
                                    fontSize: RonicType.caption))),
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
                                ? 'Se verifică…'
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
                                    showUserFailure(context, e,
                                        message:
                                            'Instalarea nu a pornit. Încearcă din nou.');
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
                              color: context.tones.muted,
                              fontSize: RonicType.caption)),
                    ])),
          ));
}
