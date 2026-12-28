import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:work_photos/widgets/grid_drag_select_controller.dart';

/// 连选控制器的轴向语义回归测试。
///
/// 重点锁死一条规则：**横向拖动只影响手指经过的那一格（本行内），绝不按列
/// 展开**。这条规则曾被破坏成「横拖选中整列」，用户看到的是「一横拖，上下
/// 几十行的同一列全打勾了——那些格子根本不在我这一行」。
void main() {
  // 3 列 × 3 行的假网格：每格 100×100，左上角在 (0,0)，id = row * 3 + col。
  const int cols = 3;
  const int rows = 3;
  const double cell = 100;

  int idAt(int col, int row) => row * cols + col;
  Rect rectOf(int id) =>
      Rect.fromLTWH((id % cols) * cell, (id ~/ cols) * cell, cell, cell);

  GridHit<int>? hitTest(Offset p) {
    for (int i = 0; i < cols * rows; i++) {
      if (rectOf(i).contains(p)) {
        return GridHit<int>(item: i, rect: rectOf(i));
      }
    }
    return null;
  }

  /// 宿主的 rowHits 实现：同 top 即同一行。
  List<GridHit<int>> sameRow(GridHit<int> hit) {
    final double top = hit.rect.top;
    return <GridHit<int>>[
      for (int i = 0; i < cols * rows; i++)
        if ((rectOf(i).top - top).abs() < GridDragSelectController.rowEpsilon)
          GridHit<int>(item: i, rect: rectOf(i)),
    ];
  }

  /// 搭一个最小的控制器宿主。
  ({
    GridDragSelectController<int> controller,
    Set<int> selection,
  }) buildController() {
    final Set<int> selection = <int>{};
    final GridDragSelectController<int> controller =
        GridDragSelectController<int>(
      hasSelection: () => selection.isNotEmpty,
      hitTest: hitTest,
      isSelected: selection.contains,
      onAdd: selection.add,
      onRemove: selection.remove,
      scrollController: ScrollController(),
      viewportKey: GlobalKey(),
      rowHits: sameRow,
    );
    return (controller: controller, selection: selection);
  }

  /// 按下起点格、模拟长按回调把起点加入选中集、并推过 400ms 长按门槛。
  Future<void> longPressAt(
    WidgetTester tester,
    GridDragSelectController<int> controller,
    Set<int> selection,
    Offset start,
    int startId,
  ) async {
    controller.onPointerDown(1, start);
    selection.add(startId); // PhotoGridItem.onLongPress 的实际行为
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('横向拖动只选中本行经过的格子，不会跨行选中整列', (WidgetTester tester) async {
    final ({GridDragSelectController<int> controller, Set<int> selection}) h =
        buildController();
    addTearDown(h.controller.dispose);

    // 长按第 1 行第 1 格，然后在同一行内向右拖到第 3 格。
    await longPressAt(tester, h.controller, h.selection, const Offset(50, 50),
        idAt(0, 0));
    h.controller.onPointerMove(1, const Offset(250, 50));

    expect(
      h.selection,
      containsAll(<int>[idAt(0, 0), idAt(1, 0), idAt(2, 0)]),
      reason: '本行经过的格子应当被选中',
    );
    expect(
      h.selection,
      isNot(contains(idAt(0, 1))),
      reason: '第 2 行第 1 格不在手指所在行，横向拖动不得选中它',
    );
    expect(
      h.selection,
      isNot(contains(idAt(0, 2))),
      reason: '第 3 行第 1 格不在手指所在行，横向拖动不得选中它',
    );
    expect(
      h.selection.intersection(<int>{
        idAt(0, 1),
        idAt(1, 1),
        idAt(2, 1),
        idAt(0, 2),
        idAt(1, 2),
        idAt(2, 2),
      }),
      isEmpty,
      reason: '横向拖动不得跨行选中',
    );
  });

  testWidgets('纵向拖动仍然展开整行（与横向的逐格行为不对称）', (WidgetTester tester) async {
    final ({GridDragSelectController<int> controller, Set<int> selection}) h =
        buildController();
    addTearDown(h.controller.dispose);

    // 长按第 1 行第 1 格，然后竖着拖到第 3 行。
    await longPressAt(tester, h.controller, h.selection, const Offset(50, 50),
        idAt(0, 0));
    h.controller.onPointerMove(1, const Offset(50, 250));

    expect(
      h.selection,
      containsAll(<int>[idAt(0, 1), idAt(1, 1), idAt(2, 1)]),
      reason: '纵向经过第 2 行时，该行应整行选中',
    );
    expect(
      h.selection,
      containsAll(<int>[idAt(0, 2), idAt(1, 2), idAt(2, 2)]),
      reason: '纵向经过第 3 行时，该行应整行选中',
    );
  });
}
