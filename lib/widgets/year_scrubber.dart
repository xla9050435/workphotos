import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 相册页右缘的「年月快速滚动条」（对齐 Google 相册的 scrubber）。
///
/// 交互：按住右缘的细竖条上下拖动 → 列表跟手快速滚动；拖动中在竖条左侧浮出
/// 一个气泡，显示当前所在分组的日期头文案；松手后气泡消失、细条复原。
///
/// ## 为什么跳转用「滚动比例」而不是「分组偏移精确定位」
///
/// 每个分组占的高度 = 组头高 + `ceil(照片数 / 列数) × 行高`，而**行高由
/// `ContinuousColumnsGridDelegate` 按当前连续列数 `columnsF` 实时算出**——
/// 捏合过程中它是小数，行高每帧都在变；外面还套了一层 `SliverPadding(all: 2)`。
/// 要精确算出「第 k 组从第几像素开始」，等于把这套布局逐像素复刻一遍，还得
/// 跟上捏合的每一帧；任何一处不一致都会表现为「拖到 3 月却停在 2 月」这种
/// 一眼可见的错误。
///
/// 按比例滚动没有这个问题：`ratio = 手指y / 轨道高`（clamp 到 0..1）→
/// `offset = min + (max - min) * ratio`。它**连续且永不偏离**：拖到顶就是最顶、
/// 到底就是最底，中间任何位置只取决于比例，与我们对布局的估算无关。
/// Google 相册拖动时本身也是连续滚动，而不是按日期吸附跳转。
///
/// 估算只用来决定**气泡文案**：把各组高度按同一套公式累加成前缀和，找第一个
/// `累计高度 > offset` 的组，显示它的 label。允许 ±1 组的误差——气泡只是提示，
/// 不参与定位，偏一组也不影响操作正确性。
///
/// ## 必须挂在连选手势层（Listener）之外
///
/// 相册页的连选用 `Listener`（原始指针、不参与手势竞技场）实现，它子树里的
/// **任何**指针事件都会被收到。本组件若放进那棵子树，按住滚动条拖动会被
/// 当成拖拽连选（多选态下会误选/误取消）。因此宿主必须把它作为 `Stack` 的
/// **兄弟节点**叠在网格之上。
class YearScrubber extends StatefulWidget {
  const YearScrubber({
    super.key,
    required this.controller,
    required this.groups,
    required this.columnsF,
    this.spacing = 2,
    this.headerHeight = 56,
    this.showHeader = true,
  });

  /// 网格的滚动控制器（[jumpTo] 用它）。
  final ScrollController controller;

  /// 分组序列：标签（日期头文案）+ 该组照片数。
  ///
  /// 不预先算好行数：行数依赖 [columnsF]，捏合改列数后行数会变，固化在
  /// 入参里会让气泡文案逐渐偏组。
  final List<({String label, int count})> groups;

  /// 当前连续列数（必须与 `ContinuousColumnsGridDelegate.columnsF` 同源）。
  final double columnsF;

  /// 瓦片间距（必须与 delegate 的 spacing 一致）。
  final double spacing;

  /// 单个日期头的总高度：48（行内按钮的 minimumSize）+ 4×2（容器垂直
  /// padding）= 56dp。未分组（[showHeader] 为 false）时不参与计算。
  final double headerHeight;

  /// 是否渲染日期组头（与宿主的 groupByDay 设置一致）。
  final bool showHeader;

  /// 手势带宽度：贴右缘的一条 24dp 命中区。
  ///
  /// 再窄会让拖动起步困难；再宽会把最右一列瓦片的可点区域吃掉太多。
  static const double kHitWidth = 24;

  /// 轨道高度占可用高度的比例（垂直居中）。
  static const double kTrackHeightFactor = 0.66;

  @override
  State<YearScrubber> createState() => _YearScrubberState();
}

class _YearScrubberState extends State<YearScrubber> {
  /// 静止态细条宽度。
  static const double _idleWidth = 3;

  /// 拖动态粗条宽度。
  static const double _activeWidth = 8;

  /// 气泡高度的**估算值**：只用于把气泡的 y 夹在轨道内（拖到顶/底时不被视口
  /// 边缘裁掉）。气泡本身按内容自适应宽高，不受这个值影响。
  static const double _bubbleHeightHint = 30;

  /// 是否拖动中（决定细条/粗条与气泡显隐）。
  bool _dragging = false;

  /// 拖动中手指在轨道内的 y（气泡跟随它，并被夹在轨道内）。
  double _dragY = 0;

  /// 按手指在轨道内的相对位置滚到对应比例处。
  ///
  /// [trackHeight] 由 build 里的 LayoutBuilder 直接捕获传入（不落成可变字段，
  /// 避免出现"build 里写状态"的隐患）。
  void _scrollToRatio(double localY, double trackHeight) {
    if (trackHeight <= 0) return;
    final ScrollController c = widget.controller;
    // 首帧 / 网格未挂载（例如列表刚切换、或分组变化导致重建）时没有 position
    // 可读，直接忽略：此时拖动没有意义，也不该崩。
    if (!c.hasClients) return;
    final ScrollPosition pos = c.position;
    // attach 之后、首次布局完成之前，position 还没有内容范围——这时读
    // maxScrollExtent 会在 debug 下断言失败，必须先等范围就绪。
    if (!pos.hasContentDimensions) return;
    final double ratio = (localY / trackHeight).clamp(0.0, 1.0).toDouble();
    final double span = pos.maxScrollExtent - pos.minScrollExtent;
    final double target = (pos.minScrollExtent + span * ratio)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent)
        .toDouble();
    // 用 jumpTo 而不是 animateTo：拖动必须严格跟手，动画会滞后、还会被下一次
    // 拖动打断（表现为"拖了不动/滑过头"）。
    c.jumpTo(target);
  }

  /// 当前滚动偏移；控制器未就绪（未挂载 / 尚未完成首次布局）时返回 null。
  ///
  /// 用 `pixels - minScrollExtent` 而不是 `ScrollController.offset`：后者只有
  /// `position.pixels`，不扣除 minScrollExtent（反转/居中布局下会有偏差），
  /// 而且它只断言 hasClients、不保证内容范围就绪。
  double? _currentOffset() {
    final ScrollController c = widget.controller;
    if (!c.hasClients) return null;
    final ScrollPosition pos = c.position;
    if (!pos.hasContentDimensions) return null;
    return pos.pixels - pos.minScrollExtent;
  }

  void _beginDrag(DragStartDetails d, double trackHeight) {
    setState(() {
      _dragging = true;
      _dragY = d.localPosition.dy;
    });
    _scrollToRatio(d.localPosition.dy, trackHeight);
  }

  void _updateDrag(DragUpdateDetails d, double trackHeight) {
    setState(() => _dragY = d.localPosition.dy);
    _scrollToRatio(d.localPosition.dy, trackHeight);
  }

  void _endDrag() {
    if (!_dragging) return;
    setState(() => _dragging = false);
  }

  /// 与 `ContinuousColumnsGridDelegate.getLayout` **完全一致**的几何量：
  ///
  /// ```text
  /// f    = columnsF.clamp(1, 100)
  /// n    = max(1, floor(f + 0.0001))                 // 结构列数（每行几个）
  /// tile = max(0, (crossAxisExtent - (f - 1) * spacing) / f)   // 瓦片边长
  /// 行步进 = tile + spacing                            // mainAxisStride
  /// ```
  ///
  /// 两个容易搞错的点：
  /// 1. 列宽 `tile` 用**连续**的 `f` 算（捏合中 f 是小数，列宽随手指连续变化），
  ///    而每行个数用取整后的 `n`——两者不能混用同一个值；
  /// 2. `n` 的取整要先加 0.0001 再 floor，和 delegate 的写法保持一致，否则
  ///    `f` 恰为 3.0 时可能因浮点误差取到 2 列。
  ///
  /// `crossAxisExtent` 取「屏幕宽 - 4」：网格外层是 `SliverPadding(all: 2)`，
  /// 实际可用宽度比页面宽度少左右各 2dp。这里不去测 RenderBox（build 中读
  /// 布局信息既不稳也没必要），4dp 的差异对气泡文案的估算没有可见影响。
  ({int columns, double tile, double stride}) _metrics(BuildContext context) {
    final double f = widget.columnsF.clamp(1.0, 100.0);
    final int n = math.max(1, (f + 0.0001).floor());
    final double extent = MediaQuery.sizeOf(context).width - 2 * 2;
    final double tile = math.max(0.0, (extent - (f - 1) * widget.spacing) / f);
    return (columns: n, tile: tile, stride: tile + widget.spacing);
  }

  /// 各组「累计结束高度」的前缀和（内容坐标系，可直接与 scroll offset 比较）。
  ///
  /// 单组高度 = 组头高 + 网格高 + `SliverPadding` 上下各 2dp；其中
  /// 网格高 = `(行数 - 1) × 行步进 + 瓦片高`（最后一行后面没有 spacing）——
  /// 与 `SliverGridRegularTileLayout` 的 `computeMaxScrollOffset` 同口径。
  List<double> _cumulativeEnds(BuildContext context) {
    final ({int columns, double tile, double stride}) m = _metrics(context);
    final List<double> ends = <double>[];
    double acc = 0;
    for (final ({String label, int count}) g in widget.groups) {
      final int rows =
          g.count <= 0 ? 0 : (g.count + m.columns - 1) ~/ m.columns;
      final double gridExtent = rows <= 0 ? 0 : (rows - 1) * m.stride + m.tile;
      acc += (widget.showHeader ? widget.headerHeight : 0) + gridExtent + 2 * 2;
      ends.add(acc);
    }
    return ends;
  }

  /// 反查「视口顶端所在的组」，返回其标签；无分组时返回 null。
  String? _labelAt(BuildContext context, double offset) {
    if (widget.groups.isEmpty) return null;
    final List<double> ends = _cumulativeEnds(context);
    for (int i = 0; i < ends.length; i++) {
      if (ends[i] > offset) return widget.groups[i].label;
    }
    // offset 已越过估算总高（估算误差或滚到底）：给最后一组的标签，
    // 总比气泡空着更符合"我到底了"的直觉。
    return widget.groups.last.label;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (BuildContext ctx, BoxConstraints constraints) {
        // 轨道高度 = 可用高度 × 比例。宿主用 Positioned(top:0,bottom:0) 给定
        // 高度所以有限；万一被放进无界高度处（复用/调试），退回屏幕高度，
        // 避免 Center 里出现 Infinity 尺寸。
        final double maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(ctx).height;
        final double trackHeight = maxHeight * YearScrubber.kTrackHeightFactor;
        // 气泡文案只在拖动中算：静止态不必每帧遍历前缀和。
        final double? offset = _dragging ? _currentOffset() : null;
        final String? label =
            offset == null ? null : _labelAt(ctx, offset);
        return Center(
          child: SizedBox(
            width: YearScrubber.kHitWidth,
            height: trackHeight,
            child: Stack(
              // 气泡画在 24dp 命中区之外（左侧），必须关掉裁剪才看得见。
              clipBehavior: Clip.none,
              children: <Widget>[
                // 视觉轨道：平时 3dp 淡色细条；拖动中变粗并换主色。
                Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOut,
                    width: _dragging ? _activeWidth : _idleWidth,
                    height: trackHeight,
                    decoration: BoxDecoration(
                      color: _dragging ? scheme.primary : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                if (label != null)
                  Positioned(
                    // 只给 right/top 时，Positioned 子节点按**自身固有尺寸**
                    // 布局（不会被 24dp 的命中区宽度挤成换行），右缘贴在
                    // 手势带左侧 8dp 处。
                    right: YearScrubber.kHitWidth + 8,
                    top: (_dragY - _bubbleHeightHint / 2)
                        .clamp(0.0,
                            math.max(0.0, trackHeight - _bubbleHeightHint))
                        .toDouble(),
                    child: _bubble(scheme, label),
                  ),
                // 手势层铺满整个命中区：opaque 保证指针不会穿透到下层网格
                // （否则按住滚动条拖动会同时触发照片的点按/长按）。
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (DragStartDetails d) =>
                        _beginDrag(d, trackHeight),
                    onVerticalDragUpdate: (DragUpdateDetails d) =>
                        _updateDrag(d, trackHeight),
                    onVerticalDragEnd: (DragEndDetails _) => _endDrag(),
                    onVerticalDragCancel: _endDrag,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 拖动中的气泡：反色底 + 反色文字，视觉上"浮"在网格之上。
  Widget _bubble(ColorScheme scheme, String label) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(fontSize: 13, color: scheme.onInverseSurface),
        ),
      ),
    );
  }
}
