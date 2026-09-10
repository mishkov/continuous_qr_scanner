class AppConfig {
  const AppConfig._();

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
