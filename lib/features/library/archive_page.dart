import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:work_photos/core/archive/archive_schema.dart';
import 'package:work_photos/core/utils/media_count_label.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/volumes.dart';
import 'package:work_photos/providers/archive_provider.dart';
import 'package:work_photos/services/archive_service.dart';

/// 馆藏页：所有卷宗的目录（多卷宗档案馆模型的入口）。
///
/// ## 为什么默认首页是"馆藏"而不是"相册"
///
/// 产品构想是"手机主力 + 电脑作为接力与长期存储端"。电脑端的心智是**档案馆**：
/// 先看到"有哪些卷宗"，再进某个卷看照片。所以桌面端首项是馆藏，手机端仍是相册
/// （手机是采集端，进 App 就该看到照片）。
///
/// ## 只索引，不搬迁
///
/// 本页只展示磁盘上已存在的卷；「入藏」= 索引一个已有文件夹，
/// **绝不移动、不重组用户的目录结构**。
class ArchivePage extends ConsumerStatefulWidget {
  const ArchivePage({super.key});

  @override
  ConsumerState<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends ConsumerState<ArchivePage> {
  bool _busy = false;

  /// 卷宗管理只在桌面端可用（手机端没有稳定可写的目录路径概念）。
  static bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AsyncValue<List<VolumeRow>> volumesAsync =
        ref.watch(volumeListProvider);
    final AsyncValue<Map<int, int>> countsAsync =
        ref.watch(volumePhotoCountsProvider);
    final AsyncValue<int> unarchivedAsync =
        ref.watch(unarchivedPhotoCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('馆藏'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新索引',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshAll,
          ),
          IconButton(
            tooltip: '从交接包导入档案关系',
            icon: const Icon(Icons.file_open_outlined),
            onPressed: _pickAndApplyRelay,
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _importFolder,
        icon: const Icon(Icons.create_new_folder_outlined),
        label: const Text('入藏新卷'),
      ),
      body: !_isDesktop ? const _DesktopOnlyView() : volumesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, StackTrace s) => _ErrorView(
          message: '读取馆藏失败：$e',
          onRetry: _refreshAll,
        ),
        data: (List<VolumeRow> volumes) {
          final Map<int, int> counts =
              countsAsync.valueOrNull ?? const <int, int>{};
          final int unarchived = unarchivedAsync.valueOrNull ?? 0;

          if (volumes.isEmpty && unarchived == 0) {
            return _EmptyView(onImport: _importFolder);
          }

          return RefreshIndicator(
            onRefresh: () async => _refreshAll(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: <Widget>[
                _SummaryBar(
                  volumeCount: volumes.length,
                  photoCount: counts.values
                      .fold<int>(0, (int a, int b) => a + b),
                  busy: _busy,
                ),
                if (unarchived > 0) ...<Widget>[
                  const SizedBox(height: 12),
                  _UnarchivedBanner(count: unarchived),
                ],
                const SizedBox(height: 16),
                if (volumes.isEmpty)
                  _HintCard(
                    icon: Icons.archive_outlined,
                    title: '还没有任何卷宗',
                    body: '点右下角「入藏新卷」，选一个已经放着照片的文件夹。'
                        '软件只建立索引，不会移动或重命名你的文件。',
                  )
                else
                  _VolumeGrid(
                    volumes: volumes,
                    counts: counts,
                    onOpen: (VolumeRow v) =>
                        context.push('/archive/${v.id}'),
                    onRescan: _rescan,
                    onApplyRelay: _applyRelayTo,
                    onRemove: _removeFromIndex,
                    onRelocate: _relocate,
                  ),
                const SizedBox(height: 24),
                _HintCard(
                  icon: Icons.info_outline,
                  title: '档案关系存在哪里',
                  body: '每个卷根目录下的 .workphotos 文件夹里（library.json），'
                      '每个照片目录下的 .workphotos.json 记录该目录的分类与备注。'
                      '把它们连同照片一起拷到别的电脑，照样能读出来。',
                  color: scheme.secondaryContainer,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _refreshAll() {
    ref.invalidate(volumeListProvider);
    ref.invalidate(volumePhotoCountsProvider);
    ref.invalidate(unarchivedPhotoCountProvider);
  }

  /// 入藏一个新卷：选文件夹 → 确认名称 → 扫描索引。
  Future<void> _importFolder() async {
    final String? dir = await getDirectoryPath(
      confirmButtonText: '入藏此文件夹',
      initialDirectory: _defaultStartDir(),
    );
    if (dir == null) return;

    final String defaultName = ArchivePaths.baseName(dir);
    final String? name = await _askName(defaultName);
    if (name == null) return;

    await _runBusy('正在扫描并建立索引…', (void Function(int, int) report) async {
      final ImportResult result = await ref
          .read(archiveServiceProvider)
          .importFolder(dir, name: name, onProgress: report);
      return result;
    }, onDone: (Object result) {
      final ImportResult r = result as ImportResult;
      _refreshAll();
      _toast('已入藏「${r.volume.name}」：扫描 ${r.scanned} 个文件，'
          '新增 ${r.added} 条索引');
      if (r.failedDirs.isNotEmpty) {
        _toast('有 ${r.failedDirs.length} 个目录写入失败（可能只读或被占用）');
      }
    });
  }

  /// 应用交接包到某个卷。
  Future<void> _applyRelayTo(VolumeRow vol) async {
    final XFile? picked = await openFile(
      acceptedTypeGroups: <XTypeGroup>[
        XTypeGroup(
          label: '交接包',
          extensions: <String>[ArchiveSchema.relayExtension.replaceAll('.', '')],
        ),
        const XTypeGroup(label: '所有文件'),
      ],
    );
    if (picked == null) return;

    await _runBusy('正在匹配交接包…', (void Function(int, int) report) async {
      final RelayApplyResult result =
          await ref.read(archiveServiceProvider).applyRelayPackage(
                dirPath: vol.rootPath,
                packageFile: File(picked.path),
                onProgress: report,
              );
      return result;
    }, onDone: (Object result) {
      final RelayApplyResult r = result as RelayApplyResult;
      _refreshAll();
      showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('交接包匹配结果'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('已写入 ${r.written} 条档案记录。'),
              const SizedBox(height: 8),
              Text(r.outcome.diagnose()),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
    });
  }

  /// 重新扫描卷（磁盘可能有新照片或用户手工整理过目录）。
  Future<void> _rescan(VolumeRow vol) async {
    await _runBusy('正在重新扫描…', (void Function(int, int) report) async {
      return ref.read(archiveServiceProvider).importFolder(
            vol.rootPath,
            name: vol.name,
            onProgress: report,
          );
    }, onDone: (Object result) {
      final ImportResult r = result as ImportResult;
      _refreshAll();
      _toast('已重新扫描：${r.scanned} 个文件，新增 ${r.added} 条');
    });
  }

  /// 重新定位（卷被移动/改名后，把索引指向新路径）。
  Future<void> _relocate(VolumeRow vol) async {
    final String? dir = await getDirectoryPath(
      confirmButtonText: '就是这个文件夹',
      initialDirectory: ArchivePaths.parentOf(vol.rootPath),
    );
    if (dir == null) return;

    final VolumeRefCheck check = await _checkVolumeId(dir, vol.volumeId);
    if (!check.ok) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('不是同一个卷'),
          content: Text(check.message),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }

    await ref.read(archiveServiceProvider).repository.upsert(
          volumeId: vol.volumeId,
          name: vol.name,
          rootPath: dir,
          note: vol.note,
        );
    await _rescan(await _reloadVolume(vol.id) ?? vol);
  }

  Future<VolumeRow?> _reloadVolume(int id) async {
    return ref.read(archiveServiceProvider).repository.findById(id);
  }

  Future<VolumeRefCheck> _checkVolumeId(String dir, String expect) async {
    try {
      final String libPath = '${ArchivePaths.normalize(dir)}'
          '/${ArchiveSchema.metaDirName}/${ArchiveSchema.libraryFileName}';
      final File f = File(libPath);
      if (!await f.exists()) {
        return const VolumeRefCheck(false, '这个文件夹里没有 library.json，不是本软件建立的卷。');
      }
      final String raw = await f.readAsString();
      if (!raw.contains(expect)) {
        return const VolumeRefCheck(
            false, '这个文件夹是另一个卷（身份不一致），不能接管。\n'
            '如果确实要用它，请把它作为新卷入藏。');
      }
      return const VolumeRefCheck(true, '');
    } catch (e) {
      return VolumeRefCheck(false, '读取失败：$e');
    }
  }

  /// 从索引移除（绝不删除磁盘文件）。
  Future<void> _removeFromIndex(VolumeRow vol) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('从馆藏移除？'),
        content: Text('「${vol.name}」将从索引中移除。\n\n'
            '**不会删除任何照片或文件**，磁盘上的文件夹原样保留，'
            '下次仍可重新入藏。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(archiveServiceProvider).repository.removeFromIndex(vol.id);
    _refreshAll();
    _toast('已从馆藏移除（文件未删除）');
  }

  Future<String?> _askName(String defaultName) async {
    final TextEditingController ctrl = TextEditingController(text: defaultName);
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('卷宗名称'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '名称',
            helperText: '默认为文件夹名，可改成项目名',
          ),
          onSubmitted: (String v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('开始入藏'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null) return null;
    return result.isEmpty ? defaultName : result;
  }

  /// 统一处理"耗时操作 + 进度对话框 + 结果提示"。
  Future<void> _runBusy(
    String label,
    Future<Object> Function(void Function(int, int)) task, {
    required void Function(Object) onDone,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ValueNotifier<String> progress = ValueNotifier<String>('准备中…');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => AlertDialog(
        content: ValueListenableBuilder<String>(
          valueListenable: progress,
          builder: (BuildContext c, String v, Widget? _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(label),
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(v, style: Theme.of(c).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );

    try {
      final Object result = await task((int done, int total) {
        if (total > 0) {
          progress.value = '$done / $total';
        }
      });
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      onDone(result);
    } catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      _toast('操作失败：$e');
    } finally {
      progress.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 选文件 → 自动推断目标卷（若交接包所在目录本身是卷，直接用它）。
  Future<void> _pickAndApplyRelay() async {
    final XFile? picked = await openFile(
      acceptedTypeGroups: <XTypeGroup>[
        XTypeGroup(
          label: '交接包',
          extensions: <String>[ArchiveSchema.relayExtension.replaceAll('.', '')],
        ),
        const XTypeGroup(label: '所有文件'),
      ],
    );
    if (picked == null) return;

    // 交接包通常和照片一起拷到某个卷里；若所在目录就是卷，直接用。
    final String parentDir =
        ArchivePaths.parentOf(ArchivePaths.normalize(picked.path));
    final List<VolumeRow> volumes =
        await ref.read(archiveRepositoryProvider).listAll();
    VolumeRow? target;
    for (final VolumeRow v in volumes) {
      if (ArchivePaths.normalize(v.rootPath).toLowerCase() ==
          parentDir.toLowerCase()) {
        target = v;
        break;
      }
    }
    if (target == null) {
      if (!mounted) return;
      _toast('请把交接包放到某个卷的文件夹里，或在卷卡片菜单里选择「应用交接包」');
      return;
    }
    await _applyRelayToWithFile(target, File(picked.path));
  }

  Future<void> _applyRelayToWithFile(VolumeRow vol, File file) async {
    await _runBusy('正在匹配交接包…', (void Function(int, int) report) async {
      return ref.read(archiveServiceProvider).applyRelayPackage(
            dirPath: vol.rootPath,
            packageFile: file,
            onProgress: report,
          );
    }, onDone: (Object result) {
      final RelayApplyResult r = result as RelayApplyResult;
      _refreshAll();
      _toast(r.outcome.diagnose());
    });
  }

  String? _defaultStartDir() {
    // Windows 上从"此电脑"开始太慢，直接让系统给默认位置。
    return null;
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// 卷身份校验结果。
class VolumeRefCheck {
  final bool ok;
  final String message;
  const VolumeRefCheck(this.ok, this.message);
}

// ── 子组件 ────────────────────────────────────────────────────────────

class _SummaryBar extends StatelessWidget {
  final int volumeCount;
  final int photoCount;
  final bool busy;
  const _SummaryBar({
    required this.volumeCount,
    required this.photoCount,
    required this.busy,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData t = Theme.of(context);
    return Row(
      children: <Widget>[
        Icon(Icons.inventory_2_outlined, size: 18, color: t.colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          '$volumeCount 个卷宗 · ${mediaCountLabel(imageCount: photoCount, videoCount: 0)}',
          style: t.textTheme.titleSmall,
        ),
        if (busy) ...<Widget>[
          const SizedBox(width: 12),
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ],
    );
  }
}

class _UnarchivedBanner extends StatelessWidget {
  final int count;
  const _UnarchivedBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: s.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.help_outline, size: 18, color: s.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '有 $count 张照片还没有归属任何卷宗。'
              '它们可能是历史导入的记录，或被你移出了卷——软件不会自动猜测，'
              '请重新入藏对应文件夹。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _VolumeGrid extends StatelessWidget {
  final List<VolumeRow> volumes;
  final Map<int, int> counts;
  final void Function(VolumeRow) onOpen;
  final void Function(VolumeRow) onRescan;
  final void Function(VolumeRow) onApplyRelay;
  final void Function(VolumeRow) onRemove;
  final void Function(VolumeRow) onRelocate;

  const _VolumeGrid({
    required this.volumes,
    required this.counts,
    required this.onOpen,
    required this.onRescan,
    required this.onApplyRelay,
    required this.onRemove,
    required this.onRelocate,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext ctx, BoxConstraints c) {
        // 桌面窗口宽，卡片可以更宽；窄屏回退单列。
        final int cols = c.maxWidth >= 1100
            ? 3
            : c.maxWidth >= 720
                ? 2
                : 1;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: volumes.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 132,
          ),
          itemBuilder: (BuildContext c2, int i) {
            final VolumeRow v = volumes[i];
            return _VolumeCard(
              volume: v,
              photoCount: counts[v.id] ?? 0,
              onOpen: () => onOpen(v),
              onRescan: () => onRescan(v),
              onApplyRelay: () => onApplyRelay(v),
              onRemove: () => onRemove(v),
              onRelocate: () => onRelocate(v),
            );
          },
        );
      },
    );
  }
}

class _VolumeCard extends StatelessWidget {
  final VolumeRow volume;
  final int photoCount;
  final VoidCallback onOpen;
  final VoidCallback onRescan;
  final VoidCallback onApplyRelay;
  final VoidCallback onRemove;
  final VoidCallback onRelocate;

  const _VolumeCard({
    required this.volume,
    required this.photoCount,
    required this.onOpen,
    required this.onRescan,
    required this.onApplyRelay,
    required this.onRemove,
    required this.onRelocate,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    final bool healthy = volume.status == VolumeStatus.ok;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: healthy ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    healthy ? Icons.folder_special : Icons.folder_off_outlined,
                    color: healthy ? s.primary : s.error,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      volume.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '更多',
                    onSelected: (String v) {
                      switch (v) {
                        case 'rescan':
                          onRescan();
                        case 'relay':
                          onApplyRelay();
                        case 'relocate':
                          onRelocate();
                        case 'remove':
                          onRemove();
                      }
                    },
                    itemBuilder: (BuildContext c) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'rescan',
                        child: Text('重新扫描'),
                      ),
                      PopupMenuItem<String>(
                        value: 'relay',
                        child: Text('应用交接包…'),
                      ),
                      PopupMenuItem<String>(
                        value: 'relocate',
                        child: Text('重新定位（文件夹移动了）'),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem<String>(
                        value: 'remove',
                        child: Text('从馆藏移除（不删文件）'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                photoCount > 0 ? '$photoCount 张照片' : '暂无照片',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const Spacer(),
              Row(
                children: <Widget>[
                  if (!healthy) ...<Widget>[
                    _StatusChip(status: volume.status),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      volume.rootPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: s.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final int status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: s.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        VolumeStatus.label(status),
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: s.onErrorContainer),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  final VoidCallback onImport;
  const _EmptyView({required this.onImport});

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.archive_outlined, size: 56, color: s.primary),
            const SizedBox(height: 16),
            Text('建立你的第一个卷宗',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              '选一个已经放着照片的文件夹。\n'
              '软件只建立索引，不会移动、重命名或删除任何文件。\n'
              '分类与备注会写在照片旁边的 .workphotos.json 里，跟着文件夹走。',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: s.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('入藏新卷'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Color? color;

  const _HintCard({
    required this.icon,
    required this.title,
    required this.body,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color ?? s.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: s.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(body, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const Icon(Icons.error_outline, size: 40),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(message, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

/// 非桌面平台（手机）进入馆藏页时的说明。
///
/// 手机端是"引用库 + 采集端"，没有卷的概念；照片归属由电脑端入藏建立。
/// 这里给出明确指引，而不是让用户在一个空列表里困惑，也避免走到
/// file_selector 选目录却拿到 content:// URI 的错误路径。
class _DesktopOnlyView extends StatelessWidget {
  const _DesktopOnlyView();

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.computer_outlined, size: 52, color: s.primary),
            const SizedBox(height: 16),
            Text('卷宗管理在电脑端使用',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Text(
              '手机上负责拍摄、分类和标记已用；\n'
              '把照片长期存到电脑并建立卷宗，请在 Windows 端操作。\n\n'
              '想把这些分类带到电脑？用「我的 → 导出交接包」。',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: s.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
