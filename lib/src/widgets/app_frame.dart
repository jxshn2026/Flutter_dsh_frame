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

  /// 小于这个宽度视为"完全收起"，不再渲染内容子树。
  ///
  /// 0.5px 以上仍可能被看到（半像素抗锯齿），所以用 0.5 作为门限。
  static const double _minVisible = 0.5;

  @override
  Widget build(BuildContext context) {
    final w = width < 0 ? 0.0 : width;

    // 宽度为 0（且不处于动画中）时整列不渲染任何内容子树。
    //
    // 动画期间必须保留 child（否则收起/展开会先闪空白），所以这里只在
    // `animate == false`（拖拽中或该列恒定）时做这个短路。
    // 动画跑完后 TweenAnimationBuilder 的 builder 里 animatedWidth 会是 0，
    // 那一帧由 buildContent 内部的判断清掉内容。
    if (!animate && w <= _minVisible) return const SizedBox.shrink();

    // 裁剪层：始终按给定宽度裁，内容不会溢出去。
    //
    // [wrap] 是可选的额外包装（Opacity / Transform），用于动画中间态。
    Widget clipped(double animatedWidth, {Widget Function(Widget)? wrap}) {
      // 动画值已归 0：不渲染 child，省掉被裁成 0 宽的无用子树。
      if (animatedWidth <= _minVisible) {
        return SizedBox(
          width: animatedWidth,
          child: const SizedBox.shrink(),
        );
      }
      return SizedBox(
        width: animatedWidth,
        child: ClipRect(
          clipBehavior: Clip.hardEdge,
          child: OverflowBox(
            alignment: alignment,
            minWidth: 0,
            maxWidth: animatedWidth,
            child: wrap == null ? child : wrap(child),
          ),
        ),
      );
    }

    // 不缓动时（拖拽中）直接返回裁剪结果。
    //
    // 关键性能点：`Opacity` 和 `Transform` 各自会生成一个合成图层，
    // 拖拽时每帧重建 3 个列 × 2 个图层完全是浪费——那时 opacity 恒为 1、
    // 位移恒为 0，什么都不需要做。
    if (!animate) return clipped(w);

    return TweenAnimationBuilder<double>(
      // Tween 由 TweenAnimationBuilder 接管并 mutate，这里每次 build 新建是
      // 它的要求（只读 end 作为新目标值）。
      tween: Tween<double>(begin: w, end: w),
      duration: DswTokens.transitionSlow,
      curve: DswTokens.easeInOut,
      builder: (context, animatedWidth, _) {
        // 比例 = 当前动画宽 / 目标宽：展开时为 1、收到 0 时为 0。
        final reference = w <= _minVisible ? 1.0 : w;
        final t = (animatedWidth / reference).clamp(0.0, 1.0);

        // 完全展开且无位移 → 跳过图层，省掉常态下的合成开销。
        if (t >= 1 && slideFrom == Offset.zero) {
          return clipped(animatedWidth);
        }

        final offset = Offset(
          slideFrom.dx * (1 - t),
          slideFrom.dy * (1 - t),
        );
        return clipped(
          animatedWidth,
          wrap: (c) => Opacity(
            opacity: t,
            child: Transform.translate(offset: offset, child: c),
          ),
        );
      },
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
  FrameController get _c => widget.controller;

  // 这里**不**注册 controller 监听器。
  //
  // 调用方（`frame_demo.dart` 的 `ListenableBuilder`）已经监听同一个
  // controller 并在变化时重建整棵 AppFrame。若这里再 `addListener`
  // + `setState`，同一变化会触发**两次**重建——拖拽时每帧双倍开销。
  //
  // 拖拽基线也不放在这里：由 FrameResizeHandle 自己持有（见其文档）。

  void _startDrag() => _c.setDragging(true);
  void _endDrag() => _c.setDragging(false);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 尺寸回灌：同步写入 controller，但**不** notifyListeners。
        //
        // 早先用 addPostFrameCallback 推迟，导致窗口 resize 时每一帧都
        // "用旧列宽渲染 → 帧末回填 → 下一帧重排"，多跑一整帧。
        //
        // 现在 updateFrameWidth 在宽度未变时直接返回；变化时由它同步
        // 重算 columns。为避免 build 期间 notifyListeners 触发
        // "setState during build"，controller 里对该路径做了标记，
        // 由外层 ListenableBuilder 在下一帧自然重建（尺寸变化本身
        // 已经会让 LayoutBuilder 重新回调）。
        final measured = constraints.maxWidth.roundToDouble();
        if (measured != _c.frameWidth) {
          _c.updateFrameWidth(measured);
        }

        final animate = _c.layoutAnimation && !_c.dragging;

        return ColoredBox(
          color: DswTokens.sidebarFill,
          child: Column(
            children: <Widget>[
              Expanded(
                // AnimatedBuilder 只在 columnsNotifier.value 变化时
                // 重建这棵子树——拖拽列宽时只重绘列布局，
                // 不重建 caption / 窗口按钮 / 响应式外壳。
                child: AnimatedBuilder(
                  animation: _c.columnsNotifier,
                  builder: (context, _) {
                    final cols = _c.columns;
                    return Stack(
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
                          currentWidth: () => _c.columns.sidebar,
                          onResize: _c.setSidebarWidth,
                          onDragStart: _startDrag,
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
                          currentWidth: () => _c.columns.rightbar,
                          onResize: _c.setRightbarWidth,
                          // 右栏往左拖变宽 → 位移取反
                          invertDelta: true,
                          onDragStart: _startDrag,
                          onDragEnd: _endDrag,
                        ),
                      ),
                    ],
                  );
                },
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
        // 宽度归 0 时由 FrameColumn 内部短路，这里始终传完整 child。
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
      // 宽度归 0 时由 FrameColumn 内部短路（不渲染内容），
      // 所以这里始终传入完整 child —— 动画中间态需要它存在以完成淡出。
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
