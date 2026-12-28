import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/volumes.dart';
import 'package:work_photos/features/library/photo_grid_page.dart';
import 'package:work_photos/providers/archive_provider.dart';

/// 卷内浏览：某个卷的照片网格。
///
/// 复用 [PhotoGridPage]（分组/筛选/多选/连选/缩略图缓存全部继承），
/// 只是把数据源按 `volumeId` 收窄，并把标题换成卷名。
///
/// 卷处于离线/失联/只读状态时**不进入网格**，而是给出明确提示 ——
/// 让用户看到一片空白会以为照片丢了。
class VolumeDetailPage extends ConsumerWidget {
  final int volumeId;

  const VolumeDetailPage({super.key, required this.volumeId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<VolumeRow?> async =
        ref.watch(volumeByIdProvider(volumeId));

    return async.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (Object e, StackTrace s) => Scaffold(
        appBar: AppBar(title: const Text('卷宗')),
        body: Center(child: Text('读取卷信息失败：$e')),
      ),
      data: (VolumeRow? vol) {
        if (vol == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('卷宗')),
            body: const Center(child: Text('这个卷已不在索引中。')),
          );
        }

        if (vol.status != VolumeStatus.ok) {
          return Scaffold(
            appBar: AppBar(title: Text(vol.name)),
            body: _UnavailableView(volume: vol),
          );
        }

        return PhotoGridPage(volumeId: volumeId, title: vol.name);
      },
    );
  }
}

/// 卷不可用时的说明页。
class _UnavailableView extends StatelessWidget {
  final VolumeRow volume;
  const _UnavailableView({required this.volume});

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    final String reason;
    final IconData icon;
    switch (volume.status) {
      case VolumeStatus.offline:
        reason = '这个卷所在的磁盘当前没有接入（可能是移动硬盘或 NAS）。'
            '接回来之后点「重试」即可，照片和分类都在。';
        icon = Icons.usb_off_outlined;
      case VolumeStatus.missing:
        reason = '记录的路径已经不存在了 —— 文件夹可能被改名、移动或删除。\n'
            '回到馆藏页，在卷卡片菜单里选「重新定位」，把它指向新的位置。';
        icon = Icons.folder_off_outlined;
      case VolumeStatus.readOnly:
        reason = '这个卷是只读的（光盘或只读共享），可以浏览，但无法保存分类修改。';
        icon = Icons.lock_outline;
      default:
        reason = '这个卷当前不可用。';
        icon = Icons.error_outline;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 52, color: s.onSurfaceVariant),
            const SizedBox(height: 16),
            Text('${VolumeStatus.label(volume.status)}：${volume.name}',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Text(
              reason,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: s.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text(
              volume.rootPath,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => context.go('/archive'),
              child: const Text('回到馆藏'),
            ),
          ],
        ),
      ),
    );
  }
}
