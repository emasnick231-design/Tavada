import 'package:flutter/widgets.dart';
import 'package:tavada_eats/core/theme/tokens/tokens.dart';

/// The Tavada brand mark: a rounded Primary/800 square holding a white
/// "plate". Used by the splash sequence and the page loader.
class BrandMark extends StatelessWidget {
  const BrandMark({required this.size, super.key, this.shadow = 1});

  final double size;

  /// Strength of the drop shadow, 0–1 (the splash fades it out while
  /// zooming through the plate).
  final double shadow;

  /// Diameter of the white plate as a fraction of [size].
  static const double plateFraction = 0.375;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary800,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          if (shadow > 0)
            BoxShadow(
              color: AppColors.primary950.withValues(alpha: 0.35 * shadow),
              blurRadius: size * 0.27,
              offset: Offset(0, size * 0.125),
            ),
        ],
      ),
      alignment: Alignment.center,
      child: Container(
        width: size * plateFraction,
        height: size * plateFraction,
        decoration: const BoxDecoration(
          color: AppColors.white,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
