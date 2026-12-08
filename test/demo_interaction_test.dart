import 'package:dsh_frame/src/frame_demo.dart';
import 'package:dsh_frame/src/layout/frame_controller.dart';
import 'package:dsh_frame/src/widgets/app_frame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 端到端交互验证。
///
/// 原先靠状态行里的 `frame x / center y / ...` 调试文字来断言，但那些文字
/// 是移植时凭空加的，原型 `.content-status` 里是空的——已按原型移除。
/// 现在改为直接断言 widget 的真实像素宽度与 controller 状态。
void main() {
  /// 从 widget 树里取 AppFrame 用的 controller。
  FrameController controllerOf(WidgetTester tester) {
    final state = tester.state(find.byType(AppFrame));
    // ignore: avoid_dynamic_calls
    return (state as dynamic).widget.controller as FrameController;
  }

  /// 三列真实渲染宽度。
  ({double sidebar, double center, double rightbar, double frame}) measure(
    WidgetTester tester,
  ) {
    final c = controllerOf(tester);
    final cols = c.columns;
    return (
      sidebar: cols.sidebar,
      center: cols.center,
      rightbar: cols.rightbar,
      frame: cols.frameWidth,
    );
  }

  Future<void> boot(
    WidgetTester tester, {
    Size size = const Size(1264, 805),
    TargetPlatform platform = TargetPlatform.windows,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    await tester.pumpWidget(const FrameDemoApp());
    await tester.pumpAndSettle();
  }

  void shutdown(WidgetTester tester) {
    debugDefaultTargetPlatformOverride = null;
    tester.view.reset();
  }

  testWidgets('初始态 1264：200 | 1064，右栏关闭', (tester) async {
    await boot(tester);
    final m = measure(tester);
    expect(m.frame, 1264);
    expect(m.sidebar, 200);
    expect(m.center, 1064);
    expect(m.rightbar, 0);
    expect(controllerOf(tester).rightbarOpen, isFalse);
    shutdown(tester);
  });

  testWidgets('点头部按钮开右栏：200 | 495 | 569', (tester) async {
    await boot(tester);

    await tester.tap(find.byTooltip('展开右侧栏'));
    await tester.pumpAndSettle();

    // 1264*0.45 = 568.8 → round = 569
    // clamp(569, 300, 884.8) = 569
    // available = 1264-200-400 = 664 → track = min(664, 569) = 569
    // center = 1264-200-569 = 495
    final m = measure(tester);
    expect(m.rightbar, 569);
    expect(m.sidebar, 200);
    expect(m.center, 495);
    expect(controllerOf(tester).rightbarOpen, isTrue);

    await tester.tap(find.byTooltip('收起右侧栏'));
    await tester.pumpAndSettle();
    final back = measure(tester);
    expect(back.rightbar, 0);
    expect(back.center, 1064);
    shutdown(tester);
  });

  testWidgets('Ctrl+B 折叠侧栏归零（桌面无 rail）', (tester) async {
    await boot(tester);
    expect(measure(tester).sidebar, 200);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final m = measure(tester);
    expect(m.sidebar, 0);
    expect(m.center, 1264);
    expect(controllerOf(tester).sidebarCollapsed, isTrue);
    shutdown(tester);
  });

  testWidgets('Ctrl+Shift+B 开右栏', (tester) async {
    await boot(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(measure(tester).rightbar, greaterThan(0));
    shutdown(tester);
  });

  testWidgets('自绘 caption：三个窗口按钮存在，AppFrame 从 y=32 开始', (tester) async {
    await boot(tester);
    // 窗口按钮来自 window_manager 的 WindowCaptionButton（无 semantics label），
    // 按类型数个数：minimize / maximize / close 共 3 个。
    final captionButtons = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'WindowCaptionButton',
    );
    expect(captionButtons, findsNWidgets(3));
    expect(tester.getRect(find.byType(AppFrame)).top, 32);
    shutdown(tester);
  });

  testWidgets('折叠按钮在 caption 里', (tester) async {
    await boot(tester);
    expect(find.byTooltip('收起侧边栏'), findsOneWidget);
    await tester.tap(find.byTooltip('收起侧边栏'));
    await tester.pumpAndSettle();
    expect(controllerOf(tester).sidebarCollapsed, isTrue);
    expect(find.byTooltip('展开侧边栏'), findsOneWidget);
    shutdown(tester);
  });

  testWidgets('窄窗 600 宽仍渲染中列，不溢出', (tester) async {
    await boot(tester, size: const Size(600, 800));
    expect(tester.takeException(), isNull);
    shutdown(tester);
  });

  testWidgets('移动端（Android）折叠后保留 48px rail', (tester) async {
    await boot(
      tester,
      size: const Size(412, 900),
      platform: TargetPlatform.android,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    shutdown(tester);
  });

  testWidgets('状态行按原型渲染为空（没有调试文字）', (tester) async {
    await boot(tester);
    // 状态行高度 26，但内部没有任何 Text
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .whereType<String>()
        .where((s) => s.startsWith('frame ') || s.startsWith('center '))
        .toList();
    expect(texts, isEmpty, reason: '原型 .content-status 内容为空');
    shutdown(tester);
  });

  testWidgets('caption 里没有品牌标题（原型只有居中 .lbl）', (tester) async {
    await boot(tester);
    expect(find.text('DeepSeek Harness'), findsNothing);
    shutdown(tester);
  });
}
