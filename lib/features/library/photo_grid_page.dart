import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:work_photos/core/utils/media_count_label.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/features/filters/filter_bar.dart';
import 'package:work_photos/features/library/multi_select_bar.dart';
import 'package:work_photos/features/library/photo_grid_item.dart';
import 'package:work_photos/features/me/settings_provider.dart';
import 'package:work_photos/features/onboarding/gesture_coach.dart';
import 'package:work_photos/providers/photo_provider.dart';
import 'package:work_photos/providers/selection_provider.dart';
import 'package:work_photos/services/media_availability.dart';
import 'package:work_photos/widgets/status_views.dart';
import 'package:work_photos/widgets/continuous_grid_delegate.dart';
import 'package:work_photos/widgets/back_blocker.dart';
import 'package:work_photos/widgets/grid_drag_select_controller.dart';
import 'package:work_photos/widgets/pinch_column_tracker.dart';
import 'package:work_photos/widgets/year_scrubber.dart';

/// 照片网格页（B4 + B6）。
///
/// 通过 [photoListProvider]（以 [gridFilterProvider] 为 family 参数）流式刷新；
/// 支持按 分类 + 已用/未用 + 日期 + 星期几 过滤（[FilterBar]，B6）；长按网格项
/// 进入多选（见 [MultiSelectBar]）。
///
/// 多选增强：长按网格项选中后**不松手拖动**，手指经过的格子逐个切换选中状态
/// ——没选中的选中、已选中的取消（对齐 Google 相册 / iOS 相册），拖到边缘会
/// 自动滚动继续选。见 [GridDragSelectController]。
///
/// 每日日期显示：当 [settingsProvider].groupByDay 为 true（默认）时，照片按
/// [Photo.displayTime]（拍摄时间优先，缺失回退导入时间）的年月日分组，
/// 每组带日期头（今天 / 昨天 / 前天 / yyyy年M月d日）。
class PhotoGridPage extends ConsumerStatefulWidget {
  const PhotoGridPage({super.key, this.volumeId, this.title});

  /// 仅显示某个卷内的照片（v6 多卷宗）。
  ///
  /// null = 全馆视图（手机端恒为 null；桌面端从「馆藏 → 某卷」进入时传入）。
  /// 卷名由调用方在 AppBar 上展示，本页只负责数据过滤。
  final int? volumeId;

  /// AppBar 标题。null 时用默认文案「相册」（手机端行为不变）。
  final String? title;

  @override
  ConsumerState<PhotoGridPage> createState() => _PhotoGridPageState();
}

/// 单日分组（用于按天显示）。
class _PhotoGroup {
  final String label;
  final List<Photo> photos;

  _PhotoGroup({required this.label, required this.photos});
}

/// 分组计数文案：统计图片 / 视频构成后交给 [mediaCountLabel]（与导入页同口径）。
String _groupCountLabel(List<Photo> photos) {
  final int videos = photos.where((Photo p) => p.isVideo).length;
  return mediaCountLabel(
    imageCount: photos.length - videos,
    videoCount: videos,
  );
}

class _PhotoGridPageState extends ConsumerState<PhotoGridPage>
    with SingleTickerProviderStateMixin {
  final ScrollController _scrollController = ScrollController();

  // 网格滚动视口的 key：自动滚动时用它取视口在屏幕上的矩形，
  // 以判定指针是否进入上/下边缘触发区。
  final GlobalKey _scrollViewKey = GlobalKey();

  // 每个网格项的 GlobalKey，供拖动多选时做命中测试（布局无关，分组/平铺均适用）。
  final Map<int, GlobalKey> _itemKeys = <int, GlobalKey>{};

  // —— 派生数据缓存 ——
  //
  // 页面级 watch 了 selectionProvider（顶栏要显示「已选 N 项」），所以每
  // 切换一次选中，整个 build 都会重跑。早期实现把「id 列表 + 下标映射 +
  // 按天分组」都写在 build 里，于是拖拽连选时**每经过一格就做三次 O(n)
  // 遍历**：万张图库直接掉帧。
  //
  // 这些派生结果只与「照片列表」「是否按天分组」「哪些照片的源文件已失效」
  // 有关，与选中集无关，因此按数据源的**实例身份** + 失效集合内容缓存：
  // provider 每次推新数据都是一个新 List，选中变化不会换实例，命中缓存直接复用。
  //
  // 注意 `_derivedMissing` 存的是 provider 状态的**引用**（该状态每次变更都是
  // 一个新 Set，绝不原地修改），所以比较内容用 setEquals 即可，不必每次拷贝。
  List<Photo>? _derivedSource;
  bool? _derivedGroupByDay;
  Set<int> _derivedMissing = const <int>{};
  List<Photo> _visiblePhotos = const <Photo>[];
  List<int> _ids = const <int>[];
  Map<int, int> _indexById = const <int, int>{};
  List<_PhotoGroup> _groups = const <_PhotoGroup>[];

  /// 是否已排队一次「源文件可用性校验」（避免同一帧里重复排队）。
  bool _verifyScheduled = false;

  // —— 命中测试矩形缓存 ——
  //
  // 一次拖动里 `_processHit` 会按 20px 插值命中十几次，每次都遍历所有可见
  // 瓦片并 `localToGlobal` 代价很高。矩形只在「滚动」或「重新布局」时变化，
  // 所以缓存起来，仅在滚动通知 / 指针按下 / 重新派生数据时失效。
  Map<int, Rect> _hitRects = const <int, Rect>{};
  bool _hitRectsDirty = true;

  // —— 拖动连选共享状态机（T2.2）——
  // 相册页与导入页共用同一套语义（见 GridDragSelectController）：
  // 长按门控 + 横向/纵列/滚动三值轴向，插值采样防跳格，
  // 逐格双向 toggle（经过的格子按自身状态选中/取消，拖回去即取消），
  // 边缘自动滚动带坐标补偿。
  late final GridDragSelectController<int> _dragSelect =
      GridDragSelectController<int>(
    hasSelection: () => ref.read(selectionProvider).isNotEmpty,
    hitTest: _hitPhoto,
    isSelected: (int id) => ref.read(selectionProvider).contains(id),
    onAdd: (int id) {
      final Set<int> current = Set<int>.from(ref.read(selectionProvider));
      if (current.add(id)) ref.read(selectionProvider.notifier).state = current;
    },
    onRemove: (int id) {
      final Set<int> current = Set<int>.from(ref.read(selectionProvider));
      if (current.remove(id)) {
        ref.read(selectionProvider.notifier).state = current;
      }
    },
    scrollController: _scrollController,
    viewportKey: _scrollViewKey,
    onStateChanged: () {
      if (mounted) setState(() {}); // physics 随连选状态刷新
    },
    // 整行连选（**仅纵向生效**）：手指换到新的一行时，把该行整行选中，
    // 形成「竖滑一行、选中一行」的橡皮筋手感。
    //
    // 横向拖动**不会**走到这里（控制器只对 verticalColumn 调用本回调）：
    // 横向时手指始终在同一行内移动，若按 left 同列展开，会把同一列上下
    // 几十行全部选中——那些格子既不在手指所在行，也没被手指经过。
    //
    // 用 _hitRects 缓存中同 top 容差匹配（布局无关，分组视图与连续列数
    // 缩放都适用；按 index 换算整行在捏合过程中会算错）。
    rowHits: (GridHit<int> hit) {
      final double rowTop = hit.rect.top;
      return <GridHit<int>>[
        for (final MapEntry<int, Rect> e in _hitRects.entries)
          if ((e.value.top - rowTop).abs() <
              GridDragSelectController.rowEpsilon)
            GridHit<int>(item: e.key, rect: e.value),
      ];
    },
  );

  // —— 双指捏合调节列数 ——（学系统相册：捏合图片变小排版变密）
  // 单指时透明，不影响连选/滚动；第二指按下即进入捏合并终止连选。
  // 布局由连续列数值 [_displayColumnsF] 逐帧驱动（R10 连续缩放）；
  // 列数跨会话持久化（R3）：初始取自设置，捏合收敛后写回。
  late final PinchColumnTracker _pinchTracker = PinchColumnTracker(
    initialColumns: ref.read(settingsProvider).gridColumns,
    onColumnsChanged: (_) {},
    onColumnsContinuous: _onPinchColumns,
    onPinchStateChanged: _onPinchStateChanged,
  );

  // 当前布局使用的连续列数值（捏合中随手指连续变化，松手后收敛到整数）。
  double _displayColumnsF = 3;
  // 捏合结束后的收敛动画（连续值 → 最近整数）：整会话复用单个控制器。
  late final AnimationController _settleAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  // 收敛起止值（动画监听器读取；forward 前写入）。
  double _settleFrom = 3;
  int _settleTarget = 3;

  // —— 系统返回拦截（分支页内 PopScope 拦不到，见 BackBlocker 说明）——
  late final BackHandler _backHandler = _handleBack;

  /// 多选态下：返回 = 退出多选（消费本次返回）；非多选态不拦截。
  bool _handleBack() {
    if (ref.read(selectionProvider).isNotEmpty) {
      // 置空后 selectionProvider 变化会触发 build 里的 ref.listen，
      // 由它把返回拦截同步为「解除」，此处不必额外调用。
      ref.read(selectionProvider.notifier).state = <int>{};
      return true;
    }
    return false;
  }

  /// 期望状态：当前**应该**是否拦截系统返回（选中集非空即为 true）。
  bool _wantBackBlock = false;
  /// 实际状态：是否**已经真正** push 到 [BackBlocker]。
  ///
  /// 与 [_wantBackBlock] 分离，是为了让「已注册」这一事实有唯一真相，
  /// 既不会重复 push，也不会 pop 一个还没 push 的 handler（见 dispose）。
  bool _backBlocked = false;
  /// 是否已排入帧后回调：合并同一帧内的多次切换，只落定一次。
  bool _backSyncScheduled = false;

  /// 请求把返回拦截同步为 [block] —— **必须在 build 之外调用**。
  ///
  /// 两条独立的理由，别混淆：
  ///
  /// 1. **为什么返回拦截改用 BackButtonListener**：go_router 13.2.5 的
  ///    `popRoute()` 在「根 Navigator 只有 shell、分支也没有可 pop 路由」时
  ///    直接 `return false`，根本不调用 `maybePop()`，所以挂在 Shell 上的
  ///    `PopScope(canPop: false)` 从未被咨询（详见 `AppScaffold` 类文档）。
  ///    现在的 `BackButtonListener` 直接读 [BackBlocker] 注册表消费返回。
  ///
  /// 2. **为什么 push/pop 仍要排到帧后**：build 期间修改全局状态
  ///    （[BackBlocker] 的注册表）会被 Flutter 判定为「构建中改状态」，
  ///    抛出 `setState() or markNeedsBuild() called during build`，中断本次
  ///    build。与返回能否生效无关，但会引发别的构建问题。
  ///
  /// 实现：改选中态时只登记「期望」，真正的 push/pop 排到帧后执行；
  /// `_wantBackBlock`（期望）与 `_backBlocked`（真实注册状态）分开维护，
  /// 保证 dispose 时不会 pop 一个从未 push 过的 handler。
  void _syncBackBlock(bool block) {
    if (block == _wantBackBlock) return; // 期望没变：无需排队
    _wantBackBlock = block;
    if (_backSyncScheduled) return; // 已有帧后回调，届时按最新期望落定
    _backSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _backSyncScheduled = false;
      // 页面已销毁：注册/注销交给 dispose 处理（此处不能再碰 BackBlocker，
      // 否则可能为一个已卸载页面留下拦截器）。
      if (!mounted) return;
      if (_wantBackBlock == _backBlocked) return; // 已与期望一致
      if (_wantBackBlock) {
        // 带上本页的分支 key：切到别的 tab 后本页仍被 IndexedStack 保活，
        // 不能让它消费别处的返回键（见 BackBlocker 类文档）。
        BackBlocker.push(
          _backHandler,
          branch: branchKeyOf(GoRouterState.of(context).matchedLocation),
        );
      } else {
        BackBlocker.pop(_backHandler);
      }
      _backBlocked = _wantBackBlock;
    });
  }

  @override
  void initState() {
    super.initState();
    _displayColumnsF = ref.read(settingsProvider).gridColumns.toDouble();
    _settleAnim.addListener(_onSettleTick);
    _settleAnim.addStatusListener(_onSettleStatus);
    // 初始选中态同步一次返回拦截：`ref.listen` 只在选中集**变化**时回调，
    // 页面首次构建时若已有选中（如分支被重建），需要这里兜住。
    // initState 位于 build 之外，登记期望后由帧后回调真正 push，安全。
    _syncBackBlock(ref.read(selectionProvider).isNotEmpty);
    // 手势引导（R13）：首次使用自动弹出（跳过/看完都写已读标记）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      GestureCoach.maybeShowOnce(context);
    });
  }

  @override
  void dispose() {
    // 只有**确实 push 过**（_backBlocked）才需要 pop。若 push 还躺在帧后
    // 回调队列里没执行：回调里的 `if (!mounted) return` 会跳过它（等于从未
    // 注册），此时 _backBlocked 仍为 false，这里也就不 pop —— 状态自洽。
    // 反过来若已注册，则必须 pop，否则拦截器会随页面卸载残留在全局栈里，
    // 让 Shell 的 canPop 永远为 false（返回键彻底失效）。
    if (_backBlocked) {
      _backBlocked = false;
      BackBlocker.pop(_backHandler);
    }
    _settleAnim.dispose();
    _dragSelect.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 将 [photos] 按 [Photo.displayTime]（拍摄时间优先）的年月日分组，
  /// 保持原有顺序。
  ///
  /// 返回的分组顺序与 [photos] 中各照片首次出现的日序一致；当 [groupByDay]
  /// 为 false 时返回单组（整体作为一组，无日期头）。
  List<_PhotoGroup> _buildGroups(List<Photo> photos, bool groupByDay) {
    if (!groupByDay) {
      return <_PhotoGroup>[_PhotoGroup(label: '', photos: photos)];
    }
    final List<_PhotoGroup> groups = <_PhotoGroup>[];
    final Map<String, _PhotoGroup> index = <String, _PhotoGroup>{};
    for (final Photo p in photos) {
      final String key = _dayLabel(p.displayTime);
      final _PhotoGroup? existing = index[key];
      if (existing != null) {
        existing.photos.add(p);
      } else {
        final _PhotoGroup g = _PhotoGroup(label: key, photos: <Photo>[p]);
        index[key] = g;
        groups.add(g);
      }
    }
    return groups;
  }

  /// 将时间戳转换为日期头文本：今天 / 昨天 / 前天 / yyyy年M月d日。
  static String _dayLabel(DateTime d) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime that = DateTime(d.year, d.month, d.day);
    final int diff = today.difference(that).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '昨天';
    if (diff == 2) return '前天';
    return '${d.year}年${d.month}月${d.day}日';
  }

  // —— 捏合连续缩放（R10）+ 列数持久化（R3）——

  /// 捏合过程中每帧上报的连续列数：直接驱动布局（列宽随手指连续过渡）。
  void _onPinchColumns(double columnsF) {
    _settleAnim.stop();
    if (!mounted) return;
    setState(() => _displayColumnsF = columnsF);
  }

  /// 捏合进入/结束：结束时把连续列数平滑收敛到最近整数
  /// （系统开启「减少动态效果」时瞬时收敛，R7 reduce-motion），
  /// 并把最终整数列数持久化（R3：跨会话保留）。
  void _onPinchStateChanged(bool pinching) {
    if (!mounted) return;
    if (pinching) {
      _settleAnim.stop();
      setState(() {});
      return;
    }
    final int target = _pinchTracker.columns;
    final double from = _displayColumnsF;
    final bool reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion || (from - target).abs() < 0.01) {
      _displayColumnsF = target.toDouble();
      setState(() {});
      _persistColumns();
      return;
    }
    _settleFrom = from;
    _settleTarget = target;
    _settleAnim.forward(from: 0);
  }

  /// 收敛动画逐帧回调：连续值沿 easeOutCubic 逼近目标整数。
  void _onSettleTick() {
    if (!mounted) return;
    const Curve curve = Curves.easeOutCubic;
    setState(() {
      _displayColumnsF = _settleFrom +
          (_settleTarget - _settleFrom) * curve.transform(_settleAnim.value);
    });
  }

  /// 收敛动画完成：锁定整数列数并持久化。
  void _onSettleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    _displayColumnsF = _settleTarget.toDouble();
    _persistColumns();
    setState(() {});
  }

  /// 把捏合得到的最终列数写入持久化设置（R3：跨会话保留）。
  void _persistColumns() {
    ref.read(settingsProvider.notifier).setGridColumns(_pinchTracker.columns);
  }

  /// 命中测试：返回指针下的照片（含其屏幕矩形，供纵列连选通道判定）。
  ///
  /// 基于每个网格项的 GlobalKey，与具体布局无关，分组视图同样适用。
  /// 矩形按需缓存（见 [_hitRectsDirty]），一次拖动内只重建一次。
  GridHit<int>? _hitPhoto(Offset global) {
    // 先把命中点裁到滚动视口内：拖到 AppBar / 筛选条 / 底部操作栏上方时，
    // 视口外（cacheExtent 里）仍有已布局的瓦片，它们的矩形可能跨过视口边界
    // 被这个点命中——用户会看到一张**根本看不见的照片**被选中。自动滚动到
    // 顶/底时最容易触发（`_edgeSpeed` 只按 dy 判断边缘区，向上不设上限）。
    final RenderBox? viewport =
        _scrollViewKey.currentContext?.findRenderObject() as RenderBox?;
    if (viewport != null) {
      final Rect vp = viewport.localToGlobal(Offset.zero) & viewport.size;
      if (!vp.contains(global)) return null;
    }
    if (_hitRectsDirty) {
      final Map<int, Rect> next = <int, Rect>{};
      for (final MapEntry<int, GlobalKey> entry in _itemKeys.entries) {
        final RenderBox? box =
            entry.value.currentContext?.findRenderObject() as RenderBox?;
        if (box == null) continue;
        next[entry.key] = box.localToGlobal(Offset.zero) & box.size;
      }
      _hitRects = next;
      _hitRectsDirty = false;
    }
    for (final MapEntry<int, Rect> entry in _hitRects.entries) {
      if (entry.value.contains(global)) {
        return GridHit<int>(item: entry.key, rect: entry.value);
      }
    }
    return null;
  }

  /// 按需重建派生数据（id 列表 / 下标映射 / 分组），数据源变了才重算。
  ///
  /// [photos] 用**实例身份**判断是否变化：provider 每次推新数据都是新
  /// List，而选中集变化不会换实例，所以拖拽连选时这里直接命中缓存。
  ///
  /// [missingIds]：源文件已确认失效的照片 id 集合。它变化时必须重算（否则
  /// 刚判定失效的照片还留在列表里），但它是 Set、每次都是同一批内容的新实例
  /// 未必成立，所以用 [setEquals] 比内容而不是比身份。
  ///
  /// 返回**数据源是否变化**（不含 missingIds 变化）：调用方据此决定要不要
  /// 再排一次可用性校验——只有真的换了新列表才值得重新校验，否则会因为
  /// 「发现失效 → 过滤 → 重建」而反复排队，把整库都查一遍。
  bool _ensureDerived(
    List<Photo> photos,
    bool groupByDay,
    Set<int> missingIds,
  ) {
    if (identical(photos, _derivedSource) &&
        groupByDay == _derivedGroupByDay &&
        setEquals(missingIds, _derivedMissing)) {
      return false;
    }
    final bool sourceChanged = !identical(photos, _derivedSource) ||
        groupByDay != _derivedGroupByDay;
    _derivedSource = photos;
    _derivedGroupByDay = groupByDay;
    _derivedMissing = missingIds;

    // 过滤掉「源文件已确认失效」的照片。
    // 只影响展示，**不动数据库**：文件将来恢复（或用户重装相册）时记录还能用。
    // id 为 null 的照片（理论上不该存在）保留，避免因为脏数据把它们莫名吞掉。
    final List<Photo> visible = missingIds.isEmpty
        ? photos
        : <Photo>[
            for (final Photo p in photos)
              if (p.id == null || !missingIds.contains(p.id)) p,
          ];
    _visiblePhotos = visible;

    final List<int> ids = <int>[];
    final Map<int, int> indexById = <int, int>{};
    for (final Photo p in visible) {
      final int? id = p.id;
      if (id == null) continue;
      indexById[id] = ids.length;
      ids.add(id);
    }
    _ids = ids;
    _indexById = indexById;
    // 清理已不在当前列表中的网格项 key，避免长期使用残留。
    _itemKeys.removeWhere(
      (int id, GlobalKey k) => !indexById.containsKey(id),
    );
    _groups = _buildGroups(visible, groupByDay);
    // 布局与可见项都变了：命中矩形缓存作废。
    _hitRectsDirty = true;
    return sourceChanged;
  }

  /// 日期头「全选」：把该组全部照片加入选择集。
  void _selectAllGroup(_PhotoGroup group) {
    final Set<int> current = Set<int>.from(ref.read(selectionProvider));
    bool changed = false;
    for (final Photo p in group.photos) {
      final int? id = p.id;
      if (id != null && current.add(id)) changed = true;
    }
    if (changed) ref.read(selectionProvider.notifier).state = current;
  }

  /// 多选态「全选」：把当前筛选下的全部照片加入选择集。
  ///
  /// 已全选时该按钮变为「取消全选」。超过 [kSelectAllConfirmThreshold]
  /// 张时先弹确认——一次选中几百张再误点删除的代价太高。
  static const int kSelectAllConfirmThreshold = 100;

  Future<void> _toggleSelectAll(List<Photo> photos) async {
    final List<int> ids = <int>[
      for (final Photo p in photos)
        if (p.id != null) p.id!,
    ];
    if (ids.isEmpty) return;
    final Set<int> current = ref.read(selectionProvider);
    if (ids.every(current.contains)) {
      ref.read(selectionProvider.notifier).state = <int>{};
      return;
    }
    if (ids.length > kSelectAllConfirmThreshold) {
      final bool? ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('全选照片'),
          content: Text('将选中当前筛选下的全部 ${ids.length} 张照片，确定继续？'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('全选'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    ref.read(selectionProvider.notifier).state = ids.toSet();
  }

  @override
  Widget build(BuildContext context) {
    final PhotoFilter baseFilter = ref.watch(gridFilterProvider);
    // 卷过滤叠加在全局筛选条件之上：分类/已用/日期筛选在卷内依然可用。
    final PhotoFilter filter = widget.volumeId == null
        ? baseFilter
        : baseFilter.copyWith(volumeId: widget.volumeId);
    final AsyncValue<List<Photo>> photosAsync =
        ref.watch(photoListProvider(filter));
    final Set<int> selectedIds = ref.watch(selectionProvider);
    final bool hasSelection = selectedIds.isNotEmpty;
    final List<Photo> allPhotos = photosAsync.valueOrNull ?? const <Photo>[];
    final AppSettings settings = ref.watch(settingsProvider);
    final bool groupByDay = settings.groupByDay;
    // 源文件已确认失效的照片 id（会话级缓存，见 [MediaAvailability]）。
    final Set<int> missingIds = ref.watch(mediaAvailabilityProvider);
    // 派生数据（可见照片 / id 列表 / 下标映射 / 分组）在这里统一准备：数据源
    // 与失效集合都没变就是一次 identical + setEquals 判断，选中变化不会重算。
    final bool sourceChanged = _ensureDerived(allPhotos, groupByDay, missingIds);
    // 列表数据变化 → 帧后 fire-and-forget 校验一批「还没校验过」的照片。
    // 不能在这里 await（会让首帧卡住），也不能每帧都排（会顺着滚动反复查）。
    if (sourceChanged && allPhotos.isNotEmpty && !_verifyScheduled) {
      _verifyScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _verifyScheduled = false;
        if (!mounted) return;
        // 传原始列表而不是过滤后的：校验要覆盖全部照片，过滤交给 Provider
        // 的失效集合驱动。
        ref.read(mediaAvailabilityProvider.notifier).verify(allPhotos);
      });
    }
    // 已全选：当前筛选下每张（有 id 的）照片都在选中集里。
    //
    // 先用「数量相等」短路：绝大多数时候是「选了其中几张」，数量不等直接
    // 判定 false，不必再遍历上万张。只有数量相等（很可能真的全选）时才逐
    // 个 contains 校验，兼顾正确性与成本。
    final bool allSelected = _ids.isNotEmpty &&
        selectedIds.length >= _ids.length &&
        _ids.every(selectedIds.contains);
    // 设置异步加载完成 / 设置页重置后回读列数：
    // 仅在静止（非捏合、非收敛动画中）时覆盖，避免与手势/动画互抢（R3）。
    if (!_pinchTracker.pinching &&
        !_settleAnim.isAnimating &&
        _pinchTracker.columns != settings.gridColumns) {
      _pinchTracker.applyColumns(settings.gridColumns);
      _displayColumnsF = settings.gridColumns.toDouble();
    }
    // 多选态 → 拦截系统返回（返回=退出多选，而非退出软件）。
    //
    // **不在 build 里直接调 `_syncBackBlock(hasSelection)`**（旧实现踩的坑：
    // 会 setState during build，导致 canPop 不更新、返回直接退出软件）。
    // 改用 ref.listen：回调在「选中集变更的那一刻」触发（手势/按钮回调中，
    // 不在 build 内），再由 `_syncBackBlock` 排到帧后落定。
    //
    // 这里必须用监听而不是在各个改选中的地方逐个调用：选中集是
    // `selectionProvider`（全局 StateProvider），写入点散落在本文件之外——
    // `PhotoGridItem` 的点按/长按（photo_grid_item.dart:160-166）、
    // `MultiSelectBar` 的「清空选择」（multi_select_bar.dart:132）都会直接改它，
    // 本页无从拦截。监听才能覆盖全部入口。
    // ref.listen 在 build 内调用是合规用法（flutter_riverpod 每次 build 会先
    // 关掉上一批订阅再重新注册），它只是「登记期望」，不在 build 中触碰
    // BackBlocker，因此不会重现旧的 setState-during-build 问题。
    // 初始值（页面首次构建时若已有选中）由 initState 里的那次同步兜住。
    // 筛选条件一变就清空选中。
    //
    // 否则会出现「选中集里的照片已经不在当前列表里」的状态：底部仍显示
    // 「已选 N 张」，但用户一张都看不到；此时点分享/删除会作用到看不见的
    // 照片上——这既反直觉也有数据风险。Android 相册类应用切筛选时都退出
    // 多选，这里保持一致。
    ref.listen<PhotoFilter>(
      gridFilterProvider,
      (PhotoFilter? previous, PhotoFilter next) {
        if (previous != null && previous != next) {
          ref.read(selectionProvider.notifier).state = <int>{};
        }
      },
    );
    ref.listen<Set<int>>(
      selectionProvider,
      (Set<int>? previous, Set<int> next) => _syncBackBlock(next.isNotEmpty),
    );
    // 照片被判定失效后，把它从选中集里摘掉。
    //
    // 否则会出现「已选 5 项」但网格里只看得到 3 张：失效的两张已被过滤，
    // 选中集却还留着它们，批量分享/删除会作用到看不见的记录上（与切筛选
    // 时清空选中是同一个道理）。这里只摘失效的那些，不动其它选中项。
    // 用 ref.listen（回调在状态变更那一刻触发，不在 build 内）而不是在
    // build 里直接改，避免 setState during build。
    ref.listen<Set<int>>(
      mediaAvailabilityProvider,
      (Set<int>? previous, Set<int> next) {
        if (next.isEmpty) return;
        final Set<int> current = ref.read(selectionProvider);
        if (current.isEmpty) return;
        if (!current.any(next.contains)) return; // 无交集：无需处理
        ref.read(selectionProvider.notifier).state = <int>{
          for (final int id in current)
            if (!next.contains(id)) id,
        };
      },
    );

    return PopScope(
      // 选择态下：返回应"退出选中界面"而非退出软件；非选择态则正常返回（到达根则退出）。
      canPop: !hasSelection,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          ref.read(selectionProvider.notifier).state = <int>{};
        }
      },
      child: Scaffold(
        appBar: AppBar(
          // —— 顶部栏信息分层（对齐 Google 相册）——
          //
          // 相册的批量操作（标已用/标未用/归分类/分享/删除）全部留在底部
          // [MultiSelectBar]，顶部只承担「已选 N 项 + ✕ + 全选」这类**导航与
          // 状态信息**，与 Google 相册的信息层级一致：
          //   · 左：✕ 退出多选（Android 惯例，关闭动作在左侧）；
          //   · 中：已选 N 项（这是状态描述，不是页面标题）；
          //   · 右：全选/取消全选。多选态**隐藏搜索**——搜索是「离开当前
          //     上下文」的动作，与「正在挑照片准备批量处理」的意图冲突，
          //     且腾出的位置正好给全选图标。
          //
          // 非多选态 leading 传 null：相册页是 Shell 的根分支，本来就无返回
          // 按钮，显式写 null 是为了让「只有多选态才有 leading」这件事在代码
          // 里一目了然，不依赖 AppBar 的自动推断。
          leading: hasSelection
              ? IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: '取消多选',
                  onPressed: () =>
                      ref.read(selectionProvider.notifier).state = <int>{},
                )
              : null,
          title: hasSelection
              ? Text('已选 ${selectedIds.length} 项')
              : Text(widget.title ?? '相册'),
          actions: <Widget>[
            if (hasSelection)
              // 多选态：只保留「全选 / 取消全选」。
              // tooltip 用「所有照片」而不是「全选」，与日期组头的「全选」
              // （只作用于该日期组）区分开，避免两个「全选」语义混淆。
              IconButton(
                icon: Icon(allSelected ? Icons.deselect : Icons.select_all),
                tooltip: allSelected ? '取消全选所有照片' : '全选所有照片',
                // 全选基于**过滤后**的可见照片：失效照片已经不在网格里，
                // 若还把它们选进选中集，会出现「已选 N 项」但只看得到更少
                // 的照片，批量操作作用到看不见的记录上。
                onPressed: () => _toggleSelectAll(_visiblePhotos),
              )
            else
              // 全局搜索入口（R9）：独立 /search 页。仅非多选态出现。
              IconButton(
                icon: const Icon(Icons.search),
                tooltip: '搜索',
                onPressed: () => context.push('/search'),
              ),
          ],
          // B6：分类 + 状态 + 日期 + 星期几 筛选条。
          //
          // 多选态**不给筛选入口**：筛选一变就会清空选中（见 build 里的
          // ref.listen(gridFilterProvider)），而筛选条的 Chip 就在网格正上方，
          // 挑照片时手滑点一下，整批选中瞬间消失且没有任何提示。
          //
          // 但**高度必须保持 48**：早期版本多选态直接 `bottom: null`，AppBar
          // 一下子矮了 48dp，整个网格跟着往上跳一截（真机实测位移约 61px）——
          // 用户正在按的那张照片会在指尖下移走，感觉像"点错/界面抖了一下"。
          // 所以这里换成同样 48dp 的操作提示条，布局零位移，顺带把「按住拖动
          // 可以连选」这条不明显的手势教给用户。
          bottom: hasSelection
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(48),
                  child: _SelectionHintBar(),
                )
              : const PreferredSize(
                  preferredSize: Size.fromHeight(48),
                  child: FilterBar(),
                ),
        ),
        body: photosAsync.when(
          data: (List<Photo> photos) {
            // 用**过滤后**的可见照片判断空态：源文件全部失效时，应当和
            // 「一张照片都没有」表现一致（提示去导入），而不是留一屏破图。
            if (_visiblePhotos.isEmpty) {
              // 区分两种"空"：真的没有照片，还是被筛选筛空了。
              // 之前一律提示"请先到导入页"，用户明明有照片却被指去导入，
              // 属于误导。
              final bool filterActive = filter != const PhotoFilter();
              return AppEmptyState(
                icon: filterActive
                    ? Icons.filter_alt_off_outlined
                    : Icons.photo_library_outlined,
                title: filterActive ? '没有符合当前筛选条件的照片' : '还没有任何照片',
                message: filterActive
                    ? '换个分类或状态看看，也可以清除全部筛选。'
                    : '到「导入」页从系统相册引用导入，仅记录引用、不复制文件。',
                action: filterActive
                    ? FilledButton.tonalIcon(
                        icon: const Icon(Icons.filter_alt_off),
                        label: const Text('清除筛选'),
                        onPressed: () => ref
                            .read(gridFilterProvider.notifier)
                            .state = const PhotoFilter(),
                      )
                    : FilledButton.icon(
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('去导入照片'),
                        onPressed: () => context.go('/import'),
                      ),
              );
            }
            // 当前上下文的照片 id 列表与分组：走缓存（选中变化时不重算），
            // 详见 [_ensureDerived]。
            final List<int> ids = _ids;
            final Map<int, int> indexById = _indexById;
            final List<_PhotoGroup> groups = _groups;
            final bool showHeader = groupByDay;

            final Widget grid = NotificationListener<ScrollNotification>(
              // 滚动会移动所有瓦片的屏幕矩形：命中缓存必须作废，否则连选
              // 命中用的是滚动前的位置（自动滚动时指针不动，尤其明显）。
              onNotification: (ScrollNotification n) {
                _hitRectsDirty = true;
                return false; // 继续向上冒泡（不影响其它监听者）
              },
              child: Listener(
                // 连选 + 捏合手势层：Listener（原始指针）不参与手势竞技场——
                // GestureDetector 的拖动会被网格滚动在竞技中抢走导致连选失效。
                // 单指拖动 → 连选；双指 → 捏合调节列数（终止连选、禁滚）。
                behavior: HitTestBehavior.translucent,
                onPointerDown: (PointerDownEvent e) {
                  // 新手势开始：布局可能刚变过（分组/列数），矩形缓存作废。
                  _hitRectsDirty = true;
                  _pinchTracker.handleDown(e.pointer, e.position);
                  if (_pinchTracker.pinching) {
                    _dragSelect.cancel(); // 进入捏合：终止连选
                    return;
                  }
                  _dragSelect.onPointerDown(e.pointer, e.position);
                },
              onPointerMove: (PointerMoveEvent e) {
                _pinchTracker.handleMove(e.pointer, e.position);
                if (_pinchTracker.pinching) return;
                _dragSelect.onPointerMove(e.pointer, e.position);
              },
              onPointerUp: (PointerUpEvent e) {
                _pinchTracker.handleUp(e.pointer);
                _dragSelect.end(e.pointer);
              },
              onPointerCancel: (PointerCancelEvent e) {
                _pinchTracker.handleUp(e.pointer);
                _dragSelect.end(e.pointer);
              },
              child: CustomScrollView(
                key: _scrollViewKey,
                controller: _scrollController,
                physics: _dragSelect.selecting || _pinchTracker.pinching
                    ? const NeverScrollableScrollPhysics()
                    : null,
                slivers: <Widget>[
                  for (final _PhotoGroup group in groups) ...<Widget>[
                    if (showHeader && group.label.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Container(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          // 垂直 padding 取 4（而非 8）：日期头恒定高度 =
                          // 48（「全选」按钮占位）+ 4×2 = 56dp。取 4 是为了让
                          // 未选中态尽量贴近原有的紧凑观感（改前约 36dp）。
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 4,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                group.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _groupCountLabel(group.photos),
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                              // 把右侧入口推到行尾：日期与张数靠左，入口靠右。
                              const Spacer(),
                              // 日期头右侧常驻入口（对齐 Google 相册）：
                              // - 非多选态显示「选择」：点它把**该组全部照片**
                              //   设为选中集（替代，而非累加）并立即进入多选，
                              //   省掉「长按一张再逐个补」的步骤；
                              // - 多选态显示「全选」：把该组累加进当前选中集。
                              //
                              // M3 触控目标：交互元素点击区至少 48x48dp。
                              //
                              // 关键：按钮**常驻**（不再用 Visibility 按状态显隐），
                              // 行高因此与选中态无关。之前必须靠
                              // `Visibility(maintainSize: true)` 恒定占位，是因为
                              // 一旦按 `if (hasSelection)` 插入/移除按钮：未选中时
                              // 这行高度由旁边 fontSize:15 的日期文字决定（约 20dp），
                              // 有选中项时插入的 TextButton 带
                              // minimumSize: Size(48,48)，Row 高度就从 20dp 撑到
                              // 48dp，下面所有网格整体下移约 28dp——用户看到的就是
                              // 「点一下照片选中，照片整体往下挪」。常驻后
                              // 行高恒为 48 + 4×2（容器垂直 padding）= 56dp，
                              // 选中/取消都不位移，也不再需要占位技巧。
                              // padding 取 4 而不是 8，是为了让日期头尽量贴近原有的
                              // 紧凑观感（约 36dp → 56dp，且恒定）。
                              //
                              // 也不要为了消位移把 minimumSize 改小（32dp 之类）：
                              // 既违反 M3 的 48x48 触控目标、点击变难，也会让行高
                              // 重新随状态变化而位移。
                              TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                ),
                                onPressed: () {
                                  if (!hasSelection) {
                                    // 进入多选：直接选中该组（**替代**选中集，
                                    // 不是累加）。此刻用户意图是「从这一组
                                    // 开始挑」，若保留旧选中会让他看不到自己
                                    // 到底选了哪些。
                                    final Set<int> ids = <int>{
                                      for (final Photo p in group.photos)
                                        if (p.id != null) p.id!,
                                    };
                                    if (ids.isNotEmpty) {
                                      ref
                                          .read(selectionProvider.notifier)
                                          .state = ids;
                                    }
                                    return;
                                  }
                                  // 已在多选态：累加进当前选中集。
                                  _selectAllGroup(group);
                                },
                                child: Text(hasSelection ? '全选' : '选择'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.all(2),
                      sliver: SliverGrid(
                        gridDelegate: ContinuousColumnsGridDelegate(
                          // 连续列数 → 列宽随手指连续过渡（R10）；
                          // 收敛到整数后与 FixedCrossAxisCount 布局一致。
                          columnsF: _displayColumnsF,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (BuildContext context, int index) {
                            final Photo p = group.photos[index];
                            final int? pid = p.id;
                            final int idx = pid != null
                                ? (indexById[pid] ?? index)
                                : index;
                            return PhotoGridItem(
                              key: pid != null
                                  ? (_itemKeys.putIfAbsent(
                                      pid, () => GlobalKey()))
                                  : null,
                              photo: p,
                              photoIds: ids,
                              index: idx,
                            );
                          },
                          childCount: group.photos.length,
                          // T4.1/R6：网格项无状态需要保活，关掉 keep-alive
                          // 减少滚动时的元素管理开销（十万级列表受益明显）。
                          addAutomaticKeepAlives: false,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            );
            // 右侧年月快速滚动条（scrubber）。
            //
            // 必须作为 grid 的**兄弟节点**叠在上层，而不是塞进 grid 的
            // [Listener] 子树：Listener 不参与手势竞技场，子树里的任何指针
            // 事件都会被它收到——滚动条若在子树内，按住它拖动会被
            // [_dragSelect] 当成拖拽连选（多选态下会误选/误取消）。
            // 作为兄弟节点后，指针落在滚动条上根本不会进入 Listener 子树。
            //
            // 只在分组 ≥3 时出现：只有一两天（或关闭按天分组）的列表不需要
            // 快速定位，留着反而挡住最右一列瓦片的点击区。
            return Stack(
              children: <Widget>[
                Positioned.fill(child: grid),
                // 仅此一处：scrubber 在 grid 之上（后插入 = 画在上面）。
                if (groups.length >= 3)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    width: YearScrubber.kHitWidth,
                    child: YearScrubber(
                      controller: _scrollController,
                      // rows 不在这里算：行数依赖当前列数，捏合过程中会变，
                      // 交给 scrubber 用它拿到的 columnsF 现算。
                      groups: <({String label, int count})>[
                        for (final _PhotoGroup g in groups)
                          (label: g.label, count: g.photos.length),
                      ],
                      columnsF: _displayColumnsF,
                      // spacing 必须与上方 ContinuousColumnsGridDelegate 的
                      // spacing（默认 2）一致，否则气泡的组高估算会偏。
                      spacing: 2,
                      showHeader: showHeader,
                    ),
                  ),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text('加载失败：$error')),
        ),
        bottomNavigationBar: const MultiSelectBar(),
      ),
    );
  }
}

/// 多选态下顶部的 48dp 提示条（占位 + 手势教学）。
///
/// 存在的唯一理由是**保持 AppBar 高度不变**：多选态若把筛选条整个摘掉，
/// 顶部会瞬间矮 48dp，整个网格跟着上跳，用户手指正按着的那张照片会在指尖
/// 下移走。这里用同高的条填住这块空间，同时把「按住拖动可连选」这条不
/// 明显的手势直接写在界面上——比放在引导里更可能在需要时被看到。
class _SelectionHintBar extends StatelessWidget {
  const _SelectionHintBar();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: <Widget>[
            Icon(Icons.touch_app_outlined,
                size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '轻点加减选，按住拖动可连选',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
