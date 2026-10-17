import 'package:continuous_qr_scanner/scan_settings_store.dart';
import 'package:continuous_qr_scanner/scan_signal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryPreferences extends Fake implements SharedPreferencesAsync {
  _MemoryPreferences(this.values);

  final Map<String, String> values;

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  test('restores existing scan signal preferences', () async {
    for (final signal in ScanSignal.values) {
      final store = PreferencesScanSettingsStore(
        preferences: _MemoryPreferences({'scan_signal': signal.name}),
      );

      expect(await store.readScanSignal(), signal);
    }
  });

  test('missing and unknown scan signals default to none', () async {
    for (final values in [
      <String, String>{},
      {'scan_signal': 'unknown'},
    ]) {
      final store = PreferencesScanSettingsStore(
        preferences: _MemoryPreferences(values),
      );

      expect(await store.readScanSignal(), ScanSignal.none);
    }
  });

  test(
    'saved signals survive a new store without changing other settings',
    () async {
      final preferences = _MemoryPreferences({'unrelated_setting': 'keep'});
      final store = PreferencesScanSettingsStore(preferences: preferences);

      for (final signal in ScanSignal.values) {
        await store.writeScanSignal(signal);

        final restored = PreferencesScanSettingsStore(preferences: preferences);
        expect(await restored.readScanSignal(), signal);
        expect(preferences.values['scan_signal'], signal.name);
        expect(preferences.values['unrelated_setting'], 'keep');
      }
    },
  );
}
