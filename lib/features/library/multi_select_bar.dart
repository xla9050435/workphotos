import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/features/classify/assign_category_sheet.dart';
import 'package:work_photos/features/library/delete_flow.dart';
import 'package:work_photos/features/share/share_panel.dart';
import 'package:work_photos/providers/photo_provider.dart';
import 'package:work_photos/providers/selection_provider.dart';

/// 多选操作栏（照片网格底部，B4）。
///
/// 支持：标记已用 / 未用、归入分类、分享、删除。
///
/// ## 为什么是 StatefulWidget
///
/// 「标为已用/未用」与「删除」都是一次写库操作，选中量大时耗时可达数百
/// 毫秒。原先是无状态组件、按钮永远可点：用户看不到任何进行中的迹象，
/// 自然会再点一次，于是同一条批量操作被并发跑两遍。这里用 [_busy] 在操作
/// 期间把整条操作栏置灰，既给出「正在处理」的反馈，也天然防重入。
class MultiSelectBar extends ConsumerStatefulWidget {
  const MultiSelectBar({super.key});

  @override
  ConsumerState<MultiSelectBar> createState() => _MultiSelectBarState();
}

class _MultiSelectBarState extends ConsumerState<MultiSelectBar> {
  /// 是否有一项批量操作正在执行（执行期间操作栏整体禁用）。
  bool _busy = false;

  /// 统一在一项批量操作前后翻转 [_busy]，并吞住异常。
  ///
  /// 吞异常不是「假装成功」：失败必须让用户知道，所以这里负责弹提示；
  /// 真正要避免的是异常冒到 Flutter 的错误处理里（红屏 + 无提示）。
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('操作失败：$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Set<int> selected = ref.watch(selectionProvider);
    if (selected.isEmpty) return const SizedBox.shrink();

    return BottomAppBar(
      child: Row(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('已选 ${selected.length}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          const Spacer(),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...<Widget>[
            IconButton(
              tooltip: '标记为已用',
              icon: const Icon(Icons.check_circle),
              onPressed: () => _mark(true),
            ),
            IconButton(
              tooltip: '标记为未用',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _mark(false),
            ),
            IconButton(
              tooltip: '归入分类',
              icon: const Icon(Icons.label),
              onPressed: _assignCategory,
            ),
            IconButton(
              tooltip: '分享',
              icon: const Icon(Icons.share),
              onPressed: _share,
            ),
            IconButton(
              tooltip: '删除',
              icon: const Icon(Icons.delete_outline),
              onPressed: _confirmDelete,
            ),
          ],
        ],
      ),
    );
  }

  /// 归入分类：面板返回 true（确实写入过）才收起多选。
  ///
  /// 只查看不修改就关掉面板时返回 false，此时保留选中集——用户可能只是想
  /// 确认某张照片属于哪个分类，不该顺手把他的选择清空。
  Future<void> _assignCategory() async {
    final List<int> ids = ref.read(selectionProvider).toList();
    if (ids.isEmpty) return;
    final bool done = await AssignCategorySheet.show(context, ids);
    if (!done || !mounted) return;
    ref.read(selectionProvider.notifier).state = <int>{};
  }

  void _share() {
    final Set<int> selected = ref.read(selectionProvider);
    final List<Photo> chosen = _resolveSelected(selected);
    if (chosen.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有可分享的照片')),
      );
      return;
    }
    // 分享后**保持**选中：分享场景下用户往往还要继续挑下一批。
    SharePanel.show(context, chosen);
  }

  /// 删除前二次确认 → 执行 → 提示。
  ///
  /// 具体流程抽到 [confirmAndDeletePhotos]，与详情页的单张删除共用同一套
  /// 对话框与提示文案，避免两处各写一份后逐渐漂移。
  Future<void> _confirmDelete() async {
    final Set<int> selected = ref.read(selectionProvider);
    if (selected.isEmpty) return;
    final List<Photo> chosen = _resolveSelected(selected);
    if (chosen.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有可删除的照片')),
      );
      return;
    }
    await _run(() async {
      // confirmAndDeletePhotos 自己负责清空选中集与结果提示。
      await confirmAndDeletePhotos(context, ref, chosen);
    });
  }

  /// 把选中 id 解析成完整 Photo（携带 mediaRef，供删除设备文件使用）。
  ///
  /// 必须用网格当前的 filter 实例：photoListProvider 是 autoDispose.family，
  /// 临时 new 一个 PhotoFilter() 会得到一个全新成员（状态是 loading，取不到
  /// 数据），表现为「选了一堆照片却提示没有可操作的照片」。
  List<Photo> _resolveSelected(Set<int> selected) {
    final AsyncValue<List<Photo>> allAsync =
        ref.read(photoListProvider(ref.read(gridFilterProvider)));
    return allAsync.valueOrNull
            ?.where((Photo p) => p.id != null && selected.contains(p.id))
            .toList() ??
        <Photo>[];
  }

  /// 批量标记已用 / 未用。
  ///
  /// 用 [PhotoRepository.markUsedMany] 一条 UPDATE 搞定：早期版本逐个
  /// `await markUsed(id)`，选中几百张时就是几百次独立写事务 + 几百轮列表流
  /// 重排，界面肉眼可见地卡顿、照片一行行慢慢消失。
  Future<void> _mark(bool used) async {
    final List<int> ids = ref.read(selectionProvider).toList();
    if (ids.isEmpty) return;
    await _run(() async {
      final int changed = await ref.read(photoRepositoryProvider)
          .markUsedMany(ids, used);
      if (!mounted) return;
      // 标记后这批照片可能不再属于当前筛选（例如「未用」态下标为已用），
      // 会从列表消失。从列表消失但选中集仍保留，会让底部「已选 N」与实际
      // 可见项不符，后续批量操作还会作用于看不见的照片，故清空选中。
      ref.read(selectionProvider.notifier).state = <int>{};
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(used ? '已标记 $changed 张为已用' : '已标记 $changed 张为未用'),
          duration: const Duration(seconds: 2),
        ),
      );
    });
  }
}
