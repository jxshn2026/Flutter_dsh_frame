import 'package:flutter/material.dart';

import '../layout/frame_controller.dart';
import '../layout/frame_metrics.dart';
import '../platform/frame_platform.dart';
import '../theme/dsw_tokens.dart';

/// 窄屏适配。
///
/// 源码是纯桌面的：`columns.ts` 里只有三列并排一种形态，没有抽屉。
/// 三端移植必须补上窄屏，否则手机与窄窗口会把中列挤到 `CENTER_MIN` 以下
/// 而无法阅读。
///
/// 规则：
/// - 宽度 >= [FrameMetrics.narrowBreakpoint]（664px）→ 三列并排，行为与原型一致
/// - 宽度 <  该阈值 → 侧栏/右栏改为遮罩抽屉，中列独占全宽
///
/// 阈值取 `CENTER_MIN + SIDEBAR_MIN`：低于它就放不下"中列最小宽 + 侧栏"，
/// 也就没有并排的意义。
class FrameResponsiveShell extends StatelessWidget {
  const FrameResponsiveShell({
    super.key,
    required this.controller,
    required this.frame,
    required this.centerOnly,
    required this.caption,
    required this.sidebarDrawer,
    this.rightbarDrawer,
  });

  final FrameController controller;

  /// 宽屏用的完整三列骨架。
  final Widget frame;

  /// 窄屏用的中列内容（只含中列，不含侧栏/右栏）。
  final Widget centerOnly;

  final Widget caption;
  final Widget sidebarDrawer;
  final Widget? rightbarDrawer;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= FrameMetrics.narrowBreakpoint;
        final mobile = FramePlatform.shell == FrameShell.mobile;

        // 宽屏：原型布局原样（三列并排）。
        // 窄屏：中列独占 + 两个抽屉。
        //
        // 窄屏分支**不能**把 `frame`（整棵三列 AppFrame）塞进中列——
        // 那会在抽屉里再渲染一遍侧栏/右栏，导致同一份内容出现两次、
        // 布局彻底错乱。所以这里用专门的 [centerOnly]。
        final body = wide
            ? frame
            : _NarrowBody(
                controller: controller,
                sidebar: sidebarDrawer,
                rightbar: rightbarDrawer,
                centerOnly: centerOnly,
                mobile: mobile,
              );

        if (mobile) {
          // 移动端没有 caption 行：SafeArea 承接状态栏，
          // 折叠/右栏按钮下移到内容头部（见 ContentScreen）。
          return SafeArea(bottom: true, child: body);
        }

        return Column(
          children: <Widget>[
            caption,
            Expanded(child: body),
          ],
        );
      },
    );
  }
}

/// 窄屏：中列全宽 + 两个抽屉。
class _NarrowBody extends StatelessWidget {
  const _NarrowBody({
    required this.controller,
    required this.sidebar,
    required this.rightbar,
    required this.centerOnly,
    required this.mobile,
  });

  final FrameController controller;
  final Widget sidebar;
  final Widget? rightbar;
  /// 窄屏时给中列用的内容。
  ///
  /// 必须是**只含中列内容**的 widget，不能是整棵 [AppFrame]——后者会把
  /// 侧栏/右栏也一起渲染进来，与抽屉重复（同一份 UI 出现两次）。
  final Widget centerOnly;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.sizeOf(context).width * 0.86)
        .clamp(240.0, FrameMetrics.sidebarMax);

    return Stack(
      children: <Widget>[
        Positioned.fill(child: centerOnly),

        // 侧栏抽屉
        if (controller.sidebarCollapsed == false)
          Positioned.fill(
            child: _DrawerScrim(
              onTap: () => controller.setSidebarCollapsed(true),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: w,
                  child: Material(
                    color: DswTokens.sidebarFill,
                    elevation: 8,
                    child: sidebar,
                  ),
                ),
              ),
            ),
          ),

        // 右栏抽屉
        if (controller.rightbarOpen && rightbar != null)
          Positioned.fill(
            child: _DrawerScrim(
              onTap: () => controller.setRightbarOpen(false),
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: w,
                  child: Material(
                    color: DswTokens.bgBase,
                    elevation: 8,
                    child: rightbar,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DrawerScrim extends StatelessWidget {
  const _DrawerScrim({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: const ColoredBox(color: Color(0x33000000)),
          ),
        ),
        child,
      ],
    );
  }
}
