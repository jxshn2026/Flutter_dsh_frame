import 'package:dsh_frame/src/frame_demo.dart';
import 'package:dsh_frame/src/layout/frame_controller.dart';
import 'package:dsh_frame/src/widgets/app_frame.dart';
import 'package:dsh_frame/src/widgets/frame_chrome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 验证 caption 的"可拖动区"行为。
///
/// 原型 `-webkit-app-region:drag` + `.chrome > *{-webkit-app-region:no-drag}`：
/// 整行可拖，但里面的按钮必须能正常点击，不能被拖动区吞掉。
void main() {
  FrameController controllerOf(WidgetTester tester) =>
      // ignore: avoid_dynamic_calls
      (tester.state(find.byType(AppFrame)) as dynamic).widget.controller
          as FrameController;

  /// 用一个假的 WindowActions 记录调用，避免依赖真实窗口。
  late List<String> calls;

  Future<void> boot(WidgetTester tester) async {
    calls = <String>[];
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1180, 720);
    await tester.pumpWidget(
      FrameDemoApp(
        windowActions: WindowActions(
          minimize: () => calls.add('minimize'),
          maximize: () => calls.add('maximize'),
          close: () => calls.add('close'),
          startDragging: () => calls.add('drag'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void shutdown(WidgetTester tester) {
    debugDefaultTargetPlatformOverride = null;
    tester.view.reset();
  }

  /// caption 区域。
  Rect captionRect(WidgetTester tester) =>
      tester.getRect(find.byType(FrameChrome));

  testWidgets('在 caption 空白处拖动 → 触发窗口拖动', (tester) async {
    await boot(tester);
    final cap = captionRect(tester);

    // 空白处拖一下。
    // 注意不能用 tapAt：拖动区用的是 GestureDetector 的 onPanStart
    // （官方 DragToMoveArea 的做法），单点不会触发 pan。
    await tester.dragFrom(cap.center, const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(calls, contains('drag'), reason: 'caption 空白处应触发 startDragging');
    shutdown(tester);
  });

  testWidgets('点折叠按钮 → 折叠侧栏，且不触发拖动', (tester) async {
    await boot(tester);
    calls.clear();

    await tester.tap(find.byTooltip('收起侧边栏'));
    await tester.pumpAndSettle();

    expect(controllerOf(tester).sidebarCollapsed, isTrue);
    expect(calls, isNot(contains('drag')),
        reason: '按钮要吃掉事件，不能漏到拖动区');
    shutdown(tester);
  });

  testWidgets('点窗口按钮 → 各自回调，不触发拖动', (tester) async {
    await boot(tester);
    calls.clear();

    // window_manager 的 WindowCaptionButton 没有暴露 semantics label，
    // 按类型 + 顺序定位：三个按钮依次是 minimize / maximize / close。
    final captionButtons = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'WindowCaptionButton',
    );
    expect(captionButtons, findsNWidgets(3));

    await tester.tap(captionButtons.at(0)); // minimize
    await tester.pumpAndSettle();
    expect(calls, contains('minimize'));

    calls.clear();
    await tester.tap(captionButtons.at(2)); // close
    await tester.pumpAndSettle();
    expect(calls, contains('close'));

    expect(calls, isNot(contains('drag')));
    shutdown(tester);
  });

  testWidgets('双击 caption 空白处 → 最大化/还原', (tester) async {
    await boot(tester);
    calls.clear();
    final cap = captionRect(tester);

    // 快速两次按下（间隔小于 400ms）
    await tester.tapAt(cap.center);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(cap.center);
    await tester.pumpAndSettle();

    expect(calls, contains('maximize'), reason: '双击应触发最大化');
    shutdown(tester);
  });
}
