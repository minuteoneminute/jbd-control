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
                title: 'Setări controler',
                textScaler: MediaQuery.textScalerOf(context)),
            body: SafeArea(
                child: DefaultTextStyle.merge(
                    style: const TextStyle(
                        fontSize: RonicType.caption, height: 1.35),
                    child:
                        ListView(padding: const EdgeInsets.all(16), children: [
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
                                label: const Text('Citește setările'))),
                        if (!session.canReadSettings &&
                            !session.readingSettings)
                          Text(!session.connected
                              ? 'Conectează controlerul pentru a citi setările.'
                              : !session.fresh
                                  ? 'Așteaptă o citire recentă a controlerului.'
                                  : session.busy
                                      ? 'Așteaptă finalizarea operației curente.'
                                      : 'Acest controler nu permite citirea setărilor prin conexiunea curentă.'),
                      ] else ...[
                        const SizedBox(height: 16),
                        Text(session.device.autoDetect
                            ? 'Conectează controlerul pentru a vedea setările.'
                            : 'Setările nu sunt disponibile pentru acest dispozitiv.'),
                      ],
                      if (session.readingSettings)
                        const LinearProgressIndicator(),
                      if (session.settingsError.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                                'Setările nu pot fi citite acum. Reîncearcă.',
                                style:
                                    TextStyle(color: context.tones.warning))),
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
                                        style: TextStyle(
                                            color: context.tones.muted)),
                                    SelectableText(field.value,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                  ])),
                        if (snapshot.note.isNotEmpty) Text(snapshot.note),
                      ],
                    ]))));
      });
}
