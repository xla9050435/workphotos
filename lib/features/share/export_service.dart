import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'package:work_photos/core/utils/file_helper.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/features/share/packer/pdf_packer.dart';
import 'package:work_photos/features/share/packer/zip_packer.dart';

/// 导出到本机（T4.4 / R16）。
///
/// 与分享面板共用 PDF / ZIP 打包器；产物写入公共下载目录
/// `/storage/emulated/0/Download`，失败（个别 ROM 的分区存储限制）
/// 降级到应用文档目录 `exports/`，并在返回值中注明实际落盘位置。
enum ExportFormat { pdf, zip }

class ExportService {
  ExportService._();

  /// 导出到本机，返回实际写入的文件与是否成功落入公共下载目录。
  ///
  /// [onSkip]：失效引用（源文件缺失）被跳过的张数回调。
  ///
  /// PDF 格式前置校验：PDF 只承载图片，0 张图片会产出 0 页的无效 PDF
  /// （pdf 包的 save() 不做 0 页校验），故在打包前抛 [StateError]，
  /// 由 UI 层捕获并提示用户。
  static Future<({File file, bool inPublicDownload, int skipped})> export(
    List<Photo> photos,
    ExportFormat format, {
    void Function(int skipped)? onSkip,
    void Function(int done, int total)? onProgress,
  }) async {
    if (format == ExportFormat.pdf &&
        photos.every((Photo p) => p.isVideo)) {
      throw StateError('所选内容没有图片，无法生成 PDF');
    }
    // 1) 打包到临时目录（复用既有打包器）。
    final (_, int skipped) = await _resolveFiles(photos);
    onSkip?.call(skipped);
    final Directory tmp = await FileHelper.getTempDir();
    final File packed = format == ExportFormat.pdf
        ? await PdfPacker.build(photos, tmp, onProgress: onProgress)
        : await ZipPacker.build(photos, tmp, onProgress: onProgress);

    // 2) 落到公共下载目录。Android 10+ 只能经 MediaStore（原生通道）写：
    //    scoped storage 下用 File API 直接写 /storage/emulated/0/Download 必然
    //    失败，旧实现因此在本机永远命中"降级"分支，用户导出后根本找不到文件。
    final String? savedPath = await _saveToDownload(packed);
    if (savedPath != null) {
      return (file: File(savedPath), inPublicDownload: true, skipped: skipped);
    }

    // 2b) 原生通道不可用（老系统 / 通道异常）时的兜底：直接 File 拷贝。
    final Directory download = Directory('/storage/emulated/0/Download');
    if (await _canWrite(download)) {
      final File target = File(p.join(
          download.path, p.basename(packed.path)));
      try {
        await packed.copy(target.path);
        return (file: target, inPublicDownload: true, skipped: skipped);
      } catch (_) {
        // 复制失败继续走降级。
      }
    }

    // 3) 降级：应用文档目录 exports/（应用私有，但可用系统分享转存）。
    final Directory docs = await FileHelper.getDocumentsDirForExport();
    final File target =
        File(p.join(docs.path, p.basename(packed.path)));
    await packed.copy(target.path);
    return (file: target, inPublicDownload: false, skipped: skipped);
  }

  static const MethodChannel _downloadChannel =
      MethodChannel('work_photos/download');

  /// 经原生 MediaStore 把 [packed] 写进公共下载目录，返回落盘绝对路径。
  ///
  /// 失败（未实现 / 权限 / 磁盘满）返回 null，由调用方降级处理。
  static Future<String?> _saveToDownload(File packed) async {
    try {
      final String ext = p.extension(packed.path).toLowerCase();
      final String mime = ext == '.pdf' ? 'application/pdf' : 'application/zip';
      return await _downloadChannel.invokeMethod<String>(
        'saveToDownload',
        <String, dynamic>{
          'path': packed.path,
          'name': p.basename(packed.path),
          'mime': mime,
        },
      );
    } catch (e) {
      debugPrint('ExportService: MediaStore 落盘失败，降级 File 拷贝: $e');
      return null;
    }
  }

  static Future<bool> _canWrite(Directory dir) async {
    try {
      if (!await dir.exists()) return false;
      final File probe = File(p.join(dir.path,
          '.work_photos_probe_${DateTime.now().millisecondsSinceEpoch}'));
      await probe.writeAsString('');
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 解析全部照片文件并统计失效张数（与 SharePanel 同规则）。
  static Future<(List<File>, int)> _resolveFiles(List<Photo> photos) async {
    final List<File> files = <File>[];
    int skipped = 0;
    for (final Photo photo in photos) {
      final File? f = await photo.resolveFile();
      if (f == null) {
        skipped++;
      } else {
        files.add(f);
      }
    }
    return (files, skipped);
  }
}
