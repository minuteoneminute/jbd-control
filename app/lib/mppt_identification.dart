import 'mppt_models.dart';
import 'solar_configuration.dart';

class MpptGattCharacteristic {
  final String uuid;
  final bool canNotify, canWrite;
  const MpptGattCharacteristic(this.uuid,
      {this.canNotify = false, this.canWrite = false});
}

class MpptGattService {
  final String uuid;
  final List<MpptGattCharacteristic> characteristics;
  const MpptGattService(this.uuid, this.characteristics);
}

bool _sameUuid(String actual, String short) {
  final value = actual.toLowerCase().replaceAll('-', '');
  return value == short ||
      value == '0000$short' ||
      value == '0000${short}00001000800000805f9b34fb';
}

/// Candidate profiles, not confirmed device identities. No radio writes here.
List<MpptFamily> mpptGattCandidates(Iterable<MpptGattService> services) => [
      for (final family in MpptFamily.values)
        if (services.any((s) =>
            _sameUuid(s.uuid, family.service) &&
            s.characteristics
                .any((c) => _sameUuid(c.uuid, family.notify) && c.canNotify) &&
            s.characteristics
                .any((c) => _sameUuid(c.uuid, family.write) && c.canWrite)))
          family,
    ];

MpptFamily selectMpptGattProfile(Iterable<MpptGattService> services) {
  final candidates = mpptGattCandidates(services);
  if (candidates.isEmpty) {
    throw StateError(
        'Nu s-a găsit un profil Bluetooth MPPT cunoscut cu notificare și scriere.');
  }
  if (candidates.length != 1) {
    throw StateError(
        'Dispozitivul oferă mai multe profiluri cunoscute. Alege manual aplicația/profilul MPPT în selector.');
  }
  return candidates.single;
}

/// Only a validated protocol identity is used; a BT10 advertisement is not a type.
ControllerKind? reportedControllerKind(Map<String, Object?> diagnostic) {
  if (diagnostic['family'] != MpptFamily.chargerConnect.name) return null;
  return switch (diagnostic['deviceType']) {
    4 || 16 => ControllerKind.hybrid,
    5 || 17 => ControllerKind.dcDc,
    1 || 2 || 3 || 7 => ControllerKind.solar,
    _ => null,
  };
}

String controllerConnectionMessage(Map<String, Object?> diagnostic) {
  final kind = reportedControllerKind(diagnostic);
  if (kind == ControllerKind.dcDc) {
    return 'Încărcător DC-DC identificat. Citirea acestui tip nu este încă disponibilă.';
  }
  if (kind == ControllerKind.hybrid && diagnostic['deviceType'] == 4) {
    return 'Controler hibrid DC-DC + MPPT identificat. Citirea acestui tip nu este încă disponibilă.';
  }
  if (diagnostic['family'] == MpptFamily.chargerConnect.name &&
      diagnostic['deviceType'] == 6) {
    return 'Încărcător AC-DC identificat. Citirea acestui tip nu este încă disponibilă.';
  }
  return 'Conectarea nu a reușit. Verifică dispozitivul și reîncearcă.';
}
