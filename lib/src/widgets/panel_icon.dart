import 'package:flutter/material.dart';

/// 面板开合图标。
///
/// 原型 `dsh-layout.html` 里侧栏与右栏用的是**同一个** svg（面板框 + 左侧
/// 竖线，见 `.win-leading` 与 `.content-head .tools` 两处）。原型的问题有二：
/// 右栏按钮画的是左栏图标；两处图标也都不随开合状态变化。
///
/// 现在按需求统一为：
///
/// - **图标恒定为"打开态"**（面板框 + 分隔线），不随状态切换
/// - 两个方向共用同一套几何，只有分隔线位置镜像：
///   - [PanelSide.left]  分隔线在左（x=5.5），对应侧边栏
///   - [PanelSide.right] 分隔线在右（x=10.5），对应右侧栏
///
/// 也就是说按钮点击只切换面板，图标本身保持不动。
enum PanelSide { left, right }

/// 图标绘制尺寸。
///
/// 与三个窗口按钮的 glyph 保持一致 —— 原来折叠图标是 16、窗口按钮是 13，
/// 排在一起大小不齐。
const double panelIconSize = 13;

/// 所有标题栏图标共用的 viewBox 与可见范围。
///
/// 折叠图标和三个窗口按钮必须用**同一组**常量，否则各写一份坐标就会
/// 悄悄分叉（之前就是这样：折叠图标占 1.5..14.5，窗口图标占 3..13，
/// 同画布下窗口图标小一圈）。集中在这里，改一处两边同步。
abstract final class IconGeometry {
  /// svg 原始 viewBox 边长。
  static const double viewBox = 16;

  /// 可见范围的起点（对齐原型 svg 里的 1.5）。
  static const double inset = 1.5;

  /// 可见范围的终点（对齐原型 svg 里的 14.5）。
  static const double extent = 14.5;

  /// 可见范围边长（13 个单位）。
  static const double span = extent - inset;

  /// 中心线（8，即 viewBox 中点）。
  static const double center = viewBox / 2;

  /// viewBox 单位 → 实际像素的缩放比。
  static double scaleOf(double size) => size / viewBox;

  /// 统一的描边笔：1 个 viewBox 单位宽、纯黑。
  ///
  /// 按 (size, color) 缓存 [Paint] 实例——`paint` 每帧都调，
  /// 每次 new 一个 `Paint` 是纯浪费。
  static final Map<String, Paint> _paintCache = <String, Paint>{};

  static Paint strokePaint(double size, Color color) {
    final key = '${size}_$color';
    return _paintCache.putIfAbsent(key, () => Paint()
      ..color = color
      ..strokeWidth = 1 * scaleOf(size)
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true);
  }
}

class PanelIcon extends StatelessWidget {
  const PanelIcon({
    super.key,
    required this.side,
    this.size = panelIconSize,
    this.color,
  });

  final PanelSide side;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // 用 SizedBox 把绘制区**锁死**在 size×size。
    //
    // 只给 CustomPaint 传 `size:` 是不够的：那只是"建议尺寸"，
    // 当父级约束更大时（例如被 Center/Row 拉伸），CustomPaint 会被撑大，
    // 于是 painter 拿到的 Size 比预期大，`scaleOf(size.width)` 随之变，
    // 画出来的框就比同尺寸的其他图标大一圈——这正是图标看起来不一致的原因。
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _PanelIconPainter(
          side: side,
          color: color ?? const Color(0xFF000000),
        ),
      ),
    );
  }
}

class _PanelIconPainter extends CustomPainter {
  const _PanelIconPainter({
    required this.side,
    required this.color,
  });

  final PanelSide side;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = IconGeometry.scaleOf(size.width);
    final p = IconGeometry.strokePaint(size.width, color);

    // 面板框：占满 1.5..14.5 的可见范围（与窗口图标一致）。
    const a = IconGeometry.inset;
    const b = IconGeometry.extent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(a * s, a * s, b * s, b * s),
        Radius.circular(1 * s),
      ),
      p,
    );

    // 恒定画分隔线（"打开态"），不随开合变化。
    final x = (side == PanelSide.left ? 5.5 : 10.5) * s;
    canvas.drawLine(
      Offset(x, a * s),
      Offset(x, b * s),
      p,
    );
  }

  @override
  bool shouldRepaint(_PanelIconPainter old) =>
      old.side != side || old.color != color;
}
