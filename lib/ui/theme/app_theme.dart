import 'package:flutter/material.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

import '../../data/settings_store.dart';

/// 全局字体：思源黑体 SC（Source Han Sans SC），避免系统字体回退导致繁简字形混用。
const String kFanFontFamily = 'SourceHanSansSC';

/// 默认配色变体：content（接近 fidelity，容器对比度更稳定）。
const DynamicSchemeVariant kDefaultSchemeVariant = DynamicSchemeVariant.content;

const List<ThemeDefinition> kBuiltInThemes = [
  ThemeDefinition(id: 'cyan', name: '天青', seedHex: '#00BCD4', builtin: true),
  ThemeDefinition(id: 'indigo', name: '靛蓝', seedHex: '#4F6BED', builtin: true),
  ThemeDefinition(id: 'amber', name: '琥珀', seedHex: '#FFB300', builtin: true),
];

String schemeVariantLabel(DynamicSchemeVariant variant) => switch (variant) {
      DynamicSchemeVariant.tonalSpot => '色调点',
      DynamicSchemeVariant.fidelity => '保真',
      DynamicSchemeVariant.monochrome => '单色',
      DynamicSchemeVariant.neutral => '中性',
      DynamicSchemeVariant.vibrant => '鲜艳',
      DynamicSchemeVariant.expressive => '表现',
      DynamicSchemeVariant.content => '内容',
      DynamicSchemeVariant.rainbow => '彩虹',
      DynamicSchemeVariant.fruitSalad => '水果沙拉',
    };

DynamicSchemeVariant schemeVariantFromName(String? name) {
  for (final variant in DynamicSchemeVariant.values) {
    if (variant.name == name) return variant;
  }
  return kDefaultSchemeVariant;
}

final RegExp _hex6Pattern = RegExp(r'^#?[0-9a-f]{6}$');
final RegExp _hex8Pattern = RegExp(r'^#?[0-9a-f]{8}$');
final RegExp _rgbPattern = RegExp(r'^rgba?\((\d+),(\d+),(\d+)(?:,([\d.]+))?\)$');

Color colorFromHex(String hex, {Color fallback = const Color(0xFF00BCD4)}) {
  final text = hex.trim().replaceFirst('#', '');
  if (text.length != 6) return fallback;
  final value = int.tryParse(text, radix: 16);
  if (value == null) return fallback;
  return Color(0xFF000000 | value);
}

/// 宽松颜色输入解析：支持 #RRGGBB、#RRGGBBAA、rgb(r,g,b)、rgba(r,g,b,a)。
/// 返回 null 表示格式不合法。
Color? parseColorInput(String input) {
  final clean = input.trim().replaceAll(' ', '').toLowerCase();
  if (_hex6Pattern.hasMatch(clean)) {
    final hex = clean.startsWith('#') ? clean.substring(1) : clean;
    final value = int.tryParse(hex, radix: 16);
    return value == null ? null : Color(0xFF000000 | value);
  }
  if (_hex8Pattern.hasMatch(clean)) {
    final hex = clean.startsWith('#') ? clean.substring(1) : clean;
    final value = int.tryParse(hex, radix: 16);
    if (value == null) return null;
    // CSS 顺序 RRGGBBAA -> Flutter ARGB
    final alpha = value & 0xFF;
    final rgb = (value >> 8) & 0xFFFFFF;
    return Color((alpha << 24) | rgb);
  }
  final match = _rgbPattern.firstMatch(clean);
  if (match != null) {
    final r = int.tryParse(match.group(1)!);
    final g = int.tryParse(match.group(2)!);
    final b = int.tryParse(match.group(3)!);
    if (r == null || g == null || b == null) return null;
    final a = match.group(4) == null ? 1.0 : double.tryParse(match.group(4)!) ?? 1.0;
    return Color.fromARGB(
      (a * 255).round().clamp(0, 255),
      r.clamp(0, 255),
      g.clamp(0, 255),
      b.clamp(0, 255),
    );
  }
  return null;
}

String colorToHex(Color color) {
  final r = (color.r * 255).round().clamp(0, 255);
  final g = (color.g * 255).round().clamp(0, 255);
  final b = (color.b * 255).round().clamp(0, 255);
  return '#${r.toRadixString(16).padLeft(2, '0')}${g.toRadixString(16).padLeft(2, '0')}${b.toRadixString(16).padLeft(2, '0')}'
      .toUpperCase();
}

/// 应用语义 token：基于 HCT 动态配色派生的表面层级与状态色。
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.appBackground,
    required this.cardBackground,
    required this.railBackground,
    required this.curveWellBackground,
    required this.inputWellBackground,
    required this.subtleFill,
    required this.subtleFillHover,
    required this.hairline,
    required this.controlOutline,
    required this.tempChipBackground,
    required this.tempChipForeground,
    required this.curveFill,
    required this.curveFillMuted,
    required this.barMuted,
    required this.track,
    required this.sliderActive,
    required this.overlayScrim,
    required this.onScrim,
    required this.scrimTrack,
    required this.scrollThumb,
    required this.onCurveWell,
  });

  final Color appBackground;
  final Color cardBackground;
  final Color railBackground;
  final Color curveWellBackground;
  final Color inputWellBackground;
  final Color subtleFill;
  final Color subtleFillHover;
  final Color hairline;
  final Color controlOutline;
  final Color tempChipBackground;
  final Color tempChipForeground;
  final Color curveFill;
  final Color curveFillMuted;
  final Color barMuted;
  final Color track;

  /// 滑条专用取色：浅色模式下 MD3 的 primary 为 tone 40，天青等色相会偏暗，
  /// 滑条轨道与滑块改用同色相提亮后的颜色；其余控件仍使用 scheme.primary。
  final Color sliderActive;
  final Color overlayScrim;
  final Color onScrim;
  final Color scrimTrack;
  final Color scrollThumb;
  final Color onCurveWell;

  @override
  AppTokens copyWith({
    Color? appBackground,
    Color? cardBackground,
    Color? railBackground,
    Color? curveWellBackground,
    Color? inputWellBackground,
    Color? subtleFill,
    Color? subtleFillHover,
    Color? hairline,
    Color? controlOutline,
    Color? tempChipBackground,
    Color? tempChipForeground,
    Color? curveFill,
    Color? curveFillMuted,
    Color? barMuted,
    Color? track,
    Color? sliderActive,
    Color? overlayScrim,
    Color? onScrim,
    Color? scrimTrack,
    Color? scrollThumb,
    Color? onCurveWell,
  }) {
    return AppTokens(
      appBackground: appBackground ?? this.appBackground,
      cardBackground: cardBackground ?? this.cardBackground,
      railBackground: railBackground ?? this.railBackground,
      curveWellBackground: curveWellBackground ?? this.curveWellBackground,
      inputWellBackground: inputWellBackground ?? this.inputWellBackground,
      subtleFill: subtleFill ?? this.subtleFill,
      subtleFillHover: subtleFillHover ?? this.subtleFillHover,
      hairline: hairline ?? this.hairline,
      controlOutline: controlOutline ?? this.controlOutline,
      tempChipBackground: tempChipBackground ?? this.tempChipBackground,
      tempChipForeground: tempChipForeground ?? this.tempChipForeground,
      curveFill: curveFill ?? this.curveFill,
      curveFillMuted: curveFillMuted ?? this.curveFillMuted,
      barMuted: barMuted ?? this.barMuted,
      track: track ?? this.track,
      sliderActive: sliderActive ?? this.sliderActive,
      overlayScrim: overlayScrim ?? this.overlayScrim,
      onScrim: onScrim ?? this.onScrim,
      scrimTrack: scrimTrack ?? this.scrimTrack,
      scrollThumb: scrollThumb ?? this.scrollThumb,
      onCurveWell: onCurveWell ?? this.onCurveWell,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return AppTokens(
      appBackground: c(appBackground, other.appBackground),
      cardBackground: c(cardBackground, other.cardBackground),
      railBackground: c(railBackground, other.railBackground),
      curveWellBackground: c(curveWellBackground, other.curveWellBackground),
      inputWellBackground: c(inputWellBackground, other.inputWellBackground),
      subtleFill: c(subtleFill, other.subtleFill),
      subtleFillHover: c(subtleFillHover, other.subtleFillHover),
      hairline: c(hairline, other.hairline),
      controlOutline: c(controlOutline, other.controlOutline),
      tempChipBackground: c(tempChipBackground, other.tempChipBackground),
      tempChipForeground: c(tempChipForeground, other.tempChipForeground),
      curveFill: c(curveFill, other.curveFill),
      curveFillMuted: c(curveFillMuted, other.curveFillMuted),
      barMuted: c(barMuted, other.barMuted),
      track: c(track, other.track),
      sliderActive: c(sliderActive, other.sliderActive),
      overlayScrim: c(overlayScrim, other.overlayScrim),
      onScrim: c(onScrim, other.onScrim),
      scrimTrack: c(scrimTrack, other.scrimTrack),
      scrollThumb: c(scrollThumb, other.scrollThumb),
      onCurveWell: c(onCurveWell, other.onCurveWell),
    );
  }
}

extension AppTokensContext on BuildContext {
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
  ColorScheme get scheme => Theme.of(this).colorScheme;
}

AppTokens buildTokens(ColorScheme scheme, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return AppTokens(
    appBackground: dark ? scheme.surfaceContainerLowest : scheme.surfaceContainer,
    cardBackground: dark ? scheme.surfaceContainerHigh : scheme.surfaceContainerLowest,
    railBackground: dark ? scheme.surfaceContainerLow : scheme.surfaceContainerHigh,
    curveWellBackground: dark ? scheme.surfaceContainerLowest : scheme.surfaceContainerLow,
    inputWellBackground: dark ? scheme.surfaceContainer : scheme.surfaceContainerHigh,
    subtleFill: scheme.onSurface.withValues(alpha: 0.08),
    subtleFillHover: scheme.onSurface.withValues(alpha: 0.12),
    hairline: scheme.outlineVariant.withValues(alpha: dark ? 0.82 : 0.90),
    controlOutline: scheme.outline.withValues(alpha: dark ? 0.51 : 0.43),
    tempChipBackground: scheme.secondaryContainer,
    tempChipForeground: scheme.onSecondaryContainer,
    curveFill: Color.lerp(scheme.outlineVariant, scheme.primary, 0.40)!,
    curveFillMuted: scheme.onSurfaceVariant.withValues(alpha: 0.25),
    barMuted: scheme.onSurfaceVariant,
    track: scheme.surfaceContainerHighest,
    sliderActive: _sliderActiveColor(scheme, dark),
    overlayScrim: Colors.black.withValues(alpha: dark ? 0.66 : 0.50),
    onScrim: Colors.white,
    scrimTrack: Colors.white.withValues(alpha: 0.25),
    scrollThumb: scheme.outline.withValues(alpha: dark ? 0.67 : 0.55),
    onCurveWell: dark ? scheme.surfaceContainerLowest : scheme.surfaceContainerLow,
  );
}

/// 滑条取色：深色模式直接使用 primary；
/// 浅色模式保持色相不变，将明度提升至 0.74、饱和度上限设为 0.92，
/// 使滑条呈现明亮的主题色。
Color _sliderActiveColor(ColorScheme scheme, bool dark) {
  if (dark) return scheme.primary;
  final hsv = HSVColor.fromColor(scheme.primary);
  return hsv
      .withSaturation(hsv.saturation.clamp(0.0, 0.92).toDouble())
      .withValue(0.74)
      .toColor();
}

/// 按「色彩浓度」缩放种子色的饱和度：0 = 灰阶中性，1 = 原始种子色。
Color adjustSeedIntensity(Color seed, double intensity) {
  final t = intensity.clamp(0.0, 1.0).toDouble();
  if (t >= 0.999) return seed;
  final hsv = HSVColor.fromColor(seed);
  return hsv.withSaturation((hsv.saturation * t).clamp(0.0, 1.0).toDouble()).toColor();
}

/// HCT 限彩度：保持表面色接近中性，避免高饱和种子色导致大面积着色。
Color _capChroma(Color color, double maxChroma) {
  final hct = Hct.fromInt(color.toARGB32());
  if (hct.chroma <= maxChroma) return color;
  return Color(Hct.from(hct.hue, maxChroma, hct.tone).toInt());
}

/// 表面去色：
/// 浅色 surface/surfaceBright 彩度上限 1.5、深色 3.0；其余表面容器 3；outlineVariant 4。
extension NeutralSurfaces on ColorScheme {
  ColorScheme toNeutralSurfaces() {
    final paper = brightness == Brightness.light ? 1.5 : 3.0;
    return copyWith(
      surface: _capChroma(surface, paper),
      surfaceBright: _capChroma(surfaceBright, paper),
      surfaceDim: _capChroma(surfaceDim, 3),
      surfaceContainerLowest: _capChroma(surfaceContainerLowest, 3),
      surfaceContainerLow: _capChroma(surfaceContainerLow, 3),
      surfaceContainer: _capChroma(surfaceContainer, 3),
      surfaceContainerHigh: _capChroma(surfaceContainerHigh, 3),
      surfaceContainerHighest: _capChroma(surfaceContainerHighest, 3),
      outlineVariant: _capChroma(outlineVariant, 4),
    );
  }
}

/// Flutter 内置 Material 3 动态配色（HCT）：种子色先按色彩浓度缩放饱和度，
/// 再按所选 `variant` 生成完整方案，最后把表面色限彩度到近中性。
ColorScheme buildColorScheme(
  Color seed,
  Brightness brightness, {
  double colorIntensity = 0.65,
  DynamicSchemeVariant variant = kDefaultSchemeVariant,
}) {
  return ColorScheme.fromSeed(
    seedColor: adjustSeedIntensity(seed, colorIntensity),
    brightness: brightness,
    dynamicSchemeVariant: variant,
  ).toNeutralSurfaces();
}

ThemeData buildAppTheme({
  required String seedHex,
  required Brightness brightness,
  double colorIntensity = 0.65,
  DynamicSchemeVariant variant = kDefaultSchemeVariant,
}) {
  final scheme = buildColorScheme(
    colorFromHex(seedHex),
    brightness,
    colorIntensity: colorIntensity,
    variant: variant,
  );
  final tokens = buildTokens(scheme, brightness);
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: tokens.appBackground,
    fontFamily: kFanFontFamily,
  );
  final textTheme = base.textTheme.apply(
    fontFamily: kFanFontFamily,
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
  return base.copyWith(
    textTheme: textTheme,
    scaffoldBackgroundColor: tokens.appBackground,
    canvasColor: tokens.appBackground,
    dividerColor: tokens.hairline,
    splashFactory: InkRipple.splashFactory,
    cardTheme: CardThemeData(
      color: tokens.cardBackground,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: tokens.hairline, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(
          fontFamily: kFanFontFamily, color: scheme.onInverseSurface, fontSize: 12.5, fontWeight: FontWeight.w500),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      insetPadding: const EdgeInsets.all(24),
      width: 680,
      showCloseIcon: false,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(
          fontFamily: kFanFontFamily, color: scheme.onInverseSurface, fontSize: 11.5, fontWeight: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      waitDuration: const Duration(milliseconds: 400),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: tokens.sliderActive,
      inactiveTrackColor: tokens.track,
      thumbColor: tokens.sliderActive,
      overlayColor: tokens.sliderActive.withValues(alpha: 0.12),
      // elevation 默认 1 会在圆滑块外产生深色投影，统一关闭。
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 0, pressedElevation: 0),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: tokens.railBackground,
      indicatorColor: scheme.secondaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      selectedIconTheme: IconThemeData(color: scheme.onSecondaryContainer, size: 22),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
      selectedLabelTextStyle:
          TextStyle(fontFamily: kFanFontFamily, color: scheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle:
          TextStyle(fontFamily: kFanFontFamily, color: scheme.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w500),
      useIndicator: true,
      minWidth: 72,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.inputWellBackground,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: const TextStyle(fontFamily: kFanFontFamily, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        textStyle: const TextStyle(fontFamily: kFanFontFamily, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(fontFamily: kFanFontFamily, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontFamily: kFanFontFamily, fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      // labelStyle 会整体覆盖 Chip 默认的按状态取色，必须自己给出可读颜色，
      // 否则 label 颜色为 null，文字会按引擎默认渲染成白色（浅色主题下看不清）。
      labelStyle: TextStyle(
        fontFamily: kFanFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          if (states.contains(WidgetState.selected)) return scheme.onSecondaryContainer;
          return scheme.onSurfaceVariant;
        }),
      ),
      shape: const StadiumBorder(),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.cardBackground,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(
        fontFamily: kFanFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w500,
        color: scheme.onSurface,
      ),
      contentTextStyle: TextStyle(
        fontFamily: kFanFontFamily,
        fontSize: 13,
        height: 1.5,
        color: scheme.onSurfaceVariant,
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: TextStyle(
        fontFamily: kFanFontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: kFanFontFamily,
        fontSize: 11.5,
        height: 1.35,
        color: scheme.onSurfaceVariant,
      ),
      leadingAndTrailingTextStyle: TextStyle(
        fontFamily: kFanFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: scheme.onSurfaceVariant,
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(tokens.inputWellBackground),
        elevation: WidgetStatePropertyAll(4),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: const TextStyle(fontFamily: kFanFontFamily, fontSize: 12, fontWeight: FontWeight.w500),
      ),
    ),
    extensions: [tokens],
  );
}
