import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:ziesocial/core/app_colors.dart';

class TypingIndicatorBubble extends StatefulWidget {
  final bool isVisible;
  final String userName;

  const TypingIndicatorBubble({
    super.key,
    required this.isVisible,
    required this.userName,
  });

  @override
  State<TypingIndicatorBubble> createState() => _TypingIndicatorBubbleState();
}

class _TypingIndicatorBubbleState extends State<TypingIndicatorBubble>
    with TickerProviderStateMixin {
  static const Duration _enterDuration = Duration(milliseconds: 220);
  static const Duration _exitDuration = Duration(milliseconds: 150);
  static const Duration _waveCycle = Duration(milliseconds: 1050);

  late final AnimationController _visibilityController;
  late final AnimationController _dotController;
  late final Animation<double> _sizeAndFade;
  late final Animation<double> _scale;

  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();

    _visibilityController = AnimationController(
      vsync: this,
      duration: _enterDuration,
      reverseDuration: _exitDuration,
      value: widget.isVisible ? 1.0 : 0.0,
    );

    _sizeAndFade = CurvedAnimation(
      parent: _visibilityController,
      curve: const Cubic(0.16, 1.0, 0.3, 1.0),
      reverseCurve: Curves.easeInCubic,
    );

    _scale = Tween<double>(begin: 0.94, end: 1.0).animate(_sizeAndFade);

    _dotController = AnimationController(vsync: this, duration: _waveCycle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduceMotion = MediaQuery.disableAnimationsOf(context);
    if (nextReduceMotion != _reduceMotion) {
      _reduceMotion = nextReduceMotion;
    }
    _syncDotPlayback();
  }

  @override
  void didUpdateWidget(covariant TypingIndicatorBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) {
      if (widget.isVisible) {
        if (_reduceMotion) {
          _visibilityController.value = 1.0;
        } else {
          _visibilityController.forward();
        }
      } else {
        if (_reduceMotion) {
          _visibilityController.value = 0.0;
        } else {
          _visibilityController.reverse();
        }
      }
      _syncDotPlayback();
    }
  }

  void _syncDotPlayback() {
    if (widget.isVisible && !_reduceMotion) {
      if (!_dotController.isAnimating) {
        _dotController.repeat();
      }
    } else {
      if (_dotController.isAnimating) {
        _dotController.stop();
      }
    }
  }

  @override
  void dispose() {
    _visibilityController.dispose();
    _dotController.dispose();
    super.dispose();
  }

  Widget _buildDot(int index) {
    const double dotSize = 7.0;

    if (_reduceMotion) {
      return Container(
        width: dotSize,
        height: dotSize,
        margin: EdgeInsets.only(right: index < 2 ? 5 : 0),
        decoration: BoxDecoration(
          color: AppColors.primaryContainer.withValues(alpha: 0.7),
          shape: BoxShape.circle,
        ),
      );
    }

    // Stagger ~168ms per titik (0.16 * 1050ms) dengan gelombang sinus halus
    final double phase = (_dotController.value - (index * 0.16)) % 1.0;
    const double activeWindow = 0.48;
    final double wave = phase < activeWindow
        ? math.sin((phase / activeWindow) * math.pi)
        : 0.0;

    return Padding(
      padding: EdgeInsets.only(right: index < 2 ? 5 : 0),
      child: Transform.translate(
        offset: Offset(0, -3.5 * wave),
        child: Opacity(
          opacity: 0.38 + (0.62 * wave),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: SizedBox(width: dotSize, height: dotSize),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bubble = Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8, top: 2),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: RepaintBoundary(
          child: _reduceMotion
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(3, _buildDot),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Sedang mengetik...',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.secondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                )
              : ExcludeSemantics(
                  child: AnimatedBuilder(
                    animation: _dotController,
                    builder: (_, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(3, _buildDot),
                    ),
                  ),
                ),
        ),
      ),
    );

    return SizeTransition(
      sizeFactor: _sizeAndFade,
      alignment: Alignment.topLeft,
      child: FadeTransition(
        opacity: _sizeAndFade,
        child: ScaleTransition(
          scale: _scale,
          alignment: Alignment.bottomLeft,
          child: Semantics(
            liveRegion: widget.isVisible,
            excludeSemantics: true,
            label: widget.isVisible ? '${widget.userName} sedang mengetik' : '',
            child: bubble,
          ),
        ),
      ),
    );
  }
}
