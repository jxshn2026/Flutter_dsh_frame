import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../layout/frame_metrics.dart';

/// 列宽拖拽手柄。
///
/// 对应 HTML `.handle`：8px 命中区、`margin-left:-4px` 骑在列缝上。
///
/// **完全不可见**：源码注释写的是 "No handle draws a visible pill"——
/// 手柄只负责接收拖拽与显示 resize 光标，不画任何东西。
///
/// 早先 hover / 拖动时会画一条 1px 提示线，但那条线会跟着鼠标在列缝上
/// 闪烁，视觉上很吵，而且列宽变化本身就是最好的反馈。现已彻底移除，
/// 只保留光标变化（`resizeColumn`）作为可交互提示。
class FrameResizeHandle extends StatefulWidget {
  const FrameResizeHandle({
    super.key,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    this.cursor = SystemMouseCursors.resizeColumn,
    this.enabled = true,
    this.semanticLabel,
  });

  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final VoidCallback onDragEnd;
  final MouseCursor cursor;
  final bool enabled;
  final String? semanticLabel;

  @override
  State<FrameResizeHandle> createState() => _FrameResizeHandleState();
}

class _FrameResizeHandleState extends State<FrameResizeHandle> {
  bool _active = false;
  double _origin = 0;

  void _handleStart(DragStartDetails d) {
    if (!widget.enabled) return;
    _origin = d.globalPosition.dx;
    _active = true;
    widget.onDragStart();
  }

  void _handleUpdate(DragUpdateDetails d) {
    if (!widget.enabled || !_active) return;
    widget.onDragUpdate(d.globalPosition.dx - _origin);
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
