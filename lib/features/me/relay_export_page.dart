import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/photos.dart';
import 'package:work_photos/providers/archive_provider.dart';
import 'package:work_photos/providers/database_provider.dart';
import 'package:work_photos/services/relay_export_service.dart';

/// 手机端：导出交接包（把"档案关系"打包带走）。
///
/// ## 这个页面要解决的核心困惑
///
/// 用户很容易以为"点完导出就备份好了"。但本方案**不自建传输协议**：
/// 导出包只含分类/已用/备注等元数据（几百 KB），照片本身还要用
/// LocalSend / 虾传 / 数据线传到电脑。
///
/// 所以页面必须做两件事：
/// 1. 明确告诉用户"照片还需另外传"，并给出推荐工具；
/// 2. 警示**不要用微信/QQ 的相册发送**——那是压缩+改名，指纹全变，
///    电脑端将无法自动匹配分类（这是本方案唯一容易踩的坑）。
class RelayExportPage extends ConsumerStatefulWidget {
  const RelayExportPage({super.key});

  @override
  ConsumerState<RelayExportPage> createState() => _RelayExportPageState();
}

class _RelayExportPageState extends ConsumerState<RelayExportPage> {
  bool _busy = false;
  String _progress = '';

  RelayExportResult? _last;

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('导出交接包')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: <Widget>[
          _PendingCountCard(),
          const SizedBox(height: 16),

          // ① 操作按钮
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(_busy ? '正在打包…' : '导出交接包'),
          ),
          if (_busy) ...<Widget>[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            if (_progress.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(_progress, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],

          // ② 结果
          if (_last != null) ...<Widget>[
            const SizedBox(height: 16),
            _ResultCard(result: _last!, onShare: _share),
          ],

          const SizedBox(height: 24),

          // ③ 照片还需另外传 —— 必须显式说明，否则用户会以为已经备份完成
          _NoticeCard(
            icon: Icons.cloud_upload_outlined,
            title: '接下来：照片本身还要另外传',
            body: '交接包只有分类和备注（几百 KB），照片文件不在里面。\n\n'
                '请用下面任一方式把原图传到电脑的同一个文件夹，然后在电脑上'
                '「馆藏 → 某卷 → 应用交接包」，分类会自动对上：\n\n'
                '· LocalSend（推荐，局域网最快）\n'
                '· 虾传\n'
                '· USB 数据线（MTP）',
            color: s.secondaryContainer,
          ),

          const SizedBox(height: 12),

          // ④ 唯一的高风险坑：微信/QQ 传图会压缩改名
          _NoticeCard(
            icon: Icons.warning_amber_rounded,
            title: '不要用微信 / QQ 的「相册」发送照片',
            body: '微信和 QQ 发送图片会自动压缩并改名，导致文件的"内容指纹"'
                '完全改变，电脑端就无法把照片和分类对应起来（匹配率会掉到接近 0）。\n\n'
                '如果要走即时通讯，请把照片打包成 ZIP 发送，而不要直接发图片。',
            color: s.errorContainer,
            iconColor: s.onErrorContainer,
            textColor: s.onErrorContainer,
          ),
        ],
      ),
    );
  }

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _progress = '准备中…';
    });
    try {
      final RelayExportService svc =
          RelayExportService(ref.read(appDatabaseProvider));
      final RelayExportResult result = await svc.export(
        onProgress: (int done, int total) {
          if (!mounted) return;
          setState(() => _progress = '$done / $total');
        },
      );
      if (!mounted) return;
      setState(() {
        _last = result;
        _busy = false;
        _progress = '';
      });
      // 导出后状态变了（relayState），刷新计数。
      _refreshCounts();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = '';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出失败：$e')),
      );
    }
  }

  Future<void> _share() async {
    final RelayExportResult? r = _last;
    if (r == null) return;
    try {
      await Share.shareXFiles(
        <XFile>[XFile(r.file.path)],
        text: '工作照片交接包（不含照片，照片请用 LocalSend/数据线另传）',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('分享失败：$e\n可到文件管理器手动拷贝：${r.file.path}')),
      );
    }
  }

  void _refreshCounts() {
    ref.invalidate(volumeListProvider);
  }
}

/// 待导出照片数量。
class _PendingCountCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return FutureBuilder<int>(
      future: _countPending(ref),
      builder: (BuildContext c, AsyncSnapshot<int> snap) {
        final int n = snap.data ?? 0;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: s.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.photo_library_outlined, color: s.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      n > 0 ? '有 $n 张照片尚未导出档案关系' : '全部照片都已导出过',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '导出会为这些照片打包分类、已用状态和备注。'
                      '已经导出过的不会被重复打包。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<int> _countPending(WidgetRef ref) async {
    final AppDatabase db = ref.read(appDatabaseProvider);
    // 直接查一次即可：本方法只在页面构建时调用一次，
    // 且"未导出"的照片数量会随导出动作变化，不值得专门建一个 provider。
    final List<PhotoRow> rows = await (db.select(db.photos)
          ..where(($PhotosTable t) => t.relayState.equals(RelayState.none)))
        .get();
    return rows.length;
  }
}

/// 导出结果卡片。
class _ResultCard extends StatelessWidget {
  final RelayExportResult result;
  final VoidCallback onShare;

  const _ResultCard({required this.result, required this.onShare});

  @override
  Widget build(BuildContext context) {
    final ColorScheme s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: s.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.check_circle_outline, color: s.onPrimaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '已导出 ${result.exported} 条档案记录',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(color: s.onPrimaryContainer),
                ),
              ),
            ],
          ),
          if (result.skipped > 0) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              '${result.skipped} 张被跳过（取不到原图，可能还在云端或权限被收回）',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: s.onPrimaryContainer),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            result.file.path,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: s.onPrimaryContainer),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              FilledButton.icon(
                onPressed: onShare,
                icon: const Icon(Icons.share_outlined),
                label: const Text('分享出去'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Color color;
  final Color? iconColor;
  final Color? textColor;

  const _NoticeCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.color,
    this.iconColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(color: textColor),
                ),
                const SizedBox(height: 6),
                Text(
                  body,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: textColor, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
