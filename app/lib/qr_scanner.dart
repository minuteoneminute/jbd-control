import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'battery_qr.dart';
import 'widgets.dart';
import 'branding.dart';

class BatteryQrScanner extends StatefulWidget {
  const BatteryQrScanner({super.key});
  @override
  State<BatteryQrScanner> createState() => _BatteryQrScannerState();
}

class _BatteryQrScannerState extends State<BatteryQrScanner>
    with WidgetsBindingObserver {
  final camera = MobileScannerController(
      autoStart: false, formats: const [BarcodeFormat.qrCode]);
  final manual = TextEditingController();
  bool completed = false, starting = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  Future<void> start() async {
    if (!mounted || completed || starting) return;
    starting = true;
    try {
      await camera.start();
    } catch (_) {
      if (mounted) {
        setState(() => error =
            'Camera nu este disponibilă. Permite accesul la cameră din setările Android sau introdu MAC-ul manual.');
      }
    } finally {
      starting = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!camera.value.isInitialized ||
        camera.value.error != null ||
        completed) {
      return;
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(start());
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(camera.stop());
    }
  }

  Future<void> accept(String value) async {
    if (completed) return;
    try {
      final mac = batteryMacFromQr(value);
      completed = true;
      try {
        await camera.stop();
      } catch (_) {/* Manual entry also works without a camera. */}
      if (mounted) Navigator.pop(context, mac);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(camera.dispose());
    manual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: RonicAppBar(
            textScaler: MediaQuery.textScalerOf(context),
            title: 'Scanează QR-ul bateriei',
            actions: [
              IconButton(
                  tooltip: 'Lanternă',
                  onPressed: () async {
                    try {
                      await camera.toggleTorch();
                    } catch (_) {/* No torch available. */}
                  },
                  icon: const Icon(Icons.flashlight_on_outlined)),
            ]),
        body: SafeArea(
            child: Column(children: [
          Expanded(
              child: Stack(alignment: Alignment.center, children: [
            MobileScanner(
                controller: camera,
                onDetect: (capture) {
                  if (!mounted || completed) return;
                  final values = capture.barcodes
                      .map((b) => b.rawValue)
                      .whereType<String>()
                      .toSet();
                  if (values.length > 1) {
                    setState(() => error =
                        'Sunt mai multe coduri în cadru. Îndreaptă camera spre o singură etichetă.');
                  } else if (values.isNotEmpty) {
                    unawaited(accept(values.single));
                  }
                },
                errorBuilder: (_, __, ___) => const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                            'Camera nu este disponibilă. Poți introduce MAC-ul manual.',
                            textAlign: TextAlign.center)))),
            IgnorePointer(
                child: Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                        border: Border.all(color: ronicGreen, width: 3),
                        borderRadius: BorderRadius.circular(20)))),
          ])),
          Padding(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text(
                    'Încadrează un singur QR. Aplicația caută și conectează numai MAC-ul de pe etichetă.',
                    textAlign: TextAlign.center),
                if (error.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error,
                          style: TextStyle(color: context.tones.warning))),
                const SizedBox(height: 12),
                TextField(
                    controller: manual,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                        labelText: 'MAC manual',
                        hintText: 'AA:BB:CC:DD:EE:FF',
                        suffixIcon: IconButton(
                            tooltip: 'Folosește acest MAC',
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: () => accept(manual.text))),
                    onSubmitted: accept),
              ])),
        ])),
      );
}
