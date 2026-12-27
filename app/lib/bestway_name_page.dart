import 'package:flutter/material.dart';
import 'bestway_protocol.dart';
import 'branding.dart';
import 'controller.dart';
import 'product_ui.dart';
import 'widgets.dart';

class BestwayNamePage extends StatefulWidget {
  final BmsController c;
  const BestwayNamePage({super.key, required this.c});
  @override
  State<BestwayNamePage> createState() => _BestwayNamePageState();
}

class _BestwayNamePageState extends State<BestwayNamePage> {
  late final device = widget.c.selected!.id;
  late final name =
      TextEditingController(text: widget.c.bestway?.bluetoothName ?? '');
  final form = GlobalKey<FormState>();
  bool working = false;
  String message = '';
  bool get same => widget.c.selected?.id == device;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> readName() async {
    if (!same || working || !widget.c.canReadBluetoothName) return;
    setState(() {
      working = true;
      message = '';
    });
    try {
      name.text = await widget.c.readBluetoothName();
    } catch (e) {
      if (mounted) {
        showUserFailure(context, e,
            message: 'Numele Bluetooth nu a fost citit. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> rename() async {
    if (!same ||
        working ||
        !widget.c.canRenameBluetooth ||
        !form.currentState!.validate()) return;
    final requested = name.text;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                scrollable: true,
                title: const Text('Schimbă numele Bluetooth?'),
                content: Text(
                    'Nume nou: $requested\n\nModulul Bluetooth va reporni. Aplicația va verifica numele într-o scanare nouă și se va reconecta după MAC. Parametrii bateriei nu se modifică.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Renunță')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Confirmă redenumirea'))
                ]));
    if (accepted != true || !mounted || !same || !widget.c.canRenameBluetooth) {
      return;
    }
    setState(() {
      working = true;
      message = 'Se verifică redenumirea…';
    });
    try {
      await widget.c.renameBluetooth(requested);
      if (mounted) {
        setState(() => message =
            'Numele memorat, anunțul Bluetooth și reconectarea au fost confirmate.');
      }
    } catch (e) {
      if (mounted) {
        final stored = widget.c.lastBluetoothRename?['storedConfirmed'] == true;
        setState(() => message = stored
            ? 'Numele memorat este confirmat. Verificarea anunțului Bluetooth sau reconectarea nu s-a încheiat. Revino și reconectează bateria după MAC înainte să reîncerci.'
            : 'Redenumirea nu a fost confirmată. Verifică legătura și recitește numele.');
        showUserFailure(context, e,
            message: 'Redenumirea nu a fost verificată complet.');
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: widget.c,
      builder: (context, _) => PopScope(
          canPop: !working,
          child: Scaffold(
              appBar: RonicAppBar(
                  title: 'Nume Bluetooth',
                  textScaler: MediaQuery.textScalerOf(context)),
              bottomNavigationBar: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.all(16),
                  child: FilledButton(
                      key: const Key('bestway-rename'),
                      onPressed: !working && same && widget.c.canRenameBluetooth
                          ? rename
                          : null,
                      child: Text(working
                          ? 'Se verifică…'
                          : 'Schimbă numele Bluetooth'))),
              body: SafeArea(
                  top: false,
                  bottom: false,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Text(device, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 12),
                    const Text(
                        'Schimbă numele transmis de modulul Bluetooth. Sunt acceptate cel mult 12 caractere ASCII: litere, cifre, - și _.'),
                    const SizedBox(height: 16),
                    Form(
                        key: form,
                        child: TextFormField(
                            key: const Key('bestway-bluetooth-name'),
                            controller: name,
                            enabled: !working && same,
                            maxLength: 12,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                                labelText: 'Nume Bluetooth',
                                hintText: 'PS-minute200'),
                            validator: (value) {
                              try {
                                BestwayProtocol.rename(value ?? '');
                                return null;
                              } catch (_) {
                                return 'Introdu 1–12 caractere: A–Z, a–z, 0–9, - sau _.';
                              }
                            })),
                    TextButton.icon(
                        onPressed:
                            !working && same && widget.c.canReadBluetoothName
                                ? readName
                                : null,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Citește numele din modul')),
                    if (message.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(message)),
                    if (!same)
                      const Text(
                          'Bateria selectată s-a schimbat. Revino la bateria inițială.'),
                    InformationGroup(title: 'Detalii tehnice', children: [
                      detail('Protocol', 'Bestway · redenumire legacy FFE2'),
                      detail('Confirmare',
                          'Citire E662, anunț nou, reconectare după MAC'),
                    ]),
                  ])))));
}
