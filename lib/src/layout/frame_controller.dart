import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'frame_metrics.dart';

/// AppFrame 的布局状态机。
///
/// 与 HTML 原型里散落在 `let rbTouched / sbTouched / --rb-pref / --sb-pref`
/// 中的状态一一对应，但把偏好存成普通字段而不是 CSS 变量——原型那版
/// 因为要 `getComputedStyle` 读回自己刚写的值，每帧触发两次强制重排。
/// Flutter 侧不存在这个问题，状态集中在这里即可。
class FrameController extends ChangeNotifier {
  // 参数用公开名（sidebarCollapsed），字段是私有（_sidebarCollapsed）。
  // 若改成 `this._sidebarCollapsed`，调用点就得写 `_sidebarCollapsed:`，
  // 把实现细节漏到 API 上——所以这里保留初始化列表并关掉该 lint。
  // ignore_for_file: prefer_initializing_formals
  FrameController({
    double? sidebarPref,
    bool sidebarCollapsed = false,
    bool rightbarOpen = false,
    double? rightbarPref,
    this.collapsedWidth = 0,
    this.layoutAnimation = true,
  })  : _sidebarPref = sidebarPref ?? FrameMetrics.sidebarMin,
        _sidebarCollapsed = sidebarCollapsed,
        _rightbarOpen = rightbarOpen,
        _rightbarPref = rightbarPref;

  /// 折叠后的侧栏宽度。Windows 为 0（真实 caption），其余平台用 rail 宽度。
  final double collapsedWidth;

  /// 是否对列宽变化做 300ms 缓动。
  final bool layoutAnimation;

  /// 列宽变化专用通知源。
  ///
  /// 拖拽列宽时**只更新这个**，不走 [notifyListeners]——后者会让外层
  /// `ListenableBuilder` 重建整棵 Scaffold（含 caption / 窗口按钮 /
  /// 响应式外壳），每帧都这么干是 Android 卡顿的主要来源。
  ///
  /// `AppFrame` 用 `AnimatedBuilder(animation: columnsNotifier)` 局部重建
  /// 列布局；折叠/展开/模式切换等**面板状态**变更仍走 [notifyListeners]，
  /// 因为它们需要重建 caption 图标等跨组件 UI。
  final ValueNotifier<FrameColumns> columnsNotifier = ValueNotifier(
    const FrameColumns(
      sidebar: FrameMetrics.sidebarMin,
      rightbar: 0,
      rightbarMax: 0,
      centerMin: 0,
      frameWidth: 0,
    ),
  );

  double _sidebarPref;
  double? _rightbarPref;
  bool _sidebarCollapsed;
  bool _rightbarOpen;
  bool _dragging = false;

  double _frameWidth = 0;
  FrameColumns _columns = const FrameColumns(
    sidebar: FrameMetrics.sidebarMin,
    rightbar: 0,
    rightbarMax: 0,
    centerMin: 0,
    frameWidth: 0,
  );

  FrameColumns get columns => _columns;
  double get frameWidth => _frameWidth;
  bool get sidebarCollapsed => _sidebarCollapsed;
  bool get rightbarOpen => _rightbarOpen;
  bool get dragging => _dragging;
  double get sidebarPref => _sidebarPref;
  double? get rightbarPref => _rightbarPref;

  // ── 状态变更 ──────────────────────────────────────────────────────

  /// 由布局层在尺寸变化时调用。
  ///
  /// 返回 `true` 表示列宽确实变了。
  ///
  /// **不通知监听者**——这个方法是从 `LayoutBuilder` 的 build 里调的，
  /// 此时 notifyListeners 会触发 "setState() or markNeedsBuild() called
  /// during build"。调用方拿到返回值后自行决定何时刷新
  /// （例如用 `addPostFrameCallback`），布局层则在同一次 build 里
  /// 直接用新的 `columns` 渲染，不需要重建。
  bool updateFrameWidth(double width) {
    final rounded = width.roundToDouble();
    if (rounded == _frameWidth) return false;
    _frameWidth = rounded;
    _recompute(notify: false);
    return true;
  }

  void toggleSidebar() {
    _sidebarCollapsed = !_sidebarCollapsed;
    _recompute();
  }

  void toggleRightbar() {
    _rightbarOpen = !_rightbarOpen;
    _recompute();
  }

  void setSidebarCollapsed(bool collapsed) {
    if (_sidebarCollapsed == collapsed) return;
    _sidebarCollapsed = collapsed;
    _recompute();
  }

  void setRightbarOpen(bool open) {
    if (_rightbarOpen == open) return;
    _rightbarOpen = open;
    _recompute();
  }

  /// 侧栏拖拽：[delta] 为相对按下点的累计位移，向右为正。
  ///
  /// 下限就是 [FrameMetrics.sidebarMin]，而 Windows 默认宽度恰好等于它，
  /// 所以向右拖之前向左拖是无效的——这与源码行为一致。
  void dragSidebar(double delta, {required double base}) {
    setSidebarWidth(base + delta);
  }

  /// 右栏拖拽：[delta] 为相对按下点的累计位移，**向右为正**。
  ///
  /// 源码写法是 `rightbar preference = base - dx`：往左拖变宽、往右拖变窄。
  void dragRightbar(double delta, {required double base}) {
    setRightbarWidth(base - delta);
  }

  /// 直接把侧栏设成某个目标宽度（拖拽用）。
  ///
  /// **只更新 [columnsNotifier]**，不调 [notifyListeners]——
  /// 拖拽每帧触发整树重建是性能瓶颈；`AppFrame` 通过
  /// `columnsNotifier` 局部刷新列布局即可。
  void setSidebarWidth(double target) {
    final next = clampWidth(
      target,
      FrameMetrics.sidebarMin,
      FrameMetrics.sidebarMax,
    );
    if (next == _sidebarPref) return;
    _sidebarPref = next;
    _recompute(notify: false);
    columnsNotifier.value = _columns;
  }

  /// 直接把右栏设成某个目标宽度（拖拽用）。同 [setSidebarWidth]。
  void setRightbarWidth(double target) {
    final hardMax = _frameWidth * FrameMetrics.rightbarMaxRatio;
    final next = clampWidth(
      target,
      FrameMetrics.rightbarMin,
      hardMax,
    );
    if (next == _rightbarPref) return;
    _rightbarPref = next;
    _recompute(notify: false);
    columnsNotifier.value = _columns;
  }

  void setDragging(bool value) {
    if (_dragging == value) return;
    _dragging = value;
    notifyListeners();
  }

  // ── 内部 ──────────────────────────────────────────────────────────

  void _recompute({bool notify = true}) {
    final next = computeColumns(
      frameWidth: _frameWidth,
      sidebarPref: _sidebarPref,
      rightbarPref: _rightbarPref,
      sidebarCollapsed: _sidebarCollapsed,
      rightbarOpen: _rightbarOpen,
      collapsedWidth: collapsedWidth,
    );
    // FrameColumns 有 == / hashCode；列宽没变就不必通知任何监听者。
    if (next == _columns) return;
    _columns = next;
    if (notify) {
      columnsNotifier.value = _columns;
      notifyListeners();
    } else {
      columnsNotifier.value = _columns;
    }
  }

  /// 对外的重算入口：需要在不通知监听者的情况下刷新一次（例如布局层）。
  void recompute({bool notify = true}) => _recompute(notify: notify);

  @override
  void dispose() {
    columnsNotifier.dispose();
    super.dispose();
  }
}

/// 拖拽手柄按下的基线宽度来源。
enum DragSide { sidebar, rightbar }

/// 计算拖拽过程中的累计位移。
///
/// 抽成纯函数便于单测；源码里这段逻辑混在 pointer 事件闭包里。
double dragDelta({
  required double pointerX,
  required double originX,
}) =>
    pointerX - originX;

/// 右栏偏好与当前 frame 宽的合法化：把偏好夹回允许区间。
///
/// 窗口从大变小再变大时，偏好可能超出 `frameWidth*0.7`；源码在每次
/// `computeColumns` 里现算上限，所以偏好本身可以"超界存放"而不会出错。
/// 这里也一样：不做破坏性夹取，只在算列宽时夹。
@visibleForTesting
double sanitizeRightbarPref(double pref, double frameWidth) => math.min(
      pref,
      frameWidth * FrameMetrics.rightbarMaxRatio,
    );
