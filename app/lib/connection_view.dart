import 'package:flutter/material.dart';
import 'controller.dart';
import 'widgets.dart';

String connectionCaption(
    {required bool hasBattery,
    required bool connected,
    required bool connecting,
    required bool reconnecting,
    required bool fresh,
    required bool hasReading,
    bool demo = false}) {
  if (!hasBattery) return 'Alege bateria';
  if (reconnecting) return 'Reconectare…';
  if (connecting) return 'Se conectează…';
  if (!connected) return 'Deconectat';
  if (!hasReading) return 'Conectat · aștept citirea';
  if (!fresh) return 'Conectat · date neactuale';
  return demo ? 'Demo' : 'Conectat';
}

String friendlyBmsError(String detail, {required bool connected}) {
  final text = detail.toLowerCase();
  if (text.contains('starea recitită diferă') ||
      text.contains('nu a confirmat') ||
      text.contains('confirmarea comenzii')) {
    return 'Comanda nu a fost confirmată de baterie.';
  }
  if (text.contains('filesystemexception') ||
      text.contains('disk full') ||
      text.contains('nu s-a putut salva') ||
      text.contains('stocare')) {
    return 'Datele nu au putut fi salvate pe telefon.';
  }
  if (text.contains('parolă service incorectă')) {
    return 'Parola Service este incorectă.';
  }
  if (text.contains('prea multe încercări')) {
    return 'Prea multe încercări. Așteaptă 30 de secunde.';
  }
  if (text.contains('service') &&
      (text.contains('blocat') || text.contains('debloc'))) {
    return 'Deblochează modul Service pentru a modifica parametrii.';
  }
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
      ? 'Operația nu a putut fi finalizată.'
      : 'Conexiunea cu bateria nu a reușit.';
}

bool isConnectionProblem(String detail, {required bool connected}) {
  final text = detail.toLowerCase();
  if (text.contains('starea recitită diferă') ||
      text.contains('confirmarea comenzii')) return false;
  return !connected ||
      text.contains('citire nereușită') ||
      text.contains('timeout') ||
      text.contains('bluetooth') ||
      text.contains('conexiun');
}

/// Keep useful form validation, without Dart exception prefixes.
String validationMessage(Object error) {
  if (error is ArgumentError) return '${error.message}';
  if (error is FormatException) return error.message;
  if (error is StateError) {
    final message = error.message;
    if (message.toLowerCase().contains('starea recitită diferă')) {
      return friendlyBmsError(message, connected: true);
    }
    return message;
  }
  return friendlyBmsError('$error', connected: true);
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
  final VoidCallback? onReconnect;
  const ConnectionHeader(
      {super.key,
      required this.controller,
      required this.onSelect,
      this.onReconnect});
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final showReconnect = !c.connected && c.reconnectTarget != null;
    final battery = showReconnect ? c.reconnectTarget : c.selected;
    final captionStyle =
        TextStyle(fontSize: 12, height: 1.35, color: context.tones.muted);
    final label = connectionCaption(
        hasBattery: battery != null,
        connected: c.connected,
        connecting: c.connecting,
        reconnecting: c.reconnecting,
        fresh: c.fresh,
        hasReading: c.sample != null,
        demo: c.demo);
    return Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: Tooltip(
                            message: showReconnect
                                ? 'Reconectează ${c.reconnectTarget!.name}'
                                : '${battery?.name ?? "Nicio baterie selectată"}\n$label',
                            child: InkWell(
                                key: const Key('selected-battery'),
                                onTap: showReconnect ? onReconnect : onSelect,
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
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
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(
                                                battery?.name ??
                                                    'Nicio baterie selectată',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            Text(label,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: captionStyle),
                                          ])),
                                      if (c.connecting)
                                        const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                    ]))))),
                    IconButton(
                        tooltip: 'Alege altă baterie',
                        onPressed: onSelect,
                        icon: Icon(Icons.expand_more_rounded,
                            color: context.tones.muted)),
                  ]),
                  if (showReconnect) ...[
                    const SizedBox(height: 6),
                    FilledButton.icon(
                        key: const Key('reconnect-battery'),
                        onPressed: onReconnect,
                        icon: const Icon(Icons.bluetooth_connected),
                        label: Text(c.connecting
                            ? 'Se conectează…'
                            : 'Reconectează bateria')),
                  ],
                ])));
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
