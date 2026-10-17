import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../error_reporting.dart';
import '../scan_signal.dart';
import 'analytics_service.dart';
import 'analytics_store.dart';

typedef AnalyticsServiceFactory = AnalyticsService Function();

class AnalyticsController extends ChangeNotifier {
  AnalyticsController({
    required AnalyticsStore store,
    required AnalyticsServiceFactory serviceFactory,
    this.isConfigured = true,
  }) : _store = store,
       _serviceFactory = serviceFactory;

  final AnalyticsStore _store;
  AnalyticsServiceFactory _serviceFactory;
  final bool isConfigured;
  AnalyticsService? _service;
  Future<void> _pending = Future.value();
  bool _enabled = false;
  // Preferences may be saved before startup; SDK work waits for initialize().
  bool _initialized = false;
  int _generation = 0;
  Map<String, Object> _systemState = const {};
  final Map<String, Object> _state = {
    'scan_signal': 'none',
    'camera_facing': 'front',
  };

  bool get enabled => _enabled;
  bool get isCollecting => enabled && _service != null;
  int get collectionGeneration => _generation;
  Map<String, Object> get state =>
      Map.unmodifiable({..._systemState, ..._state});

  Future<void> initialize() => _enqueue('initialize_analytics', () async {
    _initialized = true;
    _state['scan_signal'] = ScanSignal.fromStoredValue(
      await _store.readScanSignal(),
    ).name;
    _enabled = await _store.readEnabled() ?? false;
    if (enabled && isConfigured) await _start();
    notifyListeners();
  });

  // Serializes SDK work so events cannot overtake identity/state updates.
  // The scanner continues to function if preferences, metadata, or an SDK fail.
  Future<void> _enqueue(String operation, Future<void> Function() action) {
    _pending = _pending.then((_) async {
      try {
        await action();
      } catch (error, stackTrace) {
        unawaited(reportHandledError(error, stackTrace, operation));
      }
    });
    return _pending;
  }

  Future<void> _start({bool recordAppOpen = true}) async {
    final generation = _generation;
    final service = _serviceFactory();
    final systemState = await service.loadSystemState();

    var identifier = await _store.readIdentifier();
    if (identifier == null) {
      identifier = const Uuid().v4();
      await _store.writeIdentifier(identifier);
    }

    if (!enabled || generation != _generation) return;
    _systemState = Map.unmodifiable(systemState);
    _state['user_identifier'] = identifier;
    _service = service;
    try {
      await service.initialize(identifier, state);
      if (!enabled || generation != _generation) {
        await _stopService(service);
        _service = null;
        return;
      }
      if (recordAppOpen) await service.capture(AnalyticsEvent.appOpened, state);
    } catch (_) {
      await _stopService(service);
      _service = null;
      rethrow;
    }
  }

  Future<void> _stopService(AnalyticsService? service) async {
    try {
      await service?.stop();
    } catch (error, stackTrace) {
      unawaited(reportHandledError(error, stackTrace, 'stop_analytics'));
    }
  }

  Future<bool> setEnabled(bool enabled) async {
    // Close the event gate immediately, including already queued Dart events.
    _enabled = false;
    _generation++;
    final generation = _generation;
    notifyListeners();
    var saved = false;
    await _enqueue('set_analytics_enabled', () async {
      try {
        if (generation != _generation) return;
        await _store.writeEnabled(enabled);
        saved = true;
        final previousService = _service;
        _service = null;
        await _stopService(previousService);
        if (!enabled) {
          _systemState = const {};
          _state.remove('user_identifier');
          await _store.writeIdentifier(null);
        }
        if (generation != _generation) return;
        _enabled = enabled;
        // TODO: here you call _start with bool recordAppOpen = true but it this method may be called in privacy page multiple time within same app launch so we will have wrong analytics if I would like to know: "How often people open the app per week".
        if (_initialized && enabled && isConfigured) await _start();
      } finally {
        notifyListeners();
      }
    });
    return saved;
  }

  Future<void> updateSettings({ScanSignal? scanSignal, String? cameraFacing}) {
    if (scanSignal != null) _state['scan_signal'] = scanSignal.name;
    if (cameraFacing != null &&
        {'front', 'back', 'external', 'unknown'}.contains(cameraFacing)) {
      _state['camera_facing'] = cameraFacing;
    }
    final snapshot = Map<String, Object>.of(_state);
    final generation = _generation;
    return _enqueue('update_analytics_settings', () async {
      if (enabled && generation == _generation) {
        await _service?.updateState({..._systemState, ...snapshot});
      }
    });
  }

  Future<void> track(
    AnalyticsEvent event, {
    Map<String, Object> properties = const {},
  }) {
    if (!enabled || _service == null) return Future.value();
    final snapshot = {..._state, ...safeEventProperties(properties)};
    final generation = _generation;
    return _enqueue('capture_analytics_event', () async {
      if (enabled && generation == _generation) {
        await _service?.capture(event, {..._systemState, ...snapshot});
      }
    });
  }

  // TODO: For now remove this because it's not used anywhere.
  // A future remote-config layer can choose a factory for an installed provider.
  // Changing the provider preserves the user's analytics choice.
  Future<void> replaceService(AnalyticsServiceFactory factory) {
    _generation++;
    return _enqueue('replace_analytics_service', () async {
      try {
        await _stopService(_service);
        _service = null;
        _systemState = const {};
        _serviceFactory = factory;
        if (_initialized && enabled && isConfigured) {
          await _start(recordAppOpen: false);
        }
      } finally {
        notifyListeners();
      }
    });
  }
}
