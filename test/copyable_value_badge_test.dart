import 'package:continuous_qr_scanner/copyable_value_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? clipboardText;

  setUp(() {
    clipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('keeps the value and copy button on one fixed-height row', (
    tester,
  ) async {
    const String longValue =
        'https://example.com/a/very/long/path/that/does/not/fit/in/the/badge';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 240,
            child: CopyableValueBadge(
              value: longValue,
              copiedMessage: 'Link copied',
              copyTooltip: 'Copy link',
            ),
          ),
        ),
      ),
    );

    final Text valueText = tester.widget(find.text(longValue));
    expect(valueText.maxLines, 1);
    expect(valueText.overflow, TextOverflow.ellipsis);
    expect(valueText.softWrap, isFalse);
    expect(
      tester.getSize(find.byKey(CopyableValueBadge.valueAreaKey)).height,
      tester.getSize(find.byKey(CopyableValueBadge.copyButtonKey)).height,
    );
  });

  testWidgets('copies from the value area and replaces the snackbar', (
    tester,
  ) async {
    const String value = 'Plain text value';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CopyableValueBadge(
            value: value,
            copiedMessage: 'Text copied',
            copyTooltip: 'Copy text',
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(CopyableValueBadge.rowKey));
    await tester.pump();

    expect(clipboardText, value);
    expect(find.text('Text copied'), findsOneWidget);

    await tester.tap(find.byKey(CopyableValueBadge.copyButtonKey));
    await tester.pump(const Duration(milliseconds: 300));

    expect(clipboardText, value);
    expect(find.text('Text copied'), findsOneWidget);
  });
}
