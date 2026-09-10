enum ScanSignal {
  none('None'),
  vibration('Vibration'),
  sound('Sound');

  const ScanSignal(this.label);

  final String label;

  static ScanSignal fromStoredValue(String? storedValue) {
    return ScanSignal.values.firstWhere(
      (signal) => signal.name == storedValue,
      orElse: () => ScanSignal.none,
    );
  }
}
