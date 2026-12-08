import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 各目标平台的窗口装饰形态。
///
/// 目标平台：Windows / Linux / Web / Android / iOS（不含 macOS）。
enum FrameShell {
  /// Windows / Linux 桌面：自绘 32px caption 行，右侧画窗口按钮。
  /// 原生标题栏隐藏（由 `window_manager` 的 `TitleBarStyle.hidden` 负责）。
  ///
  /// 这是原型的做法：`dsh-layout.html` 的 `.chrome` 就是自绘的 caption，
  /// 里面放折叠按钮、标注开关和三个窗口按钮。
  desktopCaption,

  /// Web：没有窗口控制概念，但保留 32px 顶部条放折叠按钮与标注开关。
  webTopBar,

  /// Android / iOS：没有 caption 行；用 SafeArea 承接状态栏，
  /// 折叠按钮在内容区头部。
  mobile,
}

/// 平台能力查询。集中在这里，避免 `defaultTargetPlatform` 散落各处。
abstract final class FramePlatform {
  /// 当前该用哪种 shell。
  static FrameShell get shell {
    if (kIsWeb) return FrameShell.webTopBar;
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        return FrameShell.desktopCaption;
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return FrameShell.mobile;
      case TargetPlatform.macOS:
        // 本次不做 macOS；万一被跑到，退化成无窗口按钮的顶部条。
        return FrameShell.webTopBar;
      case TargetPlatform.fuchsia:
        return FrameShell.mobile;
    }
  }

  /// 是否由 Flutter 画一条顶部 caption 行（占高度）。
  static bool get hasCaption =>
      shell == FrameShell.desktopCaption || shell == FrameShell.webTopBar;

  /// caption 行高度。0 表示不占位。
  ///
  /// Windows/Linux/Web 用 32px（HTML `--win-titlebar-h`）；
  /// 移动端返回 0，由 SafeArea 承接状态栏。
  static double get captionHeight => hasCaption ? 32 : 0;

  /// 是否画最小化/最大化/关闭按钮。
  ///
  /// 是否画最小化/最大化/关闭按钮。
  ///
  /// Windows/Linux 画（原生标题栏已隐藏，只能自绘）。
  /// Web 也画：原型是 Windows 布局的静态复刻，caption 里就有这三个按钮。
  static bool get drawsWindowButtons =>
      shell == FrameShell.desktopCaption || shell == FrameShell.webTopBar;

  /// 是否存在**真实的原生窗口**（可以调 min/max/close/isMaximized 等）。
  ///
  /// Web / 移动端没有 `window_manager` 的平台通道，调用会抛异常，
  /// 涉及窗口状态的判断（例如 `isMaximized()`）必须跳过。
  static bool get hasRealWindow => !kIsWeb && shell == FrameShell.desktopCaption;

  /// 窗口按钮单元宽度。
  ///
  /// Windows 11 是 46x32；Windows 10 是 40x32。原型按 40 画过（已修正为 46）。
  /// Linux 各桌面环境差异太大，这里退回更中性的 40。
  static double get windowButtonWidth {
    if (kIsWeb) return 40;
    return defaultTargetPlatform == TargetPlatform.windows ? 46 : 40;
  }

  /// 侧栏折叠宽度。
  ///
  /// 源码：`collapsedWidth = windowsTitlebar ? 0 : SIDEBAR_COLLAPSED`。
  ///
  /// 判据是**有没有可点的折叠入口**，而不是平台本身：
  /// 桌面与 Web 的折叠按钮在内容区头部（原 caption 位置），侧栏归零后
  /// 依然能叫回来，所以取 0；触屏端（Android/iOS）没有常驻按钮区，
  /// 必须留一条 rail，否则用户没有任何办法把侧栏叫回来。
  static double get collapsedSidebarWidth {
    if (kIsWeb) return 0;
    final isTouchMobile = defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return isTouchMobile ? 48 : 0;
  }

  /// 是否支持拖拽调整列宽。
  ///
  /// 桌面与 Web 支持；移动端拖拽手柄与滚动/返回手势冲突，改为按钮开合。
  static bool get supportsResize {
    if (kIsWeb) return true;
    return shell == FrameShell.desktopCaption;
  }

  /// 窄屏时侧栏/右栏是否走抽屉。桌面窄窗也用抽屉，避免中列被挤到无法阅读。
  static bool get prefersDrawerOnNarrow => true;

  /// 内容边距：移动端收紧，桌面按原型 22/16。
  static EdgeInsets get contentHeadPadding =>
      shell == FrameShell.mobile
          ? const EdgeInsets.symmetric(horizontal: 16)
          : const EdgeInsets.symmetric(horizontal: 22);

  static EdgeInsets get sidebarPadding => const EdgeInsets.fromLTRB(10, 14, 10, 10);
}
