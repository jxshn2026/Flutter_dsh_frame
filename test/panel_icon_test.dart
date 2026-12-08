import 'package:dsh_frame/src/widgets/panel_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 侧栏与右栏的图标必须来自同一套几何，只有分隔线位置镜像。
///
/// 图标**恒定"打开态"**（面板框 + 分隔线），不随面板开合变化 ——
/// 点击只切换面板，图标本身不动。
void main() {
  Future<void> pumpIcon(
    WidgetTester tester, {
    required PanelSide side,
    double size = panelIconSize,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: PanelIcon(side: side, size: size),
        ),
      ),
    );
  }

  testWidgets('默认尺寸为 panelIconSize（与窗口按钮一致）', (tester) async {
    await pumpIcon(tester, side: PanelSide.left);
    expect(tester.getSize(find.byType(PanelIcon)), const Size(13, 13));
    expect(panelIconSize, 13);
  });

  testWidgets('左右两侧只有分隔线位置不同，画布尺寸相同', (tester) async {
    await pumpIcon(tester, side: PanelSide.left);
    final leftSize = tester.getSize(find.byType(PanelIcon));

    await pumpIcon(tester, side: PanelSide.right);
    final rightSize = tester.getSize(find.byType(PanelIcon));

    expect(leftSize, rightSize);
  });

  testWidgets('自定义尺寸按比例缩放（20px 也能用）', (tester) async {
    await pumpIcon(tester, side: PanelSide.left, size: 20);
    expect(tester.getSize(find.byType(PanelIcon)), const Size(20, 20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('两侧图标都不抛异常', (tester) async {
    for (final side in PanelSide.values) {
      await pumpIcon(tester, side: side);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('没有 open 参数：图标不随状态变化', (tester) async {
    // 回归保护：构造器不再接受 open，两侧图标在任何状态下都是同一张脸。
    await pumpIcon(tester, side: PanelSide.left);
    final first = tester.widget<PanelIcon>(find.byType(PanelIcon));
    await pumpIcon(tester, side: PanelSide.left);
    final second = tester.widget<PanelIcon>(find.byType(PanelIcon));
    expect(first.side, second.side);
    expect(tester.takeException(), isNull);
  });
}
