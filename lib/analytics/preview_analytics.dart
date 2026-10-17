import 'dart:async';

import 'package:uuid/uuid.dart';

import 'analytics_controller.dart';
import 'analytics_service.dart';

class PreviewAnalytics {
  PreviewAnalytics(
    this._analytics, {
    required this.source,
    this.timeout = const Duration(seconds: 30),
  }) : _generation = _analytics?.collectionGeneration,
       _eligible = _analytics?.isCollecting ?? false {
    if (_eligible) _timer = Timer(timeout, () => finish('timeout'));
  }

  final AnalyticsController? _analytics;
  final String source;
  final Duration timeout;
  final String id = const Uuid().v4();
  final int? _generation;
  final bool _eligible;
  final Stopwatch _watch = Stopwatch()..start();
  Timer? _timer;
  bool _finished = false;
  final Set<String> _resourceErrors = {};

  void resourceError(String kind, {int? httpStatus}) {
    if (_finished ||
        !_eligible ||
        _generation != _analytics?.collectionGeneration ||
        !_resourceErrors.add('$kind:$httpStatus')) {
      return;
    }
    unawaited(
      _analytics?.track(
        AnalyticsEvent.previewResourceFailed,
        properties: {
          'source': source,
          'attempt_id': id,
          'error_kind': kind,
          'http_status': ?httpStatus,
        },
      ),
    );
  }

  void finish(
    String outcome, {
    String? reason,
    String? errorKind,
    int? httpStatus,
  }) {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    _watch.stop();
    if (!_eligible || _generation != _analytics?.collectionGeneration) return;
    unawaited(
      _analytics?.track(
        AnalyticsEvent.previewFinished,
        properties: {
          'source': source,
          'attempt_id': id,
          'outcome': outcome,
          'duration_ms': _watch.elapsedMilliseconds,
          'reason': ?reason,
          'error_kind': ?errorKind,
          'http_status': ?httpStatus,
        },
      ),
    );
  }
}
