import 'package:flutter/material.dart';

import '../layout/frame_controller.dart';
import '../layout/frame_metrics.dart';
import '../platform/frame_platform.dart';
import '../theme/dsw_tokens.dart';
import 'frame_resize_handle.dart';

/// 宽度变化时做 300ms 缓动的列容器。
///
/// HTML 里是 `.frame[data-animating]{transition:grid-template-columns}`，
/// Flutter 没有 CSS transition，用 [TweenAnimationBuilder] 等价实现。
///
/// 拖拽中不缓动（`animate == false`）——对应 `.frame[data-dragging]{transition:none}`，
/// 否则手柄会追不上指针。
///
/// ## 内容与宽度同步（比"先空白再收宽"更顺滑）
///
/// 宽度收到 0 时，如果内容立刻被换成空白（比如 `SizedBox.shrink()`），
/// 视觉上会先"闪一下空白"再滑走。所以这里让内容跟着宽度一起走：
///
/// - 裁剪区始终按**动画中的宽度**裁，内容不会提前消失
/// - 同时按 `w / fullWidth` 的比例做透明度与位移，收到 0 时正好完全淡出
///
/// 三者共用同一条 [DswTokens.easeInOut] + 300ms，观感是一个整体在收/放。
class FrameColumn extends StatelessWidget {
  const FrameColumn({
    super.key,
    required this.width,
    required this.child,
    this.animate = true,
    this.alignment = Alignment.topLeft,
    this.slideFrom = const Offset(0, 0),
  });

  final double width;
  final Widget child;
  final bool animate;
  final Alignment alignment;

  /// 收起时内容附带的方向位移（像素，相对"完全展开"的偏移）。
  ///
  /// 侧栏向左滑出（负 x）、右栏向右滑出（正 x），与面板张开的方向一致。
  final Offset slideFrom;

  /// 展开状态的参考宽度，用于算淡出比例。
  ///
  /// 取一个不会为 0 的下界，避免 `w / reference` 除零。
  static const double _minReference = 1;

  @override
  Widget build(BuildContext context) {
    final w = width < 0 ? 0.0 : width;

    // 内容层：按比例淡出 + 位移。比例 = 当前宽 / 该列展开时的参考宽。
    //
    // 参考宽不需要精确等于最终宽度——只要求"展开时比例为 1、收起时为 0"，
    // 所以用当前目标 [width] 自己作参考即可：动画从旧值过渡到它，
    // 中途的比例自然在 0..1 之间。
    Widget buildContent(double animatedWidth, double targetWidth) {
      final reference = targetWidth <= _minReference ? 1.0 : targetWidth;
      final t = (animatedWidth / reference).clamp(0.0, 1.0);
      final offset = Offset(slideFrom.dx * (1 - t), slideFrom.dy * (1 - t));
      final faded = Opacity(
        opacity: t,
        child: Transform.translate(offset: offset, child: child),
      );
      return SizedBox(
        width: animatedWidth,
        child: ClipRect(
          clipBehavior: Clip.hardEdge,
          child: OverflowBox(
            alignment: alignment,
            minWidth: 0,
            maxWidth: animatedWidth,
            child: faded,
          ),
        ),
      );
    }

    if (!animate) return buildContent(w, w);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: w, end: w),
      duration: DswTokens.transitionSlow,
      curve: DswTokens.easeInOut,
      builder: (context, value, _) => buildContent(value, w),
    );
  }
}

/// AppFrame：三列骨架。
///
/// 对应 HTML：
/// ```html
/// <div class="frame">
///   <div class="sidebarCol">   col1  width = cols.sidebar
///   <div class="centerCol">    col2  minmax(cols.rightbar===0?0:CENTER_MIN, 1fr)
///   <div class="rightbarCol">  col3  minmax(0, rightbarMax)
///   <div class="bottomRow">    row2  默认空
/// ```
///
/// CSS Grid 换成 Row + 手算列宽：解算结果与原型共用同一套
/// [computeColumns]（对照见 `test/frame_metrics_test.dart`）。
///
/// 中列用 `Expanded`——这正是 CSS `1fr` 的语义。`computeColumns` 已保证
/// `frame - sidebar - rightbar >= centerMin`，所以剩余空间分配的结果与
/// `minmax(centerMin, 1fr)` 等价。
class AppFrame extends StatefulWidget {
  const AppFrame({
    super.key,
    required this.controller,
    required this.sidebar,
    required this.center,
    this.rightbar,
    this.bottom,
    this.sidebarRail,
  });

  final FrameController controller;
  final Widget sidebar;
  final Widget center;
  final Widget? rightbar;
  final Widget? bottom;

  /// 折叠后侧栏的窄条内容（折叠宽度 > 0 的平台才用得上）。
  final Widget? sidebarRail;

  @override
  State<AppFrame> createState() => _AppFrameState();
}

class _AppFrameState extends State<AppFrame> {
  double _sidebarDragBase = 0;
  double _rightbarDragBase = 0;

  FrameController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(AppFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _startSidebarDrag() {
    _sidebarDragBase = _c.columns.sidebar;
    _c.setDragging(true);
  }

  void _startRightbarDrag() {
    _rightbarDragBase = _c.columns.rightbar;
    _c.setDragging(true);
  }

  void _endDrag() => _c.setDragging(false);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 尺寸回灌必须推迟到帧末。
        //
        // 直接在 build 里调 updateFrameWidth → notifyListeners，会让
        // AppFrame 自己的 listener 在 build 期间 setState，
        // 触发 "setState() or markNeedsBuild() called during build"。
        // 推迟到 postFrame 后，本帧用旧列宽渲染、下一帧生效——
        // 与 CSS 里"先改变量再重排"的时序一致。
        final measured = constraints.maxWidth.roundToDouble();
        if (measured != _c.frameWidth) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _c.updateFrameWidth(measured);
          });
        }

        final cols = _c.columns;
        // 拖拽中不缓动；折叠/展开与窗口缩放才缓动。
        final animate = _c.layoutAnimation && !_c.dragging;

        return ColoredBox(
          // frame 底色 = 侧栏填充色；中列/右栏是白底，靠颜色区分列。
          color: DswTokens.sidebarFill,
          child: Column(
            children: <Widget>[
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    // ── 三列（占满整个 frame）─────────────────
                    Positioned.fill(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _buildColumns(cols, animate),
                      ),
                    ),

                    // ── 拖拽手柄（叠加层，不占列宽）──────────────
                    //
                    // 原型 `.handle{position:absolute;width:8px;
                    //              margin-left:-4px;z-index:11}`
                    // 是绝对定位、骑在列缝上，**不参与 grid 列宽计算**。
                    // 早先把手柄当 Row 的普通子项，会实打实撑开 8px，
                    // 造成中列与右栏之间那条"割裂"的缝——现已改为叠加。
                    if (FramePlatform.supportsResize && !_c.sidebarCollapsed)
                      Positioned(
                        left: cols.sidebar - FrameMetrics.handleHitWidth / 2,
                        top: 0,
                        bottom: 0,
                        width: FrameMetrics.handleHitWidth,
                        child: FrameResizeHandle(
                          semanticLabel: '调整侧边栏宽度',
                          onDragStart: _startSidebarDrag,
                          onDragUpdate: (d) =>
                              _c.dragSidebar(d, base: _sidebarDragBase),
                          onDragEnd: _endDrag,
                        ),
                      ),
                    if (FramePlatform.supportsResize && cols.rightbarVisible)
                      Positioned(
                        left: cols.frameWidth -
                            cols.rightbar -
                            FrameMetrics.handleHitWidth / 2,
                        top: 0,
                        bottom: 0,
                        width: FrameMetrics.handleHitWidth,
                        child: FrameResizeHandle(
                          semanticLabel: '调整右侧栏宽度',
                          onDragStart: _startRightbarDrag,
                          onDragUpdate: (d) =>
                              _c.dragRightbar(d, base: _rightbarDragBase),
                          onDragEnd: _endDrag,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.bottom != null) widget.bottom!,
            ],
          ),
        );
      },
    );
  }

  /// 三列本体。手柄在外层 Stack 里叠加，不在这里参与布局。
  List<Widget> _buildColumns(FrameColumns cols, bool animate) {
    return <Widget>[
      // ── col1 侧边栏 ──────────────────────────────
      FrameColumn(
        width: cols.sidebar,
        animate: animate,
        // 侧栏从左侧滑出（与面板张开方向一致）
        slideFrom: const Offset(-24, 0),
        child: ColoredBox(
          color: DswTokens.sidebarFill,
          // 撑满列：内容留空时也要占满整列。
          child: SizedBox.expand(
            child: _buildSidebar(cols),
          ),
        ),
      ),

      // ── col2 中列 ───────────────────────────────
      // 白底 + 左上圆角。
      Expanded(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: DswTokens.bgBase,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(
                DswTokens.centerTopLeftRadius,
              ),
            ),
          ),
          child: widget.center,
        ),
      ),

      // ── col3 右栏 ───────────────────────────────
      //
      // 原型 `.rightbarCol` 是**始终存在**的 grid track：
      //   .rightbarCol{grid-column:3;min-width:0;position:relative;
      //                overflow:visible;background:bg-base}
      // 关闭时该 track 宽度为 0（grid-template-columns 第三列是
      // minmax(0,0)）。
      //
      // 与侧栏同理：宽度归 0 时**不清空内容**，让 FrameColumn 按动画
      // 进度淡出；否则收起瞬间会先闪一下空白再滑走。
      FrameColumn(
        width: cols.rightbar,
        animate: animate,
        // 右栏从右侧滑出（与面板张开方向一致）
        slideFrom: const Offset(24, 0),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: DswTokens.bgBase,
            // .inner{border-left:0.5px solid border-l3}
            border: Border(
              left: BorderSide(
                color: DswTokens.borderL3,
                width: 0.5,
              ),
            ),
          ),
          child: SizedBox.expand(
            child: widget.rightbar ?? const SizedBox.shrink(),
          ),
        ),
      ),
    ];
  }

  /// 侧栏内容。
  ///
  /// 原型：
  /// ```css
  /// .sidebarCol{overflow:hidden;background:var(--dsw-specific-sidebar-fill)}
  /// .sb-inner{padding:14px 10px 10px;height:100%;display:flex;
  ///           flex-direction:column;overflow:auto}
  /// .rail{flex-direction:column;align-items:center;gap:8px;
  ///       padding-top:14px;height:100%;overflow:hidden}
  /// ```
  ///
  /// **折叠时不清空内容** —— 与原型的一处有意差异：
  /// 原型靠 `display:none` 硬切，折叠瞬间内容直接消失；
  /// 这里让内容留着，由 [FrameColumn] 按动画进度一起淡出/位移，
  /// 否则内容会在宽度还在收的时候就先变空白，看起来"闪一下"。
  ///
  /// 只有折叠宽度 > 0 的平台（Android/iOS 的 48px rail）才换成 rail 形态。
  Widget _buildSidebar(FrameColumns cols) {
    if (_c.sidebarCollapsed && _c.collapsedWidth > 0) {
      // 折叠但保留 rail（Android/iOS）：.rail{padding-top:14px;gap:8px}
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: widget.sidebarRail ?? const SizedBox.shrink(),
      );
    }
    // .sb-inner：padding 14/10/10，高度撑满。
    //
    // 折叠（宽度归 0）时仍然保留内容，交给 FrameColumn 淡出——
    // 这样动画全程有东西可看，不会先闪空白。
    return Padding(
      padding: FramePlatform.sidebarPadding,
      child: SizedBox.expand(child: widget.sidebar),
    );
  }
}
