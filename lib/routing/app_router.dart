import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:work_photos/core/app_theme.dart';
import 'package:work_photos/core/theme_mode_controller.dart';
import 'package:work_photos/features/classify/category_page.dart';
import 'package:work_photos/features/detail/photo_detail_page.dart';
import 'package:work_photos/features/import/import_page.dart';
import 'package:work_photos/features/library/archive_page.dart';
import 'package:work_photos/features/library/photo_grid_page.dart';
import 'package:work_photos/features/library/volume_detail_page.dart';
import 'package:work_photos/features/me/me_page.dart';
import 'package:work_photos/features/me/settings_provider.dart';
import 'package:work_photos/features/search/search_page.dart';
import 'package:work_photos/l10n/generated/app_localizations.dart';
import 'package:work_photos/widgets/app_scaffold.dart';

/// 构建应用路由树（go_router，B6）。
///
/// 结构：
/// - [StatefulShellRoute.indexedStack] 承载底部导航三页（相册 / 分类 / 导入），
///   由 [AppScaffold] 渲染底部导航栏并维持各分支页面状态；
/// - `/photo/:id` 为独立详情页（位于 Shell 之外，因此无底部导航栏）。
///
/// 各页面内部通过 Riverpod `ref.watch` 自行取数，故路由构建本身无需 [ref]。
/// 桌面端（Windows/Linux/macOS）首屏进「馆藏」，移动端首屏进「相册」。
///
/// 理由：产品定位是"手机主力 + 电脑长期存储"。手机是采集端，打开就该看到照片；
/// 电脑是档案馆，打开应先看到"有哪些卷宗"。同一条规则不靠用户配置。
bool get isDesktopPlatform =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

GoRouter buildRouter() {
  return GoRouter(
    initialLocation: isDesktopPlatform ? '/archive' : '/grid',
    // 未知路径兜底：没有 errorBuilder 时 go_router 会显示它自带的英文
    // 报错页（"Page Not Found" + 一堆路由诊断），深链失效、旧版本残留链接
    // 都会撞上。给一个能回主页的中文页，比让用户看调试信息好。
    errorBuilder: (BuildContext context, GoRouterState state) => Scaffold(
      appBar: AppBar(title: const Text('页面不存在')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(Icons.link_off, size: 48),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                '找不到这个页面。\n${state.uri}',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => context.go('/grid'),
              child: const Text('回到相册'),
            ),
          ],
        ),
      ),
    ),
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) =>
            AppScaffold(navigationShell: navigationShell),
        branches: <StatefulShellBranch>[
          // 分支 0：馆藏（/archive）——桌面端开屏默认页。
          //
          // 卷内浏览是它的子路由（/archive/:id），因此从卷返回馆藏天然走
          // 同一分支的栈，不会跳出 shell、也不会丢掉其它分支的状态。
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/archive',
                builder: (BuildContext context, GoRouterState state) =>
                    const ArchivePage(),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':id',
                    builder: (BuildContext context, GoRouterState state) {
                      final int id =
                          int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
                      return VolumeDetailPage(volumeId: id);
                    },
                  ),
                ],
              ),
            ],
          ),
          // 分支 1：相册（/grid）——移动端开屏默认页。
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/grid',
                builder: (BuildContext context, GoRouterState state) =>
                    const PhotoGridPage(),
              ),
            ],
          ),
          // 分支 2：分类（/category）。
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/category',
                builder: (BuildContext context, GoRouterState state) =>
                    const CategoryPage(),
              ),
            ],
          ),
          // 分支 3：导入（/import）。
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/import',
                builder: (BuildContext context, GoRouterState state) =>
                    const ImportPage(),
              ),
            ],
          ),
          // 分支 4：我的（/me）。
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/me',
                builder: (BuildContext context, GoRouterState state) =>
                    const MePage(),
              ),
            ],
          ),
        ],
      ),
      // 全局搜索（R9）：独立页，无底部导航栏；经相册页 AppBar 搜索图标进入。
      GoRoute(
        path: '/search',
        builder: (BuildContext context, GoRouterState state) =>
            const SearchPage(),
      ),
      GoRoute(
        path: '/photo/:id',
        builder: (BuildContext context, GoRouterState state) {
          final String idStr = state.pathParameters['id'] ?? '';
          final int id = int.tryParse(idStr) ?? 0;
          // 从 extra 读取同一筛选上下文的照片 id 列表与当前下标，
          // 用于详情页左右滑动切换；缺省则退化为单张模式。
          final Object? extra = state.extra;
          List<int>? ids;
          int? index;
          if (extra is Map<String, dynamic>) {
            if (extra['ids'] is List) {
              ids = List<int>.from(extra['ids'] as List);
            }
            if (extra['index'] is int) {
              index = extra['index'] as int;
            }
          }
          return PhotoDetailPage(
            photoId: id,
            photoIds: ids,
            initialIndex: index,
          );
        },
      ),
    ],
  );
}

/// 全局路由 Provider。
///
/// 供 [RouterApp] 读取；后续若需在路由中注入依赖，可改为
/// `Provider<GoRouter>((ref) => buildRouter(ref))` 并由页面经 [ref] 取数。
/// 全局路由 Provider。
///
/// 必须 `ref.onDispose(router.dispose)`：GoRouter 内部持有的
/// `RootBackButtonDispatcher` 是 `WidgetsBindingObserver`，不 dispose 就会
/// 在每次 ProviderScope 重建（widget/集成测试、热重启）时往全局注册表里
/// 多挂一个观察者，表现为 "A GoRouter was not disposed" 之类的泄漏告警，
/// 以及返回键被多个 dispatcher 重复处理。
final appRouterProvider = Provider<GoRouter>((ref) {
  final GoRouter router = buildRouter();
  ref.onDispose(router.dispose);
  return router;
});

/// 路由承载根组件：以 [appRouterProvider] 驱动 [MaterialApp.router]。
///
/// B6：授权后由 [PermissionGate] 经 [Navigator.pushReplacement] 进入本组件，
/// 从而在不破坏 B4 权限闸门的前提下切换到正式 go_router 路由体系。
class RouterApp extends ConsumerWidget {
  const RouterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter router = ref.watch(appRouterProvider);
    final AppSettings settings = ref.watch(settingsProvider);
    // 主题颜色（设置页点选种子色）：与权限壳的 App 保持同一来源。
    final Color seed = themeSeedFromHex(settings.themeSeedHex);
    return MaterialApp.router(
      title: 'Photo Manager',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(seed),
      darkTheme: buildDarkTheme(seed),
      themeMode: ref.watch(themeModeProvider),
      // R12：本地化（与 App 权限壳的 MaterialApp 保持同一套配置）。
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: localeFromMode(settings.localeMode),
      routerConfig: router,
    );
  }
}
