import 'dart:async';

import 'package:continuous_qr_scanner/analytics/analytics_controller.dart';
import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/analytics/analytics_store.dart';
import 'package:continuous_qr_scanner/scan_settings_store.dart';
import 'package:continuous_qr_scanner/scan_signal.dart';

class MemoryAnalyticsStore implements AnalyticsStore {
  bool? enabled;
  String? identifier;
  bool failWrites = false;
  bool failReads = false;
  bool failIdentifierWrites = false;

  @override
  Future<bool?> readEnabled() async {
    if (failReads) throw StateError('Unavailable storage');
    return enabled;
  }

  @override
  Future<void> writeEnabled(bool enabled) async {
    if (failWrites) throw StateError('Unavailable storage');
    this.enabled = enabled;
  }

  @override
  Future<String?> readIdentifier() async => identifier;
  @override
  Future<void> writeIdentifier(String? value) async {
    if (failIdentifierWrites) {
      throw StateError('Unavailable identifier storage');
    }
    identifier = value;
  }
}

class MemoryScanSettingsStore implements ScanSettingsStore {
  ScanSignal signal = ScanSignal.none;
  bool failReads = false;

  @override
  Future<ScanSignal> readScanSignal() async {
    if (failReads) throw StateError('Unavailable settings storage');
    return signal;
  }

  @override
  Future<void> writeScanSignal(ScanSignal signal) async {
    this.signal = signal;
  }
}

class RecordingAnalyticsService implements AnalyticsService {
  String? identifier;
  Map<String, Object> systemState = const {'flutter_version': '1.0'};
  int systemStateLoads = 0;
  final states = <Map<String, Object>>[];
  final events = <(AnalyticsEvent, Map<String, Object>)>[];
  int starts = 0;
  int stops = 0;
  bool failCapture = false;
  bool failStop = false;
  bool failInitialize = false;
  bool failUpdateState = false;
  Completer<void>? initializationBarrier;

  @override
  Future<Map<String, Object>> loadSystemState() async {
    systemStateLoads++;
    return systemState;
  }

  @override
  Future<void> initialize(
    String userIdentifier,
    Map<String, Object> state,
  ) async {
    starts++;
    if (failInitialize) throw StateError('Unavailable initialization');
    identifier = userIdentifier;
    states.add(Map.of(state));
    await initializationBarrier?.future;
  }

  @override
  Future<void> updateState(Map<String, Object> state) async {
    if (failUpdateState) throw StateError('Unavailable state update');
    states.add(Map.of(state));
  }

  @override
  Future<void> capture(
    AnalyticsEvent event,
    Map<String, Object> properties,
  ) async {
    if (failCapture) throw StateError('Unavailable SDK');
    events.add((event, Map.of(properties)));
  }

  @override
  Future<void> stop() async {
    stops++;
    if (failStop) throw StateError('Unavailable SDK');
  }
}

AnalyticsController createAnalytics(
  MemoryAnalyticsStore store,
  RecordingAnalyticsService service, {
  bool configured = true,
  ScanSettingsStore? settingsStore,
}) => AnalyticsController(
  store: store,
  settingsStore: settingsStore ?? MemoryScanSettingsStore(),
  serviceFactory: () => service,
  isConfigured: configured,
);
