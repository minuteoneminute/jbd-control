import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      autoStart: false,
      cameraResolution: const Size(1280, 720),
      formats: const [BarcodeFormat.qrCode]);
  final manual = TextEditingController();
  bool completed = false, starting = false;
  String error = '';
  String lastQr = '';

  void showQrContent() {
    final content = lastQr;
    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Conținutul QR-ului'),
                content: SingleChildScrollView(child: SelectableText(content)),
                actions: [
                  TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: content));
                        if (context.mounted) Navigator.pop(context);
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copiază')),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Închide')),
                ]));
  }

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
            'Camera nu este disponibilă. Permite accesul la cameră din setările telefonului sau introdu MAC-ul manual.');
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
            child: LayoutBuilder(
                builder: (context, bodyBox) => SingleChildScrollView(
                    child: ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: bodyBox.maxHeight),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SizedBox(
                                  height: max(160, bodyBox.maxHeight - 180),
                                  child: LayoutBuilder(builder: (context, box) {
                                    final side = max(
                                        0.0,
                                        min(
                                            240.0,
                                            min(box.maxWidth, box.maxHeight) -
                                                32));
                                    final scanWindow = Rect.fromCenter(
                                        center: Offset(box.maxWidth / 2,
                                            box.maxHeight / 2),
                                        width: side,
                                        height: side);
                                    return Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          MobileScanner(
                                              controller: camera,
                                              scanWindow: scanWindow,
                                              onDetect: (capture) {
                                                if (!mounted || completed) {
                                                  return;
                                                }
                                                lastQr = const JsonEncoder
                                                        .withIndent('  ')
                                                    .convert([
                                                  for (final b in capture
                                                      .barcodes
                                                      .take(8))
                                                    {
                                                      'format': b.format.name,
                                                      'text': b.rawValue
                                                          ?.substring(
                                                              0,
                                                              min(
                                                                  4096,
                                                                  b.rawValue!
                                                                      .length)),
                                                      'display': b.displayValue
                                                          ?.substring(
                                                              0,
                                                              min(
                                                                  4096,
                                                                  b.displayValue!
                                                                      .length)),
                                                      'byteCount':
                                                          b.rawBytes?.length,
                                                      'bytesHex': b.rawBytes
                                                          ?.take(256)
                                                          .map((v) => v
                                                              .toRadixString(16)
                                                              .padLeft(2, '0'))
                                                          .join(),
                                                    }
                                                ]);
                                                final values = capture.barcodes
                                                    .map((b) => b.rawValue
                                                                ?.isNotEmpty ==
                                                            true
                                                        ? b.rawValue
                                                        : b.displayValue
                                                                    ?.isNotEmpty ==
                                                                true
                                                            ? b.displayValue
                                                            : b.rawBytes == null
                                                                ? null
                                                                : utf8.decode(
                                                                    b.rawBytes!,
                                                                    allowMalformed:
                                                                        true))
                                                    .whereType<String>()
                                                    .toSet();
                                                if (values.length > 1) {
                                                  setState(() => error =
                                                      'Sunt mai multe coduri în cadru. Îndreaptă camera spre o singură etichetă.');
                                                } else if (values.isNotEmpty) {
                                                  unawaited(
                                                      accept(values.single));
                                                } else if (capture
                                                    .barcodes.isNotEmpty) {
                                                  setState(() => error =
                                                      'QR-ul a fost citit, dar nu conține un text MAC recunoscut. Vezi conținutul sau introdu MAC-ul manual.');
                                                }
                                              },
                                              errorBuilder: (_, __, ___) =>
                                                  const Center(
                                                      child: Padding(
                                                          padding:
                                                              EdgeInsets.all(
                                                                  24),
                                                          child: Text(
                                                              'Camera nu este disponibilă. Poți introduce MAC-ul manual.',
                                                              textAlign: TextAlign
                                                                  .center)))),
                                          IgnorePointer(
                                              child: Container(
                                                  width: side,
                                                  height: side,
                                                  decoration: BoxDecoration(
                                                      border: Border.all(
                                                          color: ronicGreen,
                                                          width: 3),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              20)))),
                                        ]);
                                  })),
                              Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                            'Încadrează un singur QR. Aplicația caută și conectează numai MAC-ul de pe etichetă.',
                                            textAlign: TextAlign.center),
                                        if (error.isNotEmpty)
                                          Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 8),
                                              child: Text(error,
                                                  style: TextStyle(
                                                      color: context
                                                          .tones.warning))),
                                        if (error.isNotEmpty &&
                                            lastQr.isNotEmpty)
                                          TextButton.icon(
                                              onPressed: showQrContent,
                                              icon: const Icon(
                                                  Icons.info_outline),
                                              label: const Text('Conținut QR')),
                                        const SizedBox(height: 12),
                                        TextField(
                                            controller: manual,
                                            autocorrect: false,
                                            enableSuggestions: false,
                                            textCapitalization:
                                                TextCapitalization.characters,
                                            textInputAction:
                                                TextInputAction.done,
                                            decoration: InputDecoration(
                                                labelText: 'MAC manual',
                                                hintText: 'AA:BB:CC:DD:EE:FF',
                                                suffixIcon: IconButton(
                                                    tooltip:
                                                        'Folosește acest MAC',
                                                    icon: const Icon(
                                                        Icons.arrow_forward),
                                                    onPressed: () =>
                                                        accept(manual.text))),
                                            onSubmitted: accept),
                                      ])),
                            ]))))),
      );
}
