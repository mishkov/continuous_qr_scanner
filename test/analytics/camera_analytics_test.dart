import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/analytics/camera_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test(
    'records one readiness/first-scan event and counts each accepted scan',
    () async {
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(
        MemoryAnalyticsStore()..enabled = true,
        service,
      );
      await analytics.initialize();
      final camera = CameraAnalytics(analytics);
      camera.start('back');
      camera.ready(false);
      camera.ready(true);
      camera.ready(true);
      camera.acceptedScan();
      camera.acceptedScan();
      camera.end('history');
      camera.end('disposed');
      await analytics.track(AnalyticsEvent.settingsChanged);
      expect(
        service.events.where((e) => e.$1 == AnalyticsEvent.cameraReady),
        hasLength(1),
      );
      expect(
        service.events.where((e) => e.$1 == AnalyticsEvent.cameraFirstScan),
        hasLength(1),
      );
      final ended = service.events
          .where((e) => e.$1 == AnalyticsEvent.cameraSessionEnded)
          .single;
      expect(ended.$2['scan_count'], 2);
      expect(ended.$2['camera_facing'], 'back');
    },
  );

  test('camera sessions do not bridge an off/on change', () async {
    final service = RecordingAnalyticsService();
    final analytics = createAnalytics(
      MemoryAnalyticsStore()..enabled = true,
      service,
    );
    await analytics.initialize();
    final camera = CameraAnalytics(analytics);
    camera.start('front');
    await analytics.setEnabled(false);
    await analytics.setEnabled(true);
    camera.end('background');
    camera.start('back');
    camera.ready(true);
    camera.end('disposed');
    await analytics.track(AnalyticsEvent.settingsChanged);
    final ended = service.events
        .where((e) => e.$1 == AnalyticsEvent.cameraSessionEnded)
        .toList();
    expect(ended, hasLength(1));
    expect(ended.single.$2['camera_facing'], 'back');
  });
}
