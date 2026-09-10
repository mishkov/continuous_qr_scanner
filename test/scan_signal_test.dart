import 'package:continuous_qr_scanner/scan_signal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults to none when there is no stored setting', () {
    expect(ScanSignal.fromStoredValue(null), ScanSignal.none);
  });

  test('restores every persisted signal value', () {
    for (final ScanSignal signal in ScanSignal.values) {
      expect(ScanSignal.fromStoredValue(signal.name), signal);
    }
  });

  test('defaults to none when the stored setting is invalid', () {
    expect(ScanSignal.fromStoredValue('invalid'), ScanSignal.none);
  });
}
