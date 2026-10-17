import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

import '../error_reporting.dart';
import 'analytics_service.dart';

class PostHogAnalyticsService implements AnalyticsService {
  PostHogAnalyticsService({
    required this.projectToken,
    required this.host,
    Posthog? sdk,
  }) : _sdk = sdk ?? Posthog();

  final String projectToken;
  final String host;
  final Posthog _sdk;
  bool _started = false;

  @override
  Future<Map<String, Object>> loadSystemState() async {
    // PostHog's native SDK supplies app, OS, and device metadata. Only add
    // context that is not already included in its built-in properties.
    final properties = <String, Object>{
      'analytics_schema_version': 1,
      'dart_version': Platform.version.split(' ').first,
      'flutter_version': const String.fromEnvironment(
        'FLUTTER_VERSION',
        defaultValue: 'unknown',
      ),
      'build_mode': kReleaseMode
          ? 'release'
          : kProfileMode
          ? 'profile'
          : 'debug',
    };
    if (Platform.isAndroid) {
      try {
        final info = await DeviceInfoPlugin().androidInfo;
        properties['android_sdk_version'] = info.version.sdkInt;
      } catch (error, stackTrace) {
        // Missing metadata must never prevent the scanner from opening.
        unawaited(
          reportHandledError(
            error,
            stackTrace,
            'load_analytics_android_metadata',
          ),
        );
      }
    }
    return Map.unmodifiable(properties);
  }

  @override
  Future<void> initialize(
    String userIdentifier,
    Map<String, Object> state,
  ) async {
    final config = PostHogConfig(projectToken)
      ..host = host
      ..optOut = true
      ..captureApplicationLifecycleEvents = false
      ..preloadFeatureFlags = false
      ..sendFeatureFlagEvent = false
      ..sessionReplay = false
      ..surveys = false
      ..capturePushNotificationOpened = false
      ..capturePushNotificationSubscriptions = false;
    config.rageClickConfig.enabled = false;
    config.logsConfig.beforeSend = [(_) => null];
    await _sdk.setup(config);
    _started = true;
    await _sdk.optIn();
    await _sdk.identify(userId: userIdentifier, userProperties: state);
  }

  @override
  Future<void> updateState(Map<String, Object> state) =>
      _sdk.setPersonProperties(userPropertiesToSet: state);

  @override
  Future<void> capture(AnalyticsEvent event, Map<String, Object> properties) =>
      _sdk.capture(eventName: event.name, properties: properties);

  @override
  Future<void> stop() async {
    if (!_started) return;
    // Reject new capture before resetting/closing. Native SDK deliveries that
    // were already queued may still complete; this is not server-side deletion.
    for (final step in [
      (operation: 'posthog_opt_out', action: _sdk.optOut),
      (operation: 'posthog_reset', action: _sdk.reset),
      (operation: 'posthog_close', action: _sdk.close),
    ]) {
      try {
        await step.action();
      } catch (error, stackTrace) {
        unawaited(reportHandledError(error, stackTrace, step.operation));
      }
    }
    _started = false;
  }
}
