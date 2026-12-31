import 'dart:io';

import 'package:fanclutch/data/profile_store.dart';
import 'package:fanclutch/data/settings_store.dart';
import 'package:fanclutch/state/app_controller.dart';
import 'package:fanclutch/ui/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

void main() {
  test('颜色输入解析支持 hex6/hex8/rgb/rgba', () {
    expect(parseColorInput('#00bcd4'), const Color(0xFF00BCD4));
    expect(parseColorInput('00BCD4'), const Color(0xFF00BCD4));
    expect(parseColorInput('#00BCD4CC'), const Color(0xCC00BCD4));
    expect(parseColorInput('rgb(0, 188, 212)'), const Color(0xFF00BCD4));
    expect(parseColorInput('rgba(0,188,212,0.5)'), const Color.fromARGB(128, 0, 188, 212));
    expect(parseColorInput('#12'), isNull);
    expect(parseColorInput('red'), isNull);
    expect(parseColorInput('rgb(a,b,c)'), isNull);
  });

  test('表面色按 HCT 限彩度，主色保持彩色', () {
    for (final brightness in Brightness.values) {
      final scheme = buildColorScheme(const Color(0xFFFF0000), brightness, colorIntensity: 1);
      // HCT 经 8 位 sRGB 往返会有 <0.5 的彩度误差，按此放宽阈值。
      final paper = brightness == Brightness.light ? 1.5 : 3.0;
      expect(Hct.fromInt(scheme.surface.toARGB32()).chroma, lessThanOrEqualTo(paper + 0.5));
      expect(Hct.fromInt(scheme.surfaceBright.toARGB32()).chroma, lessThanOrEqualTo(paper + 0.5));
      for (final color in [
        scheme.surfaceDim,
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
      ]) {
        expect(Hct.fromInt(color.toARGB32()).chroma, lessThanOrEqualTo(3.5));
      }
      expect(Hct.fromInt(scheme.outlineVariant.toARGB32()).chroma, lessThanOrEqualTo(4.5));
      expect(Hct.fromInt(scheme.primary.toARGB32()).chroma, greaterThan(10));
    }
  });

  test('不同配色变体生成不同主色', () {
    const seed = Color(0xFF00BCD4);
    final primaries = {
      for (final variant in DynamicSchemeVariant.values)
        buildColorScheme(seed, Brightness.light, variant: variant).primary,
    };
    // 9 种变体里至少应产出 3 种以上不同 primary（tonalSpot/vibrant 可能同色）。
    expect(primaries.length, greaterThanOrEqualTo(3));
    final mono = buildColorScheme(seed, Brightness.light, variant: DynamicSchemeVariant.monochrome);
    expect(Hct.fromInt(mono.primary.toARGB32()).chroma, lessThan(1));
    final vibrant = buildColorScheme(seed, Brightness.light, variant: DynamicSchemeVariant.vibrant);
    final theme = buildAppTheme(
      seedHex: '#00BCD4',
      brightness: Brightness.light,
      variant: DynamicSchemeVariant.vibrant,
    );
    expect(theme.colorScheme.primary, vibrant.primary);
  });

  test('Chip 标签按状态给出可读颜色', () {
    final theme = buildAppTheme(seedHex: '#FFB300', brightness: Brightness.light);
    final color = theme.chipTheme.labelStyle!.color;
    expect(color, isA<WidgetStateColor>());
    final resolved = color as WidgetStateColor;
    expect(resolved.resolve(<WidgetState>{}), theme.colorScheme.onSurfaceVariant);
    expect(resolved.resolve(<WidgetState>{WidgetState.selected}), theme.colorScheme.onSecondaryContainer);
    expect(resolved.resolve(<WidgetState>{WidgetState.disabled}), isNot(Colors.white));
  });

  test('配色变体持久化、恢复、按档案保存，非法值回退 content', () async {
    final tempDir = Directory.systemTemp.createTempSync('fanclutch_theme_');
    final store = SettingsStore(baseDirectory: tempDir.path);
    final profileStore = ProfileStore(directoryPath: tempDir.path);
    final controller = AppController(store: store, profileStore: profileStore);
    try {
      expect(controller.schemeVariant, DynamicSchemeVariant.content);
      controller.setSchemeVariant(DynamicSchemeVariant.vibrant);
      expect(store.load().schemeVariant, 'vibrant');

      controller.saveProfile(name: '鲜艳', asNew: true);
      expect(profileStore.load().single.schemeVariant, 'vibrant');

      controller.setSchemeVariant(DynamicSchemeVariant.tonalSpot);
      controller.applyProfile(controller.activeProfileId!);
      expect(controller.schemeVariant, DynamicSchemeVariant.vibrant);

      final reloaded = AppController(store: store, profileStore: profileStore);
      expect(reloaded.schemeVariant, DynamicSchemeVariant.vibrant);
      reloaded.dispose();
    } finally {
      controller.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }

    expect(validSchemeVariantName('vibrant'), 'vibrant');
    expect(validSchemeVariantName('unknown'), 'content');
    expect(validSchemeVariantName(null), 'content');
  });
}
