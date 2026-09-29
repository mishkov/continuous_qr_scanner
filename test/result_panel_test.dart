import 'package:continuous_qr_scanner/result_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows URL preview errors and clears them on the next preview', (
    tester,
  ) async {
    Widget preview(List<String> errors) => MaterialApp(
      home: Scaffold(
        body: ResultPanel(
          value: 'https://example.com',
          isUrl: true,
          webViewController: null,
          errors: errors,
        ),
      ),
    );

    await tester.pumpWidget(
      preview(const ['HTTP 404', 'SSL authentication failed']),
    );
    expect(find.text('HTTP 404'), findsOneWidget);
    expect(find.text('SSL authentication failed'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(preview(const []));
    expect(find.text('HTTP 404'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows camera errors while waiting for a scan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ResultPanel(
            value: null,
            isUrl: false,
            webViewController: null,
            errors: ['Camera permission denied.'],
          ),
        ),
      ),
    );

    expect(find.text('Camera permission denied.'), findsOneWidget);
  });
}
