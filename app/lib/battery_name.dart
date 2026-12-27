import 'package:flutter/material.dart';
import 'controller.dart';
import 'product_ui.dart';
import 'branding.dart';
import 'bestway_name_page.dart';

Future<void> showBatteryRename(BuildContext context, BmsController controller,
    SavedBattery battery) async {
  if (controller.isBestway && controller.selected?.id == battery.id) {
    final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const RonicMenuHeader(title: 'Redenumește bateria'),
                  ActionRow(
                      title: 'Nume în aplicație',
                      subtitle: battery.name,
                      icon: Icons.edit_outlined,
                      onTap: () => Navigator.pop(context, 'local')),
                  ActionRow(
                      title: 'Nume Bluetooth',
                      subtitle: controller.bestway?.bluetoothName ??
                          'Necesită identitate Bestway și modul Bluetooth confirmate',
                      icon: Icons.bluetooth,
                      enabled: controller.canReadBluetoothName,
                      onTap: () => Navigator.pop(context, 'bluetooth')),
                ]))));
    if (!context.mounted || choice == null) return;
    if (choice == 'bluetooth') {
      await Navigator.push<void>(context,
          MaterialPageRoute(builder: (_) => BestwayNamePage(c: controller)));
      return;
    }
  }
  final value = await showDialog<String>(
      context: context,
      builder: (_) => _BatteryNameDialog(initialName: battery.name));
  if (value == null) return;
  try {
    await controller.rename(value, battery: battery);
    if (context.mounted) {
      showSavedMessage(context, 'Numele bateriei a fost salvat.');
    }
  } catch (error) {
    if (context.mounted) {
      showUserFailure(context, error,
          message: 'Numele bateriei nu a putut fi salvat. Reîncearcă.');
    }
  }
}

class _BatteryNameDialog extends StatefulWidget {
  final String initialName;
  const _BatteryNameDialog({required this.initialName});
  @override
  State<_BatteryNameDialog> createState() => _BatteryNameDialogState();
}

class _BatteryNameDialogState extends State<_BatteryNameDialog> {
  final form = GlobalKey<FormState>();
  late final input = TextEditingController(text: widget.initialName);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void save() {
    if (form.currentState!.validate()) {
      Navigator.pop(context, input.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Redenumește bateria'),
          content: SingleChildScrollView(
              child: Form(
                  key: form,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Denumire salvată pe acest telefon.'),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: input,
                        maxLength: 48,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        decoration:
                            const InputDecoration(labelText: 'Numele bateriei'),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                                ? 'Introdu un nume pentru baterie.'
                                : null,
                        onFieldSubmitted: (_) => save()),
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Renunță')),
            FilledButton(onPressed: save, child: const Text('Salvează')),
          ]);
}
