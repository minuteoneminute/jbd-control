import 'package:flutter/material.dart';
import 'mppt_catalog.dart';
import 'mppt_controller.dart';
import 'solar_configuration.dart';
import 'palette.dart';

String equipmentNumber(double? value, [String unit = '']) => value == null
    ? '—'
    : '${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)}${unit.isEmpty ? '' : ' $unit'}';

class MpptCatalogPage extends StatefulWidget {
  final bool demonstration;
  const MpptCatalogPage({super.key, this.demonstration = false});
  @override
  State<MpptCatalogPage> createState() => _MpptCatalogPageState();
}

class _MpptCatalogPageState extends State<MpptCatalogPage> {
  String query = '';
  Future<void> choose(MpptCatalogEntry? entry) async {
    final result = await Navigator.push<MpptSetup>(
        context,
        MaterialPageRoute(
            builder: (_) => MpptProfilePage(
                entry: entry, demonstration: widget.demonstration)));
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
            in mpptCatalog.where((e) => e.name.toLowerCase().contains(query)))
          ListTile(
              key: ValueKey('catalog-${entry.id}'),
              leading: Icon(entry.bluetooth == CatalogBluetooth.none
                  ? Icons.solar_power_outlined
                  : Icons.bluetooth),
              title: Text(entry.name, style: const TextStyle(fontSize: 14)),
              subtitle: Text('${entry.summary}\n${entry.bluetooth.label}',
                  style: const TextStyle(fontSize: 11)),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => choose(entry)),
        if (!mpptCatalog.any((e) => e.name.toLowerCase().contains(query)))
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'Modelul nu este în listă. Folosește opțiunea de model personalizat.')),
        const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
                'Catalog Ronic Energy · decembrie 2026. Conectarea live se confirmă prin citirea controlerului.',
                style: TextStyle(fontSize: 11))),
      ])));
}

class MpptProfilePage extends StatefulWidget {
  final MpptCatalogEntry? entry;
  final MpptSetup? initial;
  final bool editing;
  final bool demonstration;
  const MpptProfilePage(
      {super.key,
      this.entry,
      this.initial,
      this.editing = false,
      this.demonstration = false});
  @override
  State<MpptProfilePage> createState() => _MpptProfilePageState();
}

class _MpptProfilePageState extends State<MpptProfilePage> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, amps, volts, watts;
  late double systemVoltage;
  late bool manual;
  String error = '';
  @override
  void initState() {
    super.initState();
    final s =
        widget.initial?.specifications ?? widget.entry?.specifications(12);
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
          maxPvVoltage: number(volts.text)!,
          systemVoltage: systemVoltage,
          maxPvWatts: number(watts.text));
      specs.validate();
      Navigator.pop(
          context,
          MpptSetup(specs,
              catalogId: widget.entry?.id ?? widget.initial?.catalogId,
              model: widget.entry?.model ?? widget.initial?.model,
              manual: manual || widget.demonstration));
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
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                const Text(
                    'Acești parametri descriu instalația. Nu modifică setările de încărcare din controler.',
                    style: TextStyle(fontSize: 12)),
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
                numericField('Curent maxim de încărcare (A)', amps,
                    required: true, readOnly: widget.entry != null),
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
                numericField('Putere solară maximă (W) · opțional', watts,
                    readOnly: widget.entry != null),
                if (!widget.editing &&
                    !widget.demonstration &&
                    widget.entry?.bluetooth != CatalogBluetooth.none)
                  SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Conectare Bluetooth',
                          style: TextStyle(fontSize: 14)),
                      subtitle: Text(
                          widget.entry?.bluetooth == CatalogBluetooth.optional
                              ? 'Necesită modulul Bluetooth al controlerului.'
                              : 'Date live pentru controlere compatibile.'),
                      value: !manual,
                      onChanged: (v) => setState(() => manual = !v)),
                if (manual)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Se salvează în sistem fără măsurători live.',
                          style: TextStyle(fontSize: 12))),
                if (widget.demonstration)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                          'Modelul se adaugă doar în demo, fără conectare la un dispozitiv real.',
                          style: TextStyle(fontSize: 12))),
                if (error.isNotEmpty)
                  Text(error, style: TextStyle(color: context.tones.error)),
                const SizedBox(height: 16),
                FilledButton(
                    key: const Key('save-mppt-profile'),
                    onPressed: save,
                    child: Text(widget.demonstration
                        ? 'Adaugă în demo'
                        : widget.editing || manual
                            ? 'Salvează'
                            : 'Continuă cu Bluetooth')),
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
    final d = widget.session.device;
    final entry = mpptCatalog.where((e) => e.id == d.catalogId).firstOrNull;
    final result = await Navigator.push<MpptSetup>(
        context,
        MaterialPageRoute(
            builder: (_) => MpptProfilePage(
                entry: entry,
                editing: true,
                initial: d.specifications == null
                    ? null
                    : MpptSetup(d.specifications!,
                        catalogId: d.catalogId,
                        model: d.model,
                        manual: d.manual))));
    if (mounted && result != null) {
      await store(() => widget.controller.update(widget.session,
          widget.session.device.copy(specifications: result.specifications)));
    }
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
              if (p != null) ...[
                SolarArrayDiagram(array: p),
                const SizedBox(height: 12),
                Text(p.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600)),
                Text(p.summary, style: const TextStyle(fontSize: 13)),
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
                              color: context.tones.warning, fontSize: 12))),
              ] else
                const Text('Adaugă panourile conectate la acest controler.',
                    style: TextStyle(fontSize: 14)),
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
                  style: TextStyle(fontSize: 11)),
              if (widget.session.fresh && live != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Din panouri · acum',
                                  style: TextStyle(fontSize: 12)),
                              Text(equipmentNumber(live.pvPower, 'W'),
                                  style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w600)),
                              Text(
                                  '${equipmentNumber(live.pvVoltage, 'V')} · ${equipmentNumber(live.pvCurrent, 'A')}',
                                  style: const TextStyle(fontSize: 12)),
                            ]))),
              const Divider(height: 32),
              Text(s?.name ?? 'Controlerul tău',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              if (s != null)
                Text(
                    '${equipmentNumber(s.chargeAmps, 'A')} · solar max. ${equipmentNumber(s.maxPvVoltage, 'V')}\n'
                    'Baterie ${equipmentNumber(s.systemVoltage, 'V')} · panouri max. ${equipmentNumber(s.maxPvWatts, 'W')}',
                    style: const TextStyle(fontSize: 12)),
              Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: saving ? null : profile,
                      icon: const Icon(Icons.tune),
                      label: const Text('Datele controlerului'))),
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
                      style: TextStyle(fontSize: 12)),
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
                              fontSize: 15, fontWeight: FontWeight.w600))),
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
                                  color: context.tones.warning, fontSize: 12))),
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                          'Valorile totale sunt nominale. Voc crește la frig; verifică limita controlerului și fișa panoului pentru temperatura minimă de utilizare.',
                          style: TextStyle(fontSize: 11))),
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
