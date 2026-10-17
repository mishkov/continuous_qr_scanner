import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/analytics/preview_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test(
    'a main-page error followed by page-finished produces only the error outcome',
    () async {
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(
        MemoryAnalyticsStore()..enabled = true,
        service,
      );
      await analytics.initialize();
      final preview = PreviewAnalytics(analytics, source: 'scanner');
      preview.finish('error', errorKind: 'http', httpStatus: 404);
      preview.finish('success');
      await analytics.track(AnalyticsEvent.settingsChanged);
      final outcomes = service.events
          .where((e) => e.$1 == AnalyticsEvent.previewFinished)
          .toList();
      expect(outcomes, hasLength(1));
      expect(outcomes.single.$2, containsPair('outcome', 'error'));
      expect(outcomes.single.$2, containsPair('http_status', 404));
      expect(outcomes.single.$2, containsPair('attempt_id', preview.id));
    },
  );

  test(
    'timeout is distinct from interruption and ignores late completion',
    () async {
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(
        MemoryAnalyticsStore()..enabled = true,
        service,
      );
      await analytics.initialize();
      final timeout = PreviewAnalytics(
        analytics,
        source: 'scanner',
        timeout: Duration.zero,
      );
      await Future<void>.delayed(Duration.zero);
      timeout.finish('success');
      final interrupted = PreviewAnalytics(analytics, source: 'history');
      interrupted.finish('interrupted', reason: 'disposed');
      await analytics.track(AnalyticsEvent.settingsChanged);
      final outcomes = service.events
          .where((e) => e.$1 == AnalyticsEvent.previewFinished)
          .toList();
      expect(outcomes.map((e) => e.$2['outcome']), ['timeout', 'interrupted']);
    },
  );

  test(
    'previews started while disabled or across off/on changes are not backfilled',
    () async {
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(
        MemoryAnalyticsStore()..enabled = false,
        service,
      );
      await analytics.initialize();
      final whileDisabled = PreviewAnalytics(analytics, source: 'scanner');
      await analytics.setEnabled(true);
      whileDisabled.finish('success');
      final previousCollection = PreviewAnalytics(analytics, source: 'scanner');
      await analytics.setEnabled(false);
      await analytics.setEnabled(true);
      previousCollection.finish('success');
      await analytics.track(AnalyticsEvent.settingsChanged);
      expect(
        service.events.where((e) => e.$1 == AnalyticsEvent.previewFinished),
        isEmpty,
      );
    },
  );
}
