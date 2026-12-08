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
        _sidebarProgress = sidebarCollapsed ? 0.0 : 1.0,
        _rightbarProgress = rightbarOpen ? 1.0 : 0.0,
        _rightbarPref = rightbarPref;

  /// 折叠后的侧栏宽度。Windows 为 0（真实 caption），其余平台用 rail 宽度。
  final double collapsedWidth;

  /// 是否对列宽变化做 300ms 缓动。
  final bool layoutAnimation;

  double _sidebarPref;
  double? _rightbarPref;

  /// 侧栏开合进度 t ∈ [0,1]。
  ///
  /// 1 = 完全展开（宽屏三列并排时侧栏占 [FrameMetrics.sidebarMin] 等宽度），
  /// 0 = 完全收起。
  ///
  /// **为什么用连续值而不是 bool**：窄屏抽屉需要任意中间态——手指拖到
  /// 一半、动画播到一半被接管、擦洗进度，这些都要求 `UI = f(t)`。
  /// 二元状态做不到。这个模型借鉴 slide_drawer 的单一进度值设计。
  double _sidebarProgress;

  /// 右栏开合进度 t ∈ [0,1]。同上。
  double _rightbarProgress;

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

  double get sidebarProgress => _sidebarProgress;
  double get rightbarProgress => _rightbarProgress;

  /// 侧栏是否可视为"已打开"（进度过半）。
  bool get sidebarCollapsed => _sidebarProgress < 0.5;

  /// 右栏是否可视为"已打开"（进度过半）。
  bool get rightbarOpen => _rightbarProgress >= 0.5;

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
  /// during build"。调用方拿到返回值后自行决定何时刷新。
  bool updateFrameWidth(double width) {
    final rounded = width.roundToDouble();
    if (rounded == _frameWidth) return false;
    _frameWidth = rounded;
    _recompute(notify: false);
    return true;
  }

  void toggleSidebar() {
    setSidebarCollapsed(_sidebarProgress >= 0.5);
  }

  void toggleRightbar() {
    setRightbarOpen(_rightbarProgress < 0.5);
  }

  void setSidebarCollapsed(bool collapsed) {
    setSidebarProgress(collapsed ? 0 : 1);
  }

  void setRightbarOpen(bool open) {
    setRightbarProgress(open ? 1 : 0);
  }

  /// 直接设置侧栏进度（抽屉动画 / 手势拖拽用）。
  void setSidebarProgress(double t) {
    final next = t.clamp(0.0, 1.0);
    if (next == _sidebarProgress) return;
    _sidebarProgress = next;
    _recompute();
  }

  /// 直接设置右栏进度（抽屉动画 / 手势拖拽用）。
  void setRightbarProgress(double t) {
    final next = t.clamp(0.0, 1.0);
    if (next == _rightbarProgress) return;
    _rightbarProgress = next;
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
  /// 与 [dragSidebar] 的区别：这里接收**绝对宽度**而不是位移，
  /// 便于手柄自己持有拖拽基准（这样 AppFrame 不必为拖拽持有 State）。
  void setSidebarWidth(double target) {
    final next = clampWidth(
      target,
      FrameMetrics.sidebarMin,
      FrameMetrics.sidebarMax,
    );
    if (next == _sidebarPref) return;
    _sidebarPref = next;
    _recompute();
  }

  /// 直接把右栏设成某个目标宽度（拖拽用）。
  ///
  /// 上限固定取 `frameWidth * RIGHTBAR_MAX_RATIO`——不能拿当前偏好当上限，
  /// 否则每拖一次上限就锁死到当前宽度，导致再也拖不宽。
  void setRightbarWidth(double target) {
    final hardMax = _frameWidth * FrameMetrics.rightbarMaxRatio;
    final next = clampWidth(
      target,
      FrameMetrics.rightbarMin,
      hardMax,
    );
    if (next == _rightbarPref) return;
    _rightbarPref = next;
    _recompute();
  }

  void setDragging(bool value) {
    if (_dragging == value) return;
    _dragging = value;
    notifyListeners();
  }

  // ── 内部 ──────────────────────────────────────────────────────────

  void _recompute({bool notify = true}) {
    _columns = computeColumns(
      frameWidth: _frameWidth,
      sidebarPref: _sidebarPref,
      rightbarPref: _rightbarPref,
      sidebarCollapsed: _sidebarProgress < 0.5,
      rightbarOpen: _rightbarProgress >= 0.5,
      collapsedWidth: collapsedWidth,
    );
    if (notify) notifyListeners();
  }

  /// 对外的重算入口：需要在不通知监听者的情况下刷新一次（例如布局层）。
  void recompute({bool notify = true}) => _recompute(notify: notify);

  @override
  void dispose() {
    // 无持有资源，显式保留以便将来加 listener 时不会忘。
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
