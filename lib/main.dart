import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'src/frame_demo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final actions = await _initDesktopWindow();

  runApp(FrameDemoApp(windowActions: actions));
}

/// 初始化桌面窗口（Windows / Linux）。
///
/// 返回 null 表示当前平台不需要窗口控制（Web / Android / iOS），
/// 或初始化失败（此时应当仍能起界面，只是没有原生标题栏定制）。
Future<WindowActions?> _initDesktopWindow() async {
  if (kIsWeb) return null;
  if (!(Platform.isWindows || Platform.isLinux)) return null;

  try {
    await windowManager.ensureInitialized();

    const options = WindowOptions(
      size: Size(1180, 720),
      minimumSize: Size(360, 400),
      center: true,
      // 隐藏原生标题栏，改用 Flutter 自绘的 caption（与源码 AppFrame 一致）。
      // 三个窗口按钮由 Flutter 画，点击走 WindowActions → window_manager。
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
      skipTaskbar: false,
    );

    // waitUntilReadyToShow 在某些版本永不 resolve（窗口就永远不显示）。
    // 加超时兜底：超时就自己 show，宁可先看到窗口。
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    }).timeout(
      const Duration(seconds: 5),
      onTimeout: () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  } catch (e, st) {
    // 窗口初始化失败不应该让应用起不来：退化成默认窗口。
    debugPrint('window init failed: $e\n$st');
    return null;
  }

  // 原生标题栏已隐藏，窗口拖动必须自己实现：
  // `startDragging()` 让系统接管标题栏拖动（等价于 WM_NCLBUTTONDOWN+HTCAPTION）。
  return WindowActions(
    minimize: () => windowManager.minimize(),
    maximize: () async {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    },
    close: () => windowManager.close(),
    startDragging: () => windowManager.startDragging(),
  );
}
