import 'package:flutter/material.dart';
import 'branding.dart';
import 'mppt_controller.dart';
import 'mppt_settings.dart';
import 'palette.dart';

class MpptSettingsPage extends StatelessWidget {
  final MpptSession session;
  const MpptSettingsPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        final snapshot = session.settings;
        final supported = !session.device.autoDetect &&
            MpptSettingsProtocol.supports(session.device.family);
        return Scaffold(
            appBar: RonicAppBar(
                title: 'Parametri MPPT',
                textScaler: MediaQuery.textScalerOf(context)),
            body: ListView(padding: const EdgeInsets.all(20), children: [
              Text(session.device.name,
                  style: Theme.of(context).textTheme.titleLarge),
              Text(session.device.profileLabel),
              if (session.device.model != null)
                Text(session.device.model!.label),
              const SizedBox(height: 16),
              const Text(
                  'Parametrii sunt citiți la cerere. Această pagină nu modifică setările controlerului.'),
              if (supported) ...[
                const SizedBox(height: 16),
                Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                        onPressed: !session.canReadSettings
                            ? null
                            : () async {
                                try {
                                  await session.readSettings();
                                } catch (_) {
                                  // The session keeps the failure alongside the last valid read.
                                }
                              },
                        icon: const Icon(Icons.refresh),
                        label: const Text('Citește parametrii'))),
                if (!session.fresh)
                  const Text(
                      'Conectează MPPT-ul din panoul Energie pentru o citire nouă.'),
              ] else ...[
                const SizedBox(height: 16),
                Text(session.device.autoDetect
                    ? 'Conectează MPPT-ul pentru identificarea profilului.'
                    : 'Citirea parametrilor nu este încă disponibilă pentru acest profil.'),
              ],
              if (session.readingSettings) const LinearProgressIndicator(),
              if (session.settingsError.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(session.settingsError,
                        style: TextStyle(color: context.tones.warning))),
              if (snapshot != null) ...[
                const Divider(height: 32),
                Text(
                    'Ultima citire validă: ${snapshot.time.toLocal().toString().split('.').first}'),
                const Text('Parametrii nu se actualizează automat.'),
                const SizedBox(height: 12),
                for (final field in snapshot.fields)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(field.label,
                                style: TextStyle(color: context.tones.muted)),
                            SelectableText(field.value,
                                style: Theme.of(context).textTheme.titleMedium),
                          ])),
                if (snapshot.note.isNotEmpty) Text(snapshot.note),
              ],
            ]));
      });
}
