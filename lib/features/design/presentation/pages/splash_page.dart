import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/app_theme.dart';

const splashMinDuration = Duration(milliseconds: 3600);
const _splashExitDuration = Duration(milliseconds: 320);

class SplashStartupTransition extends StatefulWidget {
  const SplashStartupTransition({
    required this.ready,
    required this.child,
    super.key,
  });

  final bool ready;
  final Widget child;

  @override
  State<SplashStartupTransition> createState() =>
      _SplashStartupTransitionState();
}

class _SplashStartupTransitionState extends State<SplashStartupTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: _splashExitDuration,
  );
  bool _motionComplete = false;
  bool _reduceMotion = false;
  bool _isExiting = false;
  bool _dismissed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.of(context).disableAnimations;
    if (_reduceMotion) _motionComplete = true;
    _maybeDismiss();
  }

  @override
  void didUpdateWidget(covariant SplashStartupTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready != oldWidget.ready) _maybeDismiss();
  }

  void _onMotionComplete() {
    if (!mounted || _motionComplete) return;
    setState(() => _motionComplete = true);
    _maybeDismiss();
  }

  void _maybeDismiss() {
    if (_dismissed || _isExiting || !widget.ready || !_motionComplete) return;
    if (_reduceMotion) {
      _dismissed = true;
      return;
    }

    _isExiting = true;
    _exit.forward().whenComplete(() {
      if (mounted) setState(() => _dismissed = true);
    });
  }

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exit = CurvedAnimation(parent: _exit, curve: Curves.easeInCubic);
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(offstage: !_dismissed, child: widget.child),
        if (!_dismissed)
          Positioned.fill(
            child: FadeTransition(
              opacity: ReverseAnimation(exit),
              child: ScaleTransition(
                scale: Tween<double>(begin: 1, end: .96).animate(exit),
                child: AnimatedSplashPage(
                  onAnimationComplete: _onMotionComplete,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AnimatedSplashPage extends StatefulWidget {
  const AnimatedSplashPage({
    this.onAnimationComplete,
    this.motionDuration = splashMinDuration,
    super.key,
  });

  final VoidCallback? onAnimationComplete;
  final Duration motionDuration;

  @override
  State<AnimatedSplashPage> createState() => _AnimatedSplashPageState();
}

class _AnimatedSplashPageState extends State<AnimatedSplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: widget.motionDuration,
  );
  bool? _reduceMotion;
  bool _completionReported = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _motion.value = 1;
    } else if (_reduceMotion != false) {
      _motion.forward(from: 0);
    }
    _reduceMotion = reduceMotion;
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _motion.addStatusListener(_handleMotionStatus);
  }

  void _handleMotionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _completionReported) return;
    _completionReported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onAnimationComplete?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final entrance = CurvedAnimation(
      parent: _motion,
      curve: const Interval(0, .28, curve: Curves.easeOutCubic),
    );
    final logoScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: .86,
          end: 1.035,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.035,
          end: 1,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 12,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(1), weight: 58),
    ]).animate(_motion);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: AppColors.brand,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.brand,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppColors.brand,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final logoSize = (constraints.maxWidth * .76)
                  .clamp(220.0, 320.0)
                  .clamp(0.0, constraints.maxHeight * .42)
                  .toDouble();
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 18,
                ),
                child: Column(
                  children: [
                    const Spacer(flex: 2),
                    FadeTransition(
                      key: const ValueKey('splash-logo-fade'),
                      opacity: entrance,
                      child: ScaleTransition(
                        key: const ValueKey('splash-logo-scale'),
                        scale: logoScale,
                        child: RepaintBoundary(
                          child: SizedBox.square(
                            dimension: logoSize,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.asset(
                                  'assets/branding/smart_event_logo.png',
                                  fit: BoxFit.contain,
                                  semanticLabel: 'شعار نظام إدارة الفعاليات الذكي: تقويم ورمز QR ونجمة',
                                ),
                                IgnorePointer(
                                  child: CustomPaint(
                                    painter: _SplashEffectsPainter(_motion),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'نظام إدارة الفعاليات الذكي',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(flex: 3),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_off_outlined,
                          color: Colors.white,
                          size: 25,
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'بياناتك جاهزة محلياً – دون انتظار الشبكة',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white, fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: constraints.maxWidth * .72,
                      child: Center(
                        child: Container(
                          width: 52,
                          height: 3,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SplashEffectsPainter extends CustomPainter {
  _SplashEffectsPainter(this.motion) : super(repaint: motion);

  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = motion.value;
    if (progress >= .44 && progress <= .74) {
      final sweep = ((progress - .44) / .30).clamp(0.0, 1.0);
      final qrRect = Rect.fromLTWH(
        size.width * .20,
        size.height * (.30 + sweep * .37),
        size.width * .60,
        size.height * .006,
      );
      final glow = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: .02),
            Colors.white.withValues(alpha: .8),
            AppColors.highlight.withValues(alpha: .92),
            Colors.white.withValues(alpha: .12),
          ],
          stops: const [0, .35, .58, 1],
        ).createShader(qrRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawRect(qrRect.inflate(3), glow);
    }

    if (progress >= .78 && progress <= .94) {
      final flash = ((progress - .78) / .16).clamp(0.0, 1.0);
      final opacity =
          (Curves.easeOut.transform(flash) *
              (1 - Curves.easeIn.transform(flash))) *
          .9;
      final center = Offset(size.width * .72, size.height * .69);
      final radius = size.width * (.055 + .045 * opacity);
      final shine = Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.secondary.withValues(alpha: opacity * .72),
            AppColors.accent.withValues(alpha: opacity * .24),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, shine);
    }
  }

  @override
  bool shouldRepaint(covariant _SplashEffectsPainter oldDelegate) =>
      oldDelegate.motion != motion;
}
