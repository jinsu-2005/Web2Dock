import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../web_engine/presentation/widgets/floating_control_handle.dart';
import '../domain/app_settings.dart';
import 'app_settings_provider.dart';

class HandleCustomizerScreen extends ConsumerStatefulWidget {
  const HandleCustomizerScreen({super.key});

  @override
  ConsumerState<HandleCustomizerScreen> createState() =>
      _HandleCustomizerScreenState();
}

class _HandleCustomizerScreenState
    extends ConsumerState<HandleCustomizerScreen> {
  bool _previewDark = true;
  String? _previewFeedback;

  void _flashFeedback(String message) {
    setState(() => _previewFeedback = message);
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted && _previewFeedback == message) {
        setState(() => _previewFeedback = null);
      }
    });
  }

  void _update(AppSettings next) {
    ref.read(appSettingsProvider.notifier).updateSettings(next);
  }

  void _resetHandle(AppSettings s) {
    HapticFeedback.lightImpact();
    _update(
      s.copyWith(
        notchAppearance: 'pill',
        notchEffect: 'glass',
        notchColorMode: 'theme',
        notchIconStyle: 'chevron',
        notchSize: 'medium',
        notchAnchor: 'top',
        notchPosX: 0.5,
        notchPosY: 0.0,
        notchTransparency: 0.72,
        notchDraggable: true,
        notchSnapToEdge: true,
        notchAutoFade: false,
        notchLongPressAction: 'back',
      ),
    );
    _flashFeedback('Reset to defaults');
  }

  void _applyAnchor(AppSettings s, String anchor) {
    switch (anchor) {
      case 'top':
        _update(s.copyWith(notchAnchor: 'top', notchPosX: 0.5, notchPosY: 0.0));
      case 'bottom':
        _update(
          s.copyWith(notchAnchor: 'bottom', notchPosX: 0.5, notchPosY: 1.0),
        );
      case 'left':
        _update(
          s.copyWith(notchAnchor: 'left', notchPosX: 0.0, notchPosY: 0.45),
        );
      case 'right':
        _update(
          s.copyWith(notchAnchor: 'right', notchPosX: 1.0, notchPosY: 0.45),
        );
      case 'free':
        _update(
          s.copyWith(
            notchAnchor: 'free',
            notchSnapToEdge: false,
            notchPosX: s.notchAnchor == 'free' ? s.notchPosX : 0.85,
            notchPosY: s.notchAnchor == 'free' ? s.notchPosY : 0.65,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Control Handle',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Reset handle',
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: () => _resetHandle(settings),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Sticky Live Interactive Preview Stage ─────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: _PreviewStage(
              settings: settings,
              previewDark: _previewDark,
              feedbackText: _previewFeedback,
              onToggleBackdrop: () =>
                  setState(() => _previewDark = !_previewDark),
              onTapHandle: () => _flashFeedback('Toolbar opened'),
              onLongPressHandle: settings.notchLongPressAction == 'none'
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      _flashFeedback(
                        'Quick action: ${HandleStyleLabels.longPress(settings.notchLongPressAction)}',
                      );
                    },
              onPositionChanged: (anchor, x, y) {
                _update(
                  settings.copyWith(
                    notchAnchor: anchor,
                    notchPosX: x,
                    notchPosY: y,
                  ),
                );
                _flashFeedback('Docked: ${HandleStyleLabels.anchor(anchor)}');
              },
            ),
          ),

          // ── Scrollable Customization Controls ─────────────────────────────
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              children: [
                // Presets
                const _GroupHeader('Presets'),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _PresetChip(
                        label: 'Frosted Pill',
                        icon: Icons.rounded_corner_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _update(
                            settings.copyWith(
                              notchAppearance: 'pill',
                              notchEffect: 'glass',
                              notchColorMode: 'theme',
                              notchIconStyle: 'chevron',
                              notchAnchor: 'top',
                              notchPosX: 0.5,
                              notchPosY: 0.0,
                              notchTransparency: 0.72,
                              notchSnapToEdge: true,
                              notchAutoFade: false,
                            ),
                          );
                        },
                      ),
                      _PresetChip(
                        label: 'Edge Grip',
                        icon: Icons.view_sidebar_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _update(
                            settings.copyWith(
                              notchAppearance: 'edge_tab',
                              notchEffect: 'glass',
                              notchColorMode: 'accent',
                              notchIconStyle: 'chevron',
                              notchAnchor: 'right',
                              notchPosX: 1.0,
                              notchPosY: 0.42,
                              notchTransparency: 0.85,
                              notchSnapToEdge: true,
                              notchAutoFade: false,
                            ),
                          );
                        },
                      ),
                      _PresetChip(
                        label: 'Neon Orb',
                        icon: Icons.blur_circular_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _update(
                            settings.copyWith(
                              notchAppearance: 'orb',
                              notchEffect: 'glow',
                              notchColorMode: 'accent',
                              notchIconStyle: 'spark',
                              notchAnchor: 'free',
                              notchPosX: 0.88,
                              notchPosY: 0.72,
                              notchTransparency: 0.90,
                              notchSnapToEdge: false,
                              notchAutoFade: false,
                            ),
                          );
                        },
                      ),
                      _PresetChip(
                        label: 'Site Bubble',
                        icon: Icons.language_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _update(
                            settings.copyWith(
                              notchAppearance: 'orb',
                              notchEffect: 'glass',
                              notchColorMode: 'site',
                              notchIconStyle: 'favicon',
                              notchAnchor: 'right',
                              notchPosX: 1.0,
                              notchPosY: 0.50,
                              notchTransparency: 0.88,
                              notchSnapToEdge: true,
                              notchAutoFade: false,
                            ),
                          );
                        },
                      ),
                      _PresetChip(
                        label: 'Shield Pill',
                        icon: Icons.shield_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _update(
                            settings.copyWith(
                              notchAppearance: 'capsule',
                              notchEffect: 'glass',
                              notchColorMode: 'theme',
                              notchIconStyle: 'chevron',
                              notchAnchor: 'top',
                              notchPosX: 0.5,
                              notchPosY: 0.0,
                              notchTransparency: 0.78,
                              notchSnapToEdge: true,
                              notchAutoFade: false,
                            ),
                          );
                        },
                      ),
                      _PresetChip(
                        label: 'Ghost Halo',
                        icon: Icons.radio_button_unchecked_rounded,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _update(
                            settings.copyWith(
                              notchAppearance: 'ring',
                              notchEffect: 'minimal',
                              notchColorMode: 'mono',
                              notchIconStyle: 'none',
                              notchAnchor: 'free',
                              notchPosX: 0.86,
                              notchPosY: 0.78,
                              notchTransparency: 0.55,
                              notchSnapToEdge: false,
                              notchAutoFade: true,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // Shape
                const _GroupHeader('Shape'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Pill',
                      icon: Icons.horizontal_rule_rounded,
                      selected: settings.notchAppearance == 'pill',
                      onTap: () =>
                          _update(settings.copyWith(notchAppearance: 'pill')),
                    ),
                    _OptionChip(
                      label: 'Edge Tab',
                      icon: Icons.view_sidebar_outlined,
                      selected: settings.notchAppearance == 'edge_tab',
                      onTap: () => _update(
                        settings.copyWith(notchAppearance: 'edge_tab'),
                      ),
                    ),
                    _OptionChip(
                      label: 'Orb',
                      icon: Icons.circle_outlined,
                      selected: settings.notchAppearance == 'orb',
                      onTap: () =>
                          _update(settings.copyWith(notchAppearance: 'orb')),
                    ),
                    _OptionChip(
                      label: 'Bar',
                      icon: Icons.drag_handle_rounded,
                      selected: settings.notchAppearance == 'bar',
                      onTap: () =>
                          _update(settings.copyWith(notchAppearance: 'bar')),
                    ),
                    _OptionChip(
                      label: 'Capsule',
                      icon: Icons.shield_outlined,
                      selected: settings.notchAppearance == 'capsule',
                      onTap: () => _update(
                        settings.copyWith(notchAppearance: 'capsule'),
                      ),
                    ),
                    _OptionChip(
                      label: 'Squircle',
                      icon: Icons.crop_square_rounded,
                      selected: settings.notchAppearance == 'squircle',
                      onTap: () => _update(
                        settings.copyWith(notchAppearance: 'squircle'),
                      ),
                    ),
                    _OptionChip(
                      label: 'Halo Ring',
                      icon: Icons.radio_button_unchecked_rounded,
                      selected: settings.notchAppearance == 'ring',
                      onTap: () =>
                          _update(settings.copyWith(notchAppearance: 'ring')),
                    ),
                  ],
                ),

                // Effect
                const _GroupHeader('Effect'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Glass',
                      icon: Icons.blur_on_rounded,
                      selected: settings.notchEffect == 'glass',
                      onTap: () =>
                          _update(settings.copyWith(notchEffect: 'glass')),
                    ),
                    _OptionChip(
                      label: 'Glow',
                      icon: Icons.auto_awesome_rounded,
                      selected: settings.notchEffect == 'glow',
                      onTap: () =>
                          _update(settings.copyWith(notchEffect: 'glow')),
                    ),
                    _OptionChip(
                      label: 'Solid',
                      icon: Icons.layers_rounded,
                      selected: settings.notchEffect == 'solid',
                      onTap: () =>
                          _update(settings.copyWith(notchEffect: 'solid')),
                    ),
                    _OptionChip(
                      label: 'Minimal',
                      icon: Icons.filter_tilt_shift_rounded,
                      selected: settings.notchEffect == 'minimal',
                      onTap: () =>
                          _update(settings.copyWith(notchEffect: 'minimal')),
                    ),
                  ],
                ),

                // Color
                const _GroupHeader('Color'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Theme',
                      icon: Icons.palette_outlined,
                      selected: settings.notchColorMode == 'theme',
                      onTap: () =>
                          _update(settings.copyWith(notchColorMode: 'theme')),
                    ),
                    _OptionChip(
                      label: 'Site',
                      icon: Icons.public_rounded,
                      selected: settings.notchColorMode == 'site',
                      onTap: () =>
                          _update(settings.copyWith(notchColorMode: 'site')),
                    ),
                    _OptionChip(
                      label: 'Accent',
                      icon: Icons.gradient_rounded,
                      selected: settings.notchColorMode == 'accent',
                      onTap: () =>
                          _update(settings.copyWith(notchColorMode: 'accent')),
                    ),
                    _OptionChip(
                      label: 'Mono',
                      icon: Icons.contrast_rounded,
                      selected: settings.notchColorMode == 'mono',
                      onTap: () =>
                          _update(settings.copyWith(notchColorMode: 'mono')),
                    ),
                  ],
                ),

                // Icon
                const _GroupHeader('Icon'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Arrow',
                      icon: Icons.keyboard_arrow_down_rounded,
                      selected: settings.notchIconStyle == 'chevron',
                      onTap: () => _update(
                        settings.copyWith(notchIconStyle: 'chevron'),
                      ),
                    ),
                    _OptionChip(
                      label: 'Menu',
                      icon: Icons.menu_rounded,
                      selected: settings.notchIconStyle == 'menu',
                      onTap: () =>
                          _update(settings.copyWith(notchIconStyle: 'menu')),
                    ),
                    _OptionChip(
                      label: 'Apps',
                      icon: Icons.apps_rounded,
                      selected: settings.notchIconStyle == 'spark',
                      onTap: () =>
                          _update(settings.copyWith(notchIconStyle: 'spark')),
                    ),
                    _OptionChip(
                      label: 'Favicon',
                      icon: Icons.image_outlined,
                      selected: settings.notchIconStyle == 'favicon',
                      onTap: () => _update(
                        settings.copyWith(notchIconStyle: 'favicon'),
                      ),
                    ),
                    _OptionChip(
                      label: 'None',
                      icon: Icons.block_rounded,
                      selected: settings.notchIconStyle == 'none',
                      onTap: () =>
                          _update(settings.copyWith(notchIconStyle: 'none')),
                    ),
                  ],
                ),

                // Size
                const _GroupHeader('Size'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Small',
                      selected: settings.notchSize == 'small',
                      onTap: () =>
                          _update(settings.copyWith(notchSize: 'small')),
                    ),
                    _OptionChip(
                      label: 'Medium',
                      selected: settings.notchSize == 'medium',
                      onTap: () =>
                          _update(settings.copyWith(notchSize: 'medium')),
                    ),
                    _OptionChip(
                      label: 'Large',
                      selected: settings.notchSize == 'large',
                      onTap: () =>
                          _update(settings.copyWith(notchSize: 'large')),
                    ),
                  ],
                ),

                // Position
                const _GroupHeader('Position'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Top',
                      selected: settings.notchAnchor == 'top',
                      onTap: () => _applyAnchor(settings, 'top'),
                    ),
                    _OptionChip(
                      label: 'Left',
                      selected: settings.notchAnchor == 'left',
                      onTap: () => _applyAnchor(settings, 'left'),
                    ),
                    _OptionChip(
                      label: 'Right',
                      selected: settings.notchAnchor == 'right',
                      onTap: () => _applyAnchor(settings, 'right'),
                    ),
                    _OptionChip(
                      label: 'Bottom',
                      selected: settings.notchAnchor == 'bottom',
                      onTap: () => _applyAnchor(settings, 'bottom'),
                    ),
                    _OptionChip(
                      label: 'Free',
                      selected: settings.notchAnchor == 'free',
                      onTap: () => _applyAnchor(settings, 'free'),
                    ),
                  ],
                ),

                // Opacity
                const _GroupHeader('Opacity'),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Handle Opacity',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${(settings.notchTransparency * 100).round()}%',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: settings.notchTransparency.clamp(0.10, 1.0),
                        min: 0.10,
                        max: 1.0,
                        onChanged: (v) => _update(
                          settings.copyWith(notchTransparency: v),
                        ),
                      ),
                    ],
                  ),
                ),

                // Behavior Toggles
                const _GroupHeader('Behavior'),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _SwitchItem(
                        title: 'Drag to Move',
                        value: settings.notchDraggable,
                        onChanged: (v) =>
                            _update(settings.copyWith(notchDraggable: v)),
                      ),
                      Divider(
                        height: 1,
                        indent: 16,
                        color: scheme.outlineVariant.withValues(alpha: 0.3),
                      ),
                      _SwitchItem(
                        title: 'Snap to Edges',
                        value: settings.notchSnapToEdge,
                        onChanged: (v) =>
                            _update(settings.copyWith(notchSnapToEdge: v)),
                      ),
                      Divider(
                        height: 1,
                        indent: 16,
                        color: scheme.outlineVariant.withValues(alpha: 0.3),
                      ),
                      _SwitchItem(
                        title: 'Auto-Fade Idle',
                        value: settings.notchAutoFade,
                        onChanged: (v) =>
                            _update(settings.copyWith(notchAutoFade: v)),
                      ),
                    ],
                  ),
                ),

                // Long-Press Action
                const _GroupHeader('Long-Press Action'),
                _ChoiceCard(
                  children: [
                    for (final entry in const [
                      ('back', 'Back'),
                      ('reload', 'Reload'),
                      ('pip', 'PiP'),
                      ('shield', 'Shield'),
                      ('home', 'Library'),
                      ('none', 'Off'),
                    ])
                      _OptionChip(
                        label: entry.$2,
                        selected: settings.notchLongPressAction == entry.$1,
                        onTap: () => _update(
                          settings.copyWith(notchLongPressAction: entry.$1),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewStage extends StatelessWidget {
  final AppSettings settings;
  final bool previewDark;
  final String? feedbackText;
  final VoidCallback onToggleBackdrop;
  final VoidCallback onTapHandle;
  final VoidCallback? onLongPressHandle;
  final void Function(String anchor, double x, double y) onPositionChanged;

  const _PreviewStage({
    required this.settings,
    required this.previewDark,
    required this.feedbackText,
    required this.onToggleBackdrop,
    required this.onTapHandle,
    required this.onLongPressHandle,
    required this.onPositionChanged,
  });

  @override
  Widget build(BuildContext context) {
    final bgTop = previewDark ? const Color(0xFF0F172A) : const Color(0xFFE0E7FF);
    final bgBottom =
        previewDark ? const Color(0xFF1E1B4B) : const Color(0xFFF8FAFC);
    final cardColor = previewDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final hintColor = previewDark ? Colors.white70 : Colors.black54;

    return Container(
      height: 210,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgTop, bgBottom],
        ),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant.withValues(
                alpha: 0.55,
              ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Decorative mock webpage cards so Glass blur and Glow pop vividly
          Positioned(
            top: 26,
            left: 20,
            right: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 62,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF06B6D4)],
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      const Icon(Icons.play_circle_filled_rounded,
                          color: Colors.white, size: 28),
                      const SizedBox(width: 10),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 112,
                            height: 10,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: 72,
                            height: 7,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 54,
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 54,
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Bottom helper / live feedback pill
          Positioned(
            left: 12,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: previewDark
                    ? Colors.black.withValues(alpha: 0.45)
                    : Colors.white.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                feedbackText ?? 'Drag handle anywhere · Tap to test',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: hintColor,
                ),
              ),
            ),
          ),

          // Dark / light mock page backdrop toggle
          Positioned(
            right: 8,
            bottom: 6,
            child: Material(
              color: previewDark
                  ? Colors.black.withValues(alpha: 0.4)
                  : Colors.white.withValues(alpha: 0.75),
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: previewDark ? 'Light preview' : 'Dark preview',
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                icon: Icon(
                  previewDark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  color: hintColor,
                ),
                onPressed: onToggleBackdrop,
              ),
            ),
          ),

          // Live interactive FloatingControlHandle
          Positioned.fill(
            child: FloatingControlHandle(
              settings: settings,
              siteThemeColor: const Color(0xFF06B6D4),
              fallbackLabel: 'W',
              blockedCount: 12,
              shieldEnabled: true,
              onTap: onTapHandle,
              onLongPress: onLongPressHandle,
              onPositionChanged: onPositionChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final String title;
  const _GroupHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final List<Widget> children;
  const _ChoiceCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Wrap(spacing: 8, runSpacing: 8, children: children),
    );
  }
}

class _OptionChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _OptionChip({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      avatar: icon != null ? Icon(icon, size: 16) : null,
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
      selected: selected,
      onSelected: (_) {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _PresetChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(icon, size: 16),
        label: Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
        ),
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
      ),
    );
  }
}

class _SwitchItem extends StatelessWidget {
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchItem({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
