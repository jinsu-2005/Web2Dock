import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../platform/favicon_resolver.dart';

/// Consistent WebApp icon avatar across Library cards, Context Menus, Splash screens,
/// and Toolbars. Respects user-picked local [customIconPath] first, then cached
/// network [faviconUrl] (with automatic [FaviconResolver] fallback discovery for
/// SPAs/domains where Google S2 404s), then a crisp letter/globe fallback.
class AppIconAvatar extends StatefulWidget {
  final String faviconUrl;
  final String customIconPath;
  final String? siteUrl;
  final Color themeColor;
  final double size;
  final double borderRadius;
  final String? fallbackLabel;
  final BoxFit fit;

  const AppIconAvatar({
    super.key,
    required this.faviconUrl,
    this.customIconPath = '',
    this.siteUrl,
    required this.themeColor,
    this.size = 48,
    this.borderRadius = 12,
    this.fallbackLabel,
    this.fit = BoxFit.cover,
  });

  @override
  State<AppIconAvatar> createState() => _AppIconAvatarState();
}

class _AppIconAvatarState extends State<AppIconAvatar> {
  String? _resolvedFallbackUrl;
  bool _resolutionRequested = false;

  String? get _host => FaviconResolver.extractHost(
        widget.faviconUrl,
        siteUrl: widget.siteUrl,
      );

  @override
  void initState() {
    super.initState();
    _syncFromCache();
  }

  @override
  void didUpdateWidget(covariant AppIconAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.faviconUrl != widget.faviconUrl ||
        oldWidget.siteUrl != widget.siteUrl) {
      _resolutionRequested = false;
      _resolvedFallbackUrl = null;
      _syncFromCache();
    }
  }

  void _syncFromCache() {
    final host = _host;
    if (host == null || host.isEmpty) return;
    final cached = FaviconResolver.getCached(host);
    if (cached != null && cached.isNotEmpty) {
      _resolvedFallbackUrl = cached;
    }
  }

  void _triggerFallbackDiscovery() {
    if (_resolutionRequested) return;
    final host = _host;
    if (host == null || host.isEmpty) return;
    _resolutionRequested = true;

    FaviconResolver.resolveForHost(host, pageUrl: widget.siteUrl).then((url) {
      if (!mounted || url == null || url.isEmpty) return;
      if (url != _resolvedFallbackUrl && url != widget.faviconUrl) {
        setState(() => _resolvedFallbackUrl = url);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.themeColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          (widget.borderRadius - 2).clamp(4, 32),
        ),
        child: _buildChild(),
      ),
    );
  }

  Widget _buildChild() {
    if (widget.customIconPath.isNotEmpty) {
      final file = File(widget.customIconPath);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: widget.size,
          height: widget.size,
          fit: widget.fit,
          errorBuilder: (_, _, _) => _fallback(),
        );
      }
    }

    final effectiveUrl = (_resolvedFallbackUrl?.isNotEmpty == true)
        ? _resolvedFallbackUrl!
        : widget.faviconUrl;

    if (effectiveUrl.isNotEmpty) {
      final px = (widget.size * 2.5).round().clamp(64, 256);
      return CachedNetworkImage(
        key: ValueKey(effectiveUrl),
        imageUrl: effectiveUrl,
        width: widget.size,
        height: widget.size,
        memCacheWidth: px,
        memCacheHeight: px,
        fadeInDuration: const Duration(milliseconds: 120),
        fadeOutDuration: const Duration(milliseconds: 80),
        fit: widget.fit,
        placeholder: (_, _) => _fallback(),
        errorWidget: (_, _, _) {
          if (_resolvedFallbackUrl == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _triggerFallbackDiscovery();
            });
          }
          return _fallback();
        },
      );
    }

    return _fallback();
  }

  Widget _fallback() {
    final letter = widget.fallbackLabel?.trim().isNotEmpty == true
        ? widget.fallbackLabel!.trim()[0].toUpperCase()
        : null;
    if (letter != null) {
      return Center(
        child: Text(
          letter,
          style: TextStyle(
            color: widget.themeColor,
            fontSize: widget.size * 0.44,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    return Icon(
      Icons.language_rounded,
      color: widget.themeColor,
      size: widget.size * 0.5,
    );
  }
}
