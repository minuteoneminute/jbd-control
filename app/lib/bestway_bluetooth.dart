import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'bestway_protocol.dart';

/// No cached platform alias: only a new advertisement from the requested MAC.
Future<bool> verifyBestwayAdvertisement(String id, String expected) async {
  final started = DateTime.now();
  final found = Completer<bool>();
  final listener = FlutterBluePlus.onScanResults.listen((results) {
    for (final r in results) {
      if (BestwayProtocol.freshAdvertisement(
              id: id,
              expected: expected,
              started: started,
              seenId: r.device.remoteId.str,
              name: r.advertisementData.advName,
              seenAt: r.timeStamp) &&
          !found.isCompleted) found.complete(true);
    }
  });
  try {
    await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 10),
        withRemoteIds: [id],
        continuousUpdates: true);
    return await found.future
        .timeout(const Duration(seconds: 10), onTimeout: () => false);
  } finally {
    await FlutterBluePlus.stopScan();
    await listener.cancel();
  }
}
