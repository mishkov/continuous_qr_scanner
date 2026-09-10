import 'package:continuous_qr_scanner/app_config.dart';
import 'package:continuous_qr_scanner/scanner_page.dart';
import 'package:flutter/material.dart';

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: ScannerPage(
        initialValue: AppConfig.mockContentValue.isNotEmpty
            ? AppConfig.mockContentValue
            : AppConfig.mockQrValue,
        mockContentPreviewAssetPath: AppConfig.mockContentPreviewAssetPath,
        mockPreviewAssetPath: AppConfig.mockCameraPreviewAssetPath,
        useMockScanner: AppConfig.useMockScanner,
      ),
    );
  }
}
