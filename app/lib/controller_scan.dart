import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'mppt_models.dart';
import 'palette.dart';

String controllerScanCode(String id) {
  final value = id.trim().toUpperCase();
  return value.length <= 8 ? value : value.substring(value.length - 8);
}

/// Advertising is only a hint. Shared FF00/FFE0 services do not establish type.
bool possibleControllerAdvertisement(ScanResult result) {
  final ad = result.advertisementData;
  if (advertisedMpptFamily(
          ad.advName,
          [...ad.serviceUuids, ...ad.serviceData.keys]
              .map((u) => u.toString())) !=
      null) return true;
  return RegExp(
          r'(^|[ _-])(mppt|win(?:2075|40100|60100)[-_ ]?k|ms(?:2420|2440)n|m2430nd|bs126030|b2b(?:121230|1260))([ _-]|$)',
          caseSensitive: false)
      .hasMatch(ad.advName.trim());
}

class ControllerScanGroups {
  final List<ScanResult> possible, other;
  final Map<String, String> savedNames;
  ControllerScanGroups(Iterable<ScanResult> results,
      {Set<String> batteryIds = const {},
      Map<String, String> knownNames = const {}})
      : possible = [],
        other = [],
        savedNames = {
          for (final e in knownNames.entries) e.key.toUpperCase(): e.value
        } {
    final excluded = batteryIds.map((id) => id.toUpperCase()).toSet();
    final latest = <String, ScanResult>{};
    for (final result in results) {
      final id = result.device.remoteId.str.toUpperCase();
      final old = latest[id];
      if (old == null || !result.timeStamp.isBefore(old.timeStamp)) {
        latest[id] = result;
      }
    }
    for (final entry in latest.entries) {
      if (excluded.contains(entry.key) ||
          !entry.value.advertisementData.connectable) continue;
      if (savedNames.containsKey(entry.key) ||
          possibleControllerAdvertisement(entry.value)) {
        possible.add(entry.value);
      } else {
        other.add(entry.value);
      }
    }
    // Stable ordering, independent of RSSI jitter and the platform's result order.
    int order(ScanResult a, ScanResult b) => a.device.remoteId.str
        .toUpperCase()
        .compareTo(b.device.remoteId.str.toUpperCase());
    possible.sort(order);
    other.sort(order);
  }
  String code(ScanResult result) {
    final id = result.device.remoteId.str.toUpperCase();
    final short = controllerScanCode(id);
    final collisions = [...possible, ...other]
        .where((r) => controllerScanCode(r.device.remoteId.str) == short);
    return collisions.length > 1 ? id : short;
  }
}

/// Uses radio hints for grouping only; connection still validates GATT and data.
class ControllerScanResults extends StatelessWidget {
  final List<ScanResult> results;
  final Set<String> batteryIds;
  final Map<String, String> knownNames;
  final bool scanning, searched, busy;
  final ValueChanged<ScanResult> onConnect;
  const ControllerScanResults(
      {super.key,
      required this.results,
      required this.onConnect,
      this.batteryIds = const {},
      this.knownNames = const {},
      this.scanning = false,
      this.searched = false,
      this.busy = false});

  @override
  Widget build(BuildContext context) {
    final groups = ControllerScanGroups(results,
        batteryIds: batteryIds, knownNames: knownNames);
    Widget device(ScanResult result, {required bool possible}) {
      final saved = groups.savedNames[result.device.remoteId.str.toUpperCase()];
      final signal = result.rssi >= -65
          ? 'Semnal bun'
          : result.rssi >= -85
              ? 'Semnal mediu'
              : 'Semnal slab';
      return ListTile(
          key: ValueKey(
              'controller-scan-${result.device.remoteId.str.toUpperCase()}'),
          leading: Icon(possible ? Icons.bluetooth : Icons.bluetooth_searching,
              size: 20),
          title: Text(
              '${saved ?? (possible ? 'Controler posibil' : 'Dispozitiv Bluetooth')} · ${groups.code(result)}',
              style: const TextStyle(fontSize: RonicType.body)),
          subtitle: Text(
              '${saved == null ? 'Tip de confirmat' : 'Dispozitiv salvat'} · $signal',
              style: const TextStyle(fontSize: RonicType.caption)),
          trailing: const Icon(Icons.chevron_right, size: 18),
          enabled: !busy,
          onTap: () => onConnect(result));
    }

    return ListView(children: [
      if (groups.possible.isNotEmpty) ...[
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text('Controlere posibile',
                style: TextStyle(
                    fontSize: RonicType.caption, fontWeight: FontWeight.w700))),
        for (final result in groups.possible) device(result, possible: true),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text('Compatibilitatea se confirmă după conectare.',
                style: TextStyle(
                    fontSize: RonicType.caption, color: context.tones.muted))),
      ] else
        Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
                scanning
                    ? 'Caut un controler în apropiere…'
                    : !searched
                        ? 'Apasă pe căutare pentru a găsi controlerul.'
                        : 'Nu am recunoscut încă un controler. Verifică dacă este pornit și disponibil pentru conectare.',
                style: const TextStyle(fontSize: RonicType.caption))),
      if (groups.other.isNotEmpty)
        ExpansionTile(
            key: const PageStorageKey('other-controller-scan-results'),
            title: Text('Alte dispozitive Bluetooth (${groups.other.length})',
                style: const TextStyle(fontSize: RonicType.caption)),
            subtitle: const Text('Dacă nu apare controlerul, verifică și aici.',
                style: TextStyle(fontSize: RonicType.caption)),
            children: [
              for (final result in groups.other) device(result, possible: false)
            ]),
    ]);
  }
}
