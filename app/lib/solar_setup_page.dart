import 'package:flutter/material.dart';
import 'mppt_catalog.dart';
import 'mppt_controller.dart';
import 'mppt_models.dart';
import 'solar_configuration.dart';
import 'palette.dart';

String equipmentNumber(double? value, [String unit = '']) => value == null
    ? '—'
    : '${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)}${unit.isEmpty ? '' : ' $unit'}';

class MpptCatalogPage extends StatefulWidget {
  final bool demonstration;
  final MpptFamily? connectedFamily;
  final MpptSetup? initial;
  final ControllerKind initialKind;
  const MpptCatalogPage(
      {super.key,
      this.demonstration = false,
      this.connectedFamily,
      this.initial,
      this.initialKind = ControllerKind.solar});
  @override
  State<MpptCatalogPage> createState() => _MpptCatalogPageState();
}

class _MpptCatalogPageState extends State<MpptCatalogPage> {
  String query = '';
  Iterable<MpptCatalogEntry> get choices => bluetoothMpptCatalog.where((e) =>
      widget.connectedFamily == null ||
      e.model == null ||
      e.model!.family == widget.connectedFamily);
  Future<void> choose(MpptCatalogEntry? entry) async {
    final result = await Navigator.push<MpptSetup>(
        context,
        MaterialPageRoute(
            builder: (_) => MpptProfilePage(
                entry: entry,
                initialKind: widget.initialKind,
                initial: entry == null && widget.initial?.catalogId == null
                    ? widget.initial
                    : null,
                editing: true,
                demonstration: widget.demonstration)));
    if (mounted && result != null) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Alege controlerul')),
      body: SafeArea(
          child: ListView(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
                key: const Key('catalog-search'),
                decoration: const InputDecoration(
                    hintText: 'Caută modelul RONIC',
                    prefixIcon: Icon(Icons.search)),
                onChanged: (v) =>
                    setState(() => query = v.toLowerCase().trim()))),
        ListTile(
            key: const Key('custom-mppt'),
            leading: const Icon(Icons.add_circle_outline),
            title: const Text('Alt model / model personalizat'),
            subtitle: const Text('Completează parametrii controlerului tău'),
            onTap: () => choose(null)),
        for (final entry
            in choices.where((e) => e.name.toLowerCase().contains(query)))
          ListTile(
              key: ValueKey('catalog-${entry.id}'),
              leading: Icon(entry.bluetooth == CatalogBluetooth.none
                  ? Icons.solar_power_outlined
                  : Icons.bluetooth),
              title: Text(entry.name,
                  style: const TextStyle(fontSize: RonicType.body)),
              subtitle: Text(
                  '${entry.kind == ControllerKind.hybrid ? 'DC-DC + MPPT · ' : ''}${entry.summary}\n${entry.bluetooth.label}',
                  style: const TextStyle(fontSize: RonicType.caption)),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => choose(entry)),
        if (!choices.any((e) => e.name.toLowerCase().contains(query)))
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'Modelul nu este în listă. Folosește opțiunea de model personalizat.')),
        const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
                'Modele cu Bluetooth inclus sau prin modul opțional. Alege modelul de pe eticheta dispozitivului conectat.',
                style: TextStyle(fontSize: RonicType.caption))),
      ])));
}

class MpptProfilePage extends StatefulWidget {
  final MpptCatalogEntry? entry;
  final MpptSetup? initial;
  final bool editing;
  final ControllerKind initialKind;
  final bool demonstration;
  const MpptProfilePage(
      {super.key,
      this.entry,
      this.initial,
      this.editing = false,
      this.initialKind = ControllerKind.solar,
      this.demonstration = false});
  @override
  State<MpptProfilePage> createState() => _MpptProfilePageState();
}

class _MpptProfilePageState extends State<MpptProfilePage> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, amps, volts, watts;
  late double systemVoltage;
  late bool manual;
  late ControllerKind kind;
  String error = '';
  @override
  void initState() {
    super.initState();
    final s =
        widget.initial?.specifications ?? widget.entry?.specifications(12);
    kind = s?.kind ?? widget.initialKind;
    name = TextEditingController(text: s?.name ?? 'Controlerul meu');
    amps = TextEditingController(
        text: s == null ? '' : equipmentNumber(s.chargeAmps));
    volts = TextEditingController(
        text: s == null ? '' : equipmentNumber(s.maxPvVoltage));
    watts = TextEditingController(
        text: s?.maxPvWatts == null ? '' : equipmentNumber(s!.maxPvWatts));
    systemVoltage = s?.systemVoltage ?? 12;
    manual = widget.initial?.manual ??
        widget.entry?.bluetooth == CatalogBluetooth.none;
  }

  @override
  void dispose() {
    for (final c in [name, amps, volts, watts]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    try {
      final specs = MpptSpecifications(
          name: name.text.trim(),
          chargeAmps: number(amps.text)!,
          maxPvVoltage: kind.hasSolar ? number(volts.text) : null,
          kind: kind,
          dcDcAmps:
              widget.entry?.dcDcAmps ?? widget.initial?.specifications.dcDcAmps,
          systemVoltage: systemVoltage,
          maxPvWatts: kind.hasSolar ? number(watts.text) : null);
      specs.validate();
      Navigator.pop(
          context,
          MpptSetup(specs,
              catalogId: widget.entry?.id ?? widget.initial?.catalogId,
              model: widget.entry?.model ?? widget.initial?.model,
              manual: manual));
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar:
          AppBar(title: Text(widget.entry?.name ?? 'Controler personalizat')),
      body: SafeArea(
          child: Form(
              key: form,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                const Text('Datele echipamentului',
                    style: TextStyle(
                        fontSize: RonicType.section,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                const Text(
                    'Acești parametri descriu instalația. Nu modifică setările de încărcare din controler.',
                    style: TextStyle(fontSize: RonicType.caption)),
                const SizedBox(height: 16),
                TextFormField(
                    controller: name,
                    maxLength: 80,
                    readOnly: widget.entry != null,
                    decoration:
                        const InputDecoration(labelText: 'Denumire model'),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Completează denumirea'
                        : null),
                if (widget.entry == null)
                  DropdownButtonFormField<ControllerKind>(
                      key: const Key('controller-kind'),
                      value: kind,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Tip echipament'),
                      items: ControllerKind.values
                          .map((k) =>
                              DropdownMenuItem(value: k, child: Text(k.label)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => kind = v);
                      }),
                if (widget.entry != null)
                  Text(kind.label,
                      style: const TextStyle(fontSize: RonicType.caption)),
                numericField(
                    kind == ControllerKind.hybrid
                        ? 'Curent maxim solar (A)'
                        : 'Curent maxim de încărcare (A)',
                    amps,
                    required: true,
                    readOnly: widget.entry != null),
                if (kind.hasSolar)
                  numericField('Tensiune solară maximă · Voc (V)', volts,
                      required: true, readOnly: widget.entry != null),
                const SizedBox(height: 12),
                DropdownButtonFormField<double>(
                    value: systemVoltage,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Tensiunea nominală a bateriei'),
                    items: (widget.entry?.voltages ??
                            {12.0, 24.0, 36.0, 48.0, 51.2, systemVoltage}
                                .toList())
                        .map((v) => DropdownMenuItem(
                            value: v, child: Text('${equipmentNumber(v)} V')))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        systemVoltage = v;
                        if (widget.entry != null) {
                          final p = widget.entry!.pvWatts[v];
                          watts.text = p == null ? '' : equipmentNumber(p);
                        }
                      });
                    }),
                if (kind.hasSolar)
                  numericField('Putere solară maximă (W) · opțional', watts,
                      readOnly: widget.entry != null),
                if (manual)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Se salvează în sistem fără măsurători live.',
                          style: TextStyle(fontSize: RonicType.caption))),
                if (widget.demonstration)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                          'Alegerea rămâne în demo. Valorile afișate sunt simulate; nu descriu funcțiile modelului real.',
                          style: TextStyle(fontSize: RonicType.caption))),
                if (error.isNotEmpty)
                  Text(error, style: TextStyle(color: context.tones.error)),
                const SizedBox(height: 16),
                FilledButton(
                    key: const Key('save-mppt-profile'),
                    onPressed: save,
                    child: const Text('Salvează')),
              ]))));
}

double? number(String value) =>
    double.tryParse(value.trim().replaceAll(',', '.'));
Widget numericField(String label, TextEditingController controller,
        {bool required = false, bool readOnly = false, bool integer = false}) =>
    Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextFormField(
            controller: controller,
            readOnly: readOnly,
            keyboardType: TextInputType.numberWithOptions(decimal: !integer),
            decoration: InputDecoration(labelText: label),
            validator: (v) {
              if ((v ?? '').trim().isEmpty) {
                return required ? 'Completează valoarea' : null;
              }
              final n = number(v!);
              if (n == null ||
                  !n.isFinite ||
                  n <= 0 ||
                  (integer && (n != n.roundToDouble() || n > 100))) {
                return 'Introdu o valoare pozitivă validă';
              }
              return null;
            }));

/// Assign only after transport identification; nameplate metadata never changes it.
Future<void> chooseConnectedMpptModel(
    BuildContext context, MpptController controller, MpptSession session,
    {bool demonstration = false}) async {
  final result = await Navigator.push<MpptSetup>(
      context,
      MaterialPageRoute(
          builder: (_) => MpptCatalogPage(
              demonstration: demonstration,
              initialKind: session.kind,
              initial: session.device.specifications == null
                  ? null
                  : MpptSetup(session.device.specifications!,
                      catalogId: session.device.catalogId,
                      model: session.device.model,
                      manual: session.device.manual),
              connectedFamily: session.device.autoDetect || demonstration
                  ? null
                  : session.device.family)));
  if (result == null || !context.mounted) return;
  try {
    await assignConnectedMpptModel(controller, session, result);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Modelul nu a putut fi salvat. Verifică modelul și reîncearcă.')));
    }
  }
}

Future<void> assignConnectedMpptModel(
    MpptController controller, MpptSession session, MpptSetup setup) async {
  setup.specifications.validate();
  if (session.device.autoDetect) {
    throw StateError('Conectează dispozitivul înainte de alegerea modelului.');
  }
  if (setup.model != null && setup.model!.family != session.device.family) {
    throw const FormatException(
        'Modelul nu corespunde dispozitivului identificat.');
  }
  await controller.update(
      session,
      session.device.copy(
          specifications: setup.specifications,
          catalogId: setup.catalogId,
          clearCatalog: setup.catalogId == null,
          model: setup.model,
          clearModel: setup.model == null));
}

class SolarEquipmentPage extends StatefulWidget {
  final MpptSession session;
  final MpptController controller;
  const SolarEquipmentPage(
      {super.key, required this.session, required this.controller});
  @override
  State<SolarEquipmentPage> createState() => _SolarEquipmentPageState();
}

class _SolarEquipmentPageState extends State<SolarEquipmentPage> {
  String error = '';
  bool saving = false;
  Future<void> store(Future<void> Function() action) async {
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
            () => error = 'Configurația nu a putut fi salvată. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> panels() async {
    final result = await Navigator.push<SolarArray>(
        context,
        MaterialPageRoute(
            builder: (_) => SolarArrayPage(
                initial: widget.session.device.panels,
                specifications: widget.session.device.specifications)));
    if (mounted && result != null) {
      await store(() => widget.controller
          .update(widget.session, widget.session.device.copy(panels: result)));
    }
  }

  Future<void> profile() async {
    await chooseConnectedMpptModel(context, widget.controller, widget.session);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: widget.session,
      builder: (context, _) {
        final d = widget.session.device,
            p = d.panels,
            s = d.specifications,
            live = widget.session.sample;
        return Scaffold(
            appBar: AppBar(title: const Text('Panouri și controler')),
            body: SafeArea(
                child: ListView(padding: const EdgeInsets.all(16), children: [
              if (saving) const LinearProgressIndicator(),
              if (error.isNotEmpty)
                Text(error, style: TextStyle(color: context.tones.error)),
              if (s?.kind.hasSolar != false) ...[
                if (p != null) ...[
                  SolarArrayDiagram(array: p),
                  const SizedBox(height: 12),
                  Text(p.name,
                      style: const TextStyle(
                          fontSize: RonicType.section,
                          fontWeight: FontWeight.w700)),
                  Text(p.summary,
                      style: const TextStyle(fontSize: RonicType.body)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 16, runSpacing: 8, children: [
                    Text('Vmp total: ${equipmentNumber(p.totalVmp, 'V')}'),
                    Text('Imp total: ${equipmentNumber(p.totalImp, 'A')}'),
                    Text('Voc total: ${equipmentNumber(p.totalVoc, 'V')}'),
                    Text('Isc total: ${equipmentNumber(p.totalIsc, 'A')}'),
                  ]),
                  for (final notice in p.notices(s))
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(notice,
                            style: TextStyle(
                                color: context.tones.warning,
                                fontSize: RonicType.caption))),
                ] else
                  const Text('Adaugă panourile conectate la acest controler.',
                      style: TextStyle(fontSize: RonicType.body)),
                Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                        key: const Key('configure-panels'),
                        onPressed: saving ? null : panels,
                        icon: const Icon(Icons.solar_power_outlined),
                        label: Text(p == null
                            ? 'Configurează panourile'
                            : 'Editează panourile'))),
                const Text(
                    'Puterea instalată (Wp) este valoarea de pe etichetă. Producția reală se citește din controler.',
                    style: TextStyle(fontSize: RonicType.caption)),
                if (widget.session.fresh && live != null)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Din panouri · acum',
                                    style:
                                        TextStyle(fontSize: RonicType.caption)),
                                Text(equipmentNumber(live.pvPower, 'W'),
                                    style: const TextStyle(
                                        fontSize: RonicType.value,
                                        fontWeight: FontWeight.w700)),
                                Text(
                                    '${equipmentNumber(live.pvVoltage, 'V')} · ${equipmentNumber(live.pvCurrent, 'A')}',
                                    style: const TextStyle(
                                        fontSize: RonicType.caption)),
                              ]))),
              ],
              const Divider(height: 32),
              Text(s?.name ?? 'Controlerul tău',
                  style: const TextStyle(
                      fontSize: RonicType.section,
                      fontWeight: FontWeight.w700)),
              if (s != null) ...[
                Text(s.kind.label,
                    style: const TextStyle(fontSize: RonicType.caption)),
                if (s.dcDcAmps != null && s.kind == ControllerKind.hybrid)
                  Text('DC-DC max. ${equipmentNumber(s.dcDcAmps, 'A')}',
                      style: const TextStyle(fontSize: RonicType.caption)),
                Text(
                    '${equipmentNumber(s.chargeAmps, 'A')} · baterie ${equipmentNumber(s.systemVoltage, 'V')}'
                    '${s.kind.hasSolar ? '\nSolar max. ${equipmentNumber(s.maxPvVoltage, 'V')} · ${equipmentNumber(s.maxPvWatts, 'W')}' : ''}',
                    style: const TextStyle(fontSize: RonicType.caption)),
              ],
              Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: saving ? null : profile,
                      icon: const Icon(Icons.tune),
                      key: const Key('choose-connected-model'),
                      label: const Text('Alege / schimbă modelul'))),
            ])));
      });
}

class SolarArrayPage extends StatefulWidget {
  final SolarArray? initial;
  final MpptSpecifications? specifications;
  const SolarArrayPage({super.key, this.initial, this.specifications});
  @override
  State<SolarArrayPage> createState() => _SolarArrayPageState();
}

class _SolarArrayPageState extends State<SolarArrayPage> {
  final form = GlobalKey<FormState>();
  late final List<TextEditingController> fields;
  String error = '';
  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    fields = [
      TextEditingController(text: p?.name ?? 'Panourile mele'),
      for (final v in [p?.panelWatts, p?.vmp, p?.imp, p?.voc, p?.isc])
        TextEditingController(text: v == null ? '' : equipmentNumber(v)),
      TextEditingController(text: '${p?.series ?? 1}'),
      TextEditingController(text: '${p?.parallel ?? 1}')
    ];
  }

  @override
  void dispose() {
    for (final c in fields) {
      c.dispose();
    }
    super.dispose();
  }

  SolarArray value() => SolarArray(
      name: fields[0].text.trim(),
      panelWatts: number(fields[1].text)!,
      vmp: number(fields[2].text),
      imp: number(fields[3].text),
      voc: number(fields[4].text),
      isc: number(fields[5].text),
      series: number(fields[6].text)!.toInt(),
      parallel: number(fields[7].text)!.toInt());
  void save() {
    if (!form.currentState!.validate()) return;
    try {
      final p = value();
      p.validate();
      Navigator.pop(context, p);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    SolarArray? preview;
    try {
      preview = value();
      preview.validate();
    } catch (_) {
      preview = null;
    }
    return Scaffold(
        appBar: AppBar(title: const Text('Configurează panourile')),
        body: SafeArea(
            child: Form(
                key: form,
                onChanged: () => setState(() {}),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'Completează datele unui panou de pe etichetă. Configurația presupune panouri identice.',
                      style: TextStyle(fontSize: RonicType.caption)),
                  // Keep one child at this position even before a preview can
                  // be calculated. Inserting siblings here replaces the form
                  // fields below and detaches the active input connection.
                  Column(children: [
                    if (preview != null) ...[
                      SolarArrayDiagram(array: preview),
                      Text(preview.summary, textAlign: TextAlign.center)
                    ] else
                      const SizedBox(
                          height: 126,
                          child: Center(
                              child:
                                  Icon(Icons.solar_power_outlined, size: 42))),
                  ]),
                  TextFormField(
                      controller: fields[0],
                      maxLength: 80,
                      decoration:
                          const InputDecoration(labelText: 'Denumire panou'),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Completează denumirea'
                          : null),
                  numericField('Putere pe panou · Pmax (W)', fields[1],
                      required: true),
                  numericField('Tensiune de lucru · Vmp (V)', fields[2]),
                  numericField('Curent de lucru · Imp (A)', fields[3]),
                  numericField('Tensiune în gol · Voc (V)', fields[4]),
                  numericField('Curent de scurtcircuit · Isc (A)', fields[5]),
                  const Padding(
                      padding: EdgeInsets.only(top: 20),
                      child: Text('Legarea panourilor',
                          style: TextStyle(
                              fontSize: RonicType.section,
                              fontWeight: FontWeight.w700))),
                  numericField('Panouri în serie pe șir', fields[6],
                      required: true, integer: true),
                  numericField('Șiruri în paralel', fields[7],
                      required: true, integer: true),
                  if (preview != null)
                    for (final notice in preview.notices(widget.specifications))
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(notice,
                              style: TextStyle(
                                  color: context.tones.warning,
                                  fontSize: RonicType.caption))),
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                          'Valorile totale sunt nominale. Voc crește la frig; verifică limita controlerului și fișa panoului pentru temperatura minimă de utilizare.',
                          style: TextStyle(fontSize: RonicType.caption))),
                  if (error.isNotEmpty)
                    Text(error, style: TextStyle(color: context.tones.error)),
                  FilledButton(
                      key: const Key('save-panels'),
                      onPressed: save,
                      child: const Text('Salvează panourile')),
                ]))));
  }
}

class SolarArrayDiagram extends StatelessWidget {
  final SolarArray array;
  const SolarArrayDiagram({super.key, required this.array});
  @override
  Widget build(BuildContext context) => Semantics(
      label: array.summary,
      child: SizedBox(
          height: 126,
          child: Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < (array.count > 4 ? 4 : array.count); i++)
              Transform(
                  transform: Matrix4.skewX(-.12),
                  child: Container(
                      width: 52,
                      height: 84,
                      margin: const EdgeInsets.all(3),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          border: Border.all(
                              color: const Color(0xff99abb7), width: 2),
                          borderRadius: BorderRadius.circular(4),
                          gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xff1d5878), Color(0xff10263e)])),
                      child: Column(children: [
                        for (var y = 0; y < 5; y++)
                          Expanded(
                              child: Row(children: [
                            for (var x = 0; x < 3; x++)
                              Expanded(
                                  child: Container(
                                      margin: const EdgeInsets.all(.7),
                                      decoration: BoxDecoration(
                                          border: Border.all(
                                              color: const Color(0xff6592b0),
                                              width: .3),
                                          color: const Color(0xff1a4169))))
                          ]))
                      ]))),
          ]))));
}
