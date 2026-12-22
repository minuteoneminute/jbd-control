import 'mppt_models.dart';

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
