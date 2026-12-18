import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../platform/frame_platform.dart';
import '../theme/dsw_tokens.dart';
import 'panel_icon.dart';
import 'window_maximize_button.dart';

/// 顶部 caption 行。
///
/// 对应 HTML `.chrome`：
/// ```css
/// .chrome{height:32px;display:flex;align-items:center;
///         background:sidebar-fill;padding:0 12px;gap:3px;
///         -webkit-app-region:drag}
/// ```
///
/// 三端差异：
/// - **Windows / Linux**：整行是窗口拖动区，右侧画系统按钮。原生标题栏由
///   `window_manager` 隐藏，这里画的按钮走平台通道执行真实的 min/max/close。
/// - **Web**：保留 32px 顶部条，但没有窗口控制（浏览器自己管），
///   因此只有左侧折叠按钮。
/// - **Android / iOS**：不画 caption（高度 0），改用 SafeArea，
///   折叠按钮下移到内容区头部。
class FrameChrome extends StatelessWidget {
  const FrameChrome({
    super.key,
    required this.sidebarCollapsed,
    required this.onToggleSidebar,
    required this.onToggleRightbar,
    required this.rightbarOpen,
    this.onMinimize,
    this.onMaximize,
    this.onClose,
    this.onStartDrag,
    this.onDoubleTapTitleBar,
  });

  final bool sidebarCollapsed;
  final VoidCallback onToggleSidebar;
  final VoidCallback onToggleRightbar;
  final bool rightbarOpen;
  final VoidCallback? onMinimize;
  final VoidCallback? onMaximize;
  final VoidCallback? onClose;

  /// 拖动窗口。原型 `-webkit-app-region:drag` —— 整行可拖。
  ///
  /// 必须在 pointer down 时同步触发，之后由系统接管。
  /// 为 null 时不构建拖动区（Web/移动端没有窗口可拖）。
  final VoidCallback? onStartDrag;

  /// 双击标题栏最大化/还原（Windows 的常见习惯，原型没写但系统有）。
  final VoidCallback? onDoubleTapTitleBar;

  @override
  Widget build(BuildContext context) {
    if (!FramePlatform.hasCaption) return const SizedBox.shrink();

    // 原型 DOM 结构（.chrome 内，从左到右）：
    //   .win-leading { iconbtn.sb-toggle }
    //   .sp (flex:1)
    //   .winbtns { min, max, close }
    // 没有品牌标题。
    //
    // 内边距处理与原型不同，原因是原型这里抄错了：
    // `.chrome{padding:0 12px}` 会让三个窗口按钮离右边缘 12px，
    // 但真实 Windows 的 caption 按钮是**贴死右上角**的（无内边距），
    // 原型那样画出来会有一条突兀的白边。所以左侧保留 12px，
    // 右侧改为 0，让按钮组顶到窗口右缘。
    final row = Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Row(
        children: <Widget>[
          // .win-leading{margin-right:6px}
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _SidebarToggle(
              collapsed: sidebarCollapsed,
              onTap: onToggleSidebar,
            ),
          ),
          // .sp{flex:1}
          const Spacer(),
          if (FramePlatform.drawsWindowButtons) ..._windowCaptionButtons(),
        ],
      ),
    );

    // `.chrome{-webkit-app-region:drag}` —— 整行可拖动窗口。
    //
    // 但 `.chrome > *{-webkit-app-region:no-drag}`：里面的按钮必须能正常
    // 响应点击，不能被拖动区吞掉。做法是把拖动区放在**底层**（Stack 第一个
    // 子项），按钮行叠在它上面——上层按钮先收到事件并消费，
    // 空白处的事件落到底层拖动区。
    //
    // 注意：不能用 GestureDetector 的 onPanStart —— 手势识别器要等
    // 超过 touch slop 才触发，窗口拖动需要按下即响应（对应
    // WM_NCLBUTTONDOWN + HTCAPTION）。所以用 Listener + pointer down。
    return SizedBox(
      height: FramePlatform.captionHeight,
      child: ColoredBox(
        color: DswTokens.sidebarFill,
        child: Stack(
          children: <Widget>[
            // 底层：拖动区
            if (onStartDrag != null)
              Positioned.fill(
                child: _WindowDragArea(
                  onStartDrag: onStartDrag!,
                  onDoubleTap: onDoubleTapTitleBar,
                ),
              ),
            // 上层：控件行（按钮自己消费点击，空白处透传到底层）
            Positioned.fill(child: row),
          ],
        ),
      ),
    );
  }

  /// 三个窗口按钮。
  ///
  /// 直接用 `window_manager` 自带的 [WindowCaptionButton]：它的图标是
  /// Windows 11 的**填充路径**（不是描边），坐标、悬停色、按下色、
  /// 关闭按钮的 #C42B1C 悬停红都取自系统真值；尺寸也是官方的
  /// `minWidth:46, minHeight:32`。
  ///
  /// 最大化按钮用 [WindowMaximizeButton] 而非官方示例的 `FutureBuilder`：
  /// 后者每次父级重建都会重新发一次 `isMaximized()` 平台调用，拖拽列宽时
  /// 整棵 caption 每帧重建 = 每秒 60 次 IPC。[WindowMaximizeButton] 只在
  /// 初始化查一次，之后靠窗口事件推送更新。
  List<Widget> _windowCaptionButtons() {
    return <Widget>[
      WindowCaptionButton.minimize(
        onPressed: onMinimize,
      ),
      WindowMaximizeButton(
        onMaximize: onMaximize,
      ),
      WindowCaptionButton.close(
        onPressed: onClose,
      ),
    ];
  }
}

/// 窗口拖动区 + 双击最大化。
///
/// 采用 `window_manager` 官方 `DragToMoveArea` 的做法：
/// ```dart
/// GestureDetector(
///   behavior: HitTestBehavior.translucent,
///   onPanStart: (_) => windowManager.startDragging(),
///   onDoubleTap: () async {
///     final isMax = await windowManager.isMaximized();
///     isMax ? windowManager.unmaximize() : windowManager.maximize();
///   },
/// )
/// ```
///
/// ## 为什么不用 Listener + pointerDown
///
/// 早先试过"按下就 `startDragging()`"，结果双击永远失效：
/// `startDragging()` 会进入系统 modal 拖动循环，第一次 pointer down 就把
/// 指针交给系统，第二次点击根本送不到 Flutter。
///
/// 也试过自己用 Timer 做延迟状态机，但那样既拖慢了拖动起步，又要和
/// 双击计时抢时间。`GestureDetector` 把这两件事交给手势竞技场处理，
/// tap 序列与 pan 互斥判定，天然不会互相干扰——官方实现就是这么做的。
///
/// 注意 `onPanStart` 需要移动超过 touch slop 才触发，这是可接受的：
/// 系统拖动本身也要等指针开始移动才有意义。
class _WindowDragArea extends StatelessWidget {
  const _WindowDragArea({
    required this.onStartDrag,
    this.onDoubleTap,
  });

  final VoidCallback onStartDrag;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final onDoubleTap = this.onDoubleTap;
    return GestureDetector(
      // translucent：空白处也要能接到事件（caption 里没有别的命中目标）
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => onStartDrag(),
      onDoubleTap: onDoubleTap == null ? null : () => onDoubleTap(),
      child: const SizedBox.expand(),
    );
  }
}

/// 侧栏折叠按钮。
///
/// 图标恒定"打开态"（分隔线在左），点击只切换面板，图标不动。
class _SidebarToggle extends StatelessWidget {
  const _SidebarToggle({required this.collapsed, required this.onTap});

  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _IconSquareButton(
      semanticLabel: collapsed ? '展开侧边栏' : '收起侧边栏',
      tooltip: collapsed ? '展开侧边栏' : '收起侧边栏',
      onTap: onTap,
      icon: const PanelIcon(side: PanelSide.left),
    );
  }
}

/// 28px 方形图标按钮，对应源码 `hlc.css .iconButton`。
class _IconSquareButton extends StatefulWidget {
  const _IconSquareButton({
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
    this.tooltip,
  });

  final Widget icon;
  final VoidCallback onTap;
  final String semanticLabel;
  final String? tooltip;

  @override
  State<_IconSquareButton> createState() => _IconSquareButtonState();
}

class _IconSquareButtonState extends State<_IconSquareButton> {
  // 用 ValueNotifier 而非 setState：hover 只改背景色，
  // 不需要重建按钮子树（PanelIcon / CustomPaint）。
  final ValueNotifier<bool> _hover = ValueNotifier(false);

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = Semantics(
      button: true,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _hover.value = true,
        onExit: (_) => _hover.value = false,
        child: GestureDetector(
          onTap: widget.onTap,
          // 只包背景色这一层：hover 变化不重建 PanelIcon 子树。
          child: ValueListenableBuilder<bool>(
            valueListenable: _hover,
            builder: (context, hovering, _) {
              return Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: hovering
                      ? DswTokens.interactiveBgHover
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(DswTokens.radiusSm),
                ),
                alignment: Alignment.center,
                child: widget.icon,
              );
            },
          ),
        ),
      ),
    );
    if (widget.tooltip == null) return child;
    return Tooltip(
      message: widget.tooltip!,
      waitDuration: const Duration(milliseconds: 600),
      child: child,
    );
  }
}

/// 内容区头部，对应原型：
/// ```css
/// .content-head{height:52px;flex:none;border-bottom:0.5px solid border-l3;
///               display:flex;align-items:center;gap:12px;padding:0 22px}
/// .content-head .tools{margin-left:auto;display:flex;gap:8px}
/// ```
///
/// 原型里没有标题文案，只有一个 `.tools`（右栏切换按钮）靠 `margin-left:auto`
/// 推到最右。`title` 参数保留是给移动端用的，桌面端不传。
class FrameContentHead extends StatelessWidget {
  const FrameContentHead({
    super.key,
    this.title,
    this.tools = const <Widget>[],
    this.leading,
  });

  final String? title;
  final List<Widget> tools;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: const BoxDecoration(
        // border-bottom:0.5px solid var(--dsw-alias-border-l3)
        border: Border(
          bottom: BorderSide(color: DswTokens.borderL3, width: 0.5),
        ),
      ),
      padding: FramePlatform.contentHeadPadding,
      child: Row(
        children: <Widget>[
          // .content-head{gap:12px}
          if (leading != null) ...<Widget>[leading!, const SizedBox(width: 12)],
          if (title != null)
            Text(
              title!,
              style: DswTokens.baseText.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          const Spacer(),
          // .tools{margin-left:auto;gap:8px}
          for (var i = 0; i < tools.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 8),
            tools[i],
          ],
        ],
      ),
    );
  }
}

/// 内容区状态行，对应原型 `.content-status`：
/// ```css
/// .content-status{height:26px;flex:none;display:flex;align-items:center;
///                 gap:16px;padding:0 16px;font-size:11px;
///                 color:var(--dsw-alias-label-tertiary);position:relative}
/// ```
///
/// 原型里这一行**内容为空**。早先我在这里塞了
/// `frame x / center y / sidebar z / rightbar w` 的调试文本，
/// 原型没有，属于凭空添加——已移除。
class FrameContentStatus extends StatelessWidget {
  const FrameContentStatus({
    super.key,
    this.items = const <String>[],
    this.gap = 16,
  });

  /// 底栏/状态行通用：默认空列表 = 与原型一致的空行。
  final List<String> items;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      child: items.isEmpty
          ? null
          : Row(
              children: <Widget>[
                for (var i = 0; i < items.length; i++) ...<Widget>[
                  if (i > 0) SizedBox(width: gap),
                  Flexible(
                    child: Text(
                      items[i],
                      style: DswTokens.captionText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// 底栏 `shell.bottom`，默认不占位。
///
/// HTML 原版把 `height:0;min-height:0` 内联写死，而这行是 `auto` +
/// `overflow:auto`——内容一填进去就被压成一条缝去滚动，撑不开行。
/// 这里用「要不要渲染」表达空，不是用 0 高。
class FrameBottomBar extends StatelessWidget {
  const FrameBottomBar({
    super.key,
    required this.items,
    this.height = 28,
  });

  final List<String> items;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      color: DswTokens.bgBase,
      child: Row(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 16),
            Flexible(
              child: Text(
                items[i],
                style: DswTokens.captionText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
