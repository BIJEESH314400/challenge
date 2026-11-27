import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/config.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../core/routes/app_navigation.dart';
import '../bloc/splash_cubit.dart';
import '../bloc/splash_state.dart';
import '../model/splash_model.dart';
import 'widgets/splash_logo_animation.dart';
import 'widgets/splash_progress.dart';
import 'widgets/splash_top_bar.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.cubit});

  /// Optional injected cubit (tests). Normally created here.
  final SplashCubit? cubit;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SplashCubit>(
      create: (_) => (cubit ?? SplashCubit())..start(),
      child: const _SplashView(),
    );
  }
}

class _SplashView extends StatefulWidget {
  const _SplashView();

  @override
  State<_SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<_SplashView>
    with TickerProviderStateMixin {
  /// One-shot intro timeline: logo pops, draws itself, then text slides up.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  /// Repeating sonar-ring pulse.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Accessibility: if the user turned off animations, show the final frame.
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
    } else {
      _intro.forward();
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _navigate(SplashDestination destination) {
    if (destination == SplashDestination.home) {
      AppNavigation.toHome(); // auto-login
    } else {
      AppNavigation.toLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: BlocListener<SplashCubit, SplashState>(
        listenWhen: (prev, curr) =>
            prev.status != curr.status &&
            curr.status == SplashStatus.completed,
        listener: (context, state) {
          if (state.destination != null) _navigate(state.destination!);
        },
        child: Scaffold(
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.splashTop,
                  AppColors.splashMiddle,
                  AppColors.splashBottom,
                ],
                stops: [0.0, 0.45, 1.0],
              ),
            ),
            child: DecoratedBox(
              // soft light glow in the upper half, like the design
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.2, -0.55),
                  radius: 0.9,
                  colors: [
                    AppColors.splashGlow.withValues(alpha: 0.45),
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    children: [
                      const SplashTopBar(),
                      const Spacer(),
                      _Branding(intro: _intro, pulse: _pulse),
                      const Spacer(),
                      BlocBuilder<SplashCubit, SplashState>(
                        buildWhen: (p, c) => p.progress != c.progress,
                        builder: (context, state) =>
                            SplashProgress(progress: state.progress),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Branding extends StatelessWidget {
  const _Branding({required this.intro, required this.pulse});

  final AnimationController intro;
  final AnimationController pulse;

  @override
  Widget build(BuildContext context) {
    // Title and subtitle fade + slide up in the last part of the intro.
    final Animation<double> title = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.6, 0.9, curve: Curves.easeOutCubic),
    );
    final Animation<double> subtitle = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.7, 1.0, curve: Curves.easeOutCubic),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SplashLogoAnimation(intro: intro, pulse: pulse, size: 80),
        const SizedBox(height: 22),
        _SlideUpFade(
          animation: title,
          child: const Text(
            Config.appName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: -0.2,
            ),
          ),
        ),
        const SizedBox(height: 8),
        _SlideUpFade(
          animation: subtitle,
          child: const Text(
            Config.appSubtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: AppColors.splashSubtitle,
            ),
          ),
        ),
      ],
    );
  }
}

class _SlideUpFade extends StatelessWidget {
  const _SlideUpFade({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.6),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }
}
