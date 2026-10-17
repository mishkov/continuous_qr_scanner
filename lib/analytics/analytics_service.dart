enum AnalyticsEvent {
  appOpened('app_opened'),
  appBackgrounded('app_backgrounded'),
  settingsChanged('settings_changed'),
  scanAccepted('scan_accepted'),
  previewFinished('preview_finished'),
  previewResourceFailed('preview_resource_failed'),
  cameraReady('camera_ready'),
  cameraFirstScan('camera_first_scan'),
  cameraError('camera_error'),
  cameraSwitched('camera_switched'),
  cameraSessionEnded('camera_session_ended'),
  previewMoved('camera_preview_moved'),
  scanReset('scan_reset'),
  historyOpened('history_opened'),
  historySearchUsed('history_search_used'),
  contentCopied('content_copied'),
  historyPreviewOpened('history_preview_opened'),
  historyExportFinished('history_export_finished'),
  historyEraseInitiated('history_erase_initiated'),
  historyEraseFinished('history_erase_finished');

  const AnalyticsEvent(this.name);
  final String name;
}

abstract interface class AnalyticsService {
  Future<Map<String, Object>> loadSystemState();
  Future<void> initialize(String userIdentifier, Map<String, Object> state);
  Future<void> updateState(Map<String, Object> state);
  Future<void> capture(AnalyticsEvent event, Map<String, Object> properties);
  Future<void> stop();
}

class NoopAnalyticsService implements AnalyticsService {
  const NoopAnalyticsService();

  @override
  Future<Map<String, Object>> loadSystemState() async => const {};

  @override
  Future<void> initialize(
    String userIdentifier,
    Map<String, Object> state,
  ) async {}
  @override
  Future<void> updateState(Map<String, Object> state) async {}
  @override
  Future<void> capture(
    AnalyticsEvent event,
    Map<String, Object> properties,
  ) async {}
  @override
  Future<void> stop() async {}
}

// Only these bounded values can cross the event boundary. In particular, raw
// scan values, URLs, search queries, and exception messages are never accepted.
Map<String, Object> safeEventProperties(Map<String, Object> properties) {
  const categories = {
    'url',
    'text',
    'wifi',
    'contact',
    'email',
    'phone',
    'sms',
    'location',
    'unknown',
  };
  const allowedValues = {
    'source': {'scanner', 'history'},
    'content_category': categories,
    'camera_facing': {'front', 'back', 'external', 'unknown'},
    'outcome': {
      'success',
      'error',
      'interrupted',
      'timeout',
      'dismissed',
      'unavailable',
    },
    'reason': {
      'new_scan',
      'reset',
      'background',
      'history',
      'privacy',
      'camera_switch',
      'disposed',
    },
    'error_kind': {
      'network',
      'http',
      'ssl',
      'initialization',
      'permission',
      'camera',
      'resource',
    },
  };
  final result = <String, Object>{};
  for (final entry in properties.entries) {
    final allowed = allowedValues[entry.key];
    if (allowed != null && allowed.contains(entry.value)) {
      result[entry.key] = entry.value;
    } else if (entry.key == 'already_running' && entry.value is bool) {
      result[entry.key] = entry.value;
    } else if ({
          'duration_ms',
          'scan_count',
          'http_status',
        }.contains(entry.key) &&
        entry.value is int &&
        (entry.value as int) >= 0) {
      result[entry.key] = entry.value;
    } else if (entry.key == 'attempt_id' &&
        entry.value is String &&
        RegExp(r'^[a-f0-9-]{36}$').hasMatch(entry.value as String)) {
      result[entry.key] = entry.value;
    }
  }
  return Map.unmodifiable(result);
}
