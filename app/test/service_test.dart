import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/service_access.dart';

class MemoryCredentials extends ServiceCredentialStore {
  String? value;
  bool failWrite = false;
  int writes = 0;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async {
    writes++;
    if (failWrite) throw StateError('Storage unavailable');
    value = v;
  }
}

void main() {
  test('Service stays locked if the default credential cannot be saved',
      () async {
    final store = MemoryCredentials()..failWrite = true;
    final service = ServiceAccess(store: store);
    try {
      await Future.wait([service.initialize(), service.initialize()]);
      expect(store.writes, 1);
      expect(service.ready, false);
      expect(service.unlocked, false);
      await expectLater(service.authenticate('000000'), throwsStateError);
      expect(() => service.requireUnlocked(), throwsStateError);
      store.failWrite = false;
      await service.authenticate('000000');
      expect(service.unlocked, true);
    } finally {
      service.dispose();
    }
  });
  test(
      'First use requires the default password; changing it requires the current password and survives updates',
      () async {
    final store = MemoryCredentials();
    final first = ServiceAccess(store: store);
    final second = ServiceAccess(store: store);
    try {
      await first.initialize();
      expect(first.configured, true);
      expect(first.unlocked, false);
      await expectLater(
          first.authenticate('first-user-choice'), throwsStateError);
      await expectLater(first.authenticate('00000'), throwsStateError);
      await expectLater(first.authenticate('0000000'), throwsStateError);
      await expectLater(
          first.authenticate('wrong', newPassword: 'new-service-test-456'),
          throwsStateError);
      expect(first.unlocked, false);
      await expectLater(first.authenticate('000000', newPassword: 'short'),
          throwsArgumentError);
      await first.authenticate('000000');
      expect(first.unlocked, true);
      expect(store.value, isNot(contains('000000')));
      first.lock();
      expect(() => first.requireUnlocked(), throwsStateError);
      await second.initialize();
      expect(second.configured, true);
      expect(second.unlocked, false);
      await expectLater(
          second.authenticate('wrong-password'), throwsStateError);
      await second.authenticate('000000', newPassword: 'new-service-test-456');
      second.lock();
      await expectLater(second.authenticate('000000'), throwsStateError);
      await second.authenticate('new-service-test-456');
      expect(second.unlocked, true);
      final pending = second.authenticate('new-service-test-456');
      second.lock();
      await expectLater(pending, throwsStateError);
      expect(second.unlocked, false);
    } finally {
      first.dispose();
      second.dispose();
    }
  });
}
