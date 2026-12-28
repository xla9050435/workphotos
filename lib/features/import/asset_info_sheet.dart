import 'dart:io';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart' as pm;

import 'package:work_photos/core/utils/asset_time.dart';
import 'package:work_photos/core/utils/duration_format.dart';

/// 导入页：选中某张照片/视频后，以底部弹层展示其详细元数据。
///
/// 数据来自 [pm.AssetEntity]（标题 / 拍摄时间 / 尺寸 / 类型 / 相对路径），
/// 文件大小需解析原文件后读取（失败则降级不显示）。
Future<void> showAssetInfoSheet(
  BuildContext context,
  pm.AssetEntity entity,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // 挂根 Navigator：与其它弹层保持一致（返回键优先关弹层、能盖住底部导航栏）。
    useRootNavigator: true,
    builder: (ctx) => _AssetInfoSheet(entity: entity),
  );
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final double kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final double mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(2)} GB';
}

class _AssetInfoSheet extends StatefulWidget {
  final pm.AssetEntity entity;

  const _AssetInfoSheet({required this.entity});

  @override
  State<_AssetInfoSheet> createState() => _AssetInfoSheetState();
}

class _AssetInfoSheetState extends State<_AssetInfoSheet> {
  /// 元数据只解析一次。
  ///
  /// 不能写在 build 里（`FutureBuilder(future: _load())`）：每次重建都会
  /// 新建一个 Future，于是又去读一次文件大小；同时 FutureBuilder 会回到
  /// waiting 态，转圈闪一下。主题切换、键盘弹出、字号变化都会触发重建。
  late final Future<_InfoData> _future = _load();

  pm.AssetEntity get entity => widget.entity;

  Future<_InfoData> _load() async {
    String? size;
    try {
      final File? file = await entity.file;
      if (file != null) size = _formatBytes(await file.length());
    } catch (_) {
      size = null;
    }
    final DateTime dt = assetTakenTime(entity);
    String p2(int n) => n.toString().padLeft(2, '0');
    final String date =
        '${dt.year}-${p2(dt.month)}-${p2(dt.day)} ${p2(dt.hour)}:${p2(dt.minute)}';
    final bool isVideo = entity.type == pm.AssetType.video;
    return _InfoData(
      title: entity.title,
      date: date,
      dimension: '${entity.width} × ${entity.height}',
      mime: entity.mimeType,
      path: entity.relativePath,
      size: size,
      duration: isVideo ? formatDuration(entity.videoDuration) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(entity.type == pm.AssetType.video ? '视频信息' : '照片信息',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            // 可滚动：行数不小，横屏 + 大字号时固定高度会直接 overflow。
            Flexible(
              child: SingleChildScrollView(
                child: FutureBuilder<_InfoData>(
                  future: _future,
                  builder: (ctx, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    // 不再用 `snap.data!`：`_load()` 里虽然包了文件 IO 的
                    // try/catch，但 `entity.file`、`formatDuration` 等仍可能
                    // 抛异常，一旦抛这里就是 null 断言崩溃（红屏）。
                    // 出错时降级为「只显示能拿到的静态信息」，比整页崩掉好。
                    final _InfoData d = snap.data ?? _fallback();
                    final List<List<String>> rows = <List<String>>[
                      <String>['标题', d.title ?? '—'],
                      <String>['拍摄时间', d.date],
                      if (d.duration != null) <String>['时长', d.duration!],
                      <String>['尺寸', d.dimension],
                      <String>['文件大小', d.size ?? '—'],
                      <String>['类型', d.mime ?? '—'],
                      <String>['相对路径', d.path ?? '—'],
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (snap.hasError)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '部分信息读取失败，以下为已知内容。',
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        for (final List<String> r in rows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                SizedBox(
                                  width: 72,
                                  child: Text(r[0],
                                      style: TextStyle(
                                          color: scheme.onSurfaceVariant)),
                                ),
                                Expanded(
                                  child: Text(r[1]),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 元数据解析彻底失败时的兜底：只填能同步拿到的字段。
  _InfoData _fallback() {
    final bool isVideo = entity.type == pm.AssetType.video;
    return _InfoData(
      title: entity.title,
      date: '—',
      dimension: '${entity.width} × ${entity.height}',
      mime: entity.mimeType,
      path: entity.relativePath,
      size: null,
      duration: isVideo ? formatDuration(entity.videoDuration) : null,
    );
  }
}

class _InfoData {
  final String? title;
  final String date;
  final String dimension;
  final String? mime;
  final String? path;
  final String? size;
  final String? duration;

  const _InfoData({
    this.title,
    required this.date,
    required this.dimension,
    this.mime,
    this.path,
    this.size,
    this.duration,
  });
}
