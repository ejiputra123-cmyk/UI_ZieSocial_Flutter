import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ziesocial/view/home_view.dart';
import 'package:ziesocial/view/login_view.dart';
import 'package:ziesocial/viewmodel/login_viewmodel.dart';

class LaunchView extends StatefulWidget {
  final Widget? nextScreen;

  const LaunchView({super.key, this.nextScreen});

  @override
  State<LaunchView> createState() => _LaunchViewState();
}

class _LaunchViewState extends State<LaunchView>
    with SingleTickerProviderStateMixin {
  // Design System ZieSocial
  static const Color _surface = Color(0xFFFCF9F8);
  static const Color _primary = Color(0xFF4D3BCE);
  static const Color _primaryContainer = Color(0xFF6657E8);
  static const Color _onSurface = Color(0xFF1C1B1B);
  static const Color _secondary = Color(0xFF5E5D6C);

  static const Curve _easeOutExpo = Cubic(0.16, 1.0, 0.3, 1.0);
  static const Duration _entranceDuration = Duration(milliseconds: 1100);
  static const Duration _exitDuration = Duration(milliseconds: 280);
  static const Duration _reducedHoldDuration = Duration(milliseconds: 320);
  static const Duration _reducedExitDuration = Duration(milliseconds: 180);

  late final AnimationController _controller;
  late final Animation<double> _markOpacity;
  late final Animation<double> _markScale;
  late final Animation<double> _strokeProgress;
  late final Animation<double> _wordmarkOpacity;
  late final Animation<Offset> _wordmarkSlide;
  late final Animation<double> _taglineOpacity;

  Timer? _reducedMotionTimer;
  Future<bool>? _restoreSessionFuture;
  bool _hasStarted = false;
  bool _hasNavigated = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(vsync: this, duration: _entranceDuration);

    // 0–220ms: Brand mark muncul halus tanpa bounce
    _markOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.20, curve: Curves.easeOut),
    );
    _markScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.26, curve: _easeOutExpo),
      ),
    );

    // 140–620ms: Focal moment — tarikan garis geometris monogram "Z"
    _strokeProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.13, 0.56, curve: _easeOutExpo),
    );

    // 440–840ms: Wordmark "ziesocial" naik halus dari balik ClipRect mask
    _wordmarkOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.40, 0.72, curve: Curves.easeOut),
    );
    _wordmarkSlide =
        Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.40, 0.76, curve: _easeOutExpo),
          ),
        );

    // 530–920ms: Tagline menyusul lembut
    _taglineOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.48, 0.84, curve: Curves.easeOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;

    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.nextScreen == null) {
      _restoreSessionFuture = context.read<LoginViewModel>().restoreSession();
    }
    if (_reduceMotion) {
      // Langsung tampilkan state akhir tanpa gerak spasial, lalu crossfade singkat
      _controller.value = 1.0;
      _reducedMotionTimer = Timer(_reducedHoldDuration, _navigateToNext);
    } else {
      _controller.addStatusListener(_onAnimationStatus);
      _controller.forward();
    }
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _navigateToNext();
    }
  }

  Future<void> _navigateToNext() async {
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;

    final Widget destination;
    if (widget.nextScreen != null) {
      destination = widget.nextScreen!;
    } else {
      final loginVM = context.read<LoginViewModel>();
      await _restoreSessionFuture;
      if (!mounted) return;
      destination = loginVM.user != null
          ? const HomeView()
          : const LoginView();
    }

    Navigator.of(
      context,
    ).pushReplacement(_buildExitRoute(destination, _reduceMotion));
  }

  PageRouteBuilder<void> _buildExitRoute(Widget target, bool reduceMotion) {
    return PageRouteBuilder<void>(
      transitionDuration: reduceMotion ? _reducedExitDuration : _exitDuration,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => target,
      transitionsBuilder: (_, animation, _, child) {
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );

        if (reduceMotion) {
          return FadeTransition(opacity: fade, child: child);
        }

        final slide =
            Tween<Offset>(
              begin: const Offset(0, 0.025),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(
                parent: animation,
                curve: const Cubic(0.2, 0.0, 0.0, 1.0),
              ),
            );

        return ColoredBox(
          color: _surface,
          child: FadeTransition(
            opacity: fade,
            child: SlideTransition(position: slide, child: child),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _reducedMotionTimer?.cancel();
    _controller.removeStatusListener(_onAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Semantics(
              label: 'ZieSocial',
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Focal brand mark + geometric "Z" stroke reveal
                  RepaintBoundary(
                    child: FadeTransition(
                      opacity: _markOpacity,
                      child: ScaleTransition(
                        scale: _markScale,
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [_primaryContainer, _primary],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: _primary.withValues(alpha: 0.18),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ExcludeSemantics(
                            child: AnimatedBuilder(
                              animation: _strokeProgress,
                              builder: (_, _) => CustomPaint(
                                painter: _ZieMonogramPainter(
                                  progress: _strokeProgress.value,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Wordmark masked rise
                  ClipRect(
                    child: FadeTransition(
                      opacity: _wordmarkOpacity,
                      child: SlideTransition(
                        position: _wordmarkSlide,
                        child: const Text(
                          'ziesocial',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            height: 1.2,
                            letterSpacing: -0.6,
                            fontWeight: FontWeight.w700,
                            color: _onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 6),

                  // Subtle tagline
                  FadeTransition(
                    opacity: _taglineOpacity,
                    child: const Text(
                      'Your moments, your community.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w400,
                        color: _secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ZieMonogramPainter extends CustomPainter {
  final double progress;

  const _ZieMonogramPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final left = size.width * 0.28;
    final right = size.width * 0.72;
    final top = size.height * 0.29;
    final bottom = size.height * 0.71;

    final fullPath = Path()
      ..moveTo(left, top)
      ..lineTo(right, top)
      ..lineTo(left, bottom)
      ..lineTo(right, bottom);

    final metric = fullPath.computeMetrics().first;
    final drawnPath = metric.extractPath(0, metric.length * progress);

    final strokePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.095
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(drawnPath, strokePaint);

    // Dua titik node sosial di awal & akhir garis "Z"
    final nodePaint = Paint()
      ..color = const Color(0xFFE4DFFF)
      ..style = PaintingStyle.fill;

    final startRadius = (progress * 3.5).clamp(0.0, 1.0) * (size.width * 0.048);
    if (startRadius > 0) {
      canvas.drawCircle(Offset(left, top), startRadius, nodePaint);
    }

    if (progress > 0.85) {
      final endFactor = ((progress - 0.85) / 0.15).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(right, bottom),
        endFactor * (size.width * 0.048),
        nodePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ZieMonogramPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
