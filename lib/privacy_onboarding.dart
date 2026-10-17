import 'dart:async';

import 'package:flutter/material.dart';

import 'analytics/analytics_controller.dart';
import 'error_reporting.dart';
import 'privacy_consent_page.dart';
import 'privacy_onboarding_store.dart';

class PrivacyOnboarding extends StatefulWidget {
  const PrivacyOnboarding({
    super.key,
    required this.analytics,
    required this.scannerBuilder,
    this.store,
  });

  final AnalyticsController analytics;
  final WidgetBuilder scannerBuilder;
  final PrivacyOnboardingStore? store;

  @override
  State<PrivacyOnboarding> createState() => _PrivacyOnboardingState();
}

class _PrivacyOnboardingState extends State<PrivacyOnboarding> {
  late final _store = widget.store ?? PreferencesPrivacyOnboardingStore();
  bool _loading = true;
  bool _loadFailed = false;
  bool _navigating = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final complete = await _store.readAccepted();
      if (complete) await widget.analytics.initialize();
      if (!mounted) return;
      if (complete) {
        _openScanner();
      } else {
        setState(() {
          _loading = false;
          _loadFailed = false;
        });
      }
    } catch (error, stackTrace) {
      unawaited(
        reportHandledError(error, stackTrace, 'load_privacy_preferences'),
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
      }
    }
  }

  Future<void> _continue(bool shareAnalytics) async {
    if (_saving || _navigating) return;
    setState(() => _saving = true);
    try {
      if (!await widget.analytics.setEnabled(shareAnalytics)) {
        _showSaveError();
        return;
      }
      await _store.writeAccepted();
      await widget.analytics.initialize();
      if (mounted) _openScanner();
    } catch (error, stackTrace) {
      unawaited(
        reportHandledError(error, stackTrace, 'save_privacy_acceptance'),
      );
      _showSaveError();
    } finally {
      if (mounted && !_navigating) setState(() => _saving = false);
    }
  }

  void _openScanner() {
    if (_navigating) return;
    _navigating = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/scanner'),
        builder: widget.scannerBuilder,
      ),
    );
  }

  void _showSaveError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not save your choices. Please try again.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadFailed) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load your privacy preferences.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      setState(() => _loading = true);
                      _load();
                    },
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PrivacyConsentPage(saving: _saving, onContinue: _continue);
  }
}
