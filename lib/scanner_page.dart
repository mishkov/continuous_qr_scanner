import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:continuous_qr_scanner/copyable_value_badge.dart';
import 'package:continuous_qr_scanner/result_panel.dart';
import 'package:continuous_qr_scanner/scan_history_page.dart';
import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:continuous_qr_scanner/scan_signal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ScannerPage extends StatefulWidget {
  const ScannerPage({
    super.key,
    this.initialValue,
    this.mockContentPreviewAssetPath,
    this.mockPreviewAssetPath,
    this.useMockScanner = false,
  });

  final String? initialValue;
  final String? mockContentPreviewAssetPath;
  final String? mockPreviewAssetPath;
  final bool useMockScanner;

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  static const double _previewSize = 100;
  static const double _previewMargin = 20;
  static const String _scanSignalPreferenceKey = 'scan_signal';
  static const String _scanSoundAssetPath = 'audio/scan_beep.wav';

  var _cameraFacing = CameraFacing.front;
  Offset? _previewOffset;
  bool _isDraggingPreview = false;

  final AudioPlayer _audioPlayer = AudioPlayer();
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  late final Future<bool> _audioReady;
  late final Future<void> _scanSignalReady;
  ScanSignal _scanSignal = ScanSignal.none;

  MobileScannerController? _scannerController;

  final ScanHistoryRepository _historyRepository = ScanHistoryRepository();
  WebViewController? _webViewController;
  _PreviewAttempt? _currentPreviewAttempt;
  String? _lastScannerError;
  String? _cameraError;

  String? _lastRawValue;
  bool _isUrl = false;

  @override
  void initState() {
    super.initState();

    _audioReady = _prepareAudio();
    _scanSignalReady = _loadScanSignal();
    if (!widget.useMockScanner) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: _cameraFacing,
        torchEnabled: false,
      );
      _scannerController!.addListener(_scannerListener);
    }

    // Startup preview fixtures are not actual camera scans.
    _applyValue(widget.initialValue, saveToHistory: false);
  }

  @override
  void dispose() {
    _scannerController?.removeListener(_scannerListener);
    _scannerController?.dispose();
    unawaited(_audioPlayer.dispose());
    super.dispose();
  }

  Future<bool> _prepareAudio() async {
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.stop);
      await _audioPlayer.setSource(AssetSource(_scanSoundAssetPath));
      return true;
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'prepare_scan_sound');
      debugPrint('Could not prepare scan sound: $error');
      return false;
    }
  }

  Future<void> _loadScanSignal() async {
    try {
      final String? storedValue = await _preferences.getString(
        _scanSignalPreferenceKey,
      );
      final ScanSignal signal = ScanSignal.fromStoredValue(storedValue);
      if (mounted && signal != _scanSignal) {
        setState(() {
          _scanSignal = signal;
        });
      }
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'load_scan_signal');
      debugPrint('Could not load scan signal setting: $error');
    }
  }

  Future<void> _saveScanSignal(ScanSignal signal) async {
    setState(() {
      _scanSignal = signal;
    });

    try {
      await _preferences.setString(_scanSignalPreferenceKey, signal.name);
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'save_scan_signal');
      debugPrint('Could not save scan signal setting: $error');
    }
  }

  Future<void> _signalSuccessfulScan() async {
    try {
      await _scanSignalReady;
      switch (_scanSignal) {
        case ScanSignal.none:
          return;
        case ScanSignal.vibration:
          await HapticFeedback.vibrate();
          return;
        case ScanSignal.sound:
          if (!await _audioReady) {
            return;
          }
          await _audioPlayer.stop();
          await _audioPlayer.resume();
          return;
      }
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'signal_successful_scan');
      debugPrint('Could not signal successful scan: $error');
    }
  }

  Future<void> _showSettings() async {
    await _scanSignalReady;
    if (!mounted) {
      return;
    }

    ScanSignal selectedSignal = _scanSignal;
    final ScanSignal? result = await showDialog<ScanSignal>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Settings'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Signal when QR is scanned:'),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<ScanSignal>(
                    initialValue: selectedSignal,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                    items: ScanSignal.values.map((signal) {
                      return DropdownMenuItem(
                        value: signal,
                        child: Text(signal.label),
                      );
                    }).toList(),
                    onChanged: (signal) {
                      if (signal != null) {
                        setDialogState(() {
                          selectedSignal = signal;
                        });
                      }
                    },
                  ),
                ],
              ),
              actions: [
                if (kDebugMode)
                  TextButton(
                    onPressed: () {
                      throw StateError('Sentry verification error');
                    },
                    child: const Text('Verify Sentry Setup'),
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(selectedSignal),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (mounted && result != null && result != _scanSignal) {
      await _saveScanSignal(result);
    }
  }

  void _scannerListener() {
    final MobileScannerException? error = _scannerController?.value.error;
    if (error == null) {
      _lastScannerError = null;
      if (_cameraError != null) {
        if (mounted) {
          setState(() => _cameraError = null);
        } else {
          _cameraError = null;
        }
      }
      return;
    }
    final String fingerprint = error.toString();
    if (fingerprint != _lastScannerError) {
      _lastScannerError = fingerprint;
      if (mounted) {
        setState(() => _cameraError = error.errorCode.message);
      } else {
        _cameraError = error.errorCode.message;
      }
      _reportError(error, StackTrace.current, 'camera_scanner');
      debugPrint('lastError: $error');
    }
  }

  void _onWebResourceError(_PreviewAttempt attempt, WebResourceError error) {
    if (attempt.interrupted) return;
    if (error.isForMainFrame == true) attempt.isComplete = true;
    final Uri? resourceUri = Uri.tryParse(error.url ?? '');
    _reportPreviewFailure(
      attempt,
      'QR URL preview resource failed: ${error.description}',
      key:
          'resource:${error.errorCode}:${error.errorType}:${error.isForMainFrame}:${resourceUri?.host}',
      tags: {
        'error_code': '${error.errorCode}',
        'error_type': '${error.errorType}',
        'main_frame': '${error.isForMainFrame}',
        'host': resourceUri?.host ?? '',
      },
    );
  }

  void _onHttpError(_PreviewAttempt attempt, HttpResponseError error) {
    if (attempt.interrupted) return;
    final Uri? resourceUri = error.request?.uri ?? error.response?.uri;
    final int? statusCode = error.response?.statusCode;
    _reportPreviewFailure(
      attempt,
      'HTTP ${statusCode ?? 'error'}',
      key: 'http:$statusCode:${resourceUri?.host}',
      tags: {'status_code': '$statusCode', 'host': resourceUri?.host ?? ''},
    );
  }

  Future<void> _onSslAuthError(
    _PreviewAttempt attempt,
    SslAuthError error,
  ) async {
    if (!attempt.interrupted) {
      attempt.isComplete = true;
      _reportPreviewFailure(attempt, 'SSL authentication failed', key: 'ssl');
    }
    try {
      await error.cancel();
    } catch (cancelError, stackTrace) {
      _reportError(cancelError, stackTrace, 'cancel_qr_url_preview_ssl_error');
    }
  }

  void _reportPreviewFailure(
    _PreviewAttempt attempt,
    String message, {
    required String key,
    Map<String, String> tags = const {},
  }) {
    if (!attempt.reportedFailures.add(key)) {
      return;
    }
    attempt.errors.add(message);
    _savePreviewOutcome(attempt);
    if (mounted && identical(_currentPreviewAttempt, attempt)) {
      setState(() {});
    }
    _reportError(
      StateError('QR URL preview failed'),
      StackTrace.current,
      'qr_url_preview',
      tags: tags,
    );
  }

  void _reportError(
    Object error,
    StackTrace stackTrace,
    String operation, {
    Map<String, String> tags = const {},
  }) {
    unawaited(
      Sentry.captureException(
        error,
        stackTrace: stackTrace,
        withScope: (scope) {
          scope.setTag('operation', operation);
          for (final entry in tags.entries) {
            scope.setTag(entry.key, entry.value);
          }
        },
      ),
    );
  }

  Future<int?> _storeScan(String value, bool isUrl, DateTime scannedAt) async {
    try {
      return await _historyRepository.addScan(
        content: value,
        isUrl: isUrl,
        scannedAt: scannedAt,
      );
    } catch (error, stackTrace) {
      _reportError(
        StateError('Could not save scan history (${error.runtimeType})'),
        stackTrace,
        'save_scan_history',
      );
      return null;
    }
  }

  void _savePreviewOutcome(_PreviewAttempt attempt) {
    final errors = List<String>.of(attempt.errors);
    final isComplete = attempt.isComplete;
    final wasLoaded = isComplete && errors.isEmpty;
    attempt.pendingWrite = attempt.pendingWrite.then((_) async {
      final id = await attempt.recordId;
      if (id == null) return;
      try {
        await _historyRepository.updateOutcome(
          id,
          isComplete: isComplete,
          wasLoaded: wasLoaded,
          errors: errors,
        );
      } catch (error, stackTrace) {
        _reportError(
          StateError('Could not update scan history (${error.runtimeType})'),
          stackTrace,
          'update_scan_history',
        );
      }
    });
  }

  Future<void> _loadPreview(Uri uri, _PreviewAttempt attempt) async {
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (attempt.interrupted) return;
            attempt.isComplete = true;
            _savePreviewOutcome(attempt);
          },
          onWebResourceError: (error) => _onWebResourceError(attempt, error),
          onHttpError: (error) => _onHttpError(attempt, error),
          onSslAuthError: (error) => unawaited(_onSslAuthError(attempt, error)),
        ),
      );
      if (attempt.interrupted || !identical(_currentPreviewAttempt, attempt)) {
        return;
      }
      if (mounted) {
        setState(() => _webViewController = controller);
      } else {
        _webViewController = controller;
      }
      await controller.loadRequest(uri);
    } catch (error, stackTrace) {
      if (attempt.interrupted) return;
      attempt.errors.add('Could not start URL preview');
      attempt.isComplete = true;
      _savePreviewOutcome(attempt);
      if (mounted && identical(_currentPreviewAttempt, attempt)) {
        setState(() {});
      }
      // Platform errors can contain the full URL, including secret query data.
      _reportError(
        StateError('QR URL preview load failed (${error.runtimeType})'),
        stackTrace,
        'qr_url_preview',
        tags: {'host': uri.host, 'stage': 'load_request'},
      );
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (capture.barcodes.isEmpty) {
      return;
    }

    final String? value = capture.barcodes.first.rawValue?.trim();
    if (_applyValue(value)) {
      unawaited(_signalSuccessfulScan());
    }
  }

  bool _applyValue(String? nextValue, {bool saveToHistory = true}) {
    final String? value = nextValue?.trim();
    if (value == null || value.isEmpty || value == _lastRawValue) {
      return false;
    }

    final Uri? uri = Uri.tryParse(value);
    final bool isWebUrl =
        uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https');

    final previousAttempt = _currentPreviewAttempt;
    if (previousAttempt != null && !previousAttempt.isComplete) {
      previousAttempt.interrupted = true;
      previousAttempt.errors.add('Preview interrupted by another scan');
      previousAttempt.isComplete = true;
      _savePreviewOutcome(previousAttempt);
    }

    final Future<int?> recordId = saveToHistory
        ? _storeScan(value, isWebUrl, DateTime.now())
        : Future<int?>.value(null);

    if (mounted) {
      setState(() {
        _lastRawValue = value;
        _isUrl = isWebUrl;
        _webViewController = null;
      });
    } else {
      _lastRawValue = value;
      _isUrl = isWebUrl;
      _webViewController = null;
    }

    if (isWebUrl) {
      final attempt = _PreviewAttempt(recordId);
      _currentPreviewAttempt = attempt;
      unawaited(_loadPreview(uri, attempt));
    } else {
      _currentPreviewAttempt = null;
    }

    return true;
  }

  void _resetScan() {
    final attempt = _currentPreviewAttempt;
    if (attempt != null && !attempt.isComplete) {
      attempt.interrupted = true;
      attempt.errors.add('Preview interrupted by reset');
      attempt.isComplete = true;
      _savePreviewOutcome(attempt);
    }
    _currentPreviewAttempt = null;
    setState(() {
      _lastRawValue = null;
      _isUrl = false;
      _webViewController = null;
    });
  }

  Future<void> _showHistory() async {
    try {
      try {
        await _scannerController?.stop();
      } catch (error, stackTrace) {
        _reportError(error, stackTrace, 'pause_camera_scanner');
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ScanHistoryPageScreen(repository: _historyRepository),
        ),
      );
    } finally {
      if (mounted) {
        try {
          await _scannerController?.start();
        } catch (error, stackTrace) {
          _reportError(error, stackTrace, 'restart_camera_scanner');
        }
      }
    }
  }

  Offset _clampPreviewOffset(Offset candidate, Size availableSize) {
    final double maxLeft = (availableSize.width - _previewSize - _previewMargin)
        .clamp(_previewMargin, double.infinity);
    final double maxTop = (availableSize.height - _previewSize - _previewMargin)
        .clamp(_previewMargin, double.infinity);

    return Offset(
      candidate.dx.clamp(_previewMargin, maxLeft),
      candidate.dy.clamp(_previewMargin, maxTop),
    );
  }

  List<Offset> _previewAnchors(Size availableSize) {
    final double left = _previewMargin;
    final double right = (availableSize.width - _previewSize - _previewMargin)
        .clamp(_previewMargin, double.infinity);
    final double top = _previewMargin;
    final double bottom = (availableSize.height - _previewSize - _previewMargin)
        .clamp(_previewMargin, double.infinity);
    final double middle = ((availableSize.height - _previewSize) / 2).clamp(
      _previewMargin,
      bottom,
    );

    return [
      Offset(left, top),
      Offset(right, top),
      Offset(left, bottom),
      Offset(right, bottom),
      Offset(left, middle),
      Offset(right, middle),
    ];
  }

  Offset _nearestPreviewAnchor(Offset current, List<Offset> anchors) {
    return anchors.reduce((a, b) {
      final double da = (current - a).distanceSquared;
      final double db = (current - b).distanceSquared;
      return da <= db ? a : b;
    });
  }

  Widget _buildPreview(Size availableSize) {
    if (widget.useMockScanner) {
      return _MockScannerPreview(
        size: _previewSize,
        assetPath: widget.mockPreviewAssetPath,
        value: _lastRawValue ?? widget.initialValue ?? '',
      );
    }

    return SizedBox.square(
      dimension: _previewSize,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_previewSize / 2),
        child: MobileScanner(
          controller: _scannerController!,
          onDetect: _onDetect,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? scannedValue = _lastRawValue;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(_isUrl ? 'Web preview' : 'Scanned content'),
        bottom: scannedValue == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: CopyableValueBadge(
                    value: scannedValue,
                    copiedMessage: _isUrl ? 'Link copied' : 'Text copied',
                    copyTooltip: _isUrl ? 'Copy link' : 'Copy text',
                  ),
                ),
              ),
        actions: [
          IconButton(
            onPressed: _resetScan,
            tooltip: 'Reset scan',
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            onPressed: () async {
              setState(() {
                if (_cameraFacing == CameraFacing.back) {
                  _cameraFacing = CameraFacing.front;
                } else {
                  _cameraFacing = CameraFacing.back;
                }
              });
              await _scannerController?.switchCamera();
            },
            icon: Icon(Icons.cameraswitch_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert),
            onSelected: (option) {
              if (option == 'settings') {
                unawaited(_showSettings());
              } else if (option == 'history') {
                unawaited(_showHistory());
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'settings', child: Text('Settings')),
              PopupMenuItem(value: 'history', child: Text('Scan history')),
            ],
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final Size availableSize = Size(
            constraints.maxWidth,
            constraints.maxHeight,
          );
          final List<Offset> anchors = _previewAnchors(availableSize);

          _previewOffset ??= anchors[1];
          _previewOffset = _clampPreviewOffset(_previewOffset!, availableSize);

          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: ResultPanel(
                  mockContentPreviewAssetPath:
                      widget.mockContentPreviewAssetPath,
                  value: _lastRawValue,
                  isUrl: _isUrl,
                  webViewController: _webViewController,
                  errors: [
                    ?_cameraError,
                    if (_isUrl) ...?_currentPreviewAttempt?.errors,
                  ],
                ),
              ),
              AnimatedPositioned(
                duration: _isDraggingPreview
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                left: _previewOffset!.dx,
                top: _previewOffset!.dy,
                child: GestureDetector(
                  onPanStart: (_) {
                    setState(() {
                      _isDraggingPreview = true;
                    });
                  },
                  onPanUpdate: (details) {
                    setState(() {
                      _previewOffset = _clampPreviewOffset(
                        _previewOffset! + details.delta,
                        availableSize,
                      );
                    });
                  },
                  onPanEnd: (_) {
                    setState(() {
                      _isDraggingPreview = false;
                      _previewOffset = _nearestPreviewAnchor(
                        _previewOffset!,
                        anchors,
                      );
                    });
                  },
                  child: _buildPreview(availableSize),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MockScannerPreview extends StatelessWidget {
  const _MockScannerPreview({
    required this.size,
    required this.value,
    this.assetPath,
  });

  final double size;
  final String value;
  final String? assetPath;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: ClipOval(child: _buildPreviewContent()),
    );
  }

  Widget _buildPreviewContent() {
    final String normalizedAssetPath = assetPath?.trim() ?? '';
    if (normalizedAssetPath.isNotEmpty) {
      return Image.asset(
        normalizedAssetPath,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          unawaited(
            Sentry.captureException(
              error,
              stackTrace: stackTrace,
              withScope: (scope) =>
                  scope.setTag('operation', 'load_camera_preview_asset'),
            ),
          );
          return _buildQrPreview();
        },
      );
    }

    return _buildQrPreview();
  }

  Widget _buildQrPreview() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(10),
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox.square(
          dimension: size,
          child: QrImageView(
            data: value,
            version: QrVersions.auto,
            backgroundColor: Colors.white,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: Colors.black,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: Colors.black,
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewAttempt {
  _PreviewAttempt(this.recordId);

  final Future<int?> recordId;
  final List<String> errors = [];
  final Set<String> reportedFailures = {};
  Future<void> pendingWrite = Future<void>.value();
  bool isComplete = false;
  bool interrupted = false;
}
