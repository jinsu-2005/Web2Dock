import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/color_utils.dart';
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
  static const List<({String label, String hex, Color previewColor})>
      _drawerColorOptions = [
    (label: 'Theme', hex: '', previewColor: Color(0xFF23283B)),
    (label: 'Black', hex: '#000000', previewColor: Color(0xFF000000)),
    (label: 'Dark Blue', hex: '#0A1628', previewColor: Color(0xFF0A1628)),
    (label: 'Royal Navy', hex: '#0F1F44', previewColor: Color(0xFF0F1F44)),
    (label: 'Carbon', hex: '#141418', previewColor: Color(0xFF141418)),
    (label: 'Deep Violet', hex: '#1A1030', previewColor: Color(0xFF1A1030)),
    (label: 'Forest', hex: '#071F1B', previewColor: Color(0xFF071F1B)),
    (label: 'Burgundy', hex: '#240B14', previewColor: Color(0xFF240B14)),
    (label: 'Site', hex: 'site', previewColor: Color(0xFF06B6D4)),
  ];

  static const List<({String label, String hex})> _quickCustomSwatches = [
    (label: 'Black', hex: '#000000'),
    (label: 'Dark Blue', hex: '#0A1628'),
    (label: 'Deep Navy', hex: '#0F1F44'),
    (label: 'Cobalt', hex: '#1D4ED8'),
    (label: 'Indigo', hex: '#4F46E5'),
    (label: 'Cyan', hex: '#0891B2'),
    (label: 'Emerald', hex: '#059669'),
    (label: 'Crimson', hex: '#BE123C'),
    (label: 'Amber', hex: '#D97706'),
    (label: 'Slate', hex: '#1E293B'),
  ];

  bool _previewDark = true;
  bool _previewExpandedPanel = false;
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
        notchCustomColorHex: '#0A1628',
        drawerColorHex: '',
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
    setState(() => _previewExpandedPanel = false);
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

  Future<void> _showCustomColorDialog({
    required String title,
    required String initialHex,
    required ValueChanged<String> onSelected,
  }) async {
    final startColor = parseHexColor(
      initialHex.startsWith('#') ? initialHex : '#0A1628',
      fallback: const Color(0xFF0A1628),
    );
    var r = (startColor.r * 255).round();
    var g = (startColor.g * 255).round();
    var b = (startColor.b * 255).round();
    String toHex(int rv, int gv, int bv) =>
        '#${rv.toRadixString(16).padLeft(2, '0')}${gv.toRadixString(16).padLeft(2, '0')}${bv.toRadixString(16).padLeft(2, '0')}'
            .toUpperCase();
    final hexController = TextEditingController(text: toHex(r, g, b));

    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final currentColor = Color.fromARGB(255, r, g, b);
            final currentHex = toHex(r, g, b);
            final textOnPreview = currentColor.computeLuminance() > 0.45
                ? const Color(0xFF0F172A)
                : Colors.white;

            void syncRgb(int nr, int ng, int nb) {
              r = nr.clamp(0, 255);
              g = ng.clamp(0, 255);
              b = nb.clamp(0, 255);
              final next = toHex(r, g, b);
              if (hexController.text != next) {
                hexController.value = TextEditingValue(
                  text: next,
                  selection: TextSelection.collapsed(offset: next.length),
                );
              }
            }

            return AlertDialog(
              title: Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      height: 54,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: currentColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Theme.of(ctx)
                              .colorScheme
                              .outlineVariant
                              .withValues(alpha: 0.6),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        currentHex,
                        style: TextStyle(
                          color: textOnPreview,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final sw in _quickCustomSwatches)
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              final c = parseHexColor(sw.hex);
                              setDialogState(() {
                                syncRgb(
                                  (c.r * 255).round(),
                                  (c.g * 255).round(),
                                  (c.b * 255).round(),
                                );
                              });
                            },
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: parseHexColor(sw.hex),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: currentHex == sw.hex
                                      ? Theme.of(ctx).colorScheme.primary
                                      : Colors.white30,
                                  width: currentHex == sw.hex ? 2.4 : 1,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _RgbSliderRow(
                      label: 'R',
                      value: r,
                      activeColor: Colors.redAccent,
                      onChanged: (v) => setDialogState(() => syncRgb(v, g, b)),
                    ),
                    _RgbSliderRow(
                      label: 'G',
                      value: g,
                      activeColor: Colors.green,
                      onChanged: (v) => setDialogState(() => syncRgb(r, v, b)),
                    ),
                    _RgbSliderRow(
                      label: 'B',
                      value: b,
                      activeColor: Colors.blueAccent,
                      onChanged: (v) => setDialogState(() => syncRgb(r, g, v)),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: hexController,
                      decoration: const InputDecoration(
                        labelText: 'Hex Color',
                        hintText: '#0A1628',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (text) {
                        final clean = text.trim().toUpperCase();
                        if (RegExp(r'^#[0-9A-F]{6}$').hasMatch(clean)) {
                          final c = parseHexColor(clean);
                          setDialogState(() {
                            r = (c.r * 255).round();
                            g = (c.g * 255).round();
                            b = (c.b * 255).round();
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogCtx, currentHex),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    Future.delayed(const Duration(milliseconds: 300), hexController.dispose);
    if (chosen != null) {
      onSelected(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final isPresetDrawerColor =
        _drawerColorOptions.any((o) => o.hex == settings.drawerColorHex);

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
              previewExpandedPanel: _previewExpandedPanel,
              feedbackText: _previewFeedback,
              onToggleBackdrop: () =>
                  setState(() => _previewDark = !_previewDark),
              onTogglePreviewMode: (expanded) =>
                  setState(() => _previewExpandedPanel = expanded),
              onTapHandle: () {
                setState(() => _previewExpandedPanel = true);
                _flashFeedback('Expanded panel preview');
              },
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
                          setState(() => _previewExpandedPanel = false);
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
                          setState(() => _previewExpandedPanel = false);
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
                          setState(() => _previewExpandedPanel = false);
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
                          setState(() => _previewExpandedPanel = false);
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
                          setState(() => _previewExpandedPanel = false);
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
                          setState(() => _previewExpandedPanel = false);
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

                // Expanded Panel Color (OLED Black, Dark Blue, Custom)
                const _GroupHeader('Expanded Panel Color'),
                _ChoiceCard(
                  children: [
                    for (final opt in _drawerColorOptions)
                      _ColorSwatchChip(
                        label: opt.label,
                        swatchColor: opt.previewColor,
                        selected: settings.drawerColorHex == opt.hex,
                        onTap: () {
                          setState(() => _previewExpandedPanel = true);
                          _update(settings.copyWith(drawerColorHex: opt.hex));
                        },
                      ),
                    _ColorSwatchChip(
                      label: !isPresetDrawerColor &&
                              settings.drawerColorHex.startsWith('#')
                          ? settings.drawerColorHex
                          : 'Custom',
                      swatchColor: !isPresetDrawerColor &&
                              settings.drawerColorHex.startsWith('#')
                          ? parseHexColor(settings.drawerColorHex)
                          : scheme.primary,
                      isCustomPicker: true,
                      selected: !isPresetDrawerColor &&
                          settings.drawerColorHex.startsWith('#'),
                      onTap: () => _showCustomColorDialog(
                        title: 'Expanded Panel Color',
                        initialHex: settings.drawerColorHex.startsWith('#')
                            ? settings.drawerColorHex
                            : '#0A1628',
                        onSelected: (hex) {
                          setState(() => _previewExpandedPanel = true);
                          _update(settings.copyWith(drawerColorHex: hex));
                        },
                      ),
                    ),
                  ],
                ),

                // Shape
                const _GroupHeader('Shape'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Pill',
                      icon: Icons.horizontal_rule_rounded,
                      selected: settings.notchAppearance == 'pill',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'pill'));
                      },
                    ),
                    _OptionChip(
                      label: 'Edge Tab',
                      icon: Icons.view_sidebar_outlined,
                      selected: settings.notchAppearance == 'edge_tab',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'edge_tab'));
                      },
                    ),
                    _OptionChip(
                      label: 'Orb',
                      icon: Icons.circle_outlined,
                      selected: settings.notchAppearance == 'orb',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'orb'));
                      },
                    ),
                    _OptionChip(
                      label: 'Bar',
                      icon: Icons.drag_handle_rounded,
                      selected: settings.notchAppearance == 'bar',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'bar'));
                      },
                    ),
                    _OptionChip(
                      label: 'Capsule',
                      icon: Icons.shield_outlined,
                      selected: settings.notchAppearance == 'capsule',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'capsule'));
                      },
                    ),
                    _OptionChip(
                      label: 'Squircle',
                      icon: Icons.crop_square_rounded,
                      selected: settings.notchAppearance == 'squircle',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'squircle'));
                      },
                    ),
                    _OptionChip(
                      label: 'Halo Ring',
                      icon: Icons.radio_button_unchecked_rounded,
                      selected: settings.notchAppearance == 'ring',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchAppearance: 'ring'));
                      },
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
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchEffect: 'glass'));
                      },
                    ),
                    _OptionChip(
                      label: 'Glow',
                      icon: Icons.flare_rounded,
                      selected: settings.notchEffect == 'glow',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchEffect: 'glow'));
                      },
                    ),
                    _OptionChip(
                      label: 'Solid',
                      icon: Icons.layers_rounded,
                      selected: settings.notchEffect == 'solid',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchEffect: 'solid'));
                      },
                    ),
                    _OptionChip(
                      label: 'Minimal',
                      icon: Icons.filter_tilt_shift_rounded,
                      selected: settings.notchEffect == 'minimal',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchEffect: 'minimal'));
                      },
                    ),
                  ],
                ),

                // Handle Color
                const _GroupHeader('Handle Color'),
                _ChoiceCard(
                  children: [
                    _OptionChip(
                      label: 'Theme',
                      icon: Icons.palette_outlined,
                      selected: settings.notchColorMode == 'theme',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchColorMode: 'theme'));
                      },
                    ),
                    _OptionChip(
                      label: 'Site',
                      icon: Icons.public_rounded,
                      selected: settings.notchColorMode == 'site',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchColorMode: 'site'));
                      },
                    ),
                    _OptionChip(
                      label: 'Accent',
                      icon: Icons.gradient_rounded,
                      selected: settings.notchColorMode == 'accent',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchColorMode: 'accent'));
                      },
                    ),
                    _OptionChip(
                      label: 'Mono',
                      icon: Icons.contrast_rounded,
                      selected: settings.notchColorMode == 'mono',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchColorMode: 'mono'));
                      },
                    ),
                    _ColorSwatchChip(
                      label: settings.notchColorMode == 'custom'
                          ? settings.notchCustomColorHex
                          : 'Custom',
                      swatchColor: parseHexColor(
                        settings.notchCustomColorHex,
                        fallback: const Color(0xFF0A1628),
                      ),
                      isCustomPicker: true,
                      selected: settings.notchColorMode == 'custom',
                      onTap: () => _showCustomColorDialog(
                        title: 'Handle Color',
                        initialHex: settings.notchCustomColorHex,
                        onSelected: (hex) {
                          setState(() => _previewExpandedPanel = false);
                          _update(
                            settings.copyWith(
                              notchColorMode: 'custom',
                              notchCustomColorHex: hex,
                            ),
                          );
                        },
                      ),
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
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchIconStyle: 'chevron'));
                      },
                    ),
                    _OptionChip(
                      label: 'Menu',
                      icon: Icons.menu_rounded,
                      selected: settings.notchIconStyle == 'menu',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchIconStyle: 'menu'));
                      },
                    ),
                    _OptionChip(
                      label: 'Apps',
                      icon: Icons.apps_rounded,
                      selected: settings.notchIconStyle == 'spark',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchIconStyle: 'spark'));
                      },
                    ),
                    _OptionChip(
                      label: 'Favicon',
                      icon: Icons.image_outlined,
                      selected: settings.notchIconStyle == 'favicon',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchIconStyle: 'favicon'));
                      },
                    ),
                    _OptionChip(
                      label: 'None',
                      icon: Icons.block_rounded,
                      selected: settings.notchIconStyle == 'none',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchIconStyle: 'none'));
                      },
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
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchSize: 'small'));
                      },
                    ),
                    _OptionChip(
                      label: 'Medium',
                      selected: settings.notchSize == 'medium',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchSize: 'medium'));
                      },
                    ),
                    _OptionChip(
                      label: 'Large',
                      selected: settings.notchSize == 'large',
                      onTap: () {
                        setState(() => _previewExpandedPanel = false);
                        _update(settings.copyWith(notchSize: 'large'));
                      },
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
                        onChanged: (v) {
                          setState(() => _previewExpandedPanel = false);
                          _update(settings.copyWith(notchTransparency: v));
                        },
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
  final bool previewExpandedPanel;
  final String? feedbackText;
  final VoidCallback onToggleBackdrop;
  final ValueChanged<bool> onTogglePreviewMode;
  final VoidCallback onTapHandle;
  final VoidCallback? onLongPressHandle;
  final void Function(String anchor, double x, double y) onPositionChanged;

  const _PreviewStage({
    required this.settings,
    required this.previewDark,
    required this.previewExpandedPanel,
    required this.feedbackText,
    required this.onToggleBackdrop,
    required this.onTogglePreviewMode,
    required this.onTapHandle,
    required this.onLongPressHandle,
    required this.onPositionChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final bgTop = previewDark ? const Color(0xFF0F172A) : const Color(0xFFE0E7FF);
    final bgBottom =
        previewDark ? const Color(0xFF1E1B4B) : const Color(0xFFF8FAFC);
    final cardColor = previewDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final hintColor = previewDark ? Colors.white70 : Colors.black54;

    final drawerBg = HandleStyleLabels.resolveDrawerBackground(
      drawerColorHex: settings.drawerColorHex,
      scheme: scheme,
      siteThemeColor: const Color(0xFF06B6D4),
      brightness: brightness,
    );
    final drawerLight = drawerBg.computeLuminance() > 0.45;
    final drawerFg = settings.drawerColorHex.isNotEmpty
        ? (drawerLight ? const Color(0xFF0F172A) : Colors.white)
        : scheme.onSurface;
    final drawerMuted = settings.drawerColorHex.isNotEmpty
        ? drawerFg.withValues(alpha: 0.72)
        : scheme.onSurfaceVariant;

    return Container(
      height: 214,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bgTop, bgBottom],
        ),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.55),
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
                      const Icon(
                        Icons.play_circle_filled_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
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

          // Live Mini Expanded Panel Preview when toggled
          if (previewExpandedPanel)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: GestureDetector(
                onTap: () => onTogglePreviewMode(false),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  decoration: BoxDecoration(
                    color: drawerBg,
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(18),
                    ),
                    border: Border.all(
                      color: drawerFg.withValues(alpha: 0.14),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black38,
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.apps_rounded, size: 17, color: drawerFg),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Web2Dock Session',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: drawerFg,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.palette_outlined,
                            size: 16,
                            color: drawerFg,
                          ),
                          const SizedBox(width: 10),
                          Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 18,
                            color: drawerFg,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: drawerFg.withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: drawerFg.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_rounded,
                              size: 13,
                              color: Colors.greenAccent.shade400,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'https://example.com/',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: drawerFg,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: drawerFg,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Icon(
                            Icons.shield_rounded,
                            size: 17,
                            color: Colors.greenAccent.shade400,
                          ),
                          Icon(
                            Icons.smartphone_rounded,
                            size: 17,
                            color: drawerMuted,
                          ),
                          Icon(
                            Icons.picture_in_picture_alt_rounded,
                            size: 17,
                            color: drawerMuted,
                          ),
                          Icon(
                            Icons.share_rounded,
                            size: 17,
                            color: drawerMuted,
                          ),
                          Icon(
                            Icons.tune_rounded,
                            size: 17,
                            color: drawerMuted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Live interactive FloatingControlHandle (when not showing expanded panel)
          if (!previewExpandedPanel)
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

          // Bottom controls bar (Mode pill + feedback + backdrop toggle)
          Positioned(
            left: 10,
            right: 8,
            bottom: 8,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: previewDark
                        ? Colors.black.withValues(alpha: 0.5)
                        : Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MiniModePill(
                        label: 'Handle',
                        active: !previewExpandedPanel,
                        onTap: () => onTogglePreviewMode(false),
                      ),
                      _MiniModePill(
                        label: 'Panel',
                        active: previewExpandedPanel,
                        onTap: () => onTogglePreviewMode(true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    feedbackText ??
                        (previewExpandedPanel
                            ? 'Tap panel to close'
                            : 'Drag anywhere · Tap to expand'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: hintColor,
                    ),
                  ),
                ),
                Material(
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniModePill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _MiniModePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? scheme.onPrimary : Colors.white70,
          ),
        ),
      ),
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  final String label;
  final Color swatchColor;
  final bool selected;
  final bool isCustomPicker;
  final VoidCallback onTap;

  const _ColorSwatchChip({
    required this.label,
    required this.swatchColor,
    required this.selected,
    this.isCustomPicker = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      avatar: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: swatchColor,
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.45),
            width: 1.2,
          ),
        ),
        child: isCustomPicker
            ? Icon(
                Icons.colorize_rounded,
                size: 10,
                color: swatchColor.computeLuminance() > 0.45
                    ? Colors.black
                    : Colors.white,
              )
            : null,
      ),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
      ),
      selected: selected,
      onSelected: (_) {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}

class _RgbSliderRow extends StatelessWidget {
  final String label;
  final int value;
  final Color activeColor;
  final ValueChanged<int> onChanged;

  const _RgbSliderRow({
    required this.label,
    required this.value,
    required this.activeColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 18,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            activeColor: activeColor,
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            '$value',
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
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
