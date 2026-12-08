import 'package:flutter/material.dart';

import '../layout/frame_controller.dart';
import '../layout/frame_metrics.dart';

/// 窄屏抽屉容器：主页面被推走，露出底下的侧栏 / 右栏。
///
/// ## 渲染模型：`UI = f(t)`
///
/// 借鉴 slide_drawer 的"单一进度值 + 纯函数渲染"思路（本移植独立实现，
/// 未复制其源码）。三层的每个可见属性都是 [FrameController] 里
/// `sidebarProgress` / `rightbarProgress` 的函数：
///
/// ```
/// Stack
///  ├─ ① 侧栏：固定在左侧，宽度 = W * ratio，不随进度移动
///  ├─ ② 右栏：固定在右侧，宽度 = W * ratio，不随进度移动
///  └─ ③ 主页面：宽度恒为 W
///       平移  = (W*ratioL*tL - W*ratioR*tR, 0)
///       top    = (safeTop + inset) * t
///       bottom = inset * t
///       radius = radius * t
///       shadow = alpha/blur/offset 均随 t 线性变化
/// ```
///
/// 其中 `t = max(tL, tR)`：左右任一打开都给主页面加入圆角与内缩。
///
/// **没有 `if (open) … else …` 的分支渲染**，任意中间进度都合法，
/// 所以手指可以在动画中途接管、可以来回擦洗。
///
/// ## 为什么不每帧改宽度
///
/// 主页面的 `Positioned` 的 `left/right` 恒为 0，布局宽度始终等于容器宽，
/// [Transform.translate] 只在绘制层平移，**不触发每帧 relayout**。
/// 侧栏/右栏的宽度只跟窗口宽度与 ratio 有关，也不随 `t` 变化。
class SlidePanel extends StatefulWidget {
  const SlidePanel({
    super.key,
    required this.controller,
    required this.sidebar,
    required this.center,
    required this.rightbar,
    this.radius = 34,
    this.verticalInset = 26,
    this.enableGestures = true,
  });

  final FrameController controller;

  /// 底层左侧抽屉。
  final Widget sidebar;

  /// 顶层主页面（会被推走的白卡片）。
  final Widget center;

  /// 底层右侧抽屉。
  final Widget rightbar;

  /// 主页面最大圆角。
  final double radius;

  /// 主页面上下最大内缩。
  final double verticalInset;

  /// 是否允许横向拖动开合。移动端为 true，桌面窄窗也 true。
  final bool enableGestures;

  @override
  State<SlidePanel> createState() => _SlidePanelState();
}

class _SlidePanelState extends State<SlidePanel> {
  FrameController get _c => widget.controller;

  /// 当前容器宽度，由 LayoutBuilder 写入。
  double _width = 0;

  /// 当前档位解出的推出比例（0 表示不该出现在这里，宽屏不走本组件）。
  double _ratio = FrameMetrics.phoneSlideRatio;

  // 拖拽状态。
  bool _dragging = false;
  double _startX = 0;
  double _startSidebar = 0;
  double _startRightbar = 0;

  /// 拖动时把「手指位移」映射成「进度增量」。
  ///
  /// 分母用 `_width * _ratio`（**与渲染同一个值**），否则平板上
  /// 手指位移与视觉位移会不同步。
  void _onDragStart(DragStartDetails d) {
    if (!widget.enableGestures) return;
    _dragging = true;
    _startX = d.globalPosition.dx;
    _startSidebar = _c.sidebarProgress;
    _startRightbar = _c.rightbarProgress;
    _c.setDragging(true);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    final dx = d.globalPosition.dx - _startX;
    final denom = _width * _ratio;
    if (denom <= 0) return;
    final delta = dx / denom;

    // 左滑 → 侧栏收起 / 右栏展开；右滑 → 侧栏展开 / 右栏收起。
    //
    // 优先级：若侧栏当前是开的，这一笔手势只作用于侧栏；反之作用于右栏。
    // 否则两侧会同时变化，手感很怪。
    if (_startSidebar >= 0.5) {
      _c.setSidebarProgress(_startSidebar + delta);
    } else if (_startRightbar >= 0.5) {
      _c.setRightbarProgress(_startRightbar - delta);
    } else {
      // 都关着：右滑开侧栏，左滑开右栏。
      if (dx > 0) {
        _c.setSidebarProgress(_startSidebar + delta);
      } else {
        _c.setRightbarProgress(_startRightbar - delta);
      }
    }
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    _c.setDragging(false);

    final vx = d.velocity.pixelsPerSecond.dx;
    const flingThreshold = 300.0;

    // 决定哪一侧由本笔手势负责：起手时开着的那一侧优先；
    // 都关着时按拖动方向判断（右滑=侧栏，左滑=右栏）。
    final handledSidebar = _startSidebar >= 0.5 ||
        (_startSidebar < 0.5 && _startRightbar < 0.5 && vx >= 0);

    if (handledSidebar) {
      // 侧栏：右滑=开，左滑=关。
      if (vx.abs() > flingThreshold) {
        _c.setSidebarProgress(vx > 0 ? 1 : 0);
      } else {
        // 速度死区按位置兜底，不会卡在半开。
        _c.setSidebarProgress(_c.sidebarProgress >= 0.5 ? 1 : 0);
      }
      // 侧栏收起时把右栏的残留半开也归位。
      if (_c.sidebarProgress == 0 && _c.rightbarProgress < 0.5) {
        _c.setRightbarProgress(0);
      }
      return;
    }

    // 右栏：左滑=开，右滑=关。
    if (vx.abs() > flingThreshold) {
      _c.setRightbarProgress(vx < 0 ? 1 : 0);
    } else {
      _c.setRightbarProgress(_c.rightbarProgress >= 0.5 ? 1 : 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        _ratio = FrameMetrics.slideRatioFor(_width);

        // 打开态让白卡片从状态栏下方再开始内缩，保证整条状态栏都是
        // 连续的抽屉底色；t=0 时 top=0，白卡片仍铺满到顶。
        final safeTop = MediaQuery.paddingOf(context).top;

        // 用 AnimatedBuilder 局部重建：只有这个子树随 t 重绘。
        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final tL = _c.sidebarProgress;
            final tR = _c.rightbarProgress;
            // 左右任一打开都给白卡片加圆角/内缩。
            final t = tL > tR ? tL : tR;

            final offsetX = _width * _ratio * (tL - tR);

            return Stack(
              children: <Widget>[
                // ── ① 左侧栏：固定底层，不随进度移动 ─────────────
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: _width * _ratio,
                  child: widget.sidebar,
                ),

                // ── ② 右侧栏：固定底层，靠右 ─────────────────────
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: _width * _ratio,
                  child: widget.rightbar,
                ),

                // ── ③ 主页面：宽度恒为 W，只做绘制层平移 ───────────
                Positioned(
                  left: 0,
                  right: 0,
                  top: (safeTop + widget.verticalInset) * t,
                  bottom: widget.verticalInset * t,
                  child: Transform.translate(
                    offset: Offset(offsetX, 0),
                    child: GestureDetector(
                      // 只在有东西可开合时接管手势，否则会抢走内容区的
                      // 横向滚动/拖动。
                      onHorizontalDragStart:
                          widget.enableGestures ? _onDragStart : null,
                      onHorizontalDragUpdate:
                          widget.enableGestures ? _onDragUpdate : null,
                      onHorizontalDragEnd:
                          widget.enableGestures ? _onDragEnd : null,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          boxShadow: t < 0.01
                              ? const <BoxShadow>[]
                              : <BoxShadow>[
                                  BoxShadow(
                                    color: Colors.black
                                        .withValues(alpha: 0.10 * t),
                                    blurRadius: 26 * t,
                                    // 阴影朝被推出的一侧偏：侧栏开时在左，
                                    // 右栏开时在右。
                                    offset: Offset(
                                      (tR - tL) * 8 * t,
                                      0,
                                    ),
                                  ),
                                ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            widget.radius * t,
                          ),
                          child: ColoredBox(
                            color: Theme.of(context).colorScheme.surface,
                            child: widget.center,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
