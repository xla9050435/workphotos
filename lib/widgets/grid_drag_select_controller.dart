import 'dart:async';

import 'package:flutter/widgets.dart';

/// 一次网格命中：命中的网格项与其在屏幕上的矩形。
///
/// [item] 的相等性语义由宿主类型决定（int 用 `==`，photo_manager 的
/// AssetEntity 重写了基于 id 的 `==`）。[rect] 保留给宿主扩展判定
/// （[GridDragSelectController.decideAxis]）使用，控制器内部不再依赖它。
class GridHit<T> {
  final T item;
  final Rect rect;

  const GridHit({required this.item, required this.rect});
}

/// 连选拖动的轴向意图（判定一次后锁定，避免拖动中反复横跳）。
///
/// 两个「连选」值的**行为不同**，这是本文件唯一需要记住的不对称：
///
/// - [horizontal]：手指在**同一行内**横向移动，只 toggle 途经的单格。
///   **绝不按列展开**——按列展开会把同一列上下几十行全部选中，而那些格子
///   根本不在手指所在行（用户原话：「横着滑动会把不属于本行的相片也选中」）。
/// - [verticalColumn]：手指跨行移动，命中一格时把**该行整行**展开
///   （由宿主提供 [GridDragSelectController.rowHits]），形成「竖滑一行选中
///   一行」的橡皮筋手感。
///
/// 两个值都只在长按门槛达成后才会出现，普通滑动仍是滚动意图。
enum DragSelectAxis {
  /// 横向主导：横向拖动连选。只 toggle 手指经过的**单格**。
  horizontal,

  /// 纵向主导且起点命中网格项：纵向拖动连选。命中一格时展开**该行整行**
  /// （宿主提供 [GridDragSelectController.rowHits] 时；未提供则逐格）。
  /// 起点落在网格空白处时视为滚动，见 [scroll]。
  verticalColumn,

  /// 纵向主导但起点未命中网格项（空白/组头起手）：滚动意图，交给列表滚动。
  scroll,
}

/// 网格拖动连选共享状态机（T2.2）：相册页与导入页共用同一套连选语义。
///
/// 宿主通过回调注入差异点（命中测试、选中集读写、滚动控制器），控制器
/// 内部收敛全部公共逻辑：长按门控、最小拖动位移、轴向判定（横滑连选 /
/// 纵列连选 / 滚动三值）、插值采样防跳格、**逐格双向 toggle**、边缘自动
/// 滚动（滚动由定时器驱动，指针不动也持续命中，并做滚动坐标补偿）。
///
/// 选中语义对齐 iOS 相册：「手指经过的每一格按它当前的状态切换」——没选中的
/// 选中、已选中的取消。所以拖回去经过已选中的格子会把它取消；也不存在
/// 「经过一格就把整行都选中」那种主流相册都没有的行为。
///
/// 长按门控（[kLongPressDelay]）：只有「按住不动达成长按门槛后继续拖动」
/// 才进入连选；普通滑动（含手指轨迹略斜的纵滑）一律视为滚动意图、不选中
/// 也不取消选中——修复多选态下想滚动却因手略斜把已选中照片逐个取消的误触。
///
/// 用法：Listener 四转发 [onPointerDown] / [onPointerMove] / [end]（up 与
/// cancel 同，都要带 `event.pointer`；控制器只认第一根按下的手指，其余指针
/// 的事件自动忽略），进入捏合时调 [cancel]；宿主布局 physics 在 [selecting]
/// 为 true 时禁滚；dispose 前调用 [dispose] 取消定时器。
class GridDragSelectController<T> {
  GridDragSelectController({
    required this.hasSelection,
    required this.hitTest,
    required this.isSelected,
    required this.onAdd,
    required this.onRemove,
    required this.scrollController,
    required this.viewportKey,
    this.onStateChanged,
    this.decideAxis,
    this.rowHits,
  });

  /// 当前是否处于选择态：仅选择态才允许连选（与相册页语义一致）。
  final bool Function() hasSelection;

  /// 命中测试：指针（屏幕坐标）下的网格项，无则 null。
  final GridHit<T>? Function(Offset global) hitTest;

  /// [item] 当前是否已被选中（用于决定该格 toggle 的方向：加还是减）。
  final bool Function(T item) isSelected;

  /// 连选「加」命中：把 [item] 加入选择集（宿主负责去重与刷新）。
  final void Function(T item) onAdd;

  /// 连选「减」命中：把 [item] 移出选择集。
  final void Function(T item) onRemove;

  /// 网格滚动控制器：边缘自动滚动使用。
  final ScrollController scrollController;

  /// 网格滚动视口的 key：用于取视口屏幕矩形，判定上/下边缘触发区。
  final GlobalKey viewportKey;

  /// 连选状态变化通知（进入/退出连选）：宿主据此 setState 刷新 physics。
  final VoidCallback? onStateChanged;

  /// 自定义轴向判定扩展点：返回 null 则走默认判定（横滑连选 / 纵列连选 / 滚动）。
  final DragSelectAxis? Function(
      Offset delta, Offset global, GridHit<T>? downHit)? decideAxis;

  /// 整行连选：返回与 [hit] **同一行**的全部网格项（含 [hit] 自身）。
  ///
  /// **只用于纵向拖动**（[DragSelectAxis.verticalColumn]）：命中一格 → 该行
  /// 整行选中，形成「竖滑一行、选中一行」的橡皮筋手感。横向拖动**永远不会**
  /// 调用本回调，横向恒为逐格。
  ///
  /// 宿主用各网格项渲染后 rect 的 `top` 判定同行（比按 index 换算整行稳：
  /// 列数可变，捏合缩放走连续列数时索引换算是错的）。未提供时纵向也回退为
  /// 「逐格 toggle」。
  final List<GridHit<T>> Function(GridHit<T> hit)? rowHits;

  /// 同一行判定的容差（逻辑像素）：同一行的项 rect.top 完全一致，用极小
  /// 容差规避 localToGlobal 的浮点误差即可，远小于行高。
  /// 宿主实现 [rowHits] 时也应使用同一容差做行匹配。
  static const double rowEpsilon = 1.0;

  /// 最小拖动位移（逻辑像素）：低于该值的移动视为点按，不进入连选。
  /// 对齐 Flutter 触摸 slop（kTouchSlop=18）：低于它的移动 tap 手势本就
  /// 不会提交，避免连选置位与点按切换在临界位移上双重触发。
  static const double kDragStartThreshold = 18;

  /// 插值采样步长（逻辑像素）：小于平均格子尺寸的一半，保证不跳格。
  static const double kSampleStep = 20;

  /// 距视口上/下边缘小于该值时触发自动滚动。
  static const double kAutoScrollEdge = 80;

  /// 单次 tick（16ms）的最大滚动量：12px/tick ≈ 720px/s；越贴近边缘越快。
  static const double kAutoScrollMaxSpeed = 12;

  /// 长按判定时长：按下后持续按住超过该时长，才允许本次拖动进入连选。
  ///
  /// 对齐 Flutter 默认长按（500ms），略提前到 400ms：宿主的长按回调
  /// （onLongPress）一旦先触发就已把起点项加入选择集，"长按选中后继续拖"
  /// 需要能衔接到连选，因此门槛略早于 500ms。
  static const Duration kLongPressDelay = Duration(milliseconds: 400);

  // —— 长按门控 ——
  /// 长按门控定时器：按下后持续按住超过 [kLongPressDelay] 才置位
  /// [_longPressEligible]。松手/取消/dispose 时取消。
  Timer? _longPressTimer;
  /// 本次按下是否已达到"长按"门槛（达到后才允许连选）。
  ///
  /// 这是「多选态下在已选中照片上纵滑却被逐个取消选中」的根因修复：
  /// 原先位移一过 [kDragStartThreshold] 就判轴向并进入连选，用户手指轨迹
  /// 略斜（dx 稍大于 dy）即被判成横向橡皮筋，沿路把已选中项逐个取消。
  /// 现在普通滑动一律不判轴向、不置 [_selecting]，滚动意图完全交还列表。
  bool _longPressEligible = false;

  // —— 拖动中状态 ——
  /// 当前占用本控制器的指针 id。
  ///
  /// 多指场景必须分流：第二根手指按下时会先被宿主登记给捏合跟踪器（进入
  /// 捏合后宿主会调 [cancel]），但两根手指「几乎同时按下」时第二次
  /// [onPointerDown] 可能在捏合标志置位之前到达，于是会覆盖 [_downPos] /
  /// [_downHit]；此后再按新的基准算位移，一趟拖动会被拆成两段斜线，出现
  /// 莫名其妙的成片选中。同理，第二根手指抬起时若走 [end] 会把仍在拖动的
  /// 第一根手指的状态整个清掉。因此只认第一个按下且未抬起的指针，
  /// 其余指针的事件一律忽略。
  int? _activePointer;
  /// 连选中（期间宿主应禁用网格滚动，松手恢复）。
  bool _selecting = false;
  /// 当前连选轴向（判定后锁定）：整带连选时决定带是行还是列。
  DragSelectAxis? _axis;
  /// 轴向是否已判定：判定一次后锁定。已判定且非连选 → 滚动意图，
  /// 本次拖动不再进入连选（否则多选态下页面将永远无法滚动）。
  bool _axisDecided = false;
  /// 上一次处理过的整行 top：同一行不重复处理，防闪烁。
  ///
  /// 只有纵向整行连选会写它；横向逐格路径不碰（横向用 [_lastHitItem] 去重）。
  double? _lastRowTop;
  /// 指针按下位置：最小拖动位移的基准。
  Offset? _downPos;
  /// 按下时命中的网格项：连选起点（也用于轴向判定「是否从格子上起手」）。
  GridHit<T>? _downHit;
  /// 上一次真正处理过的格子。
  ///
  /// 两个作用：
  /// 1. 插值采样会对同一格重复命中（[_processHit] 按 [kSampleStep] 补点），
  ///    没有它同一格会被反复 toggle 成闪烁；连续经过同一格时直接跳过。
  /// 2. 只有「离开该格、经过别的格、再回到它」才算拖回，那时才会再次 toggle
  ///    —— 这正是 iOS 相册「拖回去取消」的手感。
  T? _lastHitItem;

  // —— 边缘自动滚动 ——
  Timer? _autoScrollTimer;
  /// 最近一次指针位置：滚动由定时器驱动，指针不动也需要它做命中测试。
  Offset? _lastPointerPos;
  /// 上次连选采样点：插值采样起点（修快速滑动漏选），松手清空。
  Offset? _lastSamplePos;

  /// 是否连选中（宿主 physics 据此禁滚）。
  bool get selecting => _selecting;

  /// 指针按下：记录基准位置、按下命中与**采样起点**，并启动长按门控定时器。
  ///
  /// 采样起点必须从按下位置开始：若置空等待首次 move 才开始采样，
  /// 快速滑动时首个 move 事件可能已越过 1-2 个格子，该段路径不参与
  /// 命中——表现为「有时有格子不会被选中」（漏选 bug 根因之一）。
  void onPointerDown(int pointer, Offset global) {
    // 多指分流：已有活动指针时不接管（第二个指针属于捏合/其它手势）。
    if (_activePointer != null && _activePointer != pointer) return;
    _activePointer = pointer;
    _downPos = global;
    _downHit = hitTest(global);
    _lastSamplePos = global;
    // 长按门控复位：每次按下都重新计时，保证连续两次拖动之间状态干净
    // （上一次拖动的 eligible 不会泄漏到本次）。
    _longPressEligible = false;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(kLongPressDelay, () {
      _longPressEligible = true;
      // 达标前指针可能已因「滚动意图」移动过一段（按下即滑的情形）：此刻把
      // 拖动基准对齐到当前指针，让后续位移 / 轴向判定 / 插值采样都从「长按
      // 完成的那一刻」起算。否则达标后的首次 move 会把「按下点 → 当前点」
      // 整段路径当成连选轨迹，沿斜线一次性刷选一大片（新的误选来源）。
      // 正常长按（达标时指针未动）下 downPos == p，本分支不生效。
      final Offset? p = _lastPointerPos;
      final Offset? downPos = _downPos;
      if (p != null && downPos != null && p != downPos) {
        _downPos = p;
        _downHit = hitTest(p);
        _lastSamplePos = p;
      }
    });
  }

  /// 指针移动：按需进入连选，并处理途经网格项的选中/取消。
  ///
  /// 触发条件：处于选择态 且 本次按下已达成**长按门槛**（见 [kLongPressDelay]）
  /// 且 指针位移超过 [kDragStartThreshold]。
  /// 「长按选中后不松手继续滑动」同样会进入连选（长按回调已把起点网格项
  /// 加入选择集，随后的 move 事件满足条件；Listener 不参与手势竞技）。
  void onPointerMove(int pointer, Offset global) {
    if (_activePointer != pointer) return; // 非活动指针（第二根手指）：忽略
    final Offset? downPos = _downPos;
    if (downPos == null) return; // 无按下基准：不处理（防多点触控脏状态）
    // 记录最新指针位置：必须放在 hasSelection() 判断**之前**。
    // 这个值有两个消费者：① 长按达标瞬间用它对齐拖动基准；② 自动滚动 tick
    // 用它做命中测试。早期版本先 `if (!hasSelection()) return;` 再记录，
    // 结果「未选中 → 长按」（截图里最常见的起手方式）这一段永远拿不到指针
    // 位置，达标对齐分支永不生效。
    _lastPointerPos = global;
    // —— 长按门控（本次修复核心）——
    // 未达成门槛前，任何方向的滑动都视为滚动意图：不判轴向、不置
    // [_selecting]、不触发 onAdd/onRemove，指针事件全部放行给列表滚动。
    // 这修掉了「多选态下在已选中照片上想纵滑，却因手略斜（dx 略大于 dy）
    // 被判成横向橡皮筋、沿途把已选中项逐个取消」的误触。
    if (!_longPressEligible) {
      // 门槛达成前位移已超触摸 slop → 这一定是滑动/滚动意图：取消长按计时，
      // 本次按下彻底不再进入连选（对齐 Flutter 长按在 kTouchSlop 处取消的
      // 语义）。否则「用户慢慢滚动，手指按住超过 400ms」会在滚动途中达成
      // 门槛，随后把滚动手势劫持成连选——原 bug 只是被延后 400ms 复现。
      if ((global - downPos).distance > kDragStartThreshold) {
        _longPressTimer?.cancel();
        _longPressTimer = null;
      }
      return;
    }
    if (!hasSelection()) return; // 未进入选择态：不连选
    if (_axisDecided && !_selecting) return; // 已判定为滚动：交给列表
    final Offset delta = global - downPos;
    if (delta.distance < kDragStartThreshold) {
      return; // 位移过小：视为点按/未拖动
    }
    if (!_axisDecided) {
      final DragSelectAxis axis =
          decideAxis?.call(delta, global, _downHit) ??
              _defaultDecideAxis(delta, global, _downHit);
      _axisDecided = true; // 判定一次后锁定
      if (axis == DragSelectAxis.scroll) return;
      _axis = axis; // 记录轴向：整带连选据此决定带是行还是列
      _selecting = true;
      // 进入连选前先**停住惯性**：用户"甩一下列表再长按"时，宿主把 physics
      // 换成 NeverScrollableScrollPhysics 只影响**新的**滚动手势，已经开始的
      // ballistic 动画照样跑完整条曲线。表现为：手指按住不动，列表还在往下
      // 滑，一路把途经的照片全选中（或全取消）。
      _freezeScroll();
      // 起手随拖动**立即生效**（对齐 Google 相册：长按出现对勾后拖动就开始选）：
      // 起点格未选中则选中它，已选中则保持原状。
      // 起点**不参与 toggle**——长按回调可能已经把它选中了，再 toggle 会立刻
      // 把它取消掉（用户会看到「长按选中，一拖就没了」）。
      // 同时把 [_lastHitItem] 预置为起点：手指还停在起点格时的插值补点因此
      // 会被跳过，不会把它 toggle 掉。
      final GridHit<T>? down = _downHit;
      if (down != null) {
        _lastHitItem = down.item;
        if (!isSelected(down.item)) {
          onAdd(down.item);
        }
      }
      onStateChanged?.call();
    }
    _processHit(global);
    _handleAutoScroll(global);
  }

  /// 默认轴向判定：横向主导 → 横向连选；纵向主导且起点落在网格项上 →
  /// 纵列连选；只有起点落在网格空白处才视为滚动。
  ///
  /// 两个「连选」值现在行为一致（都只 toggle 经过的单格），区分仅用于表达
  /// 起手方向意图，供 [decideAxis] 扩展点使用。
  ///
  /// ## 为什么纵向不再检查「起点格是否已选中」
  ///
  /// 早期版本要求起点格已选中才给 [DragSelectAxis.verticalColumn]，目的是让
  /// 多选态下仍能纵滑滚动。但后来加了长按门控（[kLongPressDelay]）：**能走到
  /// 这里的调用一定已经按住满门槛**，用户意图明确是拖拽连选，不是滚动。
  /// 滚动应该走「快速滑动」路径——那种滑动在门槛达成前就超过
  /// [kDragStartThreshold]，长按定时器已被取消，根本进不到这里。
  ///
  /// 保留旧的 `isSelected` 条件会留下一个很难受的窗口：长按 400~500ms 之间
  /// （宿主的长按回调还没把该格加入选中集）开始拖动，起点「尚未选中」→
  /// 判成滚动 → 页面被带走。用户反馈的「长按后稍微上下轻移，页面就跟着动」
  /// 正是落在这个窗口里。
  DragSelectAxis _defaultDecideAxis(
      Offset delta, Offset global, GridHit<T>? downHit) {
    if (delta.dy.abs() < delta.dx.abs()) return DragSelectAxis.horizontal;
    if (downHit != null) return DragSelectAxis.verticalColumn;
    return DragSelectAxis.scroll;
  }

  /// 连选命中处理（带插值采样）：从上次采样点到当前指针位置之间按步长
  /// 补采样后再逐点命中。
  ///
  /// 修复「快速滑动有时选不中」：move 事件约每帧一个，快速拖动时两次
  /// 事件间会跳过整行网格项，直接只命中终点会漏掉中间的格子——按
  /// [kSampleStep] 插值后逐点命中，途经项全部处理。
  ///
  /// 注意：现在是**双向 toggle**，命中不再幂等（同一格命中两次会选→取消）。
  /// 因此重复采样**必须**由 [_hitAt] 里的 [_lastHitItem] 去重来兜住，
  /// 不能依赖「重复加无变化」这种旧假设。
  void _processHit(Offset global) {
    final Offset? last = _lastSamplePos;
    _lastSamplePos = global;
    if (last == null || (global - last).distance <= kSampleStep) {
      _hitAt(global);
      return;
    }
    final Offset delta = global - last;
    final int steps = (delta.distance / kSampleStep).ceil();
    for (int i = 1; i <= steps; i++) {
      _hitAt(Offset.lerp(last, global, i / steps)!);
    }
  }

  /// 单点命中：纵向拖动展开**整行**，横向拖动只处理手指下的**单格**。
  ///
  /// 由 [_processHit] 与自动滚动 tick 共用——自动滚动时指针不动，但视口滚动
  /// 使指针下的网格项持续变化，需要逐帧重新命中。
  ///
  /// **横向绝不展开整列**（本文件唯一不能写错的地方）：横向拖动时手指始终在
  /// 同一行内移动，若按 `left` 同列去展开，会把同一列上下几十行全部选中——
  /// 那些格子既不在手指所在行，也没被手指经过。这正是「横着一拖，整列都
  /// 打勾」的根因，横向恒为逐格 toggle。
  ///
  /// 纵向在提供 [rowHits] 时展开整行（「竖滑一行、选中一行」），行内按各格
  /// **当前**状态双向切换，拖回经过的行即取消。未提供 [rowHits] 时一律逐格。
  void _hitAt(Offset global) {
    final GridHit<T>? hit = hitTest(global);
    if (hit == null) return;

    // 整行连选：仅纵向生效。横向走下面的逐格路径。
    final List<GridHit<T>> Function(GridHit<T> hit)? rowHitsFn = rowHits;
    if (rowHitsFn != null && _axis == DragSelectAxis.verticalColumn) {
      final double rowTop = hit.rect.top;
      // 同一行（插值采样会重复命中）不重复处理，否则整行会被反复 toggle
      // 成闪烁。只有换行（top 变化）才处理。
      if (_lastRowTop != null && (rowTop - _lastRowTop!).abs() < rowEpsilon) {
        return;
      }
      _lastRowTop = rowTop;
      _lastHitItem = hit.item; // 记录起点，供逐格路径共用
      for (final GridHit<T> b in rowHitsFn(hit)) {
        _toggleItem(b.item);
      }
      return;
    }

    // 逐格回退：只切换手指下的那一格。
    final T item = hit.item;
    if (item == _lastHitItem) return;
    _lastHitItem = item;
    _toggleItem(item);
  }

  /// 按当前状态双向切换单项（选中 → 移除 / 未选 → 加入）。
  void _toggleItem(T item) {
    if (isSelected(item)) {
      onRemove(item);
    } else {
      onAdd(item);
    }
  }

  /// 立即终止正在进行的惯性滚动（ballistic），保持当前偏移不动。
  ///
  /// `jumpTo(当前值)` 会让 [ScrollPosition] 结束活动并 `goIdle()`——这是唯一
  /// 能在不改宿主 physics 的前提下"原地刹车"的手段（physics 只约束新手势）。
  void _freezeScroll() {
    if (!scrollController.hasClients) return;
    final ScrollPosition pos = scrollController.position;
    if (!pos.isScrollingNotifier.value) return;
    pos.jumpTo(pos.pixels);
  }

  /// 指针相对视口上/下边缘触发区的自动滚动速度（px/tick）。
  ///
  /// 上边缘为负（向上滚）、下边缘为正（向下滚）、不在触发区为 0；
  /// 越贴近视口边界越快（线性）。
  double _edgeSpeed(Offset global) {
    final RenderBox? box =
        viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return 0;
    final Rect rect = box.localToGlobal(Offset.zero) & box.size;
    if (global.dy < rect.top + kAutoScrollEdge) {
      final double depth = (rect.top + kAutoScrollEdge - global.dy)
          .clamp(0.0, kAutoScrollEdge)
          .toDouble();
      return -kAutoScrollMaxSpeed * depth / kAutoScrollEdge;
    }
    if (global.dy > rect.bottom - kAutoScrollEdge) {
      final double depth = (global.dy - (rect.bottom - kAutoScrollEdge))
          .clamp(0.0, kAutoScrollEdge)
          .toDouble();
      return kAutoScrollMaxSpeed * depth / kAutoScrollEdge;
    }
    return 0;
  }

  /// 进入/离开边缘触发区时启动或维持自动滚动（连选中才生效）。
  void _handleAutoScroll(Offset global) {
    _lastPointerPos = global;
    if (!_selecting) return;
    if (_autoScrollTimer != null) return; // 已在滚动
    if (_edgeSpeed(global) == 0) return; // 不在触发区
    _autoScrollTimer = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => _autoScrollTick(),
    );
  }

  /// 自动滚动 tick：滚动一帧后按当前指针位置重新命中，继续连选。
  void _autoScrollTick() {
    final Offset? p = _lastPointerPos;
    if (p == null || !_selecting) {
      _stopAutoScroll();
      return;
    }
    final double speed = _edgeSpeed(p);
    if (speed == 0) {
      _stopAutoScroll(); // 指针已离开触发区（等待下次 move 重启）
      return;
    }
    // 滚动控制器可能已脱离（页面切换 / 网格被替换成空态视图）：
    // 直接读 position 会抛 "ScrollController not attached to any scroll
    // views"，而这个 tick 跑在 Timer 里，异常无人捕获会每 16ms 刷一条红屏日志。
    if (!scrollController.hasClients) {
      _stopAutoScroll();
      return;
    }
    final ScrollPosition pos = scrollController.position;
    final double before = pos.pixels;
    final double target = (pos.pixels + speed)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent)
        .toDouble();
    if (target == before) {
      _stopAutoScroll(); // 已滚到头
      return;
    }
    pos.jumpTo(target);
    // 布局尚未按新偏移更新，直接用当前指针位置命中会拿到滚动前的网格项。
    // 坐标补偿：新偏移下指针下的内容 = 旧布局中 (p.y + Δoffset) 处的内容。
    _processHit(p.translate(0, target - before));
    // **必须**把采样基准还原成真实指针位置：上面传的是虚拟坐标（旧布局里
    // 的位置），若留在 [_lastSamplePos] 里，下一次真实 move 会从虚拟点插值
    // 采样到实际点——两者可能相距几十上百像素，于是沿着一条并不存在的轨迹
    // 再刷一遍格子，把刚选中的又取消掉。
    _lastSamplePos = p;
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
  }

  /// 松手 / 取消：无条件复位全部拖动状态。
  ///
  /// 滚动意图的拖动没有置位 [_selecting]，但 down 基准与方向判定同样需要
  /// 在松手时清理，供下次拖动使用。
  ///
  /// [pointer] 只处理当前活动指针的抬起：第二根手指抬起（[pointer] 与
  /// [_activePointer] 不符）时直接忽略，否则会把仍在拖动的手指状态清空，
  /// 表现为「加了一根手指又松开，连选就断了」。
  void end(int pointer) {
    if (_activePointer != pointer) return;
    _reset();
  }

  /// 无条件终止（进入捏合、宿主 dispose 前等没有具体指针的场景）。
  void cancel() => _reset();

  void _reset() {
    final bool wasSelecting = _selecting;
    _stopAutoScroll();
    // 长按门控复位：松手后未达门槛的按下不再"变成"长按（定时器已无用），
    // 也保证下一次按下从干净状态重新计时。
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _longPressEligible = false;
    _activePointer = null;
    _selecting = false;
    _axisDecided = false;
    _axis = null;
    _lastRowTop = null;
    _downPos = null;
    _downHit = null;
    _lastHitItem = null;
    _lastPointerPos = null;
    _lastSamplePos = null;
    if (wasSelecting) onStateChanged?.call();
  }

  /// 宿主 dispose 前调用：取消自动滚动与长按门控定时器。
  ///
  /// 长按定时器必须在这里取消，否则 widget 销毁后回调仍会触发，把已经失效的
  /// 控制器置为 eligible 并可能调用宿主回调（已 dispose 的 State 上 setState）。
  void dispose() {
    _stopAutoScroll();
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _longPressEligible = false;
  }
}
