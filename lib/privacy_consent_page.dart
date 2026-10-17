import 'package:flutter/material.dart';

import 'analytics/analytics_privacy_page.dart';

class PrivacyConsentPage extends StatefulWidget {
  const PrivacyConsentPage({
    super.key,
    required this.onContinue,
    required this.saving,
  });

  final void Function(bool shareAnalytics) onContinue;
  final bool saving;

  @override
  State<PrivacyConsentPage> createState() => _PrivacyConsentPageState();
}

class _PrivacyConsentPageState extends State<PrivacyConsentPage> {
  bool _policyAccepted = false;
  bool _shareAnalytics = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 520,
                  minHeight: constraints.maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        children: [
                          Image.asset(
                            'assets/privacy_policy_illustration.png',
                            height: (constraints.maxHeight * .26).clamp(
                              120.0,
                              240.0,
                            ),
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Your privacy matters',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Before you start scanning, please review our Privacy Policy '
                            'and choose whether to share usage analytics.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => openPrivacyPolicy(context),
                            child: const Text('Read our Privacy Policy'),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 24),
                          CheckboxListTile(
                            key: const Key('privacy_policy_checkbox'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text('I agree to the Privacy Policy'),
                            value: _policyAccepted,
                            onChanged: widget.saving
                                ? null
                                : (value) => setState(
                                    () => _policyAccepted = value ?? false,
                                  ),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            key: const Key('analytics_checkbox'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text(
                              'Help improve the app by sharing usage analytics',
                            ),
                            titleAlignment: ListTileTitleAlignment.top,
                            subtitle: const Text(
                              'Optional. Shares feature usage and technical data with PostHog; '
                              'never scanned values or camera images. '
                              'Change this later in Privacy & analytics.',
                            ),
                            value: _shareAnalytics,
                            onChanged: widget.saving
                                ? null
                                : (value) => setState(
                                    () => _shareAnalytics = value ?? false,
                                  ),
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: _policyAccepted && !widget.saving
                                ? () => widget.onContinue(_shareAnalytics)
                                : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(56),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(widget.saving ? 'Saving…' : 'Continue'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
