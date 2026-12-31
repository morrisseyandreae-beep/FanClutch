import 'package:flutter/material.dart';

import '../../data/settings_store.dart';
import '../../state/app_controller.dart';
import '../theme/app_theme.dart';

class ThemesPage extends StatelessWidget {
  const ThemesPage({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final scheme = context.scheme;
        final tokens = context.tokens;
        return ListView(
          key: const PageStorageKey('themes_page'),
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            _buildCurrentThemeCard(context, scheme, tokens),
            const SizedBox(height: 8),
            _buildIntensityRow(context, scheme),
            const SizedBox(height: 6),
            _buildVariantRow(context, scheme),
            const SizedBox(height: 10),
            _buildRoleSwatches(context, scheme),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('主题', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                const Spacer(),
                IconButton.filledTonal(
                  tooltip: '添加主题',
                  onPressed: () => _openAddThemeDialog(context),
                  icon: const Icon(Icons.add, size: 16),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(44, 28),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in controller.allThemes)
                  _ThemeCard(
                    definition: item,
                    isDark: controller.isDark,
                    colorIntensity: controller.colorIntensity,
                    schemeVariant: controller.schemeVariant,
                    selected: item.id == controller.currentTheme.id,
                    onTap: () => controller.selectTheme(item.id),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildCurrentThemeCard(BuildContext context, ColorScheme scheme, AppTokens tokens) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: const Icon(Icons.palette, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('当前主题',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.primary)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(controller.currentThemeName,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: scheme.onSurface)),
                      const SizedBox(width: 10),
                      Chip(
                        label: Text(controller.currentThemeModeText),
                        labelStyle: TextStyle(
                            fontFamily: kFanFontFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSecondaryContainer),
                        backgroundColor: scheme.secondaryContainer,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        padding: EdgeInsets.zero,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text('种子色', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                      const SizedBox(width: 6),
                      Chip(
                        label: Text(controller.currentSeedHex),
                        labelStyle: TextStyle(
                          fontFamily: 'Consolas',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                        backgroundColor: tokens.subtleFill,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        padding: EdgeInsets.zero,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('外观模式',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 5),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  selected: {controller.isDark},
                  onSelectionChanged: (selection) => controller.setDark(selection.first),
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.dark_mode, size: 16),
                      label: Text('深色'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.light_mode, size: 16),
                      label: Text('浅色'),
                    ),
                  ],
                  style: ButtonStyle(
                    visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    side: const WidgetStatePropertyAll(BorderSide.none),
                    shape: const WidgetStatePropertyAll(
                        RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18)))),
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      return states.contains(WidgetState.selected) ? scheme.secondaryContainer : tokens.inputWellBackground;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      return states.contains(WidgetState.selected)
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant;
                    }),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntensityRow(BuildContext context, ColorScheme scheme) {
    final intensity = controller.colorIntensity;
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 360,
        child: Row(
          children: [
            Icon(Icons.opacity, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text('色彩浓度',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface)),
            const SizedBox(width: 8),
            Expanded(
              child: Slider(
                value: intensity,
                min: 0,
                max: 1,
                divisions: 20,
                label: '${(intensity * 100).round()}%',
                onChanged: controller.setColorIntensity,
              ),
            ),
            SizedBox(
              width: 44,
              child: Text(
                '${(intensity * 100).round()}%',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: 'Consolas',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVariantRow(BuildContext context, ColorScheme scheme) {
    final current = controller.schemeVariant;
    final labelStyle = TextStyle(
      fontFamily: kFanFontFamily,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 360,
        child: Row(
          children: [
            Icon(Icons.tune, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text('配色变体',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface)),
            const SizedBox(width: 8),
            Expanded(
              // 用 MenuAnchor + 内置按钮代替 DropdownMenu：
              // DropdownMenu 内部是 TextField，在重建/悬停时容易抖动，且要多次点击才能选中；
              // MenuAnchor 是 M3 标准菜单，点一次就弹出并稳定可选。
              child: MenuAnchor(
                menuChildren: [
                  for (final variant in DynamicSchemeVariant.values)
                    MenuItemButton(
                      leadingIcon: Icon(
                        variant == current ? Icons.check : Icons.circle_outlined,
                        size: 16,
                        color: variant == current ? scheme.primary : scheme.onSurfaceVariant,
                      ),
                      onPressed: () => controller.setSchemeVariant(variant),
                      child: Text(schemeVariantLabel(variant), style: labelStyle),
                    ),
                ],
                builder: (context, menuController, _) => FilledButton.tonal(
                  onPressed: () => menuController.isOpen ? menuController.close() : menuController.open(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                        fontFamily: kFanFontFamily, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(schemeVariantLabel(current)),
                      const SizedBox(width: 4),
                      const Icon(Icons.expand_more, size: 16),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleSwatches(BuildContext context, ColorScheme scheme) {
    final roles = <(String, Color, Color)>[
      ('主色', scheme.primary, scheme.onPrimary),
      ('主色容器', scheme.primaryContainer, scheme.onPrimaryContainer),
      ('次色', scheme.secondary, scheme.onSecondary),
      ('第三色', scheme.tertiary, scheme.onTertiary),
      ('最高表面', scheme.surfaceContainerHighest, scheme.onSurface),
      ('轮廓', scheme.outline, scheme.surface),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final role in roles)
          Container(
            width: 136,
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(color: role.$2, borderRadius: BorderRadius.circular(12)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(role.$1,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.25, color: role.$3)),
                const SizedBox(height: 6),
                Text(
                  colorToHex(role.$2),
                  style: TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 11.5,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: role.$3.withValues(alpha: 0.95),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _openAddThemeDialog(BuildContext context) async {
    final result = await showDialog<_NewTheme>(
      context: context,
      builder: (_) => _AddThemeDialog(
        isDark: controller.isDark,
        colorIntensity: controller.colorIntensity,
        schemeVariant: controller.schemeVariant,
      ),
    );
    if (result != null) controller.addCustomTheme(result.name, result.seedHex);
  }
}

class _NewTheme {
  const _NewTheme(this.name, this.seedHex);

  final String name;
  final String seedHex;
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.definition,
    required this.isDark,
    required this.colorIntensity,
    required this.schemeVariant,
    required this.selected,
    required this.onTap,
  });

  final ThemeDefinition definition;
  final bool isDark;
  final double colorIntensity;
  final DynamicSchemeVariant schemeVariant;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final tokens = context.tokens;
    final palette = buildColorScheme(
      colorFromHex(definition.seedHex),
      isDark ? Brightness.dark : Brightness.light,
      colorIntensity: colorIntensity,
      variant: schemeVariant,
    );
    return SizedBox(
      width: 248,
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 96,
                  decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(12)),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Container(
                        width: 27,
                        decoration: BoxDecoration(
                          color: palette.surfaceContainer,
                          border: Border(right: BorderSide(color: palette.outlineVariant, width: 1)),
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: 8),
                            _mini(color: palette.primary, width: 10, height: 10, radius: 3),
                            const SizedBox(height: 6),
                            _mini(color: palette.secondaryContainer, width: 10, height: 6, radius: 3),
                            const SizedBox(height: 6),
                            _mini(color: palette.onSurface.withValues(alpha: 0.22), width: 10, height: 6, radius: 3),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  width: 64,
                                  height: 14,
                                  decoration: BoxDecoration(
                                      color: palette.primaryContainer, borderRadius: BorderRadius.circular(7)),
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 4),
                                  child: _mini(color: palette.primary, width: 6, height: 6, radius: 3),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 34,
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                decoration: BoxDecoration(
                                  color: palette.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: palette.outlineVariant, width: 1),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        _mini(color: palette.primaryContainer, width: 10, height: 10, radius: 3),
                                        const SizedBox(width: 5),
                                        _mini(
                                            color: palette.onSurface.withValues(alpha: 0.5),
                                            width: 48,
                                            height: 3,
                                            radius: 1.5),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        width: 60,
                                        height: 4,
                                        decoration: BoxDecoration(
                                            color: palette.primary, borderRadius: BorderRadius.circular(2)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 20,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                  color: palette.surface,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(color: palette.outlineVariant, width: 1),
                                ),
                                child: Row(
                                  children: [
                                    _mini(color: palette.primaryContainer, width: 10, height: 10, radius: 3),
                                    const SizedBox(width: 5),
                                    _mini(color: palette.secondaryContainer, width: 20, height: 7, radius: 3.5),
                                    const SizedBox(width: 4),
                                    _mini(color: palette.tertiary, width: 14, height: 7, radius: 3.5),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 2, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(definition.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 15, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                                ),
                                const SizedBox(width: 6),
                                Chip(
                                  label: Text(definition.builtin ? '预设' : '自定义'),
                                  labelStyle: TextStyle(
                                      fontFamily: kFanFontFamily,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurfaceVariant),
                                  backgroundColor: tokens.subtleFill,
                                  side: BorderSide.none,
                                  shape: const StadiumBorder(),
                                  padding: EdgeInsets.zero,
                                  labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                              ],
                            ),
                            const SizedBox(height: 1),
                            Text(definition.seedHex,
                                style: TextStyle(
                                    fontFamily: 'Consolas', fontSize: 11, color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      if (selected)
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: scheme.primary,
                          foregroundColor: scheme.onPrimary,
                          child: const Icon(Icons.check, size: 14),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mini({required Color color, required double width, required double height, required double radius}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
    );
  }
}

class _AddThemeDialog extends StatefulWidget {
  const _AddThemeDialog({
    required this.isDark,
    required this.colorIntensity,
    required this.schemeVariant,
  });

  final bool isDark;
  final double colorIntensity;
  final DynamicSchemeVariant schemeVariant;

  @override
  State<_AddThemeDialog> createState() => _AddThemeDialogState();
}

class _AddThemeDialogState extends State<_AddThemeDialog> {
  final TextEditingController _nameController = TextEditingController();
  late final TextEditingController _hexController;
  double _hue = 187;
  double _saturation = 0.85;
  double _value = 0.83;
  String? _hexError;

  Color get _seedColor => HSVColor.fromAHSV(1, _hue, _saturation, _value).toColor();
  String get _seedHex => colorToHex(_seedColor);

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController(text: _seedHex);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hexController.dispose();
    super.dispose();
  }

  void _setHexText(String text) {
    _hexController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _updateFromHsv({double? hue, double? saturation, double? value}) {
    setState(() {
      _hue = hue ?? _hue;
      _saturation = saturation ?? _saturation;
      _value = value ?? _value;
      _hexError = null;
      _setHexText(_seedHex);
    });
  }

  void _onHexChanged(String input) {
    if (input.trim().isEmpty) {
      setState(() => _hexError = null);
      return;
    }
    final parsed = parseColorInput(input);
    if (parsed == null) {
      setState(() => _hexError = '格式示例：#00BCD4 或 rgb(0,188,212)');
      return;
    }
    final hsv = HSVColor.fromColor(parsed.withAlpha(0xFF));
    setState(() {
      _hue = hsv.hue;
      _saturation = hsv.saturation;
      _value = hsv.value;
      _hexError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final preview = buildColorScheme(
      _seedColor,
      widget.isDark ? Brightness.dark : Brightness.light,
      colorIntensity: widget.colorIntensity,
      variant: widget.schemeVariant,
    );
    return AlertDialog(
      title: const Text('添加主题'),
      content: SizedBox(
        width: 584,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 340,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SvPanel(
                    hue: _hue,
                    saturation: _saturation,
                    value: _value,
                    onChanged: (sat, val) => _updateFromHsv(saturation: sat, value: val),
                  ),
                  const SizedBox(height: 10),
                  _HueSlider(
                    hue: _hue,
                    onChanged: (hue) => _updateFromHsv(hue: hue),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('种子色',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _hexController,
                    style: TextStyle(
                        fontFamily: 'Consolas',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface),
                    decoration: InputDecoration(
                      hintText: '#00BCD4 或 rgb(0,188,212)',
                      errorText: _hexError,
                    ),
                    onChanged: _onHexChanged,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: 78,
                    height: 44,
                    decoration: BoxDecoration(color: preview.surface, borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.all(5),
                    child: Row(
                      children: [
                        _swatch(preview.primary),
                        _swatch(preview.primaryContainer),
                        _swatch(preview.secondaryContainer),
                        _swatch(preview.tertiary),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('主题名称',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(hintText: '例如：海蓝'),
                    onSubmitted: (_) => _save(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('保存'),
        ),
      ],
    );
  }
  Widget _swatch(Color color) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)),
      ),
    );
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(_NewTheme(name, _seedHex));
  }
}

class _SvPanel extends StatelessWidget {
  const _SvPanel({
    required this.hue,
    required this.saturation,
    required this.value,
    required this.onChanged,
  });

  final double hue;
  final double saturation;
  final double value;
  final void Function(double saturation, double value) onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      const height = 180.0;
      void update(Offset local) {
        final sat = (local.dx / width).clamp(0.0, 1.0).toDouble();
        final val = (1 - local.dy / height).clamp(0.0, 1.0).toDouble();
        onChanged(sat, val);
      }

      return GestureDetector(
        onPanDown: (details) => update(details.localPosition),
        onPanUpdate: (details) => update(details.localPosition),
        child: SizedBox(
          width: width,
          height: height,
          child: CustomPaint(
            painter: _SvPainter(hue: hue, saturation: saturation, value: value),
          ),
        ),
      );
    });
  }
}

class _SvPainter extends CustomPainter {
  _SvPainter({required this.hue, required this.saturation, required this.value});

  final double hue;
  final double saturation;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(rrect);
    final pure = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    canvas.drawRect(
      rect,
      Paint()..shader = LinearGradient(colors: [Colors.white, pure]).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );
    canvas.restore();

    final thumb = Offset(saturation * size.width, (1 - value) * size.height);
    canvas.drawCircle(thumb, 9, Paint()..color = const Color(0x33000000));
    canvas.drawCircle(
      thumb,
      8,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _SvPainter oldDelegate) =>
      oldDelegate.hue != hue || oldDelegate.saturation != saturation || oldDelegate.value != value;
}

class _HueSlider extends StatelessWidget {
  const _HueSlider({required this.hue, required this.onChanged});

  final double hue;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      void update(Offset local) => onChanged((local.dx / width).clamp(0.0, 1.0).toDouble() * 360);
      return GestureDetector(
        onPanDown: (details) => update(details.localPosition),
        onPanUpdate: (details) => update(details.localPosition),
        child: SizedBox(
          height: 24,
          child: CustomPaint(painter: _HuePainter(hue: hue, thumbColor: Theme.of(context).colorScheme.surface)),
        ),
      );
    });
  }
}

class _HuePainter extends CustomPainter {
  _HuePainter({required this.hue, required this.thumbColor});

  final double hue;
  final Color thumbColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = Rect.fromLTWH(0, size.height / 2 - 7, size.width, 14);
    final rrect = RRect.fromRectAndRadius(bar, const Radius.circular(7));
    final colors = [for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, (i * 60.0) % 360, 1, 1).toColor()];
    canvas.drawRRect(
      rrect,
      Paint()..shader = LinearGradient(colors: colors).createShader(bar),
    );
    final x = hue / 360 * size.width;
    final thumb = Offset(x.clamp(7.0, size.width - 7.0), size.height / 2);
    canvas.drawCircle(thumb, 9, Paint()..color = thumbColor);
    canvas.drawCircle(
      thumb,
      9,
      Paint()
        ..color = const Color(0x33000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _HuePainter oldDelegate) =>
      oldDelegate.hue != hue || oldDelegate.thumbColor != thumbColor;
}
