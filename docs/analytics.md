# Analytics

The first-launch privacy screen requires privacy-policy acceptance and offers
an optional analytics checkbox, selected by default. PostHog starts only after
Continue with analytics enabled. Later launches use the saved choice, which can
be changed in **Privacy & analytics**. Scanning works with analytics disabled.

## Configuration

[AppConfig](../lib/app_config.dart) contains the default project token, ingestion
host, and privacy-policy URL. Builds can override them with
`POSTHOG_PROJECT_TOKEN`, `POSTHOG_HOST`, and `PRIVACY_POLICY_URL`.

`ANALYTICS_ENABLED=false` disables collection for a build. Mock-scanner builds
also disable analytics.

## Code

[AnalyticsService](../lib/analytics/analytics_service.dart) defines the provider
interface, event names, and allowed event properties.
[PostHogAnalyticsService](../lib/analytics/posthog_analytics_service.dart) owns
PostHog setup and its additional system metadata.
[AnalyticsController](../lib/analytics/analytics_controller.dart) manages the
analytics preference, installation identity, current settings, and event delivery.

## Collected data

Events cover feature usage, scan categories, camera activity, and preview loading
times and outcomes. Current settings and runtime metadata accompany events;
standard app, OS, and device metadata come from the SDK.

Scanned values, URLs, search terms, camera images, screen recordings, and raw
error messages are excluded from usage analytics. Scan categories are determined
on the device. Country enrichment and filtering are managed in PostHog; the app
does not request device location.

Turning analytics off stops new collection. SDK uploads already queued may
finish, and previously stored data is not automatically deleted. Sentry crash
diagnostics are handled separately.
