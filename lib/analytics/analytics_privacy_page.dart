import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_config.dart';
import '../error_reporting.dart';
import 'analytics_controller.dart';

const analyticsDisclosure =
    'When enabled, usage analytics are sent to PostHog to help improve the app. '
    'They include a random app identifier, app and SDK versions, device model and operating system, '
    'current settings, feature usage, scan categories, and loading times and outcomes. '
    'PostHog also estimates your country from your IP address. We retain only the country, '
    'not your IP address, city, or coordinates, in analytics. GPS is not used. '
    'Scanned values, website addresses, search terms, camera images, and screen recordings are not sent to PostHog. '
    'Analytics are optional. You can use every feature without them and turn them off at any time in Privacy & analytics. '
    'Turning them off stops new collection; previously queued uploads may finish. '
    'It does not delete data already received by PostHog.';

Future<void> openPrivacyPolicy(BuildContext context) async {
  try {
    final url = Uri.tryParse(AppConfig.privacyPolicyUrl);
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        !await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw StateError('Privacy policy unavailable');
    }
  } catch (error, stackTrace) {
    unawaited(reportHandledError(error, stackTrace, 'open_privacy_policy'));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the privacy policy')),
      );
    }
  }
}

class AnalyticsPrivacyPage extends StatefulWidget {
  const AnalyticsPrivacyPage({super.key, required this.analytics});
  final AnalyticsController analytics;

  @override
  State<AnalyticsPrivacyPage> createState() => _AnalyticsPrivacyPageState();
}

class _AnalyticsPrivacyPageState extends State<AnalyticsPrivacyPage> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy & analytics')),
    body: ListenableBuilder(
      listenable: widget.analytics,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(analyticsDisclosure),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Share usage analytics'),
            subtitle: widget.analytics.isConfigured
                ? null
                : const Text('Usage analytics are currently unavailable.'),
            value: widget.analytics.enabled,
            onChanged:
                _saving ||
                    (!widget.analytics.isConfigured &&
                        !widget.analytics.enabled)
                ? null
                : (enabled) async {
                    setState(() => _saving = true);
                    final saved = await widget.analytics.setEnabled(enabled);
                    if (!saved && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not save your analytics preference. Please try again.',
                          ),
                        ),
                      );
                    }
                    if (mounted) setState(() => _saving = false);
                  },
          ),
          const SizedBox(height: 16),
          const Text(
            'Crash diagnostics are handled separately by Sentry and can include technical error details. '
            'Websites opened in previews receive normal web requests and may collect their own data. '
            'Scan history stays on this device unless you choose to export it.',
          ),
          if (widget.analytics.state['user_identifier']
              case final String identifier)
            SelectableText(
              // TODO: move mishkov.dd@gmail.com to AppConfig and ensure tihs address is centralized there.
              'Analytics identifier: $identifier\nFor questions or deletion requests: mishkov.dd@gmail.com',
            ),
          if (AppConfig.privacyPolicyUrl.isNotEmpty)
            TextButton(
              onPressed: () => openPrivacyPolicy(context),
              child: const Text('Privacy policy'),
            ),
        ],
      ),
    ),
  );
}
