import 'package:flutter/material.dart';

import '../layout/frame_controller.dart';
import '../layout/frame_metrics.dart';
import '../platform/frame_platform.dart';
import '../theme/dsw_tokens.dart';
import 'slide_panel.dart';

/// 响应式外壳：按窗口宽度在三档之间切换。
///
/// ```
/// width >= wideBreakpoint(560)   → 三列并排（原型布局，无抽屉）
/// 400 <= width < 560             → 侧栏推走 50%
/// width < tabletBreakpoint(400)  → 侧栏推走 82%
/// ```
///
/// 窄屏两档都走 [SlidePanel]（`UI = f(t)` 模型），所以档位之间切换时
/// 只是 `ratio` 变了，动画逻辑完全一致——不会出现"三列↔抽屉"的硬切换。
///
/// ## 与上一版的区别
///
/// 上一版窄屏用 `_NarrowBody`：`Stack` + `Align` + 半透明遮罩。
/// 那有三个问题：
///
/// 1. `sidebarCollapsed == false` 就展开抽屉 → 宽屏默认侧栏是开的，
///    一缩到窄屏抽屉**自动弹出**并盖住整个界面。
/// 2. 抽屉宽度用 `MediaQuery.sizeOf(context).width`（整屏宽），
///    而不是 LayoutBuilder 的约束宽——窗口模式下算错。
/// 3. 遮罩盖住内容，需要额外一次点击关闭。
///
/// 现在改为"主页面被推走"，三层固定宽度、只做 `Transform` 平移，
/// 且窄屏初始进度为 0（关闭），不会自动弹。
class FrameResponsiveShell extends StatefulWidget {
  const FrameResponsiveShell({
    super.key,
    required this.controller,
    required this.frame,
    required this.centerOnly,
    required this.sidebarOnly,
    required this.rightbarOnly,
    required this.caption,
  });

  final FrameController controller;

  /// 宽屏用的完整三列骨架。
  final Widget frame;

  /// 窄屏时被推走的主页面（只含中列，不含侧栏/右栏）。
  final Widget centerOnly;

  /// 窄屏底层左侧抽屉。
  final Widget sidebarOnly;

  /// 窄屏底层右侧抽屉。
  final Widget rightbarOnly;

  /// 顶部 caption 行（Web 才有；桌面用原生标题栏时为空白）。
  final Widget caption;

  @override
  State<FrameResponsiveShell> createState() => _FrameResponsiveShellState();
}

class _FrameResponsiveShellState extends State<FrameResponsiveShell> {
  /// 上一帧是否处于宽屏档，用于检测"宽→窄"的切换瞬间。
  bool? _wasWide;

  FrameController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = FrameMetrics.isWide(constraints.maxWidth);
        final mobile = FramePlatform.shell == FrameShell.mobile;

        // 尺寸回灌：与 AppFrame 里同样的做法——同步计算但不通知，
        // 避免 build 期间 setState。
        final measured = constraints.maxWidth.roundToDouble();
        if (measured != controller.frameWidth) {
          controller.updateFrameWidth(measured);
        }

        // 检测"首次进入窄屏"或"宽 → 窄"的切换瞬间。
        //
        // `_wasWide == null` 表示首帧：如果首帧就是窄屏，同样要把进度归 0，
        // 否则构造时侧栏默认开（progress=1）会让界面一启动就把主页面推走。
        final justBecameNarrow = _wasWide != false ? !wide : false;
        final isFirstFrame = _wasWide == null;
        _wasWide = wide;

        final Widget body;
        if (wide) {
          // 宽屏：原型三列布局。
          body = widget.frame;
        } else {
          // 窄屏：`f(t)` 抽屉。
          //
          // **从宽屏切入窄屏、或首帧就是窄屏时把进度归 0**，否则宽屏默认
          // "侧栏开"的进度会带进来，一缩窗口就自动把主页面推走——这正是
          // 上一版 `_NarrowBody` 那个 bug（`sidebarCollapsed == false`
          // 就展开抽屉）。
          //
          // 只在切换的那一帧做，不能在每帧强制归零，否则用户手动打开
          // 抽屉后一拖窗口就被关掉。
          if (justBecameNarrow || isFirstFrame) {
            // 延迟到帧末：build 里改 controller 会触发 setState during build。
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (controller.sidebarProgress > 0) {
                controller.setSidebarProgress(0);
              }
              if (controller.rightbarProgress > 0) {
                controller.setRightbarProgress(0);
              }
            });
          }

          body = SlidePanel(
            controller: controller,
            sidebar: widget.sidebarOnly,
            center: widget.centerOnly,
            rightbar: widget.rightbarOnly,
            enableGestures: true,
          );
        }

        if (mobile) {
          // 移动端没有 caption 行：SafeArea 承接状态栏。
          // 窄屏的 SlidePanel 自己处理了状态栏（topPad），
          // 所以这里只在宽屏时套 SafeArea。
          return wide ? SafeArea(bottom: true, child: body) : body;
        }

        return Column(
          children: <Widget>[
            widget.caption,
            Expanded(child: body),
          ],
        );
      },
    );
  }
}

/// 三列并排时侧栏的底色。
///
/// 抽出来是因为宽屏（[AppFrame]）和窄屏（[SlidePanel] 的底层抽屉）
/// 都要用它，避免两处各写一份 color 导致不一致。
const Color kSidebarSurface = DswTokens.sidebarFill;
