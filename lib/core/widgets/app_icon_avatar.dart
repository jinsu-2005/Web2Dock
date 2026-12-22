import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Consistent WebApp icon avatar across Library cards, Context Menus, Splash screens,
/// and Toolbars. Respects user-picked local [customIconPath] first, then cached
/// network [faviconUrl], then a crisp letter/globe fallback.
class AppIconAvatar extends StatelessWidget {
  final String faviconUrl;
  final String customIconPath;
  final Color themeColor;
  final double size;
  final double borderRadius;
  final String? fallbackLabel;
  final BoxFit fit;

  const AppIconAvatar({
    super.key,
    required this.faviconUrl,
    this.customIconPath = '',
    required this.themeColor,
    this.size = 48,
    this.borderRadius = 12,
    this.fallbackLabel,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: themeColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular((borderRadius - 2).clamp(4, 32)),
        child: _buildChild(),
      ),
    );
  }

  Widget _buildChild() {
    if (customIconPath.isNotEmpty) {
      final file = File(customIconPath);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: size,
          height: size,
          fit: fit,
          errorBuilder: (_, _, _) => _fallback(),
        );
      }
    }

    if (faviconUrl.isNotEmpty) {
      final px = (size * 2.5).round().clamp(64, 256);
      return CachedNetworkImage(
        imageUrl: faviconUrl,
        width: size,
        height: size,
        memCacheWidth: px,
        memCacheHeight: px,
        fadeInDuration: const Duration(milliseconds: 120),
        fadeOutDuration: const Duration(milliseconds: 80),
        fit: fit,
        placeholder: (_, _) => _fallback(),
        errorWidget: (_, _, _) => _fallback(),
      );
    }

    return _fallback();
  }

  Widget _fallback() {
    final letter = fallbackLabel?.trim().isNotEmpty == true
        ? fallbackLabel!.trim()[0].toUpperCase()
        : null;
    if (letter != null) {
      return Center(
        child: Text(
          letter,
          style: TextStyle(
            color: themeColor,
            fontSize: size * 0.44,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    return Icon(Icons.language_rounded, color: themeColor, size: size * 0.5);
  }
}
