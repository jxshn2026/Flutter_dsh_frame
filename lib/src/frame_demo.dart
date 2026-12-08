import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'layout/frame_controller.dart';
import 'platform/frame_platform.dart';
import 'theme/dsw_tokens.dart';
import 'widgets/app_frame.dart';
import 'widgets/frame_chrome.dart';
import 'widgets/frame_responsive.dart';
import 'widgets/panel_icon.dart';

/// DSH AppFrame 布局的可运行壳。三列留空，与 HTML 原型一致。
class FrameDemoApp extends StatefulWidget {
  const FrameDemoApp({
    super.key,
    this.windowActions,
  });

  /// 桌面端的窗口按钮回调（由 main.dart 注入 window_manager 实现）。
  final WindowActions? windowActions;

  @override
  State<FrameDemoApp> createState() => _FrameDemoAppState();
}

/// 窗口操作的抽象，避免 UI 层直接依赖 window_manager（Web/移动端没有）。
class WindowActions {
  const WindowActions({
    required this.minimize,
    required this.maximize,
    required this.close,
    this.startDragging,
  });

  final VoidCallback minimize;
  final VoidCallback maximize;
  final VoidCallback close;

  /// 开始拖动窗口。
  ///
  /// 必须在 pointer **down** 时同步调用（Windows 的
  /// `WM_NCLBUTTONDOWN + HTCAPTION` 语义），之后由系统接管拖动，
  /// Flutter 侧的 pointer 事件不再参与。
  ///
  /// 为 null 表示当前平台不支持（Web/移动端），此时不构建拖动区。
  final VoidCallback? startDragging;
}

class _FrameDemoAppState extends State<FrameDemoApp> {
  late final FrameController _controller = FrameController(
    collapsedWidth: FramePlatform.collapsedSidebarWidth,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mobile = FramePlatform.shell == FrameShell.mobile;

    return MaterialApp(
      title: 'DSH AppFrame',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: null,
        fontFamilyFallback: DswTokens.fontFallback,
        scaffoldBackgroundColor: DswTokens.bgBase,
        colorScheme: ColorScheme.fromSeed(
          seedColor: DswTokens.brandPrimary,
          brightness: Brightness.light,
        ),
        textTheme: Typography.blackMountainView.apply(
          bodyColor: DswTokens.labelPrimary,
          displayColor: DswTokens.labelPrimary,
          fontFamilyFallback: DswTokens.fontFallback,
        ),
      ),
      home: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          // Ctrl/Cmd+B 是编辑器里通用的侧栏开关。
          const SingleActivator(LogicalKeyboardKey.keyB, control: true):
              _controller.toggleSidebar,
          const SingleActivator(LogicalKeyboardKey.keyB, meta: true):
              _controller.toggleSidebar,
          const SingleActivator(LogicalKeyboardKey.keyB, control: true, shift: true):
              _controller.toggleRightbar,
          const SingleActivator(LogicalKeyboardKey.keyB, meta: true, shift: true):
              _controller.toggleRightbar,
        },
        child: Focus(
          autofocus: true,
          child: ListenableBuilder(
            // 必须包住 caption 和 frame **两者**。
            //
            // 之前只有 frame 包了 ListenableBuilder，caption 在外面：
            // 状态行（在 frame 里）会跟着更新，但 caption 上的侧栏图标
            // 不重建 —— 折叠后图标仍是"线在"的状态，与面板实际状态脱节。
            listenable: _controller,
            builder: (context, _) {
              final centerBody = _CenterBody(
                controller: _controller,
                mobile: mobile,
              );
              return Scaffold(
                body: FrameResponsiveShell(
                  controller: _controller,
                  caption: FrameChrome(
                    sidebarCollapsed: _controller.sidebarCollapsed,
                    rightbarOpen: _controller.rightbarOpen,
                    onToggleSidebar: _controller.toggleSidebar,
                    onToggleRightbar: _controller.toggleRightbar,
                    onMinimize: widget.windowActions?.minimize,
                    onMaximize: widget.windowActions?.maximize,
                    onClose: widget.windowActions?.close,
                    // 原生标题栏已隐藏 → caption 必须能拖动窗口
                    onStartDrag: widget.windowActions?.startDragging,
                    onDoubleTapTitleBar: widget.windowActions?.maximize,
                  ),
                  // 宽屏：三列并排
                  frame: AppFrame(
                    controller: _controller,
                    sidebar: _SidebarBody(controller: _controller),
                    sidebarRail: _SidebarRail(controller: _controller),
                    rightbar: const _RightbarBody(),
                    center: centerBody,
                  ),
                  // 窄屏：被推走的主页面（只含中列）
                  centerOnly: centerBody,
                  // 窄屏：底层左侧抽屉
                  sidebarOnly: _SidebarBody(controller: _controller),
                  // 窄屏：底层右侧抽屉
                  rightbarOnly: const _RightbarBody(),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 侧栏内容。
///
/// HTML 原型里这里是空的（`.sb-inner` 内无任何子元素），所以侧栏那一片
/// 看起来像一整块空白灰柱。Flutter 侧保留这个"留空"语义，避免被当成
class _SidebarBody extends StatelessWidget {
  const _SidebarBody({required this.controller});

  final FrameController controller;

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand();
  }
}

class _SidebarRail extends StatelessWidget {
  const _SidebarRail({required this.controller});

  final FrameController controller;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: IconButton(
        icon: const Icon(
          Icons.keyboard_arrow_right,
          size: 18,
          color: Color(0xFF000000),
        ),
        tooltip: '展开侧边栏',
        onPressed: controller.toggleSidebar,
      ),
    );
  }
}

class _RightbarBody extends StatelessWidget {
  const _RightbarBody();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.expand();
  }
}

/// 中列：头部 + 空内容 + 状态行。
class _CenterBody extends StatelessWidget {
  const _CenterBody({required this.controller, required this.mobile});

  final FrameController controller;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final cols = controller.columns;

    // 对齐原型 DOM：
    //   .centerCol > .mainPanel
    //     ├ .content-head   （52px，下边框 0.5px）
    //     ├ .content-body
    //     └ .content-status （26px，内容为空）
    return Column(
      children: <Widget>[
        FrameContentHead(
          leading: mobile ? _MobileLeading(controller: controller) : null,
          tools: <Widget>[
            _HeadIconButton(
              // 与侧栏共用 PanelIcon 族，只是分隔线镜像到右侧。
              // 图标恒定"打开态"，点击只切换面板，图标不动。颜色走默认纯黑。
              icon: const PanelIcon(side: PanelSide.right),
              tooltip: cols.rightbarVisible ? '收起右侧栏' : '展开右侧栏',
              onTap: controller.toggleRightbar,
            ),
          ],
        ),
        const Expanded(child: SizedBox.expand()),
        const FrameContentStatus(),
      ],
    );
  }
}

class _MobileLeading extends StatelessWidget {
  const _MobileLeading({required this.controller});

  final FrameController controller;

  @override
  Widget build(BuildContext context) {
    return _HeadIconButton(
      icon: const Icon(
        Icons.menu,
        size: 16,
        // 图标统一纯黑
        color: Color(0xFF000000),
      ),
      tooltip: '侧边栏',
      onTap: controller.toggleSidebar,
    );
  }
}

class _HeadIconButton extends StatelessWidget {
  const _HeadIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  /// 直接收 Widget，这样自绘的 [PanelIcon] 和 Material 图标都能用。
  final Widget icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DswTokens.radiusSm),
        child: SizedBox(
          width: 28,
          height: 28,
          child: Center(child: icon),
        ),
      ),
    );
  }
}
