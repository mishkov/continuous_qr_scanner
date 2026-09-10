import 'package:continuous_qr_scanner/result_panel.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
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

  var _cameraFacing = CameraFacing.front;
  Offset? _previewOffset;
  bool _isDraggingPreview = false;

  MobileScannerController? _scannerController;

  final WebViewController _webViewController = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted);

  String? _lastRawValue;
  bool _isUrl = false;

  @override
  void initState() {
    super.initState();

    if (!widget.useMockScanner) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: _cameraFacing,
        torchEnabled: false,
      );
      _scannerController!.addListener(_scannerListener);
    }

    _applyValue(widget.initialValue);
  }

  @override
  void dispose() {
    _scannerController?.removeListener(_scannerListener);
    _scannerController?.dispose();
    super.dispose();
  }

  void _scannerListener() {
    if (_scannerController?.value.error != null) {
      debugPrint('lastError: ${_scannerController?.value.error}');
    }
  }

  void _onDetect(BarcodeCapture capture) {
    final String? value = capture.barcodes.first.rawValue?.trim();
    _applyValue(value);
  }

  void _applyValue(String? nextValue) {
    final String? value = nextValue?.trim();
    if (value == null || value.isEmpty || value == _lastRawValue) {
      return;
    }

    final Uri? uri = Uri.tryParse(value);
    final bool isWebUrl =
        uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https');

    if (mounted) {
      setState(() {
        _lastRawValue = value;
        _isUrl = isWebUrl;
      });
    } else {
      _lastRawValue = value;
      _isUrl = isWebUrl;
    }

    if (isWebUrl) {
      _webViewController.loadRequest(uri);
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
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(_isUrl ? 'Web preview' : 'Scanned content'),
        actions: [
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
