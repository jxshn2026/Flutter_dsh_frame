import 'package:dsh_frame/src/layout/frame_controller.dart';
import 'package:dsh_frame/src/widgets/app_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 把测试画布设到指定尺寸。
///
/// 默认测试画布是 800x600，光靠 `SizedBox(1178)` 撑不开——父级 Align 会
/// 把它裁到画布宽度，LayoutBuilder 量到的就是 800，于是所有断言都错。
void _setSurface(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

/// Widget 层验证：真实布局后三列的**实际像素宽度**必须与
/// `computeColumns` 的解算值一致。
///
/// 单测证明了解算逻辑对；这里证明 widget 树确实按解算值排布——
/// 只有两者都对，才算与 HTML 原型等价。
///
/// [AppFrame] 本身**不**监听 controller（避免与实际 app 里的外层
/// `ListenableBuilder` 双重重建），所以这里也必须用 `ListenableBuilder`
/// 包一层——与真实调用方式保持一致。
Widget _harness({
  required FrameController controller,
  required Size size,
}) {
  return SizedBox(
    width: size.width,
    height: size.height,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return AppFrame(
            controller: controller,
            sidebar: const ColoredBox(
              color: Color(0xFFF9FAFB),
              child: SizedBox.expand(key: ValueKey('sidebar')),
            ),
            center: const ColoredBox(
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(key: ValueKey('center')),
            ),
            rightbar: const ColoredBox(
              color: Color(0xFFFFFFFF),
              child: SizedBox.expand(key: ValueKey('rightbar')),
            ),
          );
        },
      ),
    ),
  );
}

double widthOf(WidgetTester tester, String key) =>
    tester.getSize(find.byKey(ValueKey(key))).width;

/// 侧栏列宽。
///
/// 不能直接用 `widthOf('sidebar')`：原型 `.sb-inner{padding:14px 10px 10px}`
/// 会让内容比列窄 20px（左右各 10）。这里反推出列宽。
double sidebarColumnTest(WidgetTester tester) => widthOf(tester, 'sidebar') + 20;

void main() {
  testWidgets('默认态实际渲染 264 | 914', (tester) async {
    _setSurface(tester, const Size(1178, 700));
    final c = FrameController();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      _harness(controller: c, size: const Size(1178, 700)),
    );
    await tester.pumpAndSettle();

    expect(sidebarColumnTest(tester), 264);
    expect(widthOf(tester, 'center'), 914);
    expect(find.byKey(const ValueKey('rightbar')), findsNothing);
  });

  testWidgets('折叠侧栏后实际渲染 0 | 1178', (tester) async {
    _setSurface(tester, const Size(1178, 700));
    final c = FrameController();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      _harness(controller: c, size: const Size(1178, 700)),
    );
    await tester.pumpAndSettle();

    c.toggleSidebar();
    await tester.pumpAndSettle();

    expect(widthOf(tester, 'center'), 1178);
    // 折叠归零时侧栏整列不渲染
    expect(c.columns.sidebar, 0);
  });

  testWidgets('开右栏后实际渲染 264 | 400 | 514', (tester) async {
    _setSurface(tester, const Size(1178, 700));
    final c = FrameController();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      _harness(controller: c, size: const Size(1178, 700)),
    );
    await tester.pumpAndSettle();

    c.toggleRightbar();
    await tester.pumpAndSettle();

    expect(sidebarColumnTest(tester), 264);
    expect(widthOf(tester, 'center'), 400);
    expect(widthOf(tester, 'rightbar'), 514);
  });

  testWidgets('窗口缩放后列宽跟随（818 → 264 | 554）', (tester) async {
    _setSurface(tester, const Size(1178, 700));
    final c = FrameController();
    addTearDown(c.dispose);

    await tester.pumpWidget(
      _harness(controller: c, size: const Size(1178, 700)),
    );
    await tester.pumpAndSettle();

    // 换尺寸要同时改画布与 SizedBox，否则画布仍是 1178。
    _setSurface(tester, const Size(818, 700));
    await tester.pumpWidget(
      _harness(controller: c, size: const Size(818, 700)),
    );
    await tester.pumpAndSettle();

    expect(sidebarColumnTest(tester), 264);
    expect(widthOf(tester, 'center'), 554);
  });

  testWidgets('三列实际宽度之和恒等于容器宽', (tester) async {
    _setSurface(tester, const Size(1178, 700));
    final c = FrameController();
    addTearDown(c.dispose);

    for (final width in <double>[1178, 900, 1440, 1600]) {
      _setSurface(tester, Size(width, 700));
      await tester.pumpWidget(
        _harness(controller: c, size: Size(width, 700)),
      );
      await tester.pumpAndSettle();

      var sum = sidebarColumnTest(tester) + widthOf(tester, 'center');
      if (c.columns.rightbarVisible) {
        sum += widthOf(tester, 'rightbar');
      }
      expect(sum, closeTo(width, 0.01), reason: 'width=$width');
    }
  });
}
