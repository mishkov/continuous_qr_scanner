class AppConfig {
  const AppConfig._();

  static const supportEmail = 'mishkov.dd@gmail.com';

  static const posthogProjectToken = String.fromEnvironment(
    'POSTHOG_PROJECT_TOKEN',
    defaultValue: 'phc_qa6tArpYT4kcaJ7RiMDzu93mpMQ36y2VhStQnF9EAKUY',
  );
  static const posthogHost = String.fromEnvironment(
    'POSTHOG_HOST',
    defaultValue: 'https://eu.i.posthog.com',
  );
  static const privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue:
        'https://mishkov.notion.site/Continuous-QR-Scanner-App-Privacy-Policy-V2-3fca3079ba3880c3a855ddf8d3f673ea',
  );
  static const analyticsEnabled = bool.fromEnvironment(
    'ANALYTICS_ENABLED',
    defaultValue: true,
  );

  static bool get analyticsConfigured =>
      analyticsEnabled &&
      !useMockScanner &&
      posthogProjectToken.isNotEmpty &&
      _isHttpsUrl(posthogHost) &&
      _isHttpsUrl(privacyPolicyUrl);

  static bool _isHttpsUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  static const bool useMockScanner = bool.fromEnvironment(
    'USE_MOCK_SCANNER',
    defaultValue: false,
  );

  static const String mockQrValue = String.fromEnvironment(
    'MOCK_QR_VALUE',
    defaultValue: '',
  );

  static const String mockContentValue = String.fromEnvironment(
    'MOCK_CONTENT_VALUE',
    defaultValue: '',
  );

  static const String mockCameraPreviewAssetPath = String.fromEnvironment(
    'MOCK_CAMERA_PREVIEW_ASSET_PATH',
    defaultValue: '',
  );

  static const String mockContentPreviewAssetPath = String.fromEnvironment(
    'MOCK_CONTENT_PREVIEW_ASSET_PATH',
    defaultValue: '',
  );
}
