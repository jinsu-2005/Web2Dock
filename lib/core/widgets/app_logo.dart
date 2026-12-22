import 'package:flutter/material.dart';

/// Theme-aware Web2Dock brand logo:
/// - Dark Mode: glowing deep-navy icon badge (`AppIcon.png`)
/// - Light Mode: transparent-background high-contrast vector mark (`AppIconLight.png`)
class Web2DockLogo extends StatelessWidget {
  final double size;
  final double borderRadius;

  const Web2DockLogo({
    super.key,
    this.size = 40,
    this.borderRadius = 11,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) {
      return Image.asset(
        'AppIconLight.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.dock_rounded,
          size: size * 0.8,
          color: Theme.of(context).colorScheme.primary,
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        'AppIcon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.dock_rounded,
          size: size * 0.8,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
