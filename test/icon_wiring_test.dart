import 'package:dsh_frame/src/frame_demo.dart';
import 'package:dsh_frame/src/layout/frame_controller.dart';
import 'package:dsh_frame/src/widgets/app_frame.dart';
import 'package:dsh_frame/src/widgets/panel_icon.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 两侧折叠按钮的图标与状态关系。
///
/// 需求：图标**只保留打开态**，点击后切换面板但图标不变。
void main() {
  FrameController controllerOf(WidgetTester tester) =>
      // ignore: avoid_dynamic_calls
      (tester.state(find.byType(AppFrame)) as dynamic).widget.controller
          as FrameController;

  Future<void> boot(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1264, 805);
    await tester.pumpWidget(const FrameDemoApp());
    await tester.pumpAndSettle();
  }

  void shutdown(WidgetTester tester) {
    debugDefaultTargetPlatformOverride = null;
    tester.view.reset();
  }

  List<PanelSide> sides(WidgetTester tester) => tester
      .widgetList<PanelIcon>(find.byType(PanelIcon))
      .map((w) => w.side)
      .toList();

  testWidgets('两侧按钮都用 PanelIcon，且方向相反', (tester) async {
    await boot(tester);
    expect(
      sides(tester).toSet(),
      <PanelSide>{PanelSide.left, PanelSide.right},
    );
    // 不再使用 Material 箭头
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    shutdown(tester);
  });

  testWidgets('图标尺寸统一为 13（与三个窗口按钮一致）', (tester) async {
    await boot(tester);
    final icons = tester.widgetList<PanelIcon>(find.byType(PanelIcon));
    expect(icons, isNotEmpty);
    for (final icon in icons) {
      expect(icon.size, panelIconSize);
    }
    expect(panelIconSize, 13);
    shutdown(tester);
  });

  testWidgets('折叠侧栏后图标不变（仍是打开态）', (tester) async {
    await boot(tester);
    final before = sides(tester);

    await tester.tap(find.byTooltip('收起侧边栏'));
    await tester.pumpAndSettle();

    expect(controllerOf(tester).sidebarCollapsed, isTrue);
    // 图标完全不变：PanelIcon 已没有 open 状态，构造上就不随状态变
    expect(sides(tester), before);
    // tooltip 仍应随状态翻转，方便读屏
    expect(find.byTooltip('展开侧边栏'), findsOneWidget);
    shutdown(tester);
  });

  testWidgets('开合右栏后图标不变', (tester) async {
    await boot(tester);
    final before = sides(tester);

    await tester.tap(find.byTooltip('展开右侧栏'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).rightbarOpen, isTrue);
    expect(sides(tester), before);

    await tester.tap(find.byTooltip('收起右侧栏'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).rightbarOpen, isFalse);
    expect(sides(tester), before);
    shutdown(tester);
  });
}
