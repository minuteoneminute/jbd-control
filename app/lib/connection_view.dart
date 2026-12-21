import 'package:flutter/material.dart';
import 'controller.dart';
import 'widgets.dart';

String readingAge(DateTime time, DateTime now) {
  final seconds = now.difference(time).inSeconds.clamp(0, 1 << 32);
  if (seconds == 0) return 'chiar acum';
  if (seconds < 60) {
    return 'acum $seconds ${seconds == 1 ? "secundă" : "secunde"}';
  }
  if (seconds < 3600) return 'acum ${seconds ~/ 60} min';
  if (seconds < 86400) return 'acum ${seconds ~/ 3600} h';
  return dateTime(time);
}

String connectionCaption(
    {required bool hasBattery,
    required bool connected,
    required bool connecting,
    required bool reconnecting,
    required bool fresh,
    required DateTime? measuredAt,
    required DateTime now,
    bool demo = false}) {
  if (!hasBattery) return 'Alege bateria';
  if (reconnecting) return 'Reconectare…';
  if (connecting) return 'Se conectează…';
  final age = measuredAt == null ? null : readingAge(measuredAt, now);
  if (connected && fresh && age != null) {
    return '${demo ? "Demo" : "Conectat"} · actualizat $age';
  }
  if (connected) {
    return age == null
        ? 'Conectat · aștept citirea'
        : 'Conectat · ultima citire $age';
  }
  return age == null ? 'Deconectat' : 'Deconectat · ultima citire $age';
}

String friendlyBmsError(String detail, {required bool connected}) {
  final text = detail.toLowerCase();
  if (text.contains('permisi') || text.contains('permission')) {
    return 'Verifică permisiunile Bluetooth ale aplicației.';
  }
  if (text.contains('nu este disponibil')) {
    return 'Bluetooth nu este disponibil.';
  }
  if (text.contains('timeout') ||
      text.contains('nu mai răspunde') ||
      text.contains('răspuns jbd')) {
    return 'Bateria nu răspunde. Verifică Bluetooth și cealaltă aplicație conectată.';
  }
  if (text.contains('citire nereușită')) {
    return 'Nu am putut actualiza citirea bateriei.';
  }
  return connected
      ? 'Operația nu a reușit. Vezi detaliile.'
      : 'Conexiunea cu bateria nu a reușit.';
}

Future<void> showDiagnosticDetails(BuildContext context, String detail,
        {Future<void> Function()? export}) =>
    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Detalii diagnostic'),
                content: SingleChildScrollView(child: SelectableText(detail)),
                actions: [
                  if (export != null)
                    TextButton.icon(
                        onPressed: export,
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('Exportă diagnosticul')),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Închide')),
                ]));

class ConnectionHeader extends StatelessWidget {
  final BmsController controller;
  final VoidCallback onSelect;
  const ConnectionHeader(
      {super.key, required this.controller, required this.onSelect});
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final captionStyle =
        TextStyle(fontSize: 12, height: 1.35, color: context.tones.muted);
    final captionHeight =
        (MediaQuery.textScalerOf(context).scale(12) * 1.35 * 2).ceilToDouble();
    final label = connectionCaption(
        hasBattery: c.selected != null,
        connected: c.connected,
        connecting: c.connecting,
        reconnecting: c.reconnecting,
        fresh: c.fresh,
        measuredAt: c.sample?.time,
        now: DateTime.now(),
        demo: c.demo);
    return Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Tooltip(
                message:
                    '${c.selected?.name ?? "Nicio baterie selectată"}\n$label',
                child: InkWell(
                    onTap: onSelect,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Icon(
                              c.reconnecting
                                  ? Icons.sync
                                  : c.fresh
                                      ? Icons.bluetooth_connected
                                      : Icons.bluetooth_disabled,
                              color: c.fresh
                                  ? context.tones.accentGreen
                                  : context.tones.muted,
                              size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(
                                    c.selected?.name ??
                                        'Nicio baterie selectată',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600)),
                                // Reading ages have different lengths. Keep
                                // their space stable across every poll/tab.
                                SizedBox(
                                    height: c.selected == null
                                        ? null
                                        : captionHeight,
                                    child: Text(label,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: captionStyle)),
                              ])),
                          if (c.connecting)
                            const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                          else
                            Icon(Icons.expand_more_rounded,
                                color: context.tones.muted),
                        ]))))));
  }
}

class ConnectionIssue extends StatelessWidget {
  final String detail;
  final String? summary;
  final bool connected;
  final Future<void> Function()? retry, export;
  const ConnectionIssue(
      {super.key,
      required this.detail,
      this.summary,
      required this.connected,
      this.retry,
      this.export});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      decoration: BoxDecoration(
          color: context.tones.error.withOpacity(.08),
          borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(summary ?? friendlyBmsError(detail, connected: connected),
            style: TextStyle(color: context.tones.error, fontSize: 13)),
        Wrap(spacing: 8, children: [
          if (retry != null)
            Tooltip(
                message: connected
                    ? 'Reia citirea. Comenzile de scriere nu se repetă.'
                    : 'Reia conexiunea Bluetooth.',
                child: TextButton.icon(
                    onPressed: retry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reîncearcă'))),
          TextButton.icon(
              onPressed: () =>
                  showDiagnosticDetails(context, detail, export: export),
              icon: const Icon(Icons.info_outline),
              label: const Text('Detalii')),
        ]),
      ]));
}
