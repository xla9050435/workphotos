import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/app.dart';
import 'package:work_photos/core/utils/perf_tracker.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/metrics/usage_log.dart';
import 'package:work_photos/providers/database_provider.dart';
import 'package:work_photos/services/migration_bridge.dart';

// 兼容 B1：保留对 main 库的再导出，便于既有
// `import 'package:work_photos/main.dart'` 仍能取到 appDatabaseProvider。
export 'package:work_photos/providers/database_provider.dart'
    show appDatabaseProvider;

void main() {
  // 全 App 异步异常兜底（fix：分类完 / 分享后按返回偶发退出软件）。
  //
  // 之前没有任何兜底：未被捕获的异步异常会变成未处理的 Future 错误，
  // 直接终止应用。典型来源是系统返回键——`AppScaffold` 里的
  // `_onBackButtonPressed` 内部 `await outermost.maybePop()` 与分享 /
  // 归入分类面板自行 pop 在同一根 Navigator 上竞态时抛错，异常冒进
  // `handlePopRoute`，导致 App 退出（即便不崩进程，也会走到
  // SystemNavigator.pop 退出）。
  //
  // 这里把整个应用包进 runZonedGuarded：任何未捕获的异步异常只记录日志，
  // 不再终止进程。修复根因的最小改动另见 AppScaffold 的返回键兜底与
  // SharePanel 的一次性 pop 守卫。
  runZonedGuarded(
    () async {
      await _bootstrap();
    },
    (Object error, StackTrace stack) {
      debugPrint('[work_photos] unhandled async error:\n$error\n$stack');
    },
  );
}

Future<void> _bootstrap() async {
  // 初始化 Flutter 绑定（数据库 / 插件在 runApp 前需确保已初始化）。
  WidgetsFlutterBinding.ensureInitialized();

  // T4.2/R15：性能追踪（冷启动计时 + 帧率统计，仅线下输出）。
  PerfTracker.install();
  // T4.5/R17：线下度量（参与度指标：启动事件；失败静默不影响启动）。
  UsageLog.instance.log('app_open');

  final AppDatabase db = AppDatabase();

  // 换机迁移桥（外部命令文件 wp_migrate.json 触发；无命令文件时为空操作）。
  unawaited(MigrationBridge.runIfNeeded(db));

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
      ],
      child: const App(),
    ),
  );
}
