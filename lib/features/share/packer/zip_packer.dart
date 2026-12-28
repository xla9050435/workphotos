import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/features/share/packer/pdf_packer.dart'
    show PackProgress;

/// ZIP 打包器（B5 + 视频支持）。
///
/// ## 为什么改成流式写盘
///
/// 原实现把所有文件读进内存堆 `Archive`，最后 `ZipEncoder.encode` 再拼出
/// 一整份 ZIP 字节——导出 1000 张手机照片（每张 5MB）需要 5GB 内存 + 5GB
/// 编码缓冲，必然 OOM。现在用 [ZipFileEncoder] 直接把每个条目流式写进
/// 目标文件，内存峰值只与**单个文件**大小有关，条目数量没有上限。
///
/// ## 为什么用 STORE（不压缩）
///
/// 照片、视频本身已经是压缩格式（JPEG/HEIC/MP4），deflate 几乎压不动，
/// 只白烧 CPU：1000 个文件的 deflate 能让打包慢好几倍。用 STORE 直接
/// 拷贝字节，速度取决于存储读写速度。
///
/// 文件名采用 `photo_<id>_<i><原扩展名>`（视频保留 mp4/mkv 等真实扩展名，
/// 解压后才能被识别播放）。失效引用直接跳过。
class ZipPacker {
  const ZipPacker._();

  /// 把 [photos] 打包为 ZIP，返回写入临时目录的文件。
  static Future<File> build(
    List<Photo> photos,
    Directory tmpDir, {
    PackProgress? onProgress,
    void Function(int failed)? onFailed,
  }) async {
    final String fileName =
        'photos_${DateTime.now().millisecondsSinceEpoch}.zip';
    final File output = File(p.join(tmpDir.path, fileName));

    final ZipFileEncoder encoder = ZipFileEncoder();
    // 目标文件已存在时 create 会覆盖；先删掉保证从空的 zip 头开始。
    if (await output.exists()) await output.delete();
    encoder.create(output.path);

    final int total = photos.length;
    int done = 0;
    int index = 0;
    // 记录真正写进去的文件名，避免同名覆盖（同一张照片被重复选中时）。
    final Set<String> usedNames = <String>{};
    // 单个文件失败只跳过这一项，不让整批作废：源文件可能被系统清理、
    // 权限可能中途失效、个别条目可能读不了——原来一次 addFile 抛异常
    // 会把前面几百张的成果整个丢掉，用户只看到"闪一下、什么都没发生"。
    int failed = 0;
    try {
      for (final Photo photo in photos) {
        done++;
        onProgress?.call(done, total);

        File? file;
        try {
          file = await photo.resolveFile();
        } catch (e) {
          debugPrint('ZipPacker: resolveFile 失败 id=${photo.id} $e');
          file = null;
        }
        if (file == null) continue; // 失效引用降级跳过

        // 真实扩展名；无扩展名时按类型兜底（视频 .mp4 / 图片 .jpg），
        // 否则解压后系统无法识别视频。
        String ext = p.extension(file.path);
        if (ext.isEmpty) ext = photo.isVideo ? '.mp4' : '.jpg';
        String name = 'photo_${photo.id ?? index}_$index$ext';
        while (!usedNames.add(name)) {
          index++;
          name = 'photo_${photo.id ?? index}_$index$ext';
        }
        index++;

        // STORE：媒体文件已是压缩格式，跳过 deflate 能显著提速。
        try {
          await encoder.addFile(file, name, ZipFileEncoder.STORE);
        } catch (e, st) {
          failed++;
          debugPrint('ZipPacker: 写入失败 name=$name path=${file.path} $e\n$st');
        }
        // 每 20 个让出一次事件循环，保证进度条能刷新、UI 不假死。
        if (done % 20 == 0) await Future<void>.delayed(Duration.zero);
      }
    } finally {
      // closeSync 写中央目录并关闭文件；即使中途抛异常也必须执行，
      // 否则会留下一个没有中央目录、任何解压工具都打不开的残包。
      //
      // 再套一层 try：如果 `create()` 本身失败（目录不可写、磁盘满），
      // 内部的 `late` 字段还没初始化，closeSync 会抛 LateInitializationError
      // 把真正的错误盖掉，用户只能看到一句莫名其妙的 "LateInitializationError"。
      try {
        encoder.closeSync();
      } catch (_) {
        // 忽略：真正的原因由外层 catch 上报。
      }
    }

    if (usedNames.isEmpty) {
      // 一个都没写进去：删掉空包，明确告诉调用方。
      if (await output.exists()) await output.delete();
      throw StateError('所选内容没有可打包的文件');
    }
    if (failed > 0) onFailed?.call(failed);
    return output;
  }
}
