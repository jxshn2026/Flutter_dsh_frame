/// 源码 `columns.ts` 的宽度常量与 `computeColumns` 求解逻辑的 Dart 移植。
///
/// 这套数值直接决定了三列布局在任何窗口宽度下的行为，属于必须与
/// 源码保持逐项一致的部分。任何"看着不对就调一下"的改动都要先回到
/// columns.ts 核对。
library;

import 'package:flutter/foundation.dart';

/// 源码 columns.ts 常量，以及本移植的少量覆盖值。
abstract final class FrameMetrics {
  /// 侧栏默认宽度，同时是拖拽下限。
  ///
  /// 源码（columns.ts）里 SIDEBAR_MIN = 264，Windows 默认宽度就取它，
  /// 因此"向左拖无效"——宽度已在下限。
  ///
  /// 这里**偏离源码**取 200：264 在空白侧栏上显得过宽。
  /// 因为默认值等于下限，向左拖仍然无效（与源码行为一致），
  /// 只是整体收窄了 64px。
  static const double sidebarMin = 200;

  /// SIDEBAR_MAX —— 拖拽上限，保持源码值。
  static const double sidebarMax = 420;

  /// CENTER_MIN —— 只有右栏打开时，中列才有这个最小宽度。
  static const double centerMin = 400;

  /// RIGHTBAR_MIN —— 右栏低于此宽度视同关闭。
  static const double rightbarMin = 300;

  /// RIGHTBAR_MAX_RATIO —— 右栏宽度硬上限占 frame 宽的比例。
  static const double rightbarMaxRatio = 0.7;

  /// RIGHTBAR_DEFAULT_RATIO —— 右栏首次展开时占 frame 宽的比例。
  static const double rightbarDefaultRatio = 0.45;

  /// 非窗口化的折叠宽度。
  ///
  /// 源码：`collapsedWidth = windowsTitlebar ? 0 : SIDEBAR_COLLAPSED`。
  /// Windows 用真实 caption，折叠宽度取 0（HTML 原型 `collapsedWidth=0`）；
  /// 其余平台保留一条 rail，宽度取 [sidebarCollapsedRail]。
  static const double sidebarCollapsedRail = 48;

  /// 拖拽手柄命中宽度（HTML `.handle{width:8px;margin-left:-4px}`）。
  static const double handleHitWidth = 8;

  // ── 三档响应式 ─────────────────────────────────────────────────────
  //
  // 源码没有这些常量——桌面端没有窄屏形态。这是本移植新增的规则，
  // 参照 Material 3 的 breakpoint 思路，并借鉴 slide_drawer 的
  // "单一进度值 t + 推出比例 max" 模型。
  //
  // ```
  // width >= wideBreakpoint          → 三列并排（原型布局，无抽屉）
  // tabletBreakpoint <= width < wide → 侧栏推走 50%，中列与侧栏各半
  // width < tabletBreakpoint         → 侧栏推走 82%，几乎全屏
  // ```

  /// 三列并排的最低下限；低于它才需要抽屉。
  ///
  /// **不要**用 `CENTER_MIN + SIDEBAR_MIN`：`CENTER_MIN(400)` 是"右栏打开
  /// 时中列要保住的宽度"，不是三列并排的前提。原型默认态中列只是 `1fr`
  /// （可以任意窄），用那个算法会把 720 逻辑宽（1440 物理屏 @200%）误判
  /// 成抽屉，导致整块界面变遮罩。
  static const double wideBreakpoint = 560;

  /// 平板档下限：低于它用手机比例（82%），介于它与 [wideBreakpoint]
  /// 之间用平板比例（50%）。
  ///
  /// 取 400 的依据：主流手机逻辑宽度 360~430dp，400 能把常见机型
  /// 划进手机档。
  static const double tabletBreakpoint = 400;

  /// 手机档推出比例：主页面被推走 82%，露出 18%。
  /// 与 slide_drawer 的 `maxSlide` 一致。
  static const double phoneSlideRatio = 0.82;

  /// 平板档推出比例：侧栏与主页面各占一半。
  static const double tabletSlideRatio = 0.5;

  /// 按窗口宽度解出当前该用的推出比例。返回 0 表示不需要抽屉。
  static double slideRatioFor(double width) {
    if (width < tabletBreakpoint) return phoneSlideRatio;
    if (width < wideBreakpoint) return tabletSlideRatio;
    return 0;
  }

  /// 是否处于"三列并排"档（不需要抽屉）。
  static bool isWide(double width) => width >= wideBreakpoint;

  /// 向后兼容别名：旧代码用 [narrowBreakpoint] 表示"切抽屉的阈值"。
  static const double narrowBreakpoint = wideBreakpoint;
}

/// [computeColumns] 的解算结果。对应源码 `cols` 对象
/// （`{sidebar, rightbar, rightbarMax}`）。
@immutable
class FrameColumns {
  const FrameColumns({
    required this.sidebar,
    required this.rightbar,
    required this.rightbarMax,
    required this.centerMin,
    required this.frameWidth,
  });

  /// 第一列实际宽度（px）。
  final double sidebar;

  /// 第三列（右栏 track）实际宽度（px）。0 表示右栏关闭。
  final double rightbar;

  /// 右栏 track 的上限（px）。0 表示关闭。
  final double rightbarMax;

  /// 中列的最小宽度：右栏打开时 400，否则 0。
  ///
  /// 源码 `gridTemplateColumns` 里的 `minmax(cols.rightbar===0?0:CENTER_MIN,1fr)`。
  final double centerMin;

  final double frameWidth;

  /// 中列实际宽度 = frame - 侧栏 - 右栏。
  double get center => (frameWidth - sidebar - rightbar).clamp(0.0, frameWidth);

  bool get rightbarVisible => rightbar > 0;

  FrameColumns copyWith({
    double? sidebar,
    double? rightbar,
    double? rightbarMax,
    double? centerMin,
    double? frameWidth,
  }) {
    return FrameColumns(
      sidebar: sidebar ?? this.sidebar,
      rightbar: rightbar ?? this.rightbar,
      rightbarMax: rightbarMax ?? this.rightbarMax,
      centerMin: centerMin ?? this.centerMin,
      frameWidth: frameWidth ?? this.frameWidth,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FrameColumns &&
        other.sidebar == sidebar &&
        other.rightbar == rightbar &&
        other.rightbarMax == rightbarMax &&
        other.centerMin == centerMin &&
        other.frameWidth == frameWidth;
  }

  @override
  int get hashCode =>
      Object.hash(sidebar, rightbar, rightbarMax, centerMin, frameWidth);

  @override
  String toString() =>
      'FrameColumns(sidebar: $sidebar, center: $center, '
      'rightbar: $rightbar, rightbarMax: $rightbarMax, '
      'centerMin: $centerMin, frame: $frameWidth)';
}

/// 源码 `clampWidth(px, min, max)`：`Math.min(max, Math.max(min, Math.round(px)))`。
///
/// 注意源码对结果做了 **Math.round**（取整到整数 px），这里必须保持一致，
/// 否则同一组输入会得到与原型不同的列宽。
double clampWidth(double px, double min, double max) {
  final rounded = px.roundToDouble();
  return rounded.clamp(min, max);
}

/// 源码 `computeColumns` 移植。
///
/// 参数含义：
/// - [frameWidth]  frame 的可用宽度（不含 caption 行）
/// - [sidebarPref] 侧栏宽度偏好（用户拖拽后的值）
/// - [rightbarPref] 右栏宽度偏好；null 表示尚未手动拖过，
///   此时按 [FrameMetrics.rightbarDefaultRatio] 从 frame 宽推导
/// - [sidebarCollapsed] 侧栏是否折叠
/// - [rightbarOpen] 右栏是否处于打开状态
/// - [collapsedWidth] 折叠后的侧栏宽度（Windows 为 0）
FrameColumns computeColumns({
  required double frameWidth,
  required double sidebarPref,
  required double? rightbarPref,
  required bool sidebarCollapsed,
  required bool rightbarOpen,
  required double collapsedWidth,
}) {
  final prefsRightbar =
      rightbarPref ?? (frameWidth * FrameMetrics.rightbarDefaultRatio).roundToDouble();

  final sidebar = sidebarCollapsed
      ? collapsedWidth
      : clampWidth(
          sidebarPref,
          FrameMetrics.sidebarMin,
          FrameMetrics.sidebarMax,
        );

  final rightbarMaxRaw = rightbarOpen
      ? clampWidth(
          prefsRightbar,
          FrameMetrics.rightbarMin,
          frameWidth * FrameMetrics.rightbarMaxRatio,
        )
      : 0.0;

  // 右栏宽度**只由 frameWidth 与自身偏好决定**，与侧栏开合无关。
  //
  // 早先写成 `track = min(frameWidth - sidebar - CENTER_MIN, rightbarMaxRaw)`，
  // 右栏宽度就依赖了 sidebar：收起左侧栏后 sidebar 变 0、可用空间变大，
  // 右栏被撑宽，它左边缘那条分隔线跟着位移——这不是想要的行为。
  //
  // 原型 CSS 第三列是 `minmax(0, rightbarMax)`，rightbarMax 只由
  // `frameWidth * RIGHTBAR_MAX_RATIO` 与偏好决定；中列吃剩下的 `1fr`。
  //
  // 下界保护用**固定的侧栏预留**（SIDEBAR_MIN）而非实际 sidebar，
  // 这样窗口尺寸不变时右栏宽度恒定，折叠侧栏不会引起分隔线移动；
  // 而窗口太窄时右栏仍会被压缩，不至于把中列挤成负数。
  final reservedForSidebar = FrameMetrics.sidebarMin;
  final spaceForRightbar =
      frameWidth - reservedForSidebar - FrameMetrics.centerMin;
  final canOpen = rightbarOpen &&
      spaceForRightbar >= FrameMetrics.rightbarMin &&
      rightbarMaxRaw > 0;
  final rightbarTrack =
      canOpen ? (spaceForRightbar < rightbarMaxRaw
          ? spaceForRightbar
          : rightbarMaxRaw) : 0.0;

  return FrameColumns(
    sidebar: sidebar,
    rightbar: rightbarTrack,
    rightbarMax: rightbarTrack > 0 ? rightbarMaxRaw : 0,
    centerMin: rightbarTrack > 0 ? FrameMetrics.centerMin : 0,
    frameWidth: frameWidth,
  );
}
