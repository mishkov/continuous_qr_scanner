import 'package:continuous_qr_scanner/analytics/scan_content_category.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'classifies payloads locally without returning any part of their content',
    () {
      const examples = {
        'https://example.com/?token=secret': ScanContentCategory.url,
        'HTTP://example.com': ScanContentCategory.url,
        'WIFI:T:WPA;S:private;P:password;;': ScanContentCategory.wifi,
        'BEGIN:VCARD\nFN:Private Name\nEND:VCARD': ScanContentCategory.contact,
        'MECARD:N:Private Name;;': ScanContentCategory.contact,
        'mailto:private@example.com': ScanContentCategory.email,
        'MATMSG:TO:private@example.com;;': ScanContentCategory.email,
        'tel:+12345678': ScanContentCategory.phone,
        'SMSTO:+12345678:private message': ScanContentCategory.sms,
        'geo:53.9,27.5': ScanContentCategory.location,
        'private plain text': ScanContentCategory.text,
        'https:': ScanContentCategory.text,
        '   ': ScanContentCategory.unknown,
      };
      for (final example in examples.entries) {
        expect(
          classifyScanContent(example.key),
          example.value,
          reason: example.value.name,
        );
      }
    },
  );
}
