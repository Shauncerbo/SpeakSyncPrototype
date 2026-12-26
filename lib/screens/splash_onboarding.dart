import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../auth_service.dart';
import '../core/app_theme.dart';
import '../login.dart';
import '../widgets/brand_waves.dart';
import '../widgets/common_widgets.dart';
import '../widgets/splash_waveform_logo.dart';
import 'authenticated_home.dart';
import 'email_verification_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer ??= Timer(AppTimingScope.of(context).splashDuration, () {
      if (!mounted) return;
      final user = AuthServiceScope.of(context).currentUser;
      final Widget destination;
      if (user == null) {
        destination = const OnboardingScreen();
      } else if (user.emailVerified) {
        destination = const AuthenticatedHome();
      } else {
        destination = const EmailVerificationScreen();
      }
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          transitionDuration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 220),
          pageBuilder: (_, _, _) => destination,
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: darkSystemBars,
      child: Scaffold(
        backgroundColor: navy,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [navy, splashDepth, splashDepth, navy],
              stops: [0, .44, .72, 1],
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final height = constraints.maxHeight;
              final width = constraints.maxWidth;
              final symbol = math.min(
                184.0,
                math.min(width * .43, height * .22),
              );
              return Stack(
                fit: StackFit.expand,
                children: [
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: height * .26,
                      width: width,
                      child: const BrandWaves(key: Key('splash_waves')),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(24, 8, 24, height * .10),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: (width - 48).clamp(1.0, 410.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SplashWaveformLogo(size: symbol),
                                SizedBox(height: height * .012),
                                SpeakSyncWordmark(
                                  size: math.min(66.0, width * .15),
                                  light: true,
                                ),
                                SizedBox(height: height * .014),
                                const Text(
                                  'Practice. Improve. Speak.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: surface,
                                    fontSize: 17,
                                    height: 1.35,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  static const _pages = [
    (
      Icons.translate_rounded,
      'Localized Speech Feedback',
      'Identify selected Filipino and Bisaya filler words, including “kuan” and “ano,” during your practice.',
      primaryBlue,
    ),
    (
      Icons.accessibility_new_rounded,
      'Body Language Awareness',
      'Build awareness of your posture and camera-facing attention while you rehearse.',
      accentTeal,
    ),
    (
      Icons.shield_outlined,
      'Private Rehearsal',
      'Practice in a focused space, then review a clear performance summary after your session.',
      navy,
    ),
  ];

  void _finish() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _next() {
    if (_page == _pages.length - 1) {
      _finish();
    } else {
      _goToPage(_page + 1);
    }
  }

  void _goToPage(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
      return;
    }
    _controller.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 96,
            child: BrandWaves(subtle: true),
          ),
          SafeArea(
            child: Column(
              children: [
                PageFrame(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SpeakSyncLogo(size: 38),
                        ),
                      ),
                      TextButton(
                        key: const Key('onboarding_skip'),
                        onPressed: _finish,
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    key: const Key('onboarding_pages'),
                    controller: _controller,
                    itemCount: _pages.length,
                    onPageChanged: (value) => setState(() => _page = value),
                    itemBuilder: (context, index) {
                      final item = _pages[index];
                      return ScrollableCenter(
                        child: PageFrame(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 170,
                                height: 170,
                                decoration: BoxDecoration(
                                  color: item.$4.withValues(alpha: .09),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(item.$1, color: item.$4, size: 82),
                              ),
                              const SizedBox(height: 42),
                              Text(
                                item.$2,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w900,
                                      color: navy,
                                      letterSpacing: -.7,
                                    ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                item.$3,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: mutedText,
                                  fontSize: 16,
                                  height: 1.55,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                PageFrame(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          _pages.length,
                          (index) => AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: index == _page ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: index == _page
                                  ? primaryBlue
                                  : const Color(0xFFC8D2DF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          if (_page > 0)
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _goToPage(_page - 1),
                                child: const Text('Back'),
                              ),
                            ),
                          if (_page > 0) const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              key: Key(
                                _page == _pages.length - 1
                                    ? 'get_started'
                                    : 'onboarding_next',
                              ),
                              onPressed: _next,
                              child: Text(
                                _page == _pages.length - 1
                                    ? 'Get Started'
                                    : 'Next',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
