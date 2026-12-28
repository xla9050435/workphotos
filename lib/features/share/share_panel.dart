import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'package:work_photos/core/utils/file_helper.dart';
import 'package:work_photos/core/utils/video_mime.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/features/share/export_service.dart';
import 'package:work_photos/features/share/packer/pdf_packer.dart';
import 'package:work_photos/features/share/packer/zip_packer.dart';

/// 分享面板（B5 + 视频支持）。
///
/// 接收一组 [Photo]（来自多选或详情页单张，可含视频），提供：
/// 1. 直接分享：逐张经 [MediaRef.resolveFile] 解析为 [File] → [XFile]，
///    按类型携带 MIME（image/* 或 video/*，混合时为 */*），经系统
///    Sharesheet [Share.shareXFiles] 调起（自动列出微信/QQ 等）；
/// 2. 打包 PDF 后分享（**视频自动跳过**——PDF 仅承载图片）；
/// 3. 打包 ZIP 后分享（视频原样进包，保留真实扩展名）。
/// 失效引用（resolveFile 返回 null）降级跳过，并提示被跳过的数量。
class SharePanel extends StatefulWidget {
  final List<Photo> photos;

  const SharePanel({super.key, required this.photos});

  /// 拉起底部弹层。
  static Future<void> show(BuildContext context, List<Photo> photos) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // 挂根 Navigator（与 quick_import_sheet / assign_category_sheet 一致）：
      // 1) 返回键：BackButtonListener 只对根 Navigator 上可 pop 的路由让路，
      //    挂分支 Navigator 时多选态按返回会先清空选中、面板却不关；
      // 2) 视觉：分支 Navigator 上的弹层盖不住底部 NavigationBar。
      useRootNavigator: true,
      builder: (_) => SharePanel(photos: photos),
    );
  }

  @override
  State<SharePanel> createState() => _SharePanelState();
}

class _SharePanelState extends State<SharePanel> {
  /// 是否有分享/导出正在执行。
  ///
  /// 这些操作都是 async（解析文件、打包 PDF/ZIP、调起 Sharesheet），
  /// 面板本身不会自动禁用按钮：连点会并发跑两条链路，各自在结束处
  /// `Navigator.pop()`，出现"打包两份 + 多 pop 一层"的竞态。
  bool _busy = false;

  /// 是否已自行 pop 过面板（一次性守卫，防双重 pop 竞态）。
  ///
  /// 分享是 async（`await Share.shareXFiles`）：若用户在等待期间按返回，
  /// `AppScaffold` 的返回 handler 会先 pop 掉本面板。分享完成后本面板若
  /// 再次 `Navigator.pop()`，`context.mounted` 仍为 true（disposal 是异步的），
  /// 但下面已没有弹层可 pop——第二次 pop 移除的是 go_router 的 Shell 路由，
  /// 表现为「分类完 / 分享后按返回偶发退出软件」。
  ///
  /// 这里用一次性守卫 + `canPop()` 双重检查：第一次 pop 后置位，后续调用
  /// 直接返回；即使守卫还没置位（如返回 handler 先 pop 了），`canPop()` 也会
  /// 发现根 Navigator 上只剩 Shell、没有可 pop 的路由而跳过。
  bool _popped = false;

  /// 安全的面板关闭：一次性守卫 + canPop 检查，避免双重 pop。
  ///
  /// 面板经 `useRootNavigator: true` 挂在根 Navigator 上，故 `Navigator.of(context)`
  /// 解析到的就是承载本弹层的根 Navigator（与原 `Navigator.of(context).pop()` 一致）。
  void _popSelf(BuildContext context) {
    if (_popped) return;
    _popped = true;
    final NavigatorState nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  /// 打包进度（上千张时打包要跑几十秒，没有进度用户会以为卡死）。
  ({int done, int total})? _progress;

  /// 统一的防重入包装：执行期间置 [_busy]，结束后恢复。
  ///
  /// 同时负责兜住异常：打包失败（0 页、磁盘满、某张图解码崩）原来只走
  /// `finally` 复位状态，异常直接冒成未处理的异步异常——用户看到的是
  /// 「点了按钮，转圈消失，什么都没发生」。
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = null;
    });
    try {
      await action();
    } catch (e, st) {
      // 一定要落到 logcat：release 包里没有控制台，这是唯一能拿到真实
      // 异常栈的地方（此前"点一下毫无反应"就是异常只在内存里冒泡）。
      debugPrint('SharePanel 操作失败: $e\n$st');
      if (mounted) {
        // 关键：必须先关掉这个底部弹层再弹提示。SnackBar 挂在 Scaffold 底部，
        // 会被这个 modal 弹层整块盖住——之前 catch 里直接 showSnackBar，
        // 用户什么都看不到，表现为"点了按钮、什么都没发生"。
        _popSelf(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('操作失败：$e'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  /// 打包进度回调（由 PdfPacker / ZipPacker 逐条上报）。
  ///
  /// 用「与上次相差 ≥ 1% 才 setState」节流：1000 张会回调 1000 次，
  /// 每次都 setState 会把 UI 线程压满，反而让进度条更卡。
  void _onProgress(int done, int total) {
    if (!mounted || total <= 0) return;
    final ({int done, int total})? last = _progress;
    if (last != null && done < last.total && done - last.done < total ~/ 100) {
      return;
    }
    setState(() => _progress = (done: done, total: total));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('分享（共 ${widget.photos.length} 项）',
                style: Theme.of(context).textTheme.titleLarge),
            if (_busy) ...<Widget>[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _progress == null || _progress!.total <= 0
                    ? null
                    : _progress!.done / _progress!.total,
              ),
              if (_progress != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  '正在处理 ${_progress!.done} / ${_progress!.total}'
                  '${_progress!.total >= 200 ? '（张数较多，请稍候）' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.share),
              label: const Text('直接分享（系统 Sharesheet）'),
              onPressed:
                  _busy ? null : () => _run(() => _shareDirect(context)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('打包为 PDF 后分享'),
              onPressed: _busy ? null : () => _run(() => _sharePdf(context)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.archive),
              label: const Text('打包为 ZIP 后分享'),
              onPressed: _busy ? null : () => _run(() => _shareZip(context)),
            ),
            const SizedBox(height: 8),
            // 导出到本机（R16/T4.4）：不经 Sharesheet，直接落盘
            // 公共下载目录（不可写时降级应用目录并提示路径）。
            OutlinedButton.icon(
              icon: const Icon(Icons.save_alt),
              label: const Text('导出 PDF 到本机（下载目录）'),
              onPressed: _busy
                  ? null
                  : () => _run(() => _exportLocal(context, ExportFormat.pdf)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.save_alt),
              label: const Text('导出 ZIP 到本机（下载目录）'),
              onPressed: _busy
                  ? null
                  : () => _run(() => _exportLocal(context, ExportFormat.zip)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _popSelf(context),
              child: const Text('取消'),
            ),
          ],
        ),
      ),
    );
  }

  /// 解析所有媒体文件，返回可读文件列表与被跳过的失效数量。
  Future<(List<File>, int)> _resolveFiles() async {
    final List<File> files = <File>[];
    int skipped = 0;
    for (final Photo p in widget.photos) {
      final File? f = await p.resolveFile();
      if (f == null) {
        skipped++;
      } else {
        files.add(f);
      }
    }
    return (files, skipped);
  }

  /// 当前选中集合中的视频数量（PDF 打包会跳过，用于提示）。
  int get _videoCount => widget.photos.where((Photo p) => p.isVideo).length;

  void _notifySkip(BuildContext context, int skipped) {
    if (skipped > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$skipped 项已失效（源文件缺失）被跳过')),
      );
    }
  }

  /// 直接分享：解析为 XFile 列表（按类型带 MIME）后调起系统 Sharesheet。
  ///
  /// Android Sharesheet 的 intent 只有一个 type 字段：全图片 → image/*，
  /// 全视频 → video/*，混合 → */*（系统面板列出全部可接收应用）。
  Future<void> _shareDirect(BuildContext context) async {
    final (files, skipped) = await _resolveFiles();
    if (files.isEmpty) {
      if (context.mounted) {
        _popSelf(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('没有可分享的媒体（源文件均缺失）')),
        );
      }
      return;
    }
    final List<XFile> xfiles = files.map((File f) {
      final String v = videoMimeFromPath(f.path);
      if (v != 'video/*') return XFile(f.path, mimeType: v);
      final String i = imageMimeFromPath(f.path);
      if (i != 'image/*') return XFile(f.path, mimeType: i);
      return XFile(f.path, mimeType: '*/*');
    }).toList();
    await Share.shareXFiles(xfiles, text: '来自 Photo Manager');
    if (context.mounted) {
      _popSelf(context);
      _notifySkip(context, skipped);
    }
  }

  /// 打包 PDF 后分享：视频自动跳过（提示数量），先统计跳过张数，
  /// 再生成并分享。
  ///
  /// 前置校验：PDF 只承载图片，所选内容全是视频时会产出 0 页的
  /// 无效 PDF（pdf 包的 save() 不做 0 页校验），故提前拦截并提示。
  Future<void> _sharePdf(BuildContext context) async {
    final int imageCount = widget.photos.where((Photo p) => !p.isVideo).length;
    if (imageCount == 0) {
      if (context.mounted) {
        _popSelf(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('所选内容没有图片，无法生成 PDF')),
        );
      }
      return;
    }
    final (_, skipped) = await _resolveFiles();
    final int videos = _videoCount;
    final Directory tmp = await FileHelper.getTempDir();
    final File pdf =
        await PdfPacker.build(widget.photos, tmp, onProgress: _onProgress);
    await Share.shareXFiles([XFile(pdf.path)], text: '照片合集（PDF）');
    if (context.mounted) {
      _popSelf(context);
      _notifySkip(context, skipped);
      if (videos > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF 仅包含图片，$videos 个视频已跳过')),
        );
      }
    }
  }

  /// 打包 ZIP 后分享：先统计跳过张数，再生成并分享。
  Future<void> _shareZip(BuildContext context) async {
    final (_, skipped) = await _resolveFiles();
    final Directory tmp = await FileHelper.getTempDir();
    int failed = 0;
    final File zip = await ZipPacker.build(
      widget.photos,
      tmp,
      onProgress: _onProgress,
      onFailed: (int n) => failed = n,
    );
    final int sizeMb = (await zip.length()) ~/ (1024 * 1024);
    // 超大体量必须**分享前**拦一道：微信单文件上限约 1GB、QQ 也有限制，
    // 3GB 的包点进去只会换来一句"发送失败"。等 Share 返回后再提示已经晚了
    // （分享面板都关了），所以这里先问一句。
    if (sizeMb >= 900 && context.mounted) {
      final bool? go = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('压缩包较大'),
          content: Text(
            '本次打包约 $sizeMb MB。微信/QQ 等应用单文件上限约 1GB，'
            '直接发送大概率失败。\n\n建议取消后分批分享（每批 100 张左右），'
            '或把手机连电脑用互传/USB 取走整个压缩包。',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消，改分批'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('仍然分享'),
            ),
          ],
        ),
      );
      if (go != true) {
        if (context.mounted) {
          _popSelf(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('已取消分享，压缩包保留在：${zip.path}'),
              duration: const Duration(seconds: 8),
            ),
          );
        }
        return;
      }
    }
    await Share.shareXFiles([XFile(zip.path)], text: '照片合集（ZIP）');
    if (context.mounted) {
      _popSelf(context);
      _notifySkip(context, skipped);
      if (failed > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$failed 项写入失败（源文件不可读）已跳过')),
        );
      }
    }
  }

  /// 导出到本机（R16/T4.4）：经 [ExportService] 落盘后提示实际路径。
  ///
  /// [ExportService.export] 可能对无效组合抛 [StateError]（如全视频导出
  /// PDF）；这里统一捕获并提示，避免静默失败或崩溃。
  Future<void> _exportLocal(BuildContext context, ExportFormat format) async {
    ({File file, bool inPublicDownload, int skipped}) result;
    try {
      result = await ExportService.export(
        widget.photos,
        format,
        onProgress: _onProgress,
      );
    } on StateError catch (e) {
      if (context.mounted) {
        _popSelf(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
      return;
    }
    final File file = result.file;
    final bool inPublicDownload = result.inPublicDownload;
    final int skipped = result.skipped;
    if (!context.mounted) return;
    _popSelf(context);
    _notifySkip(context, skipped);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(inPublicDownload
            ? '已导出到下载目录：${file.path}'
            : '下载目录不可写，已导出到应用目录：${file.path}'),
        duration: const Duration(seconds: 5),
      ),
    );
  }
}
