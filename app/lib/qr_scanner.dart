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
      cameraResolution: const Size(1920, 1080),
      formats: const [BarcodeFormat.qrCode]);
  final manual = TextEditingController();
  Future<void> cameraWork = Future.value();
  bool completed = false, active = true, inspecting = false;
  bool changingZoom = false;
  double zoom = 0, pinchStartZoom = 0;
  String error = '';
  String cameraError = '';
  String lastQr = '';

  // Serialize native camera operations, including permission-dialog lifecycle
  // events. A pending start must not leave the camera running in the background.
  Future<void> syncCamera({bool restart = false}) {
    return cameraWork = cameraWork.then((_) async {
      try {
        if (!mounted || !active || completed || inspecting) {
          await camera.stop();
          return;
        }
        if (restart || camera.value.error != null) await camera.stop();
        await camera.start();
        if (!mounted || !active || completed || inspecting) {
          await camera.stop();
          return;
        }
        if (camera.value.isRunning && zoom != 0) {
          await camera.setZoomScale(zoom);
        }
        if (camera.value.isRunning && cameraError.isNotEmpty) {
          setState(() => cameraError = '');
        }
      } catch (_) {
        if (mounted && active && !completed && !inspecting) {
          setState(() => cameraError =
              'Camera nu este disponibilă. Permite accesul la cameră din setările Android și apasă „Repornește camera” sau introdu MAC-ul manual.');
        }
      }
    });
  }

  Future<void> restartCamera() async {
    setState(() {
      error = '';
      cameraError = '';
    });
    await syncCamera(restart: true);
  }

  Future<void> setZoom(double value) async {
    if (!mounted || completed || inspecting || !camera.value.isRunning) return;
    setState(() => zoom = value.clamp(0, 1));
    if (changingZoom) return;
    changingZoom = true;
    try {
      double applied;
      do {
        applied = zoom;
        await camera.setZoomScale(applied);
      } while (mounted && active && !completed && applied != zoom);
    } catch (_) {
      if (mounted && active && !completed && !inspecting) {
        setState(() => error =
            'Mărirea nu este disponibilă acum. Apropie telefonul de etichetă sau repornește camera.');
      }
    } finally {
      changingZoom = false;
    }
  }

  Future<void> showQrContent() async {
    final content = lastQr;
    setState(() => inspecting = true);
    await syncCamera();
    if (!mounted) return;
    await showDialog<void>(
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
    if (!mounted) return;
    setState(() => inspecting = false);
    unawaited(syncCamera());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => syncCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    unawaited(syncCamera());
  }

  Future<void> finish(String mac) async {
    if (completed) return;
    completed = true;
    await syncCamera();
    if (mounted) Navigator.pop(context, mac);
  }

  Future<void> accept(String value) async {
    if (completed || inspecting) return;
    try {
      await finish(batteryMacFromQr(value));
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  void detect(BarcodeCapture capture) {
    if (!mounted ||
        !active ||
        completed ||
        inspecting ||
        capture.barcodes.isEmpty) return;
    lastQr = const JsonEncoder.withIndent('  ').convert([
      for (final b in capture.barcodes.take(8))
        {
          'format': b.format.name,
          'text': b.rawValue?.substring(0, min(4096, b.rawValue!.length)),
          'display':
              b.displayValue?.substring(0, min(4096, b.displayValue!.length)),
          'byteCount': b.rawBytes?.length,
          'bytesHex': b.rawBytes
              ?.take(256)
              .map((v) => v.toRadixString(16).padLeft(2, '0'))
              .join(),
        }
    ]);
    final addresses = <String>{};
    for (final barcode in capture.barcodes) {
      // Some scanners return a wrapper in rawValue and the address in display
      // or UTF-8 bytes. Check every representation without guessing any bytes.
      final values = <String>{
        if (barcode.rawValue != null) barcode.rawValue!,
        if (barcode.displayValue != null) barcode.displayValue!,
        if (barcode.rawBytes != null)
          utf8.decode(barcode.rawBytes!, allowMalformed: true),
      };
      for (final value in values) {
        try {
          addresses.addAll(batteryMacCandidatesFromQr(value));
        } on FormatException {
          /* An oversized unrelated QR is not an address. */
        }
      }
    }
    if (addresses.length == 1) {
      unawaited(finish(addresses.single));
    } else {
      setState(() => error = addresses.isEmpty
          ? 'QR citit, fără un MAC recunoscut. Alege codul „Second step”, lângă adresa MAC, sau introdu adresa manual.'
          : 'Sunt mai multe adrese MAC în imagine. Apropie camera de QR-ul unei singure baterii.');
    }
  }

  @override
  void dispose() {
    active = false;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(cameraWork.then((_) => camera.dispose()));
    manual.dispose();
    super.dispose();
  }

  Widget scanStatus() => ValueListenableBuilder(
      valueListenable: camera,
      builder: (context, state, _) {
        final message = cameraError.isNotEmpty
            ? cameraError
            : state.error != null
                ? 'Camera nu este disponibilă. Verifică permisiunea și apasă „Repornește camera”.'
                : error;
        return Text(
            message.isNotEmpty
                ? message
                : state.isRunning
                    ? 'Caut QR-ul bateriei…'
                    : active && !inspecting
                        ? 'Pornesc camera…'
                        : 'Citirea QR este pusă pe pauză.',
            key: const ValueKey('qr-scan-status'),
            textAlign: TextAlign.center,
            style: TextStyle(
                color: message.isNotEmpty
                    ? context.tones.warning
                    : context.tones.muted));
      });

  Widget preview(BoxConstraints box) => ValueListenableBuilder(
      valueListenable: camera,
      builder: (context, state, _) {
        // Show the entire camera image and decode it without a native crop.
        // On rotated labels a crop can discard an otherwise readable QR.
        final imageSize = state.size.isEmpty ? const Size(9, 16) : state.size;
        final visible =
            applyBoxFit(BoxFit.contain, imageSize, box.biggest).destination;
        final side =
            max(0.0, min(240.0, min(visible.width, visible.height) - 32));
        return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) => pinchStartZoom = zoom,
            onScaleUpdate: (details) {
              if (details.pointerCount >= 2) {
                unawaited(setZoom(pinchStartZoom + (details.scale - 1) * .25));
              }
            },
            child: Stack(alignment: Alignment.center, children: [
              MobileScanner(
                  controller: camera,
                  fit: BoxFit.contain,
                  onDetect: detect,
                  onDetectError: (_, __) {
                    if (mounted && active && !completed && !inspecting) {
                      setState(() => cameraError =
                          'Nu pot analiza imaginea camerei. Apasă „Repornește camera” sau introdu MAC-ul manual.');
                    }
                  },
                  errorBuilder: (_, __, ___) => const Center(
                      child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                              'Camera nu este disponibilă. Apasă „Repornește camera” sau introdu MAC-ul manual.',
                              textAlign: TextAlign.center)))),
              IgnorePointer(
                  child: Container(
                      width: side,
                      height: side,
                      decoration: BoxDecoration(
                          border: Border.all(color: ronicGreen, width: 3),
                          borderRadius: BorderRadius.circular(20)))),
            ]));
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: RonicAppBar(
            textScaler: MediaQuery.textScalerOf(context),
            title: 'Scanează QR-ul bateriei',
            actions: [
              IconButton(
                  tooltip: 'Repornește camera',
                  onPressed: restartCamera,
                  icon: const Icon(Icons.refresh)),
              ValueListenableBuilder(
                  valueListenable: camera,
                  builder: (context, state, _) => IconButton(
                      tooltip: state.torchState == TorchState.on
                          ? 'Oprește lanterna'
                          : 'Pornește lanterna',
                      onPressed: !state.isRunning ||
                              state.torchState == TorchState.unavailable
                          ? null
                          : () async {
                              try {
                                await camera.toggleTorch();
                              } catch (_) {/* No torch available. */}
                            },
                      icon: Icon(state.torchState == TorchState.on
                          ? Icons.flashlight_off_outlined
                          : Icons.flashlight_on_outlined))),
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
                                  height: max(200, bodyBox.maxHeight - 250),
                                  child: LayoutBuilder(
                                      builder: (context, box) => preview(box))),
                              Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                            'Apropie QR-ul „Second step”, lângă MAC, până este mare și clar. Se citește toată imaginea; codurile fără MAC sunt ignorate.',
                                            textAlign: TextAlign.center),
                                        ValueListenableBuilder(
                                            valueListenable: camera,
                                            builder: (context, state, _) =>
                                                Row(children: [
                                                  const Text('Mărire'),
                                                  Expanded(
                                                      child: Slider(
                                                          value: zoom,
                                                          label: 'Mărire',
                                                          semanticFormatterCallback:
                                                              (v) =>
                                                                  'Mărire ${(v * 100).round()}%',
                                                          onChanged: state
                                                                      .isRunning &&
                                                                  !inspecting
                                                              ? (v) =>
                                                                  unawaited(
                                                                      setZoom(
                                                                          v))
                                                              : null)),
                                                  IconButton(
                                                      tooltip:
                                                          'Resetează mărirea',
                                                      onPressed:
                                                          state.isRunning &&
                                                                  !inspecting
                                                              ? () => setZoom(0)
                                                              : null,
                                                      icon: const Icon(
                                                          Icons.zoom_out)),
                                                ])),
                                        scanStatus(),
                                        if (error.isNotEmpty &&
                                            lastQr.isNotEmpty)
                                          TextButton.icon(
                                              onPressed: showQrContent,
                                              icon: const Icon(
                                                  Icons.info_outline),
                                              label: const Text('Conținut QR')),
                                        const SizedBox(height: 8),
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
