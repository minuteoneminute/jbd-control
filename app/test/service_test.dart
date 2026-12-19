import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/service_access.dart';

class MemoryCredentials extends ServiceCredentialStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async {
    value = v;
  }
}

void main() {
  test(
      'Service password persists, rejects wrong password and changes with current password',
      () async {
    final store = MemoryCredentials();
    final first = ServiceAccess(store: store);
    final second = ServiceAccess(store: store);
    try {
      await first.initialize();
      expect(first.unlocked, false);
      await expectLater(first.authenticate('short'), throwsArgumentError);
      await first.authenticate('service-test-123');
      expect(first.unlocked, true);
      expect(store.value, isNot(contains('service-test-123')));
      first.lock();
      expect(() => first.requireUnlocked(), throwsStateError);
      await second.initialize();
      expect(second.configured, true);
      expect(second.unlocked, false);
      await expectLater(
          second.authenticate('wrong-password'), throwsStateError);
      await second.authenticate('service-test-123',
          newPassword: 'new-service-test-456');
      second.lock();
      await expectLater(
          second.authenticate('service-test-123'), throwsStateError);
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
