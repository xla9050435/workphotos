import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:work_photos/widgets/back_blocker.dart';

/// 系统返回的统一处理：注册给 [BackButtonListener]。
///
/// 返回 true = 本次返回已被本 App 消费（如「退出多选」）；
/// 返回 false = 交回 go_router / Flutter 的默认行为（关闭上层弹层，或在根
/// 页面时退出应用）。
///
/// [context] 用 [AppScaffold] 自身的 context：`BackButtonListener` 比
/// go_router 的 `popRoute()` 更早拿到返回，所以**必须先让压在上面的路由
/// （确认导入对话框等）优先消费**，否则会出现「对话框开着、按返回却把多选
/// 清空、对话框还在」的怪现象。见下方 `routeAbove` 判断。
Future<bool> _onBackButtonPressed(
  BuildContext context,
  StatefulNavigationShell shell,
) async {
  // 本工程有**两个** Navigator：
  //   外层 MaterialApp(home: PermissionGate)  → 一个 Navigator
  //   内层 RouterApp → MaterialApp.router      → go_router 的 Navigator
  // `rootNavigator: true` 拿到的是**最外层**那个，而不是 go_router 用的那个，
  // 所以不能只用它判断「上面有没有弹层」。三条规则按顺序执行：
  final NavigatorState? nearest = Navigator.maybeOf(context);
  final NavigatorState? outermost =
      Navigator.maybeOf(context, rootNavigator: true);

  // 1) 弹层挂在更外层（`showModalBottomSheet(useRootNavigator: true)`）：
  //    这类路由不归 go_router 管，交给它 popRoute 是弹不掉的，按返回会像
  //    「什么都没发生」甚至直接退出应用。这里直接 pop 掉最外层的那一层。
  if (outermost != null &&
      !identical(outermost, nearest) &&
      outermost.canPop()) {
    await outermost.maybePop();
    return true; // 已消费：关掉弹层就是本次返回的全部语义
  }

  // 2) 本层 Navigator 上还有对话框/弹层：让路给 go_router 的 popRoute。
  if (nearest != null && nearest.canPop()) {
    debugPrint('[BackBlocker] back passed to route above (dialog/sheet)');
    return false;
  }

  // 3) 没有上层路由：交给业务拦截器（退出多选等）。
  //
  // 只问**当前分支**的处理器：四个 tab 被 IndexedStack 长期保活，相册页
  // 注册的拦截器在用户切到「导入」后依然挂在栈上。不隔离的话，在导入页按
  // 返回会被不可见的相册页消费——相册悄悄清掉自己的选中集，导入页上什么
  // 都没发生。
  final String branch = branchKeyOf(
    GoRouter.of(context).routeInformationProvider.value.uri.path,
  );
  final bool consumed = BackBlocker.handleBack(branch: branch);
  // 无条件 debugPrint（release 包同样输出）：真机装包后用
  //   adb logcat | grep BackBlocker
  // 就能确认「按返回时到底有没有拦截器、有没有被消费」，这是排查
  // 「按返回直接退出」最直接的一条证据。
  debugPrint('[BackBlocker] back consumed=$consumed branch=$branch '
      'handlers=${BackBlocker.count.value}');
  if (consumed) return true;

  // 4) 不在首页 tab：返回应先回到「相册」tab，而不是直接退出应用。
  //    Material 的返回语义是「逐层向上」，底部导航的非首个目的地之上还有
  //    一个"首页"层级；用户从「导入」按一次返回就退出会显得很突兀。
  //
  //    注意**不能**用 `StatefulNavigationShell.of(context)`：那个查找依赖
  //    一个插在 Shell 子树内部的 InheritedWidget，而 [AppScaffold] 正是
  //    builder 返回的那个 widget（在 scope 之外），`of` 内部的 `!` 会直接
  //    抛 "Null check operator used on a null value"——异常让本次返回没有
  //    被消费，用户看到的是「按返回直接退出应用」。直接用构造参数里的
  //    shell 实例即可（它就是同一个对象）。
  if (shell.currentIndex != 0) {
    shell.goBranch(0);
    return true;
  }
  return false;
}

/// 底部导航 Shell（B6，Material 3 NavigationBar）。
///
/// 由 [StatefulShellRoute.indexedStack] 的 [StatefulNavigationShell] 驱动，
/// 渲染四页（相册 / 分类 / 导入 / 我的）并维护各分支的页面栈与状态。
/// 点击底部导航项时调用 [StatefulNavigationShell.goBranch] 切换分支。
///
/// ## 返回键：为什么用 [BackButtonListener]，而不是 PopScope（别改回去！）
///
/// go_router 13.2.5 的 `GoRouterDelegate.popRoute()`
/// （`go_router/lib/src/delegate.dart:54-78`）逻辑是：
///
/// ```dart
/// NavigatorState? state = navigatorKey.currentState;
/// if (state == null) return false;
/// if (!state.canPop()) state = null;   // 根 Navigator 只有 shell 一个路由 → null
/// RouteMatchBase walker = currentConfiguration.matches.last;
/// while (walker is ShellRouteMatch) {
///   if (walker.navigatorKey.currentState?.canPop() ?? false) {
///     state = walker.navigatorKey.currentState;   // 分支 Navigator 也没有可 pop 的路由
///   }
///   walker = walker.matches.last;
/// }
/// if (state != null) return state.maybePop();
/// final GoRoute lastRoute = currentConfiguration.last.route;
/// if (lastRoute.onExit != null && navigatorKey.currentContext != null) {
///   return !(await lastRoute.onExit!(navigatorKey.currentContext!));
/// }
/// return false;   // ← 单 tab 根页（本 App 的常态）走到这里
/// ```
///
/// 关键在最后：`state == null` 时**直接 `return false`，根本不会调用
/// `maybePop()`**，于是任何 `PopScope`（`canPop: false` /
/// `onPopInvokedWithResult`）**从未被咨询** —— 之前挂在这里的
/// `PopScope(canPop: blockers == 0)` 在 go_router 这条路径上是**死代码**。
/// `popRoute()` 返回 false 后，`WidgetsBinding.handlePopRoute()` 认为没有
/// 任何观察者处理本次返回，于是调用 `SystemNavigator.pop()` —— **退出软件**。
///
/// 正确做法是 [BackButtonListener]：它注册到
/// `Router.of(context).backButtonDispatcher`（这里就是 GoRouter 自己 new 的
/// `RootBackButtonDispatcher`，见 `go_router/lib/src/router.dart:186`），
/// 并 `createChildBackButtonDispatcher()..addCallback(...)..takePriority()`
/// 抢到优先级。`BackButtonDispatcher.invokeCallback()` 会**先问子分发器**
/// （也就是本组件），返回 true 就直接结束，压根不会走到
/// `RouterDelegate.popRoute()`。也就是说它跑在 go_router 的 popRoute 之前，
/// 这正是 `PopScope` 拿不到的位置。
///
/// ## 已知边界：压在 shell 之上的弹层
///
/// 因为拦截器比 `popRoute()` 更早执行，弹层必须先被让路，否则「对话框开着
/// 按返回」会变成「清空多选、对话框还在」。当前实现用
/// `Navigator.maybeOf(context, rootNavigator: true).canPop()` 判断，
/// 覆盖 `showDialog`（默认 `useRootNavigator: true`，落在根 Navigator）。
/// **分支 Navigator 上的弹层（`showModalBottomSheet` 默认
/// `useRootNavigator: false`）不在判断范围内**：那类弹层请显式传
/// `useRootNavigator: true`，让它也落到根 Navigator 上（顺带能盖住底部
/// 导航栏，视觉上也更正确）；否则多选态下打开该弹层按返回，会先清空多选
/// 而不是关闭弹层。
///
/// M3 规范（material.io/foundations）：
/// - NavigationBar 适用于 3~5 个顶级目的地（当前 4 个）；
/// - 标签常显（不允许纯图标导航）；
/// - 选中态用填充图标 / 未选中用轮廓图标区分；
/// - 活动指示器（pill）默认 secondaryContainer，不覆盖。
class AppScaffold extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const AppScaffold({super.key, required this.navigationShell});

  /// 当前平台可见的导航目的地（顺序即显示顺序）。
  ///
  /// - 桌面：馆藏 / 分类 / 导入 / 我的 —— 电脑是"档案馆"，先看有哪些卷宗；
  /// - 移动：相册 / 分类 / 导入 / 我的 —— 手机是"采集端"，打开就该看照片。
  List<_NavDest> get _dests => _isDesktop
      ? const <_NavDest>[
          _NavDest(0, Icons.inventory_2_outlined, Icons.inventory_2, '馆藏'),
          _NavDest(2, Icons.category_outlined, Icons.category, '分类'),
          _NavDest(3, Icons.download_outlined, Icons.download, '导入'),
          _NavDest(4, Icons.person_outlined, Icons.person, '我的'),
        ]
      : const <_NavDest>[
          _NavDest(1, Icons.grid_view_outlined, Icons.grid_view, '相册'),
          _NavDest(2, Icons.category_outlined, Icons.category, '分类'),
          _NavDest(3, Icons.download_outlined, Icons.download, '导入'),
          _NavDest(4, Icons.person_outlined, Icons.person, '我的'),
        ];

  static bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// 把当前分支下标映射回"可见列表"的下标。
  ///
  /// 若当前分支不在可见列表里（例如桌面端通过深链进了 /grid），
  /// 归到第 0 项，避免 `NavigationBar` 因越界断言崩溃。
  int get _selectedVisibleIndex {
    final int i = _dests.indexWhere(
      (_NavDest d) => d.branchIndex == navigationShell.currentIndex,
    );
    return i >= 0 ? i : 0;
  }

  @override
  Widget build(BuildContext context) {
    // 注意：这里必须是 MaterialApp.router 的 Router 子树内的位置——
    // BackButtonListener 依赖 `Router.of(context)` 找到祖先 Router，
    // 本组件由 StatefulShellRoute.indexedStack 的 builder 渲染，正处在
    // routerDelegate 构建出的子树里，满足前提（详见类文档）。
    //
    // 回调是 per-build 闭包（而不是顶层函数）：需要 AppScaffold 的 context
    // 去判断「上面是否还有可 pop 的弹层」。代价是切 tab 重建时会走一次
    // BackButtonListener.didUpdateWidget 里的 remove/add/takePriority，
    // 三次轻量调用，可接受。
    return BackButtonListener(
      // Flutter 的 `onBackButtonPressed` 是 `ValueGetter<Future<bool>>`，
      // Flutter 会 await 其结果（BackButtonDispatcher.invokeCallback）。
      // 但 `handlePopRoute`（binding.dart）的语义是：**只要 observer 抛异常**，
      // 就 catch + `FlutterError.reportError`，然后**照样往下走到
      // `SystemNavigator.pop()` → 退出 App**。也就是说 handler 抛异常 ≈
      // 直接退出，即使不崩进程。
      //
      // 这里给 `_onBackButtonPressed` 兜 try/catch：内部 `await outermost.maybePop()`
      // 在与分享 / 归入分类面板自行 pop 竞态时可能抛错，兜住后返回 false，
      // 保证按返回永远不会因为边界异常而杀掉整个应用。
      // 全局异步异常兜底另见 main.dart 的 runZonedGuarded。
      onBackButtonPressed: () async {
        try {
          return await _onBackButtonPressed(context, navigationShell);
        } catch (error, stack) {
          debugPrint('[BackBlocker] back handler error: $error\n$stack');
          return false;
        }
      },
      child: Scaffold(
        // navigationShell 即当前激活分支的页面（StatefulShellRoute 已用
        // IndexedStack 维持各分支状态）。
        body: navigationShell,
        bottomNavigationBar: NavigationBar(
          // 导航栏显示的是"可见目的地"，而 goBranch 收的是**分支下标**。
          // 桌面端用馆藏替换相册作为第一项，两者下标不同，必须显式映射
          // （直接把 visibleIndex 传给 goBranch 会跳错分支）。
          selectedIndex: _selectedVisibleIndex,
          onDestinationSelected: (int visibleIndex) =>
              navigationShell.goBranch(_dests[visibleIndex].branchIndex),
          destinations: <Widget>[
            for (final _NavDest d in _dests)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// 一个导航目的地：显示信息 + 对应的 shell 分支下标。
class _NavDest {
  final int branchIndex;
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _NavDest(this.branchIndex, this.icon, this.selectedIcon, this.label);
}
