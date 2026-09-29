# continuous_qr_scanner

## Sentry verification

Run a debug build, open **Settings**, and tap **Verify Sentry Setup**. The
button throws an intentional error that should appear in the
`continuous_qr_scanner` project in Sentry. The button is hidden in release builds.

QR URL preview failures are reported with an error type or status code and the
affected host. Full scanned URLs and query strings are not added to these
preview reports.
