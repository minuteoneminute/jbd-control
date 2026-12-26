import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'branding.dart';
import 'config_snapshot.dart';
import 'connection_view.dart';
import 'controller.dart';
import 'parameters.dart';
import 'product_ui.dart';
import 'widgets.dart';

const _parameterGroups = [
  ('capacity', 'Capacitate', [0]),
  ('cell-voltage', 'Tensiuni celule', [20, 21, 22, 23]),
  ('battery-voltage', 'Tensiuni baterie', [16, 17, 18, 19]),
  ('current', 'Curenți', [24, 25]),
  ('temperature', 'Temperaturi', [8, 9, 10, 11, 12, 13, 14, 15]),
  ('balance', 'Balansare', [26, 27]),
];

String _changedLabel(int count) =>
    count == 1 ? '1 parametru modificat' : '$count parametri modificați';

class ParameterPage extends StatefulWidget {
  final BmsController c;
  final bool serviceMode;
  final Future<void> Function()? onService;
  final VoidCallback? onLock, onChangePassword;
  const ParameterPage(
      {super.key,
      required this.c,
      this.serviceMode = false,
      this.onService,
      this.onLock,
      this.onChangePassword});
  @override
  State<ParameterPage> createState() => _ParameterPageState();
}

class _ParameterPageState extends State<ParameterPage> {
  final fields = <int, TextEditingController>{};
  final interventionReason = TextEditingController();
  final fieldKeys = <int, GlobalKey>{};
  final fieldFocus = <int, FocusNode>{};
  final groupControllers = <String, ExpansionTileController>{};
  final fieldErrors = <int, String>{};
  late Map<int, int> originalValues;
  bool acknowledged = false,
      saving = false,
      refreshing = false,
      asking = false,
      leaving = false,
      syncing = false,
      initialLoading = true;
  String error = '';
  String initialError = '';
  late final String batteryId;
  late final String batteryName;
  late final bool large;
  ConfigSnapshot? restoring;
  ConfigSnapshot? initial;
  BmsController get c => widget.c;
  bool get sameBattery => c.selected?.id == batteryId;
  bool get sameUnits => c.sample != null && (c.sample!.fet & 128 != 0) == large;
  bool get editable =>
      widget.serviceMode &&
      c.service.unlocked &&
      sameBattery &&
      sameUnits &&
      c.fresh &&
      !c.monitoringOnly &&
      !saving &&
      !refreshing &&
      c.chemistry != Chemistry.unknown;
  bool get initialAvailable =>
      initial != null &&
      sameBattery &&
      sameUnits &&
      c.configCompatible(initial!);
  int? value(Parameter p) {
    final number =
        double.tryParse(fields[p.id]!.text.trim().replaceAll(',', '.'));
    if (number == null) return null;
    try {
      return p.encode(number, largeUnits: large);
    } catch (_) {
      return null;
    }
  }

  int get changedCount =>
      parameters.where((p) => value(p) != originalValues[p.id]).length;
  bool get dirty =>
      widget.serviceMode &&
      (changedCount > 0 || interventionReason.text.trim().isNotEmpty);
  String displayValue(Parameter p, int raw) =>
      p.decode(raw, largeUnits: large).toStringAsFixed(p.decimals);
  @override
  void initState() {
    super.initState();
    batteryId = c.selected!.id;
    batteryName = c.selected!.name;
    large = c.sample!.fet & 128 != 0;
    originalValues = Map.of(c.parameterValues);
    for (final group in _parameterGroups) {
      groupControllers[group.$1] = ExpansionTileController();
    }
    for (final p in parameters) {
      fieldKeys[p.id] = GlobalKey();
      fieldFocus[p.id] = FocusNode();
      fields[p.id] =
          TextEditingController(text: displayValue(p, c.parameterValues[p.id]!))
            ..addListener(() {
              if (!mounted || syncing) return;
              setState(() {
                restoring = null;
                acknowledged = false;
                fieldErrors.remove(p.id);
                error = '';
              });
            });
    }
    interventionReason.addListener(() {
      if (mounted && !syncing) setState(() {});
    });
    unawaited(loadInitial());
  }

  Future<void> loadInitial() async {
    try {
      final saved = await c.store.configs(batteryId);
      if (!mounted) return;
      setState(() {
        initial = saved.where((s) => s.kind == 'initial').firstOrNull;
        initialError = initial == null
            ? 'Nu există o configurație inițială salvată pentru această baterie.'
            : '';
      });
    } catch (_) {
      if (mounted) {
        setState(
            () => initialError = 'Valorile inițiale nu au putut fi încărcate.');
      }
    } finally {
      if (mounted) setState(() => initialLoading = false);
    }
  }

  Future<bool> confirmDiscard(String action) async {
    if (!dirty) return true;
    if (asking || saving || refreshing) return false;
    asking = true;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Modificări nesalvate'),
                content: Text(
                    'Ai modificări în formularul Service. $action va renunța la ele.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Continuă editarea')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Renunță')),
                ]));
    asking = false;
    return mounted && accepted == true;
  }

  Future<void> requestLeave() async {
    if (saving || refreshing || leaving) return;
    if (!await confirmDiscard('Ieșirea')) return;
    if (!mounted) return;
    setState(() => leaving = true);
    Navigator.pop(context);
  }

  Future<void> requestLock() async {
    if (await confirmDiscard('Blocarea sesiunii')) {
      if (mounted) widget.onLock?.call();
    }
  }

  void applyValues(Map<int, int> values, {ConfigSnapshot? snapshot}) {
    syncing = true;
    for (final p in parameters) {
      fields[p.id]!.text = displayValue(p, values[p.id]!);
    }
    syncing = false;
    restoring = snapshot;
    acknowledged = false;
    fieldErrors.clear();
    error = '';
  }

  Future<void> loadSnapshot(ConfigSnapshot snapshot) async {
    if (!await confirmDiscard('Încărcarea configurației')) return;
    if (!mounted) return;
    try {
      if (!sameBattery || !sameUnits || !widget.serviceMode) {
        throw StateError('Redeschide modul Service pentru bateria selectată.');
      }
      final values = c.restorationValues(snapshot);
      setState(() {
        applyValues(values, snapshot: snapshot);
        interventionReason.text = snapshot.kind == 'initial'
            ? 'Revenire la configurația inițială'
            : 'Restaurare copie configurație';
      });
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    }
  }

  void resetParameter(Parameter p) {
    if (!editable || !initialAvailable) return;
    try {
      final values = c.restorationValues(initial!);
      fields[p.id]!.text = displayValue(p, values[p.id]!);
      if (interventionReason.text.trim().isEmpty) {
        interventionReason.text = 'Revenire la valoarea inițială: ${p.label}';
      }
    } catch (e) {
      setState(() => error = validationMessage(e));
    }
  }

  void syncFields() {
    originalValues = Map.of(c.parameterValues);
    applyValues(originalValues);
    syncing = true;
    interventionReason.clear();
    syncing = false;
  }

  Future<void> openService() async {
    await widget.onService?.call();
    if (mounted && sameBattery && c.parameterValues.length == 32) {
      setState(syncFields);
    }
  }

  Future<void> reload() async {
    if (!await confirmDiscard('Recitirea parametrilor')) return;
    if (!mounted) return;
    setState(() => refreshing = true);
    try {
      if (c.selected?.id != batteryId) {
        throw StateError(
            'Bateria selectată s-a schimbat. Redeschide parametrii.');
      }
      await c.readParameters();
      if (!mounted) return;
      if (!sameBattery) {
        throw StateError(
            'Bateria selectată s-a schimbat. Redeschide parametrii.');
      }
      setState(syncFields);
      await loadInitial();
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  Future<void> copies() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      final saved = await c.store.configs(batteryId);
      if (!mounted) return;
      final chosen = await showModalBottomSheet<ConfigSnapshot>(
          context: context,
          isScrollControlled: true,
          builder: (context) => AnimatedBuilder(
              animation: c,
              builder: (context, _) => SafeArea(
                  child: SizedBox(
                      height: MediaQuery.sizeOf(context).height * .75,
                      child: Column(children: [
                        const Padding(
                            padding: EdgeInsets.all(RonicSpace.page),
                            child:
                                RonicMenuHeader(title: 'Copii configurație')),
                        const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                                'Configurația inițială este prima citire salvată pe acest telefon. Nu este o resetare garantată la valorile din fabrică. Restaurarea include parametrii editabili.')),
                        TextButton.icon(
                            icon: const Icon(Icons.ios_share),
                            label: const Text('Exportă copiile'),
                            onPressed: saved.isEmpty
                                ? null
                                : () async {
                                    try {
                                      final dir = await getTemporaryDirectory();
                                      final file = File(
                                          '${dir.path}/ronic_config_${DateTime.now().millisecondsSinceEpoch}.json');
                                      await file.writeAsString(
                                          const JsonEncoder.withIndent('  ')
                                              .convert({
                                            'schemaVersion': 1,
                                            'application': appName,
                                            'snapshots': saved
                                                .map((s) => s.toJson())
                                                .toList()
                                          }),
                                          flush: true);
                                      await Share.shareXFiles(
                                          [XFile(file.path)],
                                          text: 'Copii configurație $appName');
                                    } catch (e) {
                                      if (context.mounted) {
                                        showUserFailure(context, e,
                                            message:
                                                'Copiile nu au putut fi exportate. Reîncearcă.');
                                      }
                                    }
                                  }),
                        if (!widget.serviceMode || !c.service.unlocked)
                          Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                  'Deschide modul Service pentru restaurare.',
                                  style:
                                      TextStyle(color: context.tones.warning))),
                        Expanded(
                            child: saved.isEmpty
                                ? const Center(
                                    child: Text(
                                        'Nu există încă o configurație salvată.'))
                                : ListView(children: [
                                    for (final snapshot in saved)
                                      ListTile(
                                          leading: Icon(
                                              snapshot.kind == 'initial'
                                                  ? Icons.flag_outlined
                                                  : Icons.history),
                                          title: Text(snapshot.kind == 'initial'
                                              ? 'Configurație inițială'
                                              : 'Înainte de modificare'),
                                          subtitle: Text(
                                              '${dateTime(snapshot.time)}\n${snapshot.model} · ${snapshot.cellCount} celule'),
                                          trailing: const Icon(Icons.restore),
                                          enabled: widget.serviceMode &&
                                              c.service.unlocked &&
                                              sameBattery &&
                                              sameUnits &&
                                              !saving,
                                          onTap: () =>
                                              Navigator.pop(context, snapshot)),
                                  ])),
                      ])))));
      if (chosen == null || !mounted) return;
      await loadSnapshot(chosen);
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    }
  }

  @override
  void dispose() {
    for (final field in fields.values) {
      field.dispose();
    }
    for (final focus in fieldFocus.values) {
      focus.dispose();
    }
    interventionReason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() {
      error = '';
      fieldErrors.clear();
    });
    try {
      c.service.requireUnlocked();
      if (!widget.serviceMode) {
        throw StateError('Deschide modul Service pentru modificări.');
      }
      if (!sameBattery || !sameUnits || c.parameterValues.length != 32) {
        throw StateError(
            'Recitește configurația curentă înainte de modificare.');
      }
      if (!mapEquals(originalValues, c.parameterValues)) {
        throw StateError(
            'Configurația citită s-a schimbat. Recitește parametrii înainte de modificare.');
      }
      final next = Map<int, int>.of(originalValues), changes = <Parameter>[];
      for (final p in parameters) {
        final raw = value(p);
        if (raw == null) {
          fieldErrors[p.id] =
              'Introdu o valoare între ${p.min} și ${p.max} ${p.unit}.';
        } else {
          next[p.id] = raw;
          if (raw != originalValues[p.id]) changes.add(p);
        }
      }
      if (fieldErrors.isNotEmpty) {
        final id = fieldErrors.keys.first;
        setState(() => error = 'Verifică valoarea marcată în formular.');
        final group = _parameterGroups.firstWhere((g) => g.$3.contains(id));
        groupControllers[group.$1]!.expand();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final fieldContext = fieldKeys[id]!.currentContext;
          if (fieldContext != null) {
            unawaited(Scrollable.ensureVisible(fieldContext,
                duration: const Duration(milliseconds: 200), alignment: .2));
            fieldFocus[id]!.requestFocus();
          }
        });
        return;
      }
      validateParameters(next, c.chemistry, c.sample!,
          preservedValues: restoring?.values ?? c.parameterValues);
      if (changes.isEmpty) {
        setState(() => error = 'Nu există modificări de salvat.');
        return;
      }
      if (interventionReason.text.trim().isEmpty) {
        throw ArgumentError('Completează motivul intervenției.');
      }
      if (!acknowledged) {
        throw ArgumentError(
            'Confirmă verificarea valorilor în specificația bateriei.');
      }
      final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Confirmă modificările'),
                  content: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        Text('$batteryName · ${_changedLabel(changes.length)}'),
                        const SizedBox(height: 16),
                        for (final p in changes)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(p.label,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 6),
                                    Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                              child: Text(
                                                  'Actuală\n${displayValue(p, originalValues[p.id]!)} ${p.unit}')),
                                          const SizedBox(width: 12),
                                          Expanded(
                                              child: Text(
                                                  'Nouă\n${displayValue(p, next[p.id]!)} ${p.unit}',
                                                  style: TextStyle(
                                                      color: context
                                                          .tones.accentGreen))),
                                        ]),
                                  ])),
                        const Text(
                            'Dacă legătura se întrerupe, unele valori pot fi deja modificate. Recitește configurația înainte să continui.'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Renunță')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Aplică modificările'))
                  ]));
      if (accepted != true || !mounted) return;
      c.service.requireUnlocked();
      if (!sameBattery ||
          !sameUnits ||
          !mapEquals(originalValues, c.parameterValues)) {
        throw StateError(
            'Bateria sau configurația s-a schimbat. Redeschide parametrii.');
      }
      setState(() => saving = true);
      await c.saveParameters(next,
          restoreFrom: restoring, reason: interventionReason.text);
      if (mounted) {
        showSavedMessage(
            context, 'Modificările au fost salvate și verificate.');
        setState(() {
          syncFields();
          interventionReason.clear();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = validationMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: c,
      builder: (context, _) => PopScope(
            canPop: !saving && !refreshing && (leaving || !dirty),
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && dirty) unawaited(requestLeave());
            },
            child: Scaffold(
                appBar: RonicAppBar(
                    textScaler: MediaQuery.textScalerOf(context),
                    title: widget.serviceMode
                        ? 'Mod Service'
                        : 'Parametrii bateriei',
                    automaticallyImplyLeading: !saving && !refreshing,
                    actions: [
                      IconButton(
                          tooltip: 'Recitește configurația',
                          onPressed: saving ||
                                  refreshing ||
                                  !c.canControl ||
                                  !sameBattery
                              ? null
                              : reload,
                          icon: const Icon(Icons.refresh)),
                      IconButton(
                          tooltip: 'Copii și restaurare',
                          onPressed: saving || refreshing || !sameBattery
                              ? null
                              : copies,
                          icon: const Icon(Icons.restore)),
                    ]),
                bottomNavigationBar: Material(
                    color: context.tones.surface,
                    child: SafeArea(
                        top: false,
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                                RonicSpace.page, 12, RonicSpace.page, 16),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (widget.serviceMode && changedCount > 0)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: Text(_changedLabel(changedCount),
                                            key: const Key(
                                                'parameter-change-count'),
                                            style: TextStyle(
                                                color: context
                                                    .tones.accentOrange))),
                                  if (error.isNotEmpty)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: Semantics(
                                            liveRegion: true,
                                            child: Text(error,
                                                style: TextStyle(
                                                    color:
                                                        context.tones.error)))),
                                  saveButton(),
                                ])))),
                body: SafeArea(
                    bottom: false,
                    child: ListView(
                        padding: const EdgeInsets.all(RonicSpace.page),
                        children: [
                          Text(batteryName,
                              style: Theme.of(context).textTheme.titleMedium),
                          if (widget.serviceMode)
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.lock_open,
                                    color: context.tones.accentGreen),
                                title: const Text('Service deblocat'),
                                trailing: const ContextHelpButton(
                                    title: 'Sesiunea Service',
                                    text:
                                        'Sesiunea durează cel mult 15 minute și se blochează când aplicația trece în fundal. Pragurile trebuie să respecte specificația celulelor și a bateriei. Salvarea creează o copie a configurației și verifică valorile prin recitire.'))
                          else
                            const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Text('Doar vizualizare')),
                          if (widget.serviceMode) ...[
                            Wrap(spacing: 12, children: [
                              TextButton.icon(
                                  onPressed:
                                      saving || refreshing ? null : requestLock,
                                  icon: const Icon(Icons.lock_outline),
                                  label: const Text('Blochează Service')),
                              TextButton(
                                  onPressed: saving || refreshing
                                      ? null
                                      : widget.onChangePassword,
                                  child: const Text('Schimbă parola')),
                            ]),
                            const SizedBox(height: 12),
                          ],
                          if (!sameBattery)
                            Notice(
                                icon: Icons.info_outline,
                                color: context.tones.warning,
                                text:
                                    'Bateria selectată s-a schimbat. Redeschide parametrii pentru a continua.')
                          else if (!sameUnits)
                            Notice(
                                icon: Icons.info_outline,
                                color: context.tones.warning,
                                text:
                                    'Formatul valorilor transmise de baterie s-a schimbat. Redeschide parametrii pentru a continua.')
                          else if (widget.serviceMode &&
                              (!c.fresh ||
                                  c.monitoringOnly ||
                                  c.testingConnection ||
                                  c.connecting ||
                                  (c.sample?.fet ?? 0) & 0x40 != 0))
                            Notice(
                                icon: Icons.info_outline,
                                color: context.tones.warning,
                                text: c.controlUnavailableReason ??
                                    'Așteaptă o citire recentă a bateriei.'),
                          if (restoring != null)
                            Notice(
                                icon: Icons.restore,
                                color: context.tones.warning,
                                text:
                                    'Copia din ${dateTime(restoring!.time)} este pregătită pentru restaurare. Verifică diferențele înainte de a aplica modificările.'),
                          Text(
                              'Profil: ${chemistryName(c.chemistry)} · ${c.sample?.cellCount ?? 0} celule',
                              style: TextStyle(color: context.tones.muted)),
                          if (initialLoading)
                            const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Text('Încarc valorile inițiale…'))
                          else if (initialAvailable)
                            Row(children: [
                              Expanded(
                                  child: widget.serviceMode
                                      ? OutlinedButton.icon(
                                          key: const Key(
                                              'parameter-reset-initial'),
                                          onPressed: editable
                                              ? () => loadSnapshot(initial!)
                                              : null,
                                          icon: const Icon(
                                              Icons.settings_backup_restore),
                                          label: const Text(
                                              'Încarcă valorile inițiale'))
                                      : Text(
                                          'Reper salvat: ${dateTime(initial!.time)}',
                                          style: TextStyle(
                                              color: context.tones.muted))),
                              ContextHelpButton(
                                  title: 'Valorile inițiale',
                                  text:
                                      'Prima configurație salvată pentru această baterie pe acest telefon, la ${dateTime(initial!.time)}. '
                                      'Acest reper rămâne păstrat după modificări. Valorile sunt cele salvate atunci și pot fi diferite de setările din fabrică. '
                                      'Verifică și confirmă valorile înainte de a le aplica bateriei.'),
                            ])
                          else
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Text(
                                    initialError.isNotEmpty
                                        ? initialError
                                        : 'Configurația inițială salvată nu corespunde bateriei sau unităților curente.',
                                    style:
                                        TextStyle(color: context.tones.muted))),
                          if (c.chemistry == Chemistry.unknown)
                            Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                    'Selectează chimia bateriei din pagina Config pentru a permite modificări.',
                                    style: TextStyle(
                                        color: context.tones.warning))),
                          const SizedBox(height: 20),
                          Column(key: const Key('parameter-groups'), children: [
                            for (final group in _parameterGroups)
                              Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: ExpansionTile(
                                      key: Key('parameter-group-${group.$1}'),
                                      controller: groupControllers[group.$1],
                                      initiallyExpanded: group.$1 == 'capacity',
                                      maintainState: true,
                                      title: Text(group.$2),
                                      childrenPadding:
                                          const EdgeInsets.fromLTRB(
                                              14, 8, 14, 0),
                                      children: [
                                        for (final id in group.$3)
                                          parameterField(parameters
                                              .firstWhere((p) => p.id == id)),
                                      ])),
                          ]),
                          if (widget.serviceMode) ...[
                            TextField(
                                key: const Key('parameter-intervention-reason'),
                                controller: interventionReason,
                                enabled: editable,
                                maxLength: 1000,
                                minLines: 1,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                    labelText: 'Motivul intervenției Service',
                                    hintText:
                                        'De exemplu: configurare conform fișei bateriei')),
                            CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: acknowledged,
                                onChanged: !editable
                                    ? null
                                    : (v) => setState(
                                        () => acknowledged = v ?? false),
                                title: const Text(
                                    'Am verificat valorile în specificația bateriei.',
                                    style:
                                        TextStyle(fontSize: RonicType.body))),
                          ],
                        ]))),
          ));

  Widget parameterField(Parameter p) {
    final changed = value(p) != originalValues[p.id];
    return Padding(
        key: fieldKeys[p.id],
        padding: const EdgeInsets.only(bottom: 20),
        child: TextField(
            key: Key('parameter-${p.id}'),
            controller: fields[p.id],
            focusNode: fieldFocus[p.id],
            enabled: editable,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            decoration: InputDecoration(
                labelText: p.label,
                suffixText: p.unit,
                labelStyle: changed
                    ? TextStyle(color: context.tones.accentOrange)
                    : null,
                helperText: initialAvailable
                    ? 'Inițial: ${displayValue(p, initial!.values[p.id]!)} ${p.unit}${changed ? ' · modificat' : ''}'
                    : changed
                        ? 'Modificat'
                        : null,
                helperMaxLines: 3,
                errorText: fieldErrors[p.id],
                errorMaxLines: 3,
                suffixIcon: editable &&
                        initialAvailable &&
                        value(p) != initial!.values[p.id]
                    ? IconButton(
                        key: Key('reset-parameter-${p.id}'),
                        tooltip: 'Revino la valoarea inițială · ${p.label}',
                        onPressed: () => resetParameter(p),
                        icon: const Icon(Icons.undo))
                    : null)));
  }

  Widget saveButton() => SizedBox(
      key: const Key('parameter-save-button'),
      width: double.infinity,
      child: !widget.serviceMode
          ? FilledButton.icon(
              onPressed:
                  sameBattery && widget.onService != null ? openService : null,
              icon: const Icon(Icons.lock_outline),
              label: const Text('Modifică în Service'))
          : FilledButton.icon(
              onPressed: saving ||
                      refreshing ||
                      changedCount == 0 ||
                      !c.service.unlocked ||
                      !sameBattery ||
                      !sameUnits ||
                      c.parameterValues.length != 32 ||
                      !acknowledged ||
                      !c.canControl ||
                      c.chemistry == Chemistry.unknown
                  ? null
                  : save,
              icon: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: Text(saving
                  ? 'Se scrie și se verifică…'
                  : restoring != null
                      ? 'Revizuiește restaurarea'
                      : 'Revizuiește modificările')));
}
