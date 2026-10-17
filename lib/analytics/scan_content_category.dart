enum ScanContentCategory {
  url,
  text,
  wifi,
  contact,
  email,
  phone,
  sms,
  location,
  unknown,
}

ScanContentCategory classifyScanContent(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return ScanContentCategory.unknown;
  final upper = trimmed.toUpperCase();
  if (upper.startsWith('WIFI:')) return ScanContentCategory.wifi;
  if (upper.startsWith('BEGIN:VCARD') || upper.startsWith('MECARD:')) {
    return ScanContentCategory.contact;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return ScanContentCategory.text;
  switch (uri.scheme.toLowerCase()) {
    case 'http':
    case 'https':
      return uri.host.isEmpty
          ? ScanContentCategory.text
          : ScanContentCategory.url;
    case 'mailto':
    case 'matmsg':
      return ScanContentCategory.email;
    case 'tel':
      return ScanContentCategory.phone;
    case 'sms':
    case 'smsto':
    case 'mms':
    case 'mmsto':
      return ScanContentCategory.sms;
    case 'geo':
      return ScanContentCategory.location;
    default:
      return ScanContentCategory.text;
  }
}
