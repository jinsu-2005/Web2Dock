import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/color_utils.dart';
import '../../../../core/widgets/app_icon_avatar.dart';
import '../../../settings/domain/app_settings.dart';

/// Shared human-readable labels for Control Handle options.
class HandleStyleLabels {
  HandleStyleLabels._();

  static String shape(String value) => switch (value) {
        'edge_tab' => 'Edge Tab',
        'orb' => 'Orb',
        'bar' => 'Bar',
        'capsule' => 'Capsule',
        'squircle' => 'Squircle',
        'ring' => 'Halo Ring',
        _ => 'Pill',
      };

  static String effect(String value) => switch (value) {
        'glow' => 'Glow',
        'solid' => 'Solid',
        'minimal' => 'Minimal',
        _ => 'Glass',
      };

  static String anchor(String value) => switch (value) {
        'left' => 'Left',
        'right' => 'Right',
        'bottom' => 'Bottom',
        'free' => 'Free',
        _ => 'Top',
      };

  static String longPress(String value) => switch (value) {
        'back' => 'Back',
        'reload' => 'Reload',
        'pip' => 'PiP',
        'shield' => 'Shield',
        'home' => 'Library',
        _ => 'Off',
      };

  static String summary(AppSettings settings) =>
      '${shape(settings.notchAppearance)} · ${effect(settings.notchEffect)} · ${anchor(settings.notchAnchor)}';

  static Color resolveDrawerBackground({
    required String drawerColorHex,
    required ColorScheme scheme,
    required Color siteThemeColor,
    required Brightness brightness,
  }) {
    if (drawerColorHex.isEmpty) return scheme.surfaceContainer;
    if (drawerColorHex == 'site') {
      return brightness == Brightness.dark
          ? Color.alphaBlend(
              siteThemeColor.withValues(alpha: 0.24),
              const Color(0xFF0A0D16),
            )
          : Color.alphaBlend(
              siteThemeColor.withValues(alpha: 0.14),
              const Color(0xFFF8FAFC),
            );
    }
    return parseHexColor(drawerColorHex, fallback: scheme.surfaceContainer);
  }
}

/// Customizable, draggable, edge-snapping session control handle.
///
/// Uses [LayoutBuilder] + [Stack] + [Positioned] so only the handle itself
/// intercepts touches — all taps and scrolls outside the handle pass directly
/// through to the underlying WebView or preview canvas.
class FloatingControlHandle extends StatefulWidget {
  final AppSettings settings;
  final Color siteThemeColor;
  final String faviconUrl;
  final String customIconPath;
  final String fallbackLabel;
  final int blockedCount;
  final bool shieldEnabled;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final void Function(String anchor, double posX, double posY)?
      onPositionChanged;

  const FloatingControlHandle({
    super.key,
    required this.settings,
    required this.siteThemeColor,
    this.faviconUrl = '',
    this.customIconPath = '',
    this.fallbackLabel = 'W',
    this.blockedCount = 0,
    this.shieldEnabled = true,
    required this.onTap,
    this.onLongPress,
    this.onPositionChanged,
  });

  @override
  State<FloatingControlHandle> createState() => _FloatingControlHandleState();
}

class _FloatingControlHandleState extends State<FloatingControlHandle> {
  static const _brandIndigo = Color(0xFF6366F1);
  static const _brandCyan = Color(0xFF06B6D4);

  bool _isDragging = false;
  double _dragLeft = 0;
  double _dragTop = 0;

  bool _isIdle = false;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _armIdleTimer();
  }

  @override
  void didUpdateWidget(covariant FloatingControlHandle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.notchAutoFade != widget.settings.notchAutoFade ||
        oldWidget.settings.notchAppearance != widget.settings.notchAppearance ||
        oldWidget.settings.notchEffect != widget.settings.notchEffect ||
        oldWidget.settings.notchColorMode != widget.settings.notchColorMode ||
        oldWidget.settings.notchAnchor != widget.settings.notchAnchor ||
        oldWidget.settings.notchTransparency !=
            widget.settings.notchTransparency) {
      _wakeHandle();
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  void _wakeHandle() {
    if (_isIdle && mounted) {
      setState(() => _isIdle = false);
    }
    _armIdleTimer();
  }

  void _armIdleTimer() {
    _idleTimer?.cancel();
    if (!widget.settings.notchAutoFade) {
      if (_isIdle && mounted) setState(() => _isIdle = false);
      return;
    }
    _idleTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !_isDragging && widget.settings.notchAutoFade) {
        setState(() => _isIdle = true);
      }
    });
  }

  double get _scale => switch (widget.settings.notchSize) {
        'small' => 0.84,
        'large' => 1.2,
        _ => 1.0,
      };

  Size _visualSize(String shape, String anchor, double scale) {
    final isVertical = anchor == 'left' || anchor == 'right';
    return switch (shape) {
      'edge_tab' => isVertical
          ? Size(18 * scale, 56 * scale)
          : Size(56 * scale, 18 * scale),
      'orb' => Size(38 * scale, 38 * scale),
      'bar' => isVertical
          ? Size(8 * scale, 92 * scale)
          : Size(92 * scale, 8 * scale),
      'capsule' => isVertical
          ? Size(28 * scale, 72 * scale)
          : Size(84 * scale, 28 * scale),
      'squircle' => Size(38 * scale, 38 * scale),
      'ring' => Size(38 * scale, 38 * scale),
      _ => isVertical
          ? Size(24 * scale, 68 * scale)
          : Size(68 * scale, 24 * scale),
    };
  }

  EdgeInsets _hitPadding(Size visual, String anchor) {
    final extraX = math.max(0.0, 44.0 - visual.width);
    final extraY = math.max(0.0, 44.0 - visual.height);
    return switch (anchor) {
      'top' => EdgeInsets.fromLTRB(
          extraX / 2 + 6,
          0,
          extraX / 2 + 6,
          extraY + 10,
        ),
      'bottom' => EdgeInsets.fromLTRB(
          extraX / 2 + 6,
          extraY + 10,
          extraX / 2 + 6,
          0,
        ),
      'left' => EdgeInsets.fromLTRB(
          0,
          extraY / 2 + 6,
          extraX + 10,
          extraY / 2 + 6,
        ),
      'right' => EdgeInsets.fromLTRB(
          extraX + 10,
          extraY / 2 + 6,
          0,
          extraY / 2 + 6,
        ),
      _ => EdgeInsets.symmetric(
          horizontal: extraX / 2 + 6,
          vertical: extraY / 2 + 6,
        ),
    };
  }

  BorderRadius _borderRadius(String shape, String anchor, double scale) {
    if (shape == 'orb' || shape == 'ring' || shape == 'bar' || shape == 'capsule') {
      return BorderRadius.circular(999);
    }
    if (shape == 'squircle') {
      return BorderRadius.circular(11 * scale);
    }
    // Pill and edge_tab hug their docked edge cleanly
    final r = Radius.circular(shape == 'edge_tab' ? 12 * scale : 14 * scale);
    return switch (anchor) {
      'top' => BorderRadius.vertical(bottom: r),
      'bottom' => BorderRadius.vertical(top: r),
      'left' => BorderRadius.horizontal(right: r),
      'right' => BorderRadius.horizontal(left: r),
      _ => BorderRadius.circular(999),
    };
  }

  IconData? _resolveIcon(String style, String anchor) {
    return switch (style) {
      'chevron' => switch (anchor) {
          'top' => Icons.keyboard_arrow_down_rounded,
          'bottom' => Icons.keyboard_arrow_up_rounded,
          'left' => Icons.keyboard_arrow_right_rounded,
          'right' => Icons.keyboard_arrow_left_rounded,
          _ => Icons.drag_indicator_rounded,
        },
      'menu' => Icons.menu_rounded,
      'spark' => Icons.apps_rounded,
      _ => null,
    };
  }

  Widget _buildHandleVisual(
    BuildContext context,
    Size visual,
    String anchor,
    double scale,
  ) {
    final s = widget.settings;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alpha = s.notchTransparency.clamp(0.10, 1.0);
    final shape = s.notchAppearance;
    final effect = s.notchEffect;
    final colorMode = s.notchColorMode;
    final isVertical = anchor == 'left' || anchor == 'right';
    final radius = _borderRadius(shape, anchor, scale);

    // Resolve palette per colorMode
    late Color baseFill;
    late Color fgColor;
    late Color accentColor;
    Gradient? gradient;

    switch (colorMode) {
      case 'site':
        baseFill = widget.siteThemeColor;
        accentColor = widget.siteThemeColor;
        fgColor = widget.siteThemeColor.computeLuminance() > 0.55
            ? const Color(0xFF0F172A)
            : Colors.white;
      case 'accent':
        baseFill = _brandIndigo;
        accentColor = _brandCyan;
        fgColor = Colors.white;
        gradient = LinearGradient(
          begin: isVertical ? Alignment.topCenter : Alignment.centerLeft,
          end: isVertical ? Alignment.bottomCenter : Alignment.centerRight,
          colors: [
            _brandIndigo.withValues(
              alpha: effect == 'minimal'
                  ? (alpha * 0.22).clamp(0.04, 1.0)
                  : effect == 'glass'
                      ? (alpha * 0.78).clamp(0.10, 1.0)
                      : alpha,
            ),
            _brandCyan.withValues(
              alpha: effect == 'minimal'
                  ? (alpha * 0.22).clamp(0.04, 1.0)
                  : effect == 'glass'
                      ? (alpha * 0.78).clamp(0.10, 1.0)
                      : alpha,
            ),
          ],
        );
      case 'mono':
        baseFill = isDark ? const Color(0xFF0B0F1A) : Colors.white;
        fgColor = isDark ? Colors.white : const Color(0xFF0F172A);
        accentColor = fgColor;
      case 'custom':
        baseFill = parseHexColor(
          s.notchCustomColorHex,
          fallback: const Color(0xFF0A1628),
        );
        accentColor = baseFill.computeLuminance() < 0.08
            ? scheme.primary
            : baseFill;
        fgColor = baseFill.computeLuminance() > 0.50
            ? const Color(0xFF0F172A)
            : Colors.white;
      default:
        baseFill = scheme.surfaceContainerHigh;
        fgColor = scheme.onSurface;
        accentColor = scheme.primary;
    }

    // Resolve surface decoration per shape & effect
    final isRing = shape == 'ring';
    final double fillAlpha = switch (effect) {
      'glass' => isRing ? (alpha * 0.14) : (alpha * 0.72),
      'glow' => isRing ? (alpha * 0.16) : (alpha * 0.88),
      'minimal' => isRing ? (alpha * 0.08) : (alpha * 0.16),
      _ => isRing ? (alpha * 0.14) : alpha,
    }.clamp(0.04, 1.0);

    final Color borderColor = switch (effect) {
      'glow' => accentColor.withValues(alpha: (0.85 * alpha).clamp(0.25, 1.0)),
      'glass' => (isDark ? Colors.white : Colors.black)
          .withValues(alpha: (isRing ? 0.85 : 0.26) * alpha),
      'minimal' => fgColor.withValues(alpha: (0.55 * alpha).clamp(0.20, 1.0)),
      _ => (isRing ? accentColor : scheme.outlineVariant)
          .withValues(alpha: (isRing ? 0.90 : 0.45) * alpha),
    };

    final double borderWidth = isRing
        ? 2.6 * scale
        : (effect == 'glow' ? 1.4 : (effect == 'minimal' ? 1.2 : 1.0));

    final List<BoxShadow> shadows = switch (effect) {
      'glow' => [
          BoxShadow(
            color: accentColor.withValues(alpha: (0.55 * alpha).clamp(0.15, 0.75)),
            blurRadius: 14 * scale,
            spreadRadius: 1.0,
          ),
          BoxShadow(
            color: baseFill.withValues(alpha: (0.30 * alpha).clamp(0.08, 0.45)),
            blurRadius: 6 * scale,
          ),
        ],
      'glass' => [
          BoxShadow(
            color: Colors.black.withValues(alpha: (0.22 * alpha).clamp(0.05, 0.30)),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      'solid' => [
          BoxShadow(
            color: Colors.black.withValues(alpha: (0.20 * alpha).clamp(0.05, 0.26)),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      _ => const [],
    };

    final decoration = BoxDecoration(
      color: (gradient != null && !isRing) ? null : baseFill.withValues(alpha: fillAlpha),
      gradient: (gradient != null && !isRing) ? gradient : null,
      borderRadius: radius,
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: shadows,
    );

    final Widget? content = _buildContent(
      shape: shape,
      anchor: anchor,
      scale: scale,
      fgColor: fgColor.withValues(alpha: math.max(0.45, alpha)),
      isVertical: isVertical,
    );

    Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: visual.width,
      height: visual.height,
      decoration: decoration,
      alignment: Alignment.center,
      child: content,
    );

    if (effect == 'glass') {
      body = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: body,
        ),
      );
      if (shadows.isNotEmpty) {
        body = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: shadows,
          ),
          child: body,
        );
      }
    }

    return body;
  }

  Widget? _buildContent({
    required String shape,
    required String anchor,
    required double scale,
    required Color fgColor,
    required bool isVertical,
  }) {
    final s = widget.settings;
    if (shape == 'bar') return null;

    final iconStyle = s.notchIconStyle;
    final double iconSize = (shape == 'edge_tab' ? 14.0 : 17.0) * scale;

    Widget? primaryGlyph;
    if (iconStyle == 'favicon') {
      final avatarSize = (shape == 'edge_tab' ? 13.0 : 20.0) * scale;
      primaryGlyph = ClipOval(
        child: AppIconAvatar(
          faviconUrl: widget.faviconUrl,
          customIconPath: widget.customIconPath,
          themeColor: widget.siteThemeColor,
          size: avatarSize,
          borderRadius: avatarSize / 2,
          fallbackLabel: widget.fallbackLabel,
        ),
      );
    } else if (iconStyle != 'none') {
      final iconData = _resolveIcon(iconStyle, anchor);
      if (iconData != null) {
        primaryGlyph = Icon(iconData, size: iconSize, color: fgColor);
      }
    }

    if (shape == 'capsule') {
      final shieldColor =
          widget.shieldEnabled ? const Color(0xFF4ADE80) : fgColor.withValues(alpha: 0.55);
      final shieldChildren = <Widget>[
        Icon(
          widget.shieldEnabled ? Icons.shield_rounded : Icons.shield_outlined,
          size: 13 * scale,
          color: shieldColor,
        ),
        if (widget.blockedCount > 0) ...[
          SizedBox(width: isVertical ? 0 : 2, height: isVertical ? 1 : 0),
          Text(
            widget.blockedCount > 99 ? '99+' : '${widget.blockedCount}',
            style: TextStyle(
              fontSize: 9.5 * scale,
              fontWeight: FontWeight.w700,
              color: fgColor,
              height: 1,
            ),
          ),
        ],
      ];

      final children = <Widget>[
        ?primaryGlyph,
        if (primaryGlyph != null)
          SizedBox(width: isVertical ? 0 : 5 * scale, height: isVertical ? 4 * scale : 0),
        if (isVertical)
          Column(mainAxisSize: MainAxisSize.min, children: shieldChildren)
        else
          Row(mainAxisSize: MainAxisSize.min, children: shieldChildren),
      ];

      return isVertical
          ? Column(mainAxisSize: MainAxisSize.min, children: children)
          : Row(mainAxisSize: MainAxisSize.min, children: children);
    }

    return primaryGlyph;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final anchor = s.notchAnchor;
    final scale = _scale;
    final visual = _visualSize(s.notchAppearance, anchor, scale);
    final pad = _hitPadding(visual, anchor);
    final hitW = visual.width + pad.horizontal;
    final hitH = visual.height + pad.vertical;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final availW = math.max(0.0, maxW - hitW);
        final availH = math.max(0.0, maxH - hitH);

        final double settledLeft = switch (anchor) {
          'left' => 0.0,
          'right' => availW,
          _ => availW * s.notchPosX.clamp(0.0, 1.0),
        };
        final double settledTop = switch (anchor) {
          'top' => 0.0,
          'bottom' => availH,
          _ => availH * s.notchPosY.clamp(0.0, 1.0),
        };

        final left = _isDragging ? _dragLeft.clamp(0.0, availW) : settledLeft;
        final top = _isDragging ? _dragTop.clamp(0.0, availH) : settledTop;

        final handleWidget = Semantics(
          button: true,
          label: 'Open Web2Dock toolbar',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _wakeHandle();
              widget.onTap();
            },
            onLongPress: widget.onLongPress == null
                ? null
                : () {
                    _wakeHandle();
                    widget.onLongPress!();
                  },
            onPanStart: s.notchDraggable
                ? (_) {
                    HapticFeedback.selectionClick();
                    _idleTimer?.cancel();
                    setState(() {
                      _isIdle = false;
                      _isDragging = true;
                      _dragLeft = settledLeft;
                      _dragTop = settledTop;
                    });
                  }
                : null,
            onPanUpdate: s.notchDraggable
                ? (details) {
                    setState(() {
                      _dragLeft =
                          (_dragLeft + details.delta.dx).clamp(0.0, availW);
                      _dragTop =
                          (_dragTop + details.delta.dy).clamp(0.0, availH);
                    });
                  }
                : null,
            onPanEnd: s.notchDraggable
                ? (_) {
                    final cx = _dragLeft + pad.left + visual.width / 2;
                    final cy = _dragTop + pad.top + visual.height / 2;
                    final bx =
                        availW > 0 ? (_dragLeft / availW).clamp(0.0, 1.0) : 0.5;
                    final by =
                        availH > 0 ? (_dragTop / availH).clamp(0.0, 1.0) : 0.0;

                    String newAnchor = 'free';
                    double newX = bx;
                    double newY = by;

                    if (s.notchSnapToEdge) {
                      final dTop = cy;
                      final dBottom = math.max(0.0, maxH - cy);
                      final dLeft = cx;
                      final dRight = math.max(0.0, maxW - cx);
                      final minDist = math.min(
                        math.min(dTop, dBottom),
                        math.min(dLeft, dRight),
                      );
                      if (minDist == dTop) {
                        newAnchor = 'top';
                        newX = bx.clamp(0.08, 0.92);
                        newY = 0.0;
                      } else if (minDist == dBottom) {
                        newAnchor = 'bottom';
                        newX = bx.clamp(0.08, 0.92);
                        newY = 1.0;
                      } else if (minDist == dLeft) {
                        newAnchor = 'left';
                        newX = 0.0;
                        newY = by.clamp(0.08, 0.92);
                      } else {
                        newAnchor = 'right';
                        newX = 1.0;
                        newY = by.clamp(0.08, 0.92);
                      }
                      HapticFeedback.lightImpact();
                    }

                    setState(() => _isDragging = false);
                    _armIdleTimer();
                    widget.onPositionChanged?.call(newAnchor, newX, newY);
                  }
                : null,
            onPanCancel: s.notchDraggable
                ? () {
                    setState(() => _isDragging = false);
                    _armIdleTimer();
                  }
                : null,
            child: Padding(
              padding: pad,
              child: AnimatedOpacity(
                opacity: (_isIdle && !_isDragging) ? 0.28 : 1.0,
                duration: const Duration(milliseconds: 280),
                child: AnimatedScale(
                  scale: _isDragging ? 1.12 : 1.0,
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutBack,
                  child: _buildHandleVisual(context, visual, anchor, scale),
                ),
              ),
            ),
          ),
        );

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: left,
              top: top,
              child: handleWidget,
            ),
          ],
        );
      },
    );
  }
}
