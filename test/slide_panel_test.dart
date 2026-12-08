import 'package:dsh_frame/src/layout/frame_controller.dart';
import 'package:dsh_frame/src/layout/frame_metrics.dart';
import 'package:dsh_frame/src/widgets/frame_responsive.dart';
import 'package:dsh_frame/src/widgets/slide_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 三档响应式与 `f(t)` 抽屉的验证。
///
/// 核心断言：窄屏时主页面被**推走**（平移量 = W * ratio * t），
/// 而不是被遮罩盖住；且从宽屏切进窄屏时不会自动弹出。
void main() {
  group('slideRatioFor 三档', () {
    test('手机档 < 400 → 0.82', () {
      expect(FrameMetrics.slideRatioFor(360), FrameMetrics.phoneSlideRatio);
      expect(FrameMetrics.slideRatioFor(399), FrameMetrics.phoneSlideRatio);
    });

    test('平板档 400~559 → 0.5', () {
      expect(FrameMetrics.slideRatioFor(400), FrameMetrics.tabletSlideRatio);
      expect(FrameMetrics.slideRatioFor(500), FrameMetrics.tabletSlideRatio);
      expect(FrameMetrics.slideRatioFor(559), FrameMetrics.tabletSlideRatio);
    });

    test('宽屏 >= 560 → 0（不用抽屉）', () {
      expect(FrameMetrics.slideRatioFor(560), 0);
      expect(FrameMetrics.slideRatioFor(1200), 0);
    });

    test('isWide 与 ratio==0 一致', () {
      for (final w in <double>[360, 399, 400, 559, 560, 800]) {
        expect(
          FrameMetrics.isWide(w),
          FrameMetrics.slideRatioFor(w) == 0,
          reason: 'width=$w',
        );
      }
    });
  });

  group('FrameController 进度值', () {
    late FrameController c;

    setUp(() {
      c = FrameController();
      c.updateFrameWidth(1200);
    });

    tearDown(() => c.dispose());

    test('初始态：侧栏满开、右栏关', () {
      expect(c.sidebarProgress, 1.0);
      expect(c.rightbarProgress, 0.0);
      expect(c.sidebarCollapsed, isFalse);
      expect(c.rightbarOpen, isFalse);
    });

    test('setSidebarProgress 接受任意中间值（可擦洗）', () {
      c.setSidebarProgress(0.37);
      expect(c.sidebarProgress, 0.37);
      // 进度过半才算"已打开"
      expect(c.sidebarCollapsed, isTrue);
      c.setSidebarProgress(0.51);
      expect(c.sidebarCollapsed, isFalse);
    });

    test('进度被夹在 [0,1]', () {
      c.setSidebarProgress(-5);
      expect(c.sidebarProgress, 0);
      c.setSidebarProgress(9);
      expect(c.sidebarProgress, 1);
    });

    test('toggleSidebar 在两端之间翻转', () {
      expect(c.sidebarProgress, 1);
      c.toggleSidebar();
      expect(c.sidebarProgress, 0);
      c.toggleSidebar();
      expect(c.sidebarProgress, 1);
    });

    test('setSidebarCollapsed(false) → 进度 1', () {
      c.setSidebarCollapsed(true);
      expect(c.sidebarProgress, 0);
      c.setSidebarCollapsed(false);
      expect(c.sidebarProgress, 1);
    });

    test('右栏同理', () {
      c.setRightbarProgress(0.4);
      expect(c.rightbarOpen, isFalse); // 0.4 < 0.5
      c.setRightbarProgress(0.6);
      expect(c.rightbarOpen, isTrue);
    });

    test('进度变化会通知监听者', () {
      var n = 0;
      void listener() => n++;
      c.addListener(listener);
      c.setSidebarProgress(0.5);
      c.setRightbarProgress(0.5);
      expect(n, 2);
      // 设成相同值不通知
      c.setSidebarProgress(0.5);
      expect(n, 2);
      c.removeListener(listener);
    });
  });

  group('窄屏 SlidePanel 行为', () {
    Future<void> boot(
      WidgetTester tester, {
      required Size size,
      required FrameController controller,
    }) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = size;
    }

    /// 取主页面（被推走的白卡片）的实际绘制偏移。
    ///
    /// SlidePanel 用 Transform.translate 平移，所以看 Transform 的 offset
    /// 比看 RenderBox 的 position 更直接。
    double mainOffset(WidgetTester tester) {
      final transforms = tester.widgetList<Transform>(
        find.byType(Transform),
      );
      for (final t in transforms) {
        final m = t.transform;
        // 找带水平位移的那个（垂直位移是 0）
        final tx = m.getTranslation().x;
        if (tx.abs() > 0.01) return tx;
      }
      return 0;
    }

    testWidgets('窄屏侧栏关闭时主页面不偏移', (tester) async {
      final c = FrameController();
      addTearDown(c.dispose);
      await boot(tester, size: const Size(360, 700), controller: c);

      await tester.pumpWidget(
        MaterialApp(
          home: FrameResponsiveShell(
            controller: c,
            frame: const SizedBox.expand(key: ValueKey('frame')),
            centerOnly: const ColoredBox(
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(),
            ),
            sidebarOnly: const ColoredBox(
              color: Color(0xFFF9FAFB),
              child: SizedBox.expand(),
            ),
            rightbarOnly: const ColoredBox(
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(),
            ),
            caption: const SizedBox(height: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 初始进度 1 → 但进入窄屏会归 0，所以应该不偏移
      expect(c.sidebarProgress, 0,
          reason: '从宽屏切入窄屏应把进度归 0');
      expect(mainOffset(tester).abs(), lessThan(0.5));

      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });

    testWidgets('打开侧栏 → 主页面右移 W*ratio', (tester) async {
      final c = FrameController();
      addTearDown(c.dispose);
      await boot(tester, size: const Size(360, 700), controller: c);

      await tester.pumpWidget(
        MaterialApp(
          home: FrameResponsiveShell(
            controller: c,
            frame: const SizedBox.expand(key: ValueKey('frame')),
            centerOnly: const ColoredBox(
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(),
            ),
            sidebarOnly: const ColoredBox(
              color: Color(0xFFF9FAFB),
              child: SizedBox.expand(),
            ),
            rightbarOnly: const ColoredBox(
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(),
            ),
            caption: const SizedBox(height: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      c.setSidebarProgress(1);
      await tester.pumpAndSettle();

      // 360 宽 → 手机档 ratio 0.82 → 位移 360*0.82 = 295.2
      expect(mainOffset(tester), closeTo(360 * 0.82, 1.0));

      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });

    testWidgets('宽屏不渲染 SlidePanel', (tester) async {
      final c = FrameController();
      addTearDown(c.dispose);
      await boot(tester, size: const Size(900, 700), controller: c);

      await tester.pumpWidget(
        MaterialApp(
          home: FrameResponsiveShell(
            controller: c,
            frame: const SizedBox.expand(key: ValueKey('frame')),
            centerOnly: const SizedBox.expand(),
            sidebarOnly: const SizedBox.expand(),
            rightbarOnly: const SizedBox.expand(),
            caption: const SizedBox(height: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('frame')), findsOneWidget);
      // SlidePanel 不该出现在宽屏
      expect(find.byType(SlidePanel), findsNothing);

      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
  });
}
