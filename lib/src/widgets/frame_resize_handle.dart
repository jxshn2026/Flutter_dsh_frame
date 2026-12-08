import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../layout/frame_metrics.dart';

/// 列宽拖拽手柄。
///
/// 对应 HTML `.handle`：8px 命中区、`margin-left:-4px` 骑在列缝上。
///
/// **完全不可见**：源码注释写的就是 "No handle draws a visible pill"——
/// 手柄只负责接收拖拽与显示 resize 光标，不画任何东西。
///
/// ## 为什么自己持有拖拽基线
///
/// 拖拽需要"按下瞬间的列宽"作为基准，之后按位移增量算新宽度。
/// 若把这个基准放在父级 State 里，父级就得是 StatefulWidget 并在
/// 拖动时 setState——但父级（AppFrame）本来只负责布局，不该为拖拽持状态。
///
/// 改由手柄自己持有：按下时通过 [currentWidth] 读一次当前列宽，
/// 之后用 `base + delta` 直接调 [onResize]。父级保持无状态。
class FrameResizeHandle extends StatefulWidget {
  const FrameResizeHandle({
    super.key,
    required this.currentWidth,
    required this.onResize,
    required this.onDragStart,
    required this.onDragEnd,
    this.enabled = true,
    this.invertDelta = false,
    this.cursor = SystemMouseCursors.resizeColumn,
    this.semanticLabel,
  });

  /// 按下瞬间读取当前列宽（作为拖拽基准）。
  final double Function() currentWidth;

  /// 拖动中回调：传入本列应变成的目标宽度。
  final ValueChanged<double> onResize;

  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final bool enabled;

  /// 右栏的位移方向是反的（往左拖变宽），由调用方声明。
  final bool invertDelta;

  final MouseCursor cursor;
  final String? semanticLabel;

  @override
  State<FrameResizeHandle> createState() => _FrameResizeHandleState();
}

class _FrameResizeHandleState extends State<FrameResizeHandle> {
  bool _active = false;
  double _origin = 0;
  double _base = 0;

  void _handleStart(DragStartDetails d) {
    if (!widget.enabled) return;
    _origin = d.globalPosition.dx;
    _base = widget.currentWidth();
    _active = true;
    widget.onDragStart();
  }

  void _handleUpdate(DragUpdateDetails d) {
    if (!widget.enabled || !_active) return;
    final delta = d.globalPosition.dx - _origin;
    widget.onResize(_base + (widget.invertDelta ? -delta : delta));
  }

  void _handleEnd() {
    if (!_active) return;
    _active = false;
    widget.onDragEnd();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    return MouseRegion(
      cursor: widget.cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: _handleStart,
        onHorizontalDragUpdate: _handleUpdate,
        onHorizontalDragEnd: (_) => _handleEnd(),
        onHorizontalDragCancel: _handleEnd,
        child: Semantics(
          label: widget.semanticLabel,
          child: const SizedBox(
            width: FrameMetrics.handleHitWidth,
          ),
        ),
      ),
    );
  }
}
