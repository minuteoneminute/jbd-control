import 'package:flutter/material.dart';
import 'controller.dart';
import 'branding.dart';
import 'product_ui.dart';
import 'widgets.dart';

String batterySearchText(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[ăâ]'), 'a')
    .replaceAll('î', 'i')
    .replaceAll(RegExp('[șş]'), 's')
    .replaceAll(RegExp('[țţ]'), 't');

List<SavedBattery> organizedBatteries(Iterable<SavedBattery> batteries,
    {String query = '', String location = 'all'}) {
  final needle = batterySearchText(query.trim());
  final result = batteries
      .where((b) =>
          (location == 'all' ||
              (location == 'none'
                  ? b.location.isEmpty
                  : 'loc:${b.location}' == location)) &&
          (needle.isEmpty ||
              batterySearchText('${b.name} ${b.location} ${b.id}')
                  .contains(needle)))
      .toList();
  result.sort((a, b) {
    final pinned = (b.favorite ? 1 : 0).compareTo(a.favorite ? 1 : 0);
    if (pinned != 0) return pinned;
    final name = batterySearchText(a.name).compareTo(batterySearchText(b.name));
    return name != 0 ? name : a.id.compareTo(b.id);
  });
  return result;
}

Future<void> organizeBattery(
    BuildContext context, BmsController c, SavedBattery battery) async {
  final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _OrganizationForm(c: c, battery: battery));
  if (saved == true && context.mounted) {
    showSavedMessage(context, 'Organizarea bateriei a fost salvată.');
  }
}

Future<void> showBatteryDetails(
        BuildContext callerContext, BmsController c, SavedBattery battery) =>
    showModalBottomSheet<void>(
        context: callerContext,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(RonicSpace.page),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RonicMenuHeader(title: battery.name),
                      const SizedBox(height: 12),
                      Text(
                          'Identificator Bluetooth: ${battery.id}\nChimie: ${chemistryName(battery.chemistry)}'),
                      const SizedBox(height: 12),
                      if (battery.location.isNotEmpty)
                        Text('Locație: ${battery.location}'),
                      if (battery.favorite) const Text('Baterie preferată'),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                          onPressed: () async {
                            Navigator.pop(context);
                            await organizeBattery(callerContext, c, battery);
                          },
                          icon: const Icon(Icons.place_outlined),
                          label: const Text('Locație și preferată')),
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Închide')),
                    ]))));

class _OrganizationForm extends StatefulWidget {
  final BmsController c;
  final SavedBattery battery;
  const _OrganizationForm({required this.c, required this.battery});
  @override
  State<_OrganizationForm> createState() => _OrganizationFormState();
}

class _OrganizationFormState extends State<_OrganizationForm> {
  late final location = TextEditingController(text: widget.battery.location);
  late bool favorite = widget.battery.favorite;
  bool saving = false;
  String error = '';
  @override
  void dispose() {
    location.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await widget.c.organizeBattery(widget.battery,
          location: location.text, favorite: favorite);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() =>
            error = 'Locația și preferata nu au putut fi salvate. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !saving,
      child: SafeArea(
          child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const RonicMenuHeader(title: 'Organizează bateria'),
                    const SizedBox(height: 12),
                    Text(widget.battery.name),
                    const SizedBox(height: 16),
                    TextField(
                        key: const Key('battery-location'),
                        controller: location,
                        enabled: !saving,
                        maxLength: 48,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                            labelText: 'Locație',
                            hintText: 'De exemplu: Autorulotă sau Depozit')),
                    CheckboxListTile(
                        key: const Key('battery-favorite'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Baterie preferată'),
                        subtitle:
                            const Text('Apare prima în lista bateriilor.'),
                        value: favorite,
                        onChanged: saving
                            ? null
                            : (v) => setState(() => favorite = v ?? false)),
                    if (error.isNotEmpty)
                      Text(error, style: TextStyle(color: context.tones.error)),
                    const SizedBox(height: 12),
                    FilledButton(
                        onPressed: saving ? null : save,
                        child: Text(
                            saving ? 'Se salvează…' : 'Salvează organizarea')),
                    TextButton(
                        onPressed: saving ? null : () => Navigator.pop(context),
                        child: const Text('Renunță')),
                  ]))));
}
