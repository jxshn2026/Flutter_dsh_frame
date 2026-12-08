import 'dart:async';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../platform/frame_platform.dart';

/// 窗口最大化/还原按钮。
///
/// 为什么单独抽一个 StatefulWidget：
///
/// 官方示例用 `FutureBuilder(windowManager.isMaximized())` 决定画哪个图标，
/// 但那有个致命问题——**每次父级重建都会重新发起一次平台通道调用**。
/// 拖拽列宽时整棵 caption 每帧重建，等于每秒 60 次 IPC。
///
/// 这里改为：
/// - 只在 initState 查一次
/// - 之后订阅 `WindowListener` 的 `onWindowMaximize` / `onWindowUnmaximize`
///   更新本地状态，**零轮询**
class WindowMaximizeButton extends StatefulWidget {
  const WindowMaximizeButton({
    super.key,
    required this.onMaximize,
    this.brightness,
  });

  /// 点击回调。最大化与还原都走它（由调用方判断当前状态）。
  final VoidCallback? onMaximize;
  final Brightness? brightness;

  @override
  State<WindowMaximizeButton> createState() => _WindowMaximizeButtonState();
}

class _WindowMaximizeButtonState extends State<WindowMaximizeButton>
    with WindowListener {
  bool _isMaximized = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    if (!FramePlatform.hasRealWindow) return;

    windowManager.addListener(this);
    // 初值只查一次。
    unawaited(
      windowManager.isMaximized().then((value) {
        if (_disposed || !mounted) return;
        if (value != _isMaximized) setState(() => _isMaximized = value);
      }).catchError((Object e) {
        // 平台通道异常不应影响界面，保持"未最大化"。
        debugPrint('isMaximized failed: $e');
      }),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    if (FramePlatform.hasRealWindow) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() {
    if (mounted && !_isMaximized) setState(() => _isMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted && _isMaximized) setState(() => _isMaximized = false);
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onMaximize;
    if (_isMaximized) {
      return WindowCaptionButton.unmaximize(
        brightness: widget.brightness,
        onPressed: onPressed,
      );
    }
    return WindowCaptionButton.maximize(
      brightness: widget.brightness,
      onPressed: onPressed,
    );
  }
}
