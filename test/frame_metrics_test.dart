import 'package:dsh_frame/src/layout/frame_controller.dart';
import 'package:dsh_frame/src/layout/frame_metrics.dart';
import 'package:flutter_test/flutter_test.dart';

/// 期望值以 HTML 原型实测为基准，但侧栏默认宽度**有意偏离**源码：
/// 源码 SIDEBAR_MIN = 264，这里取 200（264 在空白侧栏上显得过宽）。
///
/// frame=1178、右栏偏好未拖动时的期望：
/// - 默认：      sidebar 200, center 978, rightbar 0
/// - 折叠侧栏：  sidebar 0,   center 1178, rightbar 0
/// - 开右栏：    sidebar 200, center 464, rightbar 514
/// - 窗口 818：  sidebar 200, center 618, rightbar 0
void main() {
  group('clampWidth 与源码 Math.min/max/round 一致', () {
    test('按四舍五入取整', () {
      expect(clampWidth(263.6, 264, 420), 264);
      expect(clampWidth(264.4, 264, 420), 264);
      expect(clampWidth(300.5, 264, 420), 301); // Math.round(300.5) = 301
      expect(clampWidth(419.7, 264, 420), 420);
    });

    test('两端夹取', () {
      expect(clampWidth(100, 264, 420), 264);
      expect(clampWidth(9999, 264, 420), 420);
    });
  });

  group('computeColumns 对齐 HTML 实测', () {
    FrameColumns solve({
      required double frameWidth,
      double sidebarPref = 200,
      double? rightbarPref,
      bool collapsed = false,
      bool rightbarOpen = false,
      double collapsedWidth = 0,
    }) {
      return computeColumns(
        frameWidth: frameWidth,
        sidebarPref: sidebarPref,
        rightbarPref: rightbarPref,
        sidebarCollapsed: collapsed,
        rightbarOpen: rightbarOpen,
        collapsedWidth: collapsedWidth,
      );
    }

    test('默认态 1178：200 | 978 | 0', () {
      final c = solve(frameWidth: 1178);
      expect(c.sidebar, 200);
      expect(c.center, 978);
      expect(c.rightbar, 0);
      expect(c.centerMin, 0);
      expect(c.rightbarVisible, isFalse);
    });

    test('折叠侧栏 1178：0 | 1178 | 0', () {
      final c = solve(frameWidth: 1178, collapsed: true);
      expect(c.sidebar, 0);
      expect(c.center, 1178);
      expect(c.rightbar, 0);
    });

    test('开右栏 1178：200 | 448 | 530', () {
      final c = solve(frameWidth: 1178, rightbarOpen: true);
      expect(c.sidebar, 200);
      expect(c.center, 448);
      expect(c.rightbar, 530);
      expect(c.centerMin, 400);
      // rightbarMax = clamp(frame*0.45) = clamp(530.1) = 530
      expect(c.rightbarMax, 530);
    });

    test('窗口缩到 818：200 | 618 | 0', () {
      final c = solve(frameWidth: 818);
      expect(c.sidebar, 200);
      expect(c.center, 618);
      expect(c.rightbar, 0);
    });

    test('三列之和恒等于 frame 宽（无重叠、无溢出）', () {
      for (final w in <double>[1178, 818, 900, 1200, 1440, 1600]) {
        for (final open in <bool>[false, true]) {
          for (final collapsed in <bool>[false, true]) {
            final c = solve(
              frameWidth: w,
              rightbarOpen: open,
              collapsed: collapsed,
            );
            final sum = c.sidebar + c.center + c.rightbar;
            expect(
              sum,
              closeTo(w, 0.001),
              reason: 'frame=$w open=$open collapsed=$collapsed → $c',
            );
          }
        }
      }
    });

    test('右栏偏好默认取 frame*0.45', () {
      // 能开右栏的最小 frame 是 964（664 + 300），此时 0.45*964=434 > 300，
      // 所以「默认偏好被夹到 RIGHTBAR_MIN」在现实中不会发生——这是好事：
      // 说明默认比例永远够宽。这里验证的是默认比例本身。
      final c = solve(frameWidth: 1178, rightbarOpen: true);
      expect(c.rightbarMax, 530); // round(1178*0.45) = 530
    });

    test('显式传入过小的右栏偏好时被夹到 RIGHTBAR_MIN', () {
      // 手动拖到 100，应被夹到 300，但实际 track 仍受 available 限制。
      final c = solve(
        frameWidth: 1178,
        rightbarOpen: true,
        rightbarPref: 100,
      );
      expect(c.rightbarMax, 300);
      expect(c.rightbar, 300);
      expect(c.center, 678); // 1178 - 200 - 300
    });

    test('中列放不下 CENTER_MIN 时右栏不开', () {
      // available = 664 - 200 - 400 = 64 < RIGHTBAR_MIN(300)
      final c = solve(frameWidth: 664, rightbarOpen: true);
      expect(c.rightbar, 0);
      expect(c.centerMin, 0);
      // frame=1200: available=936 >= 300 → 可开
      final ok = solve(frameWidth: 1200, rightbarOpen: true);
      expect(ok.rightbar, greaterThan(0));
    });

    test('侧栏拖拽上限 SIDEBAR_MAX，下限 SIDEBAR_MIN（左侧拖不动）', () {
      final atMin = solve(frameWidth: 1178, sidebarPref: 100);
      expect(atMin.sidebar, 200);
      final atMax = solve(frameWidth: 1178, sidebarPref: 9999);
      expect(atMax.sidebar, 420);
    });

    test('容器折叠宽度为 48 时（移动端）折叠后保留 rail', () {
      final c = solve(
        frameWidth: 900,
        collapsed: true,
        collapsedWidth: 48,
      );
      expect(c.sidebar, 48);
      expect(c.center, 852);
    });
  });

  group('FrameController 状态机', () {
    late FrameController c;

    setUp(() {
      c = FrameController();
      c.updateFrameWidth(1178);
    });

    tearDown(() => c.dispose());

    test('初始态：侧栏 200，中列 978', () {
      expect(c.columns.sidebar, 200);
      expect(c.columns.center, 978);
      expect(c.columns.rightbar, 0);
      expect(c.sidebarCollapsed, isFalse);
      expect(c.rightbarOpen, isFalse);
    });

    test('toggleSidebar 归零再复原', () {
      c.toggleSidebar();
      expect(c.columns.sidebar, 0);
      expect(c.columns.center, 1178);
      c.toggleSidebar();
      expect(c.columns.sidebar, 200);
      expect(c.columns.center, 978);
    });

    test('toggleRightbar 打开后：200 | 448 | 530', () {
      c.toggleRightbar();
      expect(c.columns.rightbar, 530);
      expect(c.columns.center, 448);
      c.toggleRightbar();
      expect(c.columns.rightbar, 0);
      expect(c.columns.center, 978);
    });

    test('侧栏右拖 100 → 300，右栏宽度不变', () {
      c.toggleRightbar();
      expect(c.columns.rightbar, 530);

      c.dragSidebar(100, base: 200);
      expect(c.columns.sidebar, 300);
      // 右栏宽度**只由 frameWidth 与自身偏好决定**，不随侧栏变化。
      // 这是修"关左栏后右栏分隔线位移"时的语义变更：早先会被挤到
      // frame - 364 - 400 = 414，导致分隔线跟着侧栏动。
      expect(c.columns.rightbar, 530);
      // 中列吃掉剩余空间
      expect(c.columns.center, 1178 - 300 - 530);
    });

    test('侧栏左拖无效（默认即最小）', () {
      c.dragSidebar(-100, base: 200);
      expect(c.columns.sidebar, 200);
    });

    test('右栏右拖变窄，左拖变宽（源码 base - dx）', () {
      c.toggleRightbar();
      c.dragRightbar(200, base: 530);
      expect(c.columns.rightbar, 330);

      c.dragRightbar(-200, base: 330);
      expect(c.columns.rightbar, 530);
    });

    test('右栏上限是 frame*0.7，不会锁死在当前宽度', () {
      c.toggleRightbar();
      // 先大幅收窄
      c.dragRightbar(2000, base: 530);
      expect(c.columns.rightbar, 300); // RIGHTBAR_MIN
      expect(c.rightbarPref, 300);
      // 再往左拖：偏好必须能回到硬上限 824.6，而不是卡在 300
      c.dragRightbar(-2000, base: 300);
      final hardMax = 1178 * FrameMetrics.rightbarMaxRatio; // 824.6
      expect(c.rightbarPref, closeTo(hardMax, 0.001));
      // 实际列宽受中列 CENTER_MIN 约束：available = 1178-200-400 = 578
      expect(c.columns.rightbar, 578);
      expect(c.columns.center, 400);
    });

    test('frame 缩小时右栏被挤压到 RIGHTBAR_MIN，不溢出', () {
      c.toggleRightbar();
      expect(c.columns.rightbar, 530);
      // 900 - 200(预留侧栏) - 400(CENTER_MIN) = 300
      // → 右栏被压到 RIGHTBAR_MIN，仍可打开
      c.updateFrameWidth(900);
      expect(c.columns.rightbar, 300);
      expect(c.columns.sidebar + c.columns.center + c.columns.rightbar, 900);

      // 再窄下去就放不下了 → 右栏关闭
      c.updateFrameWidth(700);
      expect(c.columns.rightbar, 0);
    });

    test('frame 变宽后右栏偏好不被破坏（源码不破坏性夹取）', () {
      c.toggleRightbar();
      c.updateFrameWidth(1440);
      // 未手动拖过 → 偏好仍是 null，每次按 frame*0.45 现算
      expect(c.rightbarPref, isNull);
      // rightbarMax = clamp(prefs, MIN, fw*0.7) = clamp(648, 300, 1008) = 648
      expect(c.columns.rightbarMax, 648);
      expect(c.columns.rightbar, 648);
      c.updateFrameWidth(1178);
      // 缩回来仍按 0.45 现算：round(1178*0.45) = 530
      expect(c.columns.rightbarMax, 530);
      expect(c.columns.rightbar, 530); // available = 578 > 530，不再受限
    });

    test('变更会通知监听者', () {
      var n = 0;
      void listener() => n++;
      c.addListener(listener);
      c.toggleSidebar();
      c.toggleRightbar();
      c.dragSidebar(50, base: 200);
      expect(n, 3);
      c.removeListener(listener);
    });

    test('updateFrameWidth 不通知监听者（由调用方决定何时刷新）', () {
      var n = 0;
      void listener() => n++;
      c.addListener(listener);

      // 宽度未变 → 返回 false，不通知
      expect(c.updateFrameWidth(1178), isFalse);
      expect(n, 0);

      // 宽度变化 → 返回 true，但仍**不**通知。
      // 该方法从 LayoutBuilder 的 build 里调用，notifyListeners 会触发
      // "setState during build"；布局层直接用新的 columns 渲染即可。
      expect(c.updateFrameWidth(1179), isTrue);
      expect(n, 0);
      // 但列宽确实已更新
      expect(c.frameWidth, 1179);

      c.removeListener(listener);
    });
  });

  group('narrowBreakpoint', () {
    test('是"侧栏 + 可读中列"，不是 CENTER_MIN + SIDEBAR_MIN', () {
      // CENTER_MIN(400) 只约束"右栏打开时中列的最小宽"，与三列能否并排
      // 无关。用它做阈值会把 720 逻辑宽的窗口（1440 物理 @200%）误判成
      // 窄屏，整块界面变遮罩——这正是"点标注后内容跑到中间"的成因。
      expect(FrameMetrics.narrowBreakpoint, 560);
      expect(
        FrameMetrics.narrowBreakpoint,
        lessThan(FrameMetrics.centerMin + FrameMetrics.sidebarMin),
      );
      // 720 逻辑宽必须能并排三列
      expect(720, greaterThan(FrameMetrics.narrowBreakpoint));
    });
  });
}
