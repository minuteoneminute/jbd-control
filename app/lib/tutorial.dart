import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'branding.dart';
import 'energy_flow.dart';
import 'palette.dart';
import 'protocol.dart';
import 'system_summary.dart';

const tutorialSeenKey = 'ronicGuideSeenVersion';
const tutorialVersion = 1;

enum TutorialAction { start, demo }

Future<void> openRonicTutorial(BuildContext context,
    {VoidCallback? onDemo, bool remember = true}) async {
  final action = await Navigator.push<TutorialAction>(
      context,
      MaterialPageRoute<TutorialAction>(
          builder: (_) => RonicTutorialPage(offerDemo: onDemo != null)));
  if (remember) {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(tutorialSeenKey, tutorialVersion);
    } catch (_) {
      // The guide must never prevent access to the application.
    }
  }
  if (context.mounted && action == TutorialAction.demo) onDemo?.call();
}

/// Keeps the real workspace mounted; opening a guide never claims a device.
class TutorialGate extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final VoidCallback? onDemo;
  const TutorialGate(
      {super.key, required this.child, required this.enabled, this.onDemo});
  @override
  State<TutorialGate> createState() => _TutorialGateState();
}

class _TutorialGateState extends State<TutorialGate> {
  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check()));
    }
  }

  Future<void> _check() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted ||
          !widget.enabled ||
          (prefs.getInt(tutorialSeenKey) ?? 0) >= tutorialVersion ||
          ModalRoute.of(context)?.isCurrent != true) return;
      await openRonicTutorial(context, onDemo: widget.onDemo);
    } catch (_) {
      // A storage failure leaves the normal workspace available.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TutorialStep {
  final String title, text;
  const _TutorialStep(this.title, this.text);
}

const _steps = [
  _TutorialStep(
      appTagline,
      'Bateria și energia solară, într-o singură aplicație. '
      'Descoperă cum urmărești sistemul tău cu Ronic Smart Manager.'),
  _TutorialStep(
      'Începe cu bateria',
      'Scanează și conectează bateria prin Bluetooth. Vezi nivelul de încărcare, '
          'temperatura și energia disponibilă. Poți folosi aplicația și doar cu bateria.'),
  _TutorialStep(
      'Adaugă energia solară',
      'Conectează controlerul solar și asociază-l cu bateria pe care o încarcă. '
          'Graficul reunește fluxurile când ambele dispozitive au citiri actuale. '
          'Dispozitivele independente își păstrează informațiile separate.'),
  _TutorialStep(
      'Detaliile, la o atingere',
      'Atinge bateria sau controlerul din grafic ori din cardurile de dedesubt. '
          'Ai acces la celule, temperaturi, configurare și comenzile disponibile.'),
  _TutorialStep(
      'Vezi cum evoluează energia',
      'Deschide Istoric pentru grafice și evoluția măsurătorilor. '
          'Alege perioada și urmărește valorile în timp. '
          'Rapoartele și exporturile sunt disponibile din Setări.'),
  _TutorialStep(
      'Explorează în ritmul tău',
      'Încearcă modul demo cu un sistem complet, grafice și comenzi simulate. '
          'Schimbă scenariul între soare, nori, noapte și consum ridicat. '
          'Poți relua acest ghid oricând din Setări.'),
];

class RonicTutorialPage extends StatefulWidget {
  final bool offerDemo;
  const RonicTutorialPage({super.key, this.offerDemo = true});
  @override
  State<RonicTutorialPage> createState() => _RonicTutorialPageState();
}

class _RonicTutorialPageState extends State<RonicTutorialPage> {
  int step = 0;
  bool get last => step == _steps.length - 1;
  void _close(TutorialAction action) => Navigator.pop(context, action);
  @override
  Widget build(BuildContext context) => PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (step > 0) {
          setState(() => step--);
        } else {
          _close(TutorialAction.start);
        }
      },
      child: Scaffold(
          appBar: AppBar(
              automaticallyImplyLeading: false,
              toolbarHeight: 60,
              title: const RonicLogo(width: 100, height: 40),
              actions: [
                TextButton(
                    key: const Key('tutorial-skip'),
                    onPressed: () => _close(TutorialAction.start),
                    child: const Text('Sari peste',
                        style: TextStyle(fontSize: 12))),
                const SizedBox(width: 8),
              ]),
          body: SafeArea(
              top: false,
              child: Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                              liveRegion: true,
                              child: Text(
                                  'Pasul ${step + 1} din ${_steps.length}',
                                  key: const Key('tutorial-progress'),
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: context.tones.muted))),
                          const SizedBox(height: 8),
                          ExcludeSemantics(
                              child: Row(children: [
                            for (var i = 0; i < _steps.length; i++)
                              Expanded(
                                  child: Container(
                                      height: 3,
                                      margin: EdgeInsets.only(
                                          right:
                                              i == _steps.length - 1 ? 0 : 6),
                                      decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          color: i <= step
                                              ? context.tones.accentGreen
                                              : context.tones.outline))),
                          ])),
                        ])),
                Expanded(
                    child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        child: SingleChildScrollView(
                            key: ValueKey('tutorial-step-$step'),
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                            child: Center(
                                child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 480),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _TutorialArt(step: step),
                                          const SizedBox(height: 12),
                                          Text(_steps[step].title,
                                              key: const Key('tutorial-title'),
                                              style: TextStyle(
                                                  fontSize:
                                                      MediaQuery.sizeOf(context)
                                                                  .height <
                                                              640
                                                          ? 19
                                                          : 21,
                                                  height: 1.15,
                                                  fontWeight: FontWeight.w600)),
                                          const SizedBox(height: 12),
                                          Text(_steps[step].text,
                                              key: const Key(
                                                  'tutorial-description'),
                                              style: TextStyle(
                                                  fontSize:
                                                      MediaQuery.sizeOf(context)
                                                                  .height <
                                                              640
                                                          ? 12
                                                          : 13,
                                                  height: 1.45,
                                                  color: context.tones.muted)),
                                        ])))))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Center(
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(children: [
                                    if (step > 0) ...[
                                      IconButton.outlined(
                                          key: const Key('tutorial-back'),
                                          tooltip: 'Înapoi',
                                          onPressed: () =>
                                              setState(() => step--),
                                          icon: const Icon(Icons.arrow_back)),
                                      const SizedBox(width: 10),
                                    ],
                                    Expanded(
                                        flex: step == 0 ? 1 : 2,
                                        child: FilledButton(
                                            key: const Key('tutorial-next'),
                                            onPressed: last
                                                ? () =>
                                                    _close(TutorialAction.start)
                                                : () => setState(() => step++),
                                            child: Text(
                                                last ? 'Începe' : 'Înainte'))),
                                  ]),
                                  if (last && widget.offerDemo) ...[
                                    const SizedBox(height: 4),
                                    TextButton.icon(
                                        key: const Key('tutorial-demo'),
                                        onPressed: () =>
                                            _close(TutorialAction.demo),
                                        icon: const Icon(
                                            Icons.play_circle_outline,
                                            size: 18),
                                        label: const Text('Încearcă demo-ul')),
                                  ],
                                ])))),
              ]))));
}

class _TutorialArt extends StatelessWidget {
  final int step;
  const _TutorialArt({required this.step});
  @override
  Widget build(BuildContext context) {
    final at = DateTime(2026, 6, 1, 12);
    final compact = MediaQuery.sizeOf(context).height < 640;
    final previewHeight = compact ? 112.0 : 180.0;
    return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(context.tones.accentGreen.withOpacity(.06),
                      context.tones.surface),
                  context.tones.surface
                ]),
            border: Border.all(color: context.tones.outline.withOpacity(.45))),
        child: Column(children: [
          if (step <= 2)
            ExcludeSemantics(
                child: SizedBox(
                    height: previewHeight,
                    child: Center(
                        child: AspectRatio(
                            aspectRatio: step == 1 ? 320 / 190 : 320 / 248,
                            child: step == 1
                                ? BatteryFlowDiagram(
                                    sample: BatterySample(
                                        time: at,
                                        voltage: 13.28,
                                        current: 26.36,
                                        remaining: 78,
                                        capacity: 100,
                                        cycles: 146,
                                        soc: 78,
                                        balance: 0,
                                        protections: 0,
                                        fet: 3,
                                        cellCount: 4,
                                        firmware: '2.1',
                                        production: '2025-05-18',
                                        temperatures: const [26.4]),
                                    fresh: true,
                                    onBatteryTap: () {})
                                : EnergyFlowDiagram(
                                    snapshot: SystemSnapshot.simulated(
                                        time: at,
                                        solarW: 684,
                                        solarA: 51.51,
                                        batteryW: 350,
                                        batteryA: 26.36),
                                    soc: 78,
                                    panelWatts: 720,
                                    batteryTemperature: 26.4,
                                    controllerTemperature: 38.5))))),
          if (step == 3)
            LayoutBuilder(
                builder: (context, box) =>
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      for (final item in [
                        (Icons.grid_view_rounded, 'Celule'),
                        (Icons.thermostat, 'Temperaturi'),
                        (Icons.tune, 'Configurare'),
                        (Icons.power_settings_new, 'Comenzi'),
                      ])
                        SizedBox(
                            width: (box.maxWidth - 10) / 2,
                            child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 10),
                                decoration: BoxDecoration(
                                    color: context.tones.surface,
                                    borderRadius: BorderRadius.circular(12)),
                                child: Row(children: [
                                  Icon(item.$1,
                                      size: 20,
                                      color: context.tones.accentGreen),
                                  const SizedBox(width: 6),
                                  Expanded(
                                      child: Text(item.$2,
                                          style:
                                              const TextStyle(fontSize: 11))),
                                ]))),
                    ])),
          if (step == 4) ...[
            SizedBox(
                height: math.min(156, previewHeight),
                width: double.infinity,
                child: ExcludeSemantics(
                    child: CustomPaint(
                        painter: _TutorialChartPainter(context.tones)))),
            const SizedBox(height: 8),
            Wrap(spacing: 18, runSpacing: 6, children: [
              _legend(context, 'Baterie', context.tones.accentGreen),
              _legend(context, 'Solar', context.tones.accentOrange),
            ]),
          ],
          if (step == 5) ...[
            const SizedBox(height: 6),
            Icon(Icons.play_circle_outline,
                size: compact ? 36 : 60, color: context.tones.accentGreen),
            const SizedBox(height: 10),
            Text('Sistem complet în modul demo',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: compact ? 12 : 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final item in [
                    (Icons.wb_sunny_outlined, 'Soare'),
                    (Icons.cloud_outlined, 'Nori'),
                    (Icons.nightlight_outlined, 'Noapte'),
                    (Icons.bolt, 'Consum'),
                    (Icons.warning_amber, 'Alertă')
                  ])
                    Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                            color: context.tones.surface,
                            borderRadius: BorderRadius.circular(10)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(item.$1,
                              size: 14, color: context.tones.accentOrange),
                          const SizedBox(width: 4),
                          Text(item.$2, style: const TextStyle(fontSize: 10)),
                        ])),
                ]),
          ],
          const SizedBox(height: 10),
          Text(step == 5 ? 'Date și comenzi simulate' : 'Exemplu de afișare',
              style: TextStyle(fontSize: 10, color: context.tones.muted)),
        ]));
  }

  Widget _legend(BuildContext context, String label, Color color) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.circle, size: 7, color: color),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, color: context.tones.muted)),
      ]);
}

class _TutorialChartPainter extends CustomPainter {
  final RonicPalette palette;
  const _TutorialChartPainter(this.palette);
  @override
  void paint(Canvas canvas, Size size) {
    final plot =
        Rect.fromLTWH(8, 14, math.max(1, size.width - 16), size.height - 28);
    for (var i = 0; i < 4; i++) {
      final y = plot.top + plot.height * i / 3;
      canvas.drawLine(
          Offset(plot.left, y),
          Offset(plot.right, y),
          Paint()
            ..color = palette.outline.withOpacity(.5)
            ..strokeWidth = .7);
    }
    for (final solar in [true, false]) {
      final line = Path();
      for (var i = 0; i <= 96; i++) {
        final x = i / 96;
        final daylight = math.max(0.0, math.sin((x - .23) / .56 * math.pi));
        final value = solar
            ? daylight * .84
            : daylight * .60 + .06 * math.sin(x * 12) + .08;
        final point = Offset(
            plot.left + x * plot.width, plot.bottom - value * plot.height);
        if (i == 0) {
          line.moveTo(point.dx, point.dy);
        } else {
          line.lineTo(point.dx, point.dy);
        }
      }
      final color = solar ? palette.accentOrange : palette.accentGreen;
      final area = Path.from(line)
        ..lineTo(plot.right, plot.bottom)
        ..lineTo(plot.left, plot.bottom)
        ..close();
      canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [color.withOpacity(.15), color.withOpacity(0)])
                .createShader(plot));
      canvas.drawPath(
          line,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(covariant _TutorialChartPainter old) =>
      palette != old.palette;
}
