import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ratmap/theme/tokens.dart';

/// Animated splash screen matching Figma frames `Splash 1`–`Splash 6`
/// (`stHKipuWiwojaZxSSNoZKL`, nodes `6:2`–`6:43`).
///
/// Uses sequential per-step delays after the first painted frame so cold-start
/// GPU/engine stalls (`Davey!` / skipped frames) can never jump past the
/// 4-paw animation in a single tick.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onFinished,
    this.stepDuration = const Duration(milliseconds: 280),
  });

  final VoidCallback onFinished;
  final Duration stepDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const double _designW = 360;
  static const double _designH = 780;
  static const double _stepOffset = 18;

  static const List<String> _pawAssets = [
    'assets/icons/paw_left_hind.svg',
    'assets/icons/paw_right_hind.svg',
    'assets/icons/paw_left_front.svg',
    'assets/icons/paw_right_front.svg',
  ];

  // 0 = blank olive, 1..4 = paws 1..4 stepped in, 5 = wordmark + tagline visible
  int _stage = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSequence();
    });
  }

  Future<void> _runSequence() async {
    // Preload SVGs so each paw renders immediately when its stage activates.
    try {
      await Future.wait(
        _pawAssets.map((asset) async {
          final loader = SvgAssetLoader(asset);
          await svg.cache.putIfAbsent(
            loader.cacheKey(null),
            () => loader.loadBytes(null),
          );
        }),
      );
    } catch (_) {
      // Ignore in test environments if asset preloading is skipped.
    }

    // Let the first olive frame settle on screen before starting the paw steps.
    await Future<void>.delayed(widget.stepDuration);
    if (!mounted) return;

    for (var step = 1; step <= 5; step++) {
      if (!mounted) return;
      setState(() => _stage = step);
      await Future<void>.delayed(widget.stepDuration);
    }

    // Brief hold on Splash 6 before transitioning to MapScreen.
    await Future<void>.delayed(widget.stepDuration * 2);
    if (mounted) {
      widget.onFinished();
    }
  }

  Widget _buildPaw({
    required String assetPath,
    required double left,
    required double finalTop,
    required double width,
    required double height,
    required bool visible,
    required double scaleX,
    required double scaleY,
  }) {
    final top = visible
        ? finalTop * scaleY
        : (finalTop + _stepOffset) * scaleY;

    return AnimatedPositioned(
      duration: widget.stepDuration,
      curve: Curves.easeOut,
      left: left * scaleX,
      top: top,
      width: width * scaleX,
      height: height * scaleY,
      child: AnimatedOpacity(
        duration: widget.stepDuration,
        curve: Curves.easeOut,
        opacity: visible ? 1.0 : 0.0,
        child: SvgPicture.asset(assetPath, fit: BoxFit.contain),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RatMapColors.brandOlive,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final scaleX = constraints.maxWidth / _designW;
          final scaleY = constraints.maxHeight / _designH;

          return Stack(
            fit: StackFit.expand,
            children: [
              // Frame 2: left hind
              _buildPaw(
                assetPath: _pawAssets[0],
                left: 96,
                finalTop: 420,
                width: 65.79,
                height: 135.63,
                visible: _stage >= 1,
                scaleX: scaleX,
                scaleY: scaleY,
              ),
              // Frame 3: right hind
              _buildPaw(
                assetPath: _pawAssets[1],
                left: 198,
                finalTop: 325,
                width: 65.87,
                height: 135.62,
                visible: _stage >= 2,
                scaleX: scaleX,
                scaleY: scaleY,
              ),
              // Frame 4: left front
              _buildPaw(
                assetPath: _pawAssets[2],
                left: 92,
                finalTop: 215,
                width: 68.48,
                height: 89.03,
                visible: _stage >= 3,
                scaleX: scaleX,
                scaleY: scaleY,
              ),
              // Frame 5: right front
              _buildPaw(
                assetPath: _pawAssets[3],
                left: 200,
                finalTop: 115,
                width: 68.55,
                height: 88.99,
                visible: _stage >= 4,
                scaleX: scaleX,
                scaleY: scaleY,
              ),
              // Frame 6: wordmark & tagline
              Positioned(
                left: 0,
                right: 0,
                top: 633 * scaleY,
                child: AnimatedOpacity(
                  duration: widget.stepDuration,
                  curve: Curves.easeOut,
                  opacity: _stage >= 5 ? 1.0 : 0.0,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'RatMap',
                        style: RatMapTypography.splashWordmark,
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: RatMapSpacing.xs),
                      Text(
                        'your every scurry.',
                        style: RatMapTypography.splashTagline,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
