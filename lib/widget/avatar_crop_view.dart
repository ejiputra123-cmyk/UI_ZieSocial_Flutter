import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gap/gap.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AvatarCropView extends StatefulWidget {
  final File imageFile;

  const AvatarCropView({super.key, required this.imageFile});

  static Future<File?> open(
    BuildContext context, {
    required File imageFile,
  }) {
    return Navigator.of(context).push<File?>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AvatarCropView(imageFile: imageFile),
      ),
    );
  }

  @override
  State<AvatarCropView> createState() => _AvatarCropViewState();
}

class _AvatarCropViewState extends State<AvatarCropView> {
  static const Color _canvasColor = Color(0xFF141416);
  static const Color _primary = Color(0xFF4D3BCE);
  static const Color _errorContainer = Color(0xFFFFDAD6);
  static const Color _error = Color(0xFFBA1A1A);
  static const int _maxOutputBytes = 5 * 1024 * 1024;

  final GlobalKey _cropBoundaryKey = GlobalKey();
  final TransformationController _transformController =
      TransformationController();

  Size _naturalImageSize = const Size(1, 1);
  double _currentCropSize = 280;
  bool _isExporting = false;
  bool _hasInitialCentered = false;
  String? _exportError;

  @override
  void initState() {
    super.initState();
    _loadNaturalImageSize();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _loadNaturalImageSize() async {
    try {
      if (!widget.imageFile.existsSync()) return;
      final bytes = await widget.imageFile.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final decodedSize = Size(
        image.width.toDouble().clamp(1, 100000),
        image.height.toDouble().clamp(1, 100000),
      );
      image.dispose();
      codec.dispose();

      if (!mounted) return;
      setState(() {
        _naturalImageSize = decodedSize;
        _hasInitialCentered = false;
      });
    } catch (_) {
      // Fallback 1:1 size remains active when image metadata cannot be decoded.
    }
  }

  Size _computeCoverChildSize(double cropSize) {
    final width = _naturalImageSize.width;
    final height = _naturalImageSize.height;
    if (width <= 0 || height <= 0) {
      return Size(cropSize, cropSize);
    }

    final aspectRatio = width / height;
    if (aspectRatio >= 1) {
      return Size(cropSize * aspectRatio, cropSize);
    } else {
      return Size(cropSize, cropSize / aspectRatio);
    }
  }

  void _resetTransform(double cropSize) {
    final childSize = _computeCoverChildSize(cropSize);
    final dx = (cropSize - childSize.width) / 2;
    final dy = (cropSize - childSize.height) / 2;
    _transformController.value = Matrix4.translationValues(dx, dy, 0);
  }

  Future<void> _exportCroppedImage() async {
    if (_isExporting) return;

    setState(() {
      _isExporting = true;
      _exportError = null;
    });

    try {
      final renderObject = _cropBoundaryKey.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        throw StateError('Crop boundary unavailable');
      }

      final primaryRatio = (720.0 / _currentCropSize).clamp(1.5, 4.0);
      ui.Image image = await renderObject.toImage(pixelRatio: primaryRatio);
      var byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      if (byteData != null && byteData.lengthInBytes > _maxOutputBytes) {
        final compactRatio = (512.0 / _currentCropSize).clamp(1.0, 2.5);
        image = await renderObject.toImage(pixelRatio: compactRatio);
        byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
      }

      if (byteData == null) {
        throw StateError('Failed to encode PNG bytes');
      }

      final tempDir = await getTemporaryDirectory();
      final outputPath = p.join(
        tempDir.path,
        'cropped_avatar_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      final outputFile = File(outputPath);
      await outputFile.writeAsBytes(
        byteData.buffer.asUint8List(),
        flush: true,
      );

      if (!mounted) return;
      Navigator.of(context).pop(outputFile);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _exportError = 'Gagal memproses foto. Silakan coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isExporting,
      child: Scaffold(
        backgroundColor: _canvasColor,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Batal menyesuaikan foto',
                      child: TextButton(
                        onPressed: _isExporting
                            ? null
                            : () => Navigator.of(context).pop(null),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white38,
                          minimumSize: const Size(64, 48),
                        ),
                        child: const Text(
                          'Batal',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        'Sesuaikan Foto',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Reset posisi dan zoom foto',
                      child: TextButton(
                        onPressed: _isExporting
                            ? null
                            : () => _resetTransform(_currentCropSize),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white38,
                          minimumSize: const Size(64, 48),
                        ),
                        child: const Text(
                          'Reset',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final shortestSide = math.min(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    final cropSize = (shortestSide - 32).clamp(180.0, 340.0);
                    _currentCropSize = cropSize;
                    final childSize = _computeCoverChildSize(cropSize);

                    if (!_hasInitialCentered) {
                      _hasInitialCentered = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          _resetTransform(cropSize);
                        }
                      });
                    }

                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        RepaintBoundary(
                          key: _cropBoundaryKey,
                          child: SizedBox.square(
                            dimension: cropSize,
                            child: ClipRect(
                              child: InteractiveViewer(
                                constrained: false,
                                minScale: 1.0,
                                maxScale: 4.0,
                                boundaryMargin: EdgeInsets.zero,
                                transformationController: _transformController,
                                child: SizedBox(
                                  width: childSize.width,
                                  height: childSize.height,
                                  child: Image.file(
                                    widget.imageFile,
                                    fit: BoxFit.fill,
                                    errorBuilder: (_, _, _) => Container(
                                      color: const Color(0xFF232328),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.person_outline_rounded,
                                        color: Colors.white54,
                                        size: 64,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _CircleCropMaskPainter(
                                holeDiameter: cropSize,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Geser dan cubit untuk menyesuaikan posisi foto',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    if (_exportError != null) ...[
                      const Gap(12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _exportError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _error,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const Gap(16),
                    Semantics(
                      button: true,
                      label: 'Gunakan foto yang telah disesuaikan',
                      child: FilledButton(
                        onPressed: _isExporting ? null : _exportCroppedImage,
                        style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _primary.withValues(
                            alpha: 0.7,
                          ),
                          disabledForegroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                          shape: const StadiumBorder(),
                          elevation: 0,
                        ),
                        child: _isExporting
                            ? const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Gap(10),
                                  Text(
                                    'Memproses...',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              )
                            : const Text(
                                'Gunakan Foto',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleCropMaskPainter extends CustomPainter {
  final double holeDiameter;

  _CircleCropMaskPainter({required this.holeDiameter});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = holeDiameter / 2;
    final outerRect = Offset.zero & size;
    final circleRect = Rect.fromCircle(center: center, radius: radius);

    final scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(outerRect)
      ..addOval(circleRect);

    final scrimPaint = Paint()
      ..color = const Color(0xFF141416).withValues(alpha: 0.65);
    canvas.drawPath(scrimPath, scrimPaint);

    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _CircleCropMaskPainter oldDelegate) {
    return oldDelegate.holeDiameter != holeDiameter;
  }
}
