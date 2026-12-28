import 'package:flutter/foundation.dart';

/// 返回拦截注册表（多选态系统返回退出的修复）。
///
/// 背景：`StatefulShellRoute.indexedStack` 的分支页面位于**内嵌 Navigator**
/// 中，且整个 Shell 在根 Navigator 里只有一个路由。按系统返回时 go_router
/// 的 `GoRouterDelegate.popRoute()` 会发现「哪一层都没有可 pop 的路由」，
/// **直接 `return false`**（根本不会调用 `maybePop()`），所以分支页面里的
/// `PopScope` 以及 Shell 外层的 `PopScope` 都不会被咨询 —— 表现为多选态
/// 按返回直接退出软件。详见 `AppScaffold` 类文档里的源码引用。
///
/// 方案：分支页面把 [BackHandler] 注册到本注册表；Shell（[AppScaffold]）
/// 用 **`BackButtonListener`**（不是 PopScope！它跑在
/// `RouterDelegate.popRoute()` 之前）统一拦截：有活跃拦截器时由栈顶处理器
/// 消费本次返回（如"清除选中"），没人消费则返回 false 交回 go_router 默认
/// 行为（根页面 → 退出软件）。
///
/// ## 为什么要按分支隔离（[branch] 参数）
///
/// 四个 tab 被 `StatefulShellRoute.indexedStack` **长期保活**：用户切到
/// 「导入」页时，相册页并没有销毁，它注册的拦截器还挂在栈上。原来的
/// `handleBack()` 从栈顶逐个问，于是「在导入页按返回」会被**不可见的相册页**
/// 消费掉——相册页悄悄清空了自己的选中集，导入页上什么都没发生，用户只会
/// 觉得「返回键失灵了一次」。
///
/// 现在每个处理器带一个分支 key（见 [branchKeyOf]），`handleBack` 只问
/// 与当前分支匹配的处理器。
///
/// 用法（ConsumerState 分支页面）：注册/注销**不要放在 build 里**
/// （改 [count] 会在 build 期间触发监听者重建，见各页 `_syncBackBlock`
/// 的说明），应在改变选中集的入口处调用：
/// ```dart
/// late final BackHandler _backHandler = () { ... }();
/// bool _wantBackBlock = false;   // 期望
/// bool _backBlocked = false;     // 已真正 push
/// void _syncBackBlock(bool block) { /* 记录期望 + 帧后 push/pop */ }
/// // push: BackBlocker.push(_backHandler, branch: _branchKey);
/// // dispose：if (_backBlocked) BackBlocker.pop(_backHandler);
/// ```
typedef BackHandler = bool Function();

/// 取路由位置的「分支 key」：多段路径只取第一段。
///
/// 分支页面与 [AppScaffold] 必须用**同一个函数**算出同一个 key，否则隔离
/// 就会失效（页面注册在一个 key 上、Shell 用另一个 key 去问）。
///
/// 例：`/` → `''`；`/import` → `import`；`/classify` → `classify`；
/// `/photo/12` → `photo`。
String branchKeyOf(String location) {
  final String p = location.startsWith('/') ? location.substring(1) : location;
  final int slash = p.indexOf('/');
  return slash < 0 ? p : p.substring(0, slash);
}

class BackBlocker {
  BackBlocker._();

  /// 一个注册项：分支 key + 处理器。
  static final List<({String branch, BackHandler handler})> _entries =
      <({String branch, BackHandler handler})>[];

  /// 活跃拦截器数量（驱动 Shell 的 PopScope.canPop，需可监听）。
  static final ValueNotifier<int> count = ValueNotifier<int>(0);

  /// 注册拦截器。
  ///
  /// [branch] 为路由分支 key（见 [branchKeyOf]）；留空表示「任何分支都算」，
  /// 仅用于没有分支概念的场景（测试、单页应用）。
  static void push(BackHandler handler, {String branch = ''}) {
    _entries.add((branch: branch, handler: handler));
    count.value = _entries.length;
  }

  static void pop(BackHandler handler) {
    _entries.removeWhere((({String branch, BackHandler handler}) e) =>
        identical(e.handler, handler));
    count.value = _entries.length;
  }

  /// 系统返回被 Shell 拦截后分发：从栈顶询问同分支的处理器。
  ///
  /// [branch] 为**当前**分支 key：只有同分支（或未限定分支）的处理器会被
  /// 咨询。这样不可见 tab 的处理器不会偷偷消费返回键。
  static bool handleBack({String? branch}) {
    for (int i = _entries.length - 1; i >= 0; i--) {
      final ({String branch, BackHandler handler}) e = _entries[i];
      if (branch != null && e.branch.isNotEmpty && e.branch != branch) {
        continue; // 不是当前分支的处理器：跳过
      }
      if (e.handler()) return true;
    }
    return false;
  }
}
