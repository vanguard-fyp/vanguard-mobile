import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_colors.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  bool _introDone = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lavenderBg,
      body: _introDone
          ? const _OnboardingFlow()
          : _IntroSequence(onFinished: () => setState(() => _introDone = true)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Narrative intro: app name → flood wave rising → hand off to onboarding
// ─────────────────────────────────────────────────────────────────────────────
class _IntroSequence extends StatefulWidget {
  final VoidCallback onFinished;
  const _IntroSequence({required this.onFinished});

  @override
  State<_IntroSequence> createState() => _IntroSequenceState();
}

class _IntroSequenceState extends State<_IntroSequence>
    with TickerProviderStateMixin {
  late final AnimationController _nameController;
  late final AnimationController _waveController;

  late final Animation<double> _nameFade;
  late final Animation<double> _nameSlide;
  late final Animation<double> _waveRise; // 0 → 1 water level rising
  late final Animation<double> _fadeOut;

  @override
  void initState() {
    super.initState();

    // 1. App name introduction.
    _nameController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _nameFade = CurvedAnimation(
      parent: _nameController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
    );
    _nameSlide = Tween<double>(begin: 18, end: 0).animate(
      CurvedAnimation(
        parent: _nameController,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
      ),
    );

    // 2. Flood wave rising up the screen, then a soft fade to the flow.
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _waveRise = CurvedAnimation(
      parent: _waveController,
      curve: const Interval(0.0, 0.75, curve: Curves.easeInOutCubic),
    );
    _fadeOut = CurvedAnimation(
      parent: _waveController,
      curve: const Interval(0.82, 1.0, curve: Curves.easeIn),
    );

    _run();
  }

  Future<void> _run() async {
    await _nameController.forward();
    await Future<void>.delayed(const Duration(milliseconds: 350));
    await _waveController.forward();
    if (mounted) widget.onFinished();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_nameController, _waveController]),
      builder: (context, _) {
        return Opacity(
          opacity: 1 - _fadeOut.value,
          child: Stack(
            children: [
              // Rising flood wave fills from the bottom.
              Positioned.fill(
                child: CustomPaint(
                  painter: _RisingWavePainter(
                    progress: _waveRise.value,
                    phase: _waveController.value * 2 * math.pi,
                  ),
                ),
              ),

              // App name introduction, centered.
              Center(
                child: Opacity(
                  opacity: _nameFade.value,
                  child: Transform.translate(
                    offset: Offset(0, _nameSlide.value),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'VANGUARD',
                          style: GoogleFonts.outfit(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 4,
                            color: _waveRise.value > 0.35
                                ? Colors.white
                                : AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Disaster Response, One Step Ahead',
                          style: GoogleFonts.nunito(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _waveRise.value > 0.35
                                ? Colors.white.withValues(alpha: 0.85)
                                : AppColors.steelBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Paints water rising from the bottom with an animated crest.
class _RisingWavePainter extends CustomPainter {
  final double progress; // 0 = empty, 1 = full
  final double phase;

  _RisingWavePainter({required this.progress, required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final baseLevel = size.height * (1 - progress);
    final amplitude = 16.0 * (1 - progress).clamp(0.15, 1.0);

    void drawLayer(Color color, double dy, double ampScale, double phaseShift) {
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;
      final path = Path()..moveTo(0, baseLevel + dy);
      for (double x = 0; x <= size.width; x += 6) {
        final y =
            baseLevel +
            dy +
            math.sin((x / size.width * 2 * math.pi) + phase + phaseShift) *
                amplitude *
                ampScale;
        path.lineTo(x, y);
      }
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
      path.close();
      canvas.drawPath(path, paint);
    }

    // Layered blues for depth.
    drawLayer(AppColors.softBlue.withValues(alpha: 0.55), -10, 1.2, 0.8);
    drawLayer(AppColors.primary.withValues(alpha: 0.85), 4, 1.0, 0.0);
    drawLayer(AppColors.navy, 20, 0.7, 1.6);
  }

  @override
  bool shouldRepaint(covariant _RisingWavePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.phase != phase;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Onboarding slides
// ─────────────────────────────────────────────────────────────────────────────
class _OnboardingFlow extends StatefulWidget {
  const _OnboardingFlow();

  @override
  State<_OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<_OnboardingFlow> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<_OnboardingSlide> _slides = const [
    _OnboardingSlide(
      title: 'Early Warning,\nInstantly',
      subtitle:
          'Live hazard alerts and AI flood detection, before it reaches you.',
      lottieAsset: 'assets/lottie/loading_paperplane.json',
    ),
    _OnboardingSlide(
      title: 'Routes to Safety',
      subtitle: 'Navigate to the nearest shelters, relief points and medical centers.',
      lottieAsset: 'assets/lottie/loading.json',
    ),
    _OnboardingSlide(
      title: 'One-Tap SOS',
      subtitle: 'Share your location and medical profile with rescue teams instantly.',
      lottieAsset: 'assets/lottie/chat_lottie.json',
    ),
  ];

  Future<void> _completeOnboarding({required String route}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_onboarding', true);
    if (mounted) context.go(route);
  }

  void _nextPage() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _completeOnboarding(route: '/register');
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLastPage = _currentPage == _slides.length - 1;
    final colorScheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _completeOnboarding(route: '/login'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.steelBlue,
                  textStyle: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Skip'),
              ),
            ),
          ),

          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _slides.length,
              onPageChanged: (index) => setState(() => _currentPage = index),
              itemBuilder: (context, index) {
                final slide = _slides[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: 240,
                        child: Lottie.asset(
                          slide.lottieAsset,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        slide.title,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        slide.subtitle,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.nunito(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.steelBlue,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Page indicators
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_slides.length, (i) {
              final isActive = i == _currentPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: isActive ? 24 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isActive
                      ? colorScheme.primary
                      : AppColors.softBlue.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),

          const SizedBox(height: 28),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _nextPage,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      isLastPage ? 'Get Started' : 'Next',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () => _completeOnboarding(route: '/login'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.steelBlue,
                  ),
                  child: Text(
                    'I already have an account',
                    style: GoogleFonts.nunito(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _OnboardingSlide {
  final String title;
  final String subtitle;
  final String lottieAsset;

  const _OnboardingSlide({
    required this.title,
    required this.subtitle,
    required this.lottieAsset,
  });
}
