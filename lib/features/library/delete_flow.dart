import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/data/repositories/photo_repository.dart';
import 'package:work_photos/providers/photo_provider.dart';
import 'package:work_photos/providers/selection_provider.dart';

/// 删除照片的统一流程（多选操作栏与详情页共用）。
///
/// 流程：二次确认（区分「删除文件」与「仅删除导入数据」）→ 执行删除 →
/// 结果提示（「仅删除数据」模式额外提供「撤销」）。两种删除语义差别很大，
/// 必须在确认框里讲清楚：
/// - **删除文件**：从设备相册永久删除原图，并移除本软件的引用记录；
/// - **仅删除数据**：保留设备原图，只移除本软件的引用记录。
///
/// [clearSelection] 为 true 时删除后清空多选集（多选条用），详情页单张删除
/// 传 false，避免影响其它页面的选中态。
///
/// 返回 true 表示确实执行了删除，调用方据此决定是否退出详情页。
Future<bool> confirmAndDeletePhotos(
  BuildContext context,
  WidgetRef ref,
  List<Photo> photos, {
  bool clearSelection = true,
}) async {
  if (photos.isEmpty) return false;

  // 返回：0=取消 / 1=仅删数据 / 2=删除文件
  final int? choice = await showDialog<int>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: Text(photos.length == 1
          ? '删除这张照片'
          : '删除选中的 ${photos.length} 张照片'),
      content: const Text(
        '请选择删除方式：\n\n'
        '• 仅删除导入数据：保留设备上的原图，只移除本软件的引用记录（可撤销）。\n'
        '• 删除文件：从设备相册中永久删除原图，并移除本软件的引用记录。',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(0),
          child: const Text('取消'),
        ),
        // 破坏性操作不做视觉主按钮：把它降级成红色文字按钮，主按钮留给
        // 安全的默认选项。行业惯例（iOS 删除确认、Google 的 destructive
        // action）都是「安全项实心、危险项文字」，拇指落下时不该正好压在
        // 「永久删除原图」上。
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(2),
          style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error),
          child: const Text('删除文件'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(1),
          child: const Text('仅删除数据'),
        ),
      ],
    ),
  );
  if (choice == null || choice == 0) return false; // 取消
  if (!context.mounted) return false;
  final bool deleteFile = choice == 2;

  // 永久删除原图再过一道确认：
  // 第一层对话框里两行说明很容易被滑过去，而这一档**不可恢复**（没有撤销、
  // 文件也不进回收站）。多一次点击换一个不可逆操作，是值得的。
  if (deleteFile) {
    final bool? really = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('永久删除设备原图？'),
        content: Text(
          photos.length == 1
              ? '这张照片的原图将从设备相册中永久删除，无法恢复，也无法撤销。'
              : '这 ${photos.length} 张照片的原图将从设备相册中永久删除，'
                  '无法恢复，也无法撤销。',
        ),
        actions: <Widget>[
          FilledButton.tonal(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('改用「仅删除数据」'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(ctx).colorScheme.error),
            child: const Text('仍要永久删除'),
          ),
        ],
      ),
    );
    if (really != true) return false;
    if (!context.mounted) return false;
  }

  // 仓储与 ScaffoldMessenger 提前取出并捕获给撤销回调：
  // 「撤销」是在 SnackBar 上被点的，那时本页可能已经 pop（详情页删除成功后
  // 立刻返回列表），`ref` / `context` 都已失效；提前拿到的这两个对象仍可用
  // （photoRepositoryProvider 是全局 Provider，messenger 是 MaterialApp 根上
  // 那个，都不随本页销毁）。
  final PhotoRepository repo = ref.read(photoRepositoryProvider);
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

  // 仅「仅删数据」模式可撤销：引用记录能按原 id 完整重建（含分类归属）；
  // 「删除文件」时设备原图已被永久删除，恢复半条记录没有意义，故不抓快照。
  //
  // 顺序关键：快照必须在 deletePhotos **之前**取，否则行与关联都已删掉。
  List<DeletedPhotoSnapshot>? undoSnapshot;
  late final ({int dbDeleted, int deviceDeleted, int deviceFailed}) res;
  try {
    undoSnapshot = deleteFile ? null : await repo.snapshotForUndo(photos);
    res = await repo.deletePhotos(photos, deleteFiles: deleteFile);
  } catch (e) {
    // 取快照或写库失败：不能再往下走（否则会静默停留在原页面，用户以为
    // 删除成功）。给出明确失败提示，选中集保持不变，方便重试。
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('删除失败：$e')));
    }
    return false;
  }

  if (clearSelection) {
    ref.read(selectionProvider.notifier).state = <int>{};
  }
  if (!context.mounted) return true;

  // 文案必须和实际结果一致：「删除文件」模式下设备删除失败的记录是被
  // **保留**的（可以重试），不能笼统说成「已删除 N 张」。
  final String msg;
  if (!deleteFile) {
    msg = '已移除 ${res.dbDeleted} 条引用数据（设备原图保留）';
  } else if (res.deviceFailed == 0) {
    msg = '已删除 ${res.dbDeleted} 张照片（设备原图与引用数据均删除）';
  } else if (res.dbDeleted == 0) {
    msg = '${res.deviceFailed} 张设备原图删除失败，记录已保留，可稍后重试';
  } else {
    msg = '已删除 ${res.dbDeleted} 张；另有 ${res.deviceFailed} 张设备原图'
        '删除失败，其记录已保留，可稍后重试';
  }
  final List<DeletedPhotoSnapshot>? undo = undoSnapshot;
  messenger.showSnackBar(
    SnackBar(
      content: Text(msg),
      // 快照为空（没有可恢复的行）时不显示按钮，避免出现「点了没反应」的撤销。
      action: (undo == null || undo.isEmpty)
          ? null
          : SnackBarAction(
              label: '撤销',
              // SnackBarAction.onPressed 是同步签名：这里把异步的撤销流程
              // 交给 unawaited，异常在 _undoDelete 内部捕获，不会变成
              // 未处理的异步异常。
              onPressed: () => unawaited(_undoDelete(repo, messenger, undo)),
            ),
    ),
  );
  return true;
}

/// 执行「撤销删除」并给出结果提示。
///
/// 单独抽成顶层函数而不是内联进 [SnackBarAction.onPressed]，是为了集中处理
/// 失败：撤销是一次异步写库（事务），若异常冒出去就变成未处理的异步异常
/// （日志噪音 + 用户侧表现为「点了撤销什么都没发生」）。
///
/// [repo] 与 [messenger] 由调用方提前捕获，原因见 [confirmAndDeletePhotos]
/// 里的注释——回调触发时页面可能已经销毁。
Future<void> _undoDelete(
  PhotoRepository repo,
  ScaffoldMessengerState messenger,
  List<DeletedPhotoSnapshot> snapshot,
) async {
  try {
    await repo.restoreFromSnapshot(snapshot);
  } catch (e) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text('撤销失败：$e')));
    }
    return;
  }
  if (messenger.mounted) {
    messenger.showSnackBar(
      SnackBar(content: Text('已恢复 ${snapshot.length} 张照片')),
    );
  }
}
