import 'package:flutter/widgets.dart';

/// DSH 设计 token —— 数值原样取自
/// `ui-theme/src/styles/design-platform.css`（浅色套）与 `th-base.css`。
///
/// HTML 原型里这些是 CSS 自定义属性；这里是它们的 Dart 镜像。
/// 改这里前请先核对源样式表，不要凭观感调。
abstract final class DswTokens {
  // ── static/neutral-bluish（原始色阶）────────────────────────────────
  static const Color neutral00 = Color(0xFFFFFFFF);
  static const Color neutral50 = Color(0xFFF9FAFB);
  static const Color neutral60 = Color(0xFFF5F6F7);
  static const Color neutral75 = Color(0xFFF1F3F5);
  static const Color neutral100 = Color(0xFFEBEEF2);
  static const Color neutral200 = Color(0xFFE1E5EE);
  static const Color neutral300 = Color(0xFFCFD3D6);
  static const Color neutral400 = Color(0xFFADB2B8);
  static const Color neutral600 = Color(0xFF81858C);
  static const Color neutral700 = Color(0xFF61666B);
  static const Color neutral1000 = Color(0xFF0F1115);

  // ── alias ─────────────────────────────────────────────────────────
  static const Color bgBase = neutral00;
  static const Color bgLayer1 = neutral00;
  static const Color bgModulePlatform = neutral60;
  static const Color bgSkeleton = Color(0x0A000000); // rgba(0,0,0,.04)
  static const Color sidebarFill = neutral50; // --dsw-specific-sidebar-fill

  /// --dsw-alias-border-l3 : rgba(0,0,0,.12)
  static const Color borderL3 = Color(0x1F000000);

  static const Color labelPrimary = neutral1000;
  static const Color labelSecondary = neutral700;
  static const Color labelTertiary = neutral600;
  static const Color labelCaption = neutral400;
  static const Color labelOnColor = neutral00;
  static const Color brandPrimary = neutral1000;

  /// --dsw-alias-interactive-bg-hover : rgba(38,49,72,.06)
  static const Color interactiveBgHover = Color(0x0F263148);

  // ── 几何 ───────────────────────────────────────────────────────────
  /// th-base.css:19
  static const double radiusSm = 8;

  /// 中列左上角圆角（HTML `.centerCol{border-radius:16px 0 0 0}`）
  static const double centerTopLeftRadius = 16;

  /// th-base.css 过渡曲线 cubic-bezier(.4,0,.2,1)
  static const Cubic easeInOut = Cubic(0.4, 0, 0.2, 1);

  /// --ds-transition-duration-slow
  static const Duration transitionSlow = Duration(milliseconds: 300);

  // ── 字体 ───────────────────────────────────────────────────────────
  /// -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei"
  /// （macOS 分支不在本次目标平台内，但字体回退链保持一致）
  static const List<String> fontFallback = <String>[
    'Segoe UI',
    'PingFang SC',
    'Microsoft YaHei',
  ];

  static const TextStyle baseText = TextStyle(
    fontSize: 13,
    height: 1.2,
    color: labelPrimary,
    fontFamilyFallback: fontFallback,
  );

  static const TextStyle captionText = TextStyle(
    fontSize: 11,
    height: 1.2,
    color: labelTertiary,
    fontFamilyFallback: fontFallback,
  );
}
