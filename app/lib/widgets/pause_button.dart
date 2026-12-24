import 'package:material_ui/material_ui.dart';
import 'package:ratmap/theme/tokens.dart';

/// Bottom-center Pause / Resume CTA matching Figma (`3:20`, `3:40`, `3:60`):
/// 200x56dp, sharp corners.
/// - Pause: `brandOlive` background with `onBrand` text.
/// - Resume: `textPrimary` background with `bgElevated` (#FFFFFF) text.
class PauseButton extends StatelessWidget {
  const PauseButton({
    super.key,
    required this.isPaused,
    required this.onPressed,
  });

  final bool isPaused;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final background = isPaused
        ? RatMapColors.textPrimary
        : RatMapColors.brandOlive;
    final foreground = isPaused
        ? RatMapColors.bgElevated
        : RatMapColors.onBrand;
    final label = isPaused ? 'Resume' : 'Pause';

    return SizedBox(
      width: RatMapSizes.buttonWidth,
      height: RatMapSizes.buttonHeight,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(RatMapRadii.none),
        child: InkWell(
          onTap: onPressed,
          child: Center(
            child: Text(
              label,
              style: RatMapTypography.labelButton.copyWith(color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
