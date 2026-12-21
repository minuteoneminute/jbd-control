import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/battery_qr.dart';

void main() {
  test('QR address formats normalize to one exact Android Bluetooth MAC', () {
    for (final value in [
      'aa:bb:cc:dd:ee:12',
      ' AA-BB-CC-DD-EE-12 ',
      'aabbccddee12',
      'MAC=AABBCCDDEE12',
      'RONIC MAC: aa:bb:cc:dd:ee:12',
      'https://example.test/battery?mac=AA%3ABB%3ACC%3ADD%3AEE%3A12',
      'https://example.test/battery?mac=AABBCCDDEE12',
      '{"mac":"AABBCCDDEE12","name":"RONIC"}',
      '{"ble_mac":"aa-bb-cc-dd-ee-12"}',
      '\u0000aabbccddee12\u0000\r\n',
      'aa\u200b:bb:cc:dd:ee:12',
      'AA : BB : CC : DD : EE : 12',
      'AA BB CC DD EE 12',
      'ＡＡ：ＢＢ：ＣＣ：ＤＤ：ＥＥ：１２',
      'AA–BB–CC–DD–EE–12',
      '"AABBCCDDEE12"',
    ]) {
      expect(batteryMacFromQr(value), 'AA:BB:CC:DD:EE:12', reason: value);
    }
  });
  test('Printed battery MAC works as plain, compact and terminated QR text',
      () {
    for (final value in [
      'A5:C2:00:11:22:33',
      'A5C200112233',
      'A5C200112233\u0000',
      '"A5C200112233"',
    ]) {
      expect(batteryMacFromQr(value), 'A5:C2:00:11:22:33');
    }
  });
  test(
      'Unrelated serials, partial addresses and invalid addresses are rejected',
      () {
    for (final value in [
      '',
      'RONIC-100Ah',
      'serial=AABBCCDDEE12',
      'https://example.test/products/AABBCCDDEE12',
      'AA:BB:CC:DD:EE',
      'AA:BB:CC:DD:EE:GG',
      '00:00:00:00:00:00',
      'FF:FF:FF:FF:FF:FF',
      '123AA:BB:CC:DD:EE:12ABC',
      'AA:BB-CC:DD:EE:12',
      'https://example.test/?mac=%GG',
      '%not-a-MAC',
    ]) {
      expect(() => batteryMacFromQr(value), throwsFormatException,
          reason: value);
    }
    expect(() => batteryMacFromQr('x' * 4097), throwsFormatException);
  });
  test('Ambiguous labels cannot silently choose another battery', () {
    expect(() => batteryMacFromQr('AA:BB:CC:DD:EE:12 BB:CC:DD:EE:FF:13'),
        throwsFormatException);
    expect(
        () =>
            batteryMacFromQr('{"mac":"AABBCCDDEE12","address":"BBCCDDEEFF13"}'),
        throwsFormatException);
    expect(batteryMacFromQr('MAC=AA:BB:CC:DD:EE:12; AA-BB-CC-DD-EE-12'),
        'AA:BB:CC:DD:EE:12');
  });
}
