import 'dart:async';

import 'analytics_controller.dart';
import 'analytics_service.dart';

class CameraAnalytics {
  CameraAnalytics(this._analytics);

  final AnalyticsController? _analytics;
  Stopwatch? _watch;
  Stopwatch? _readyWatch;
  int? _generation;
  String _facing = 'front';
  int _scans = 0;
  bool _alreadyRunning = false;

  bool get _eligible =>
      (_analytics?.isCollecting ?? false) &&
      _generation == _analytics?.collectionGeneration;

  void start(String facing, {bool alreadyRunning = false}) {
    if (_watch != null && !_eligible) end('privacy');
    if (_watch != null || !(_analytics?.isCollecting ?? false)) return;
    _generation = _analytics?.collectionGeneration;
    _facing = facing;
    _scans = 0;
    _alreadyRunning = alreadyRunning;
    _watch = Stopwatch()..start();
  }

  void ready(bool running) {
    if (_watch == null || _readyWatch != null || !_eligible || !running) return;
    _readyWatch = Stopwatch()..start();
    unawaited(
      _analytics?.track(
        AnalyticsEvent.cameraReady,
        properties: {
          'duration_ms': _watch!.elapsedMilliseconds,
          'camera_facing': _facing,
          'already_running': _alreadyRunning,
        },
      ),
    );
  }

  void acceptedScan() {
    if (_watch == null || !_eligible) return;
    if (_scans == 0 && _readyWatch != null) {
      unawaited(
        _analytics?.track(
          AnalyticsEvent.cameraFirstScan,
          properties: {
            'duration_ms': _readyWatch!.elapsedMilliseconds,
            'camera_facing': _facing,
          },
        ),
      );
    }
    _scans++;
  }

  void end(String reason) {
    final watch = _watch;
    if (watch == null) return;
    watch.stop();
    _readyWatch?.stop();
    if (_eligible) {
      unawaited(
        _analytics?.track(
          AnalyticsEvent.cameraSessionEnded,
          properties: {
            'duration_ms': watch.elapsedMilliseconds,
            'scan_count': _scans,
            'camera_facing': _facing,
            'reason': reason,
          },
        ),
      );
    }
    _watch = null;
    _readyWatch = null;
  }
}
