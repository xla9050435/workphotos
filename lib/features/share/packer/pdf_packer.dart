import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:photo_manager/photo_manager.dart' as pm;

import 'package:work_photos/data/models/photo.dart';

/// 打包进度回调：已完成 [done] / 总数 [total]。
///
/// UI 侧用它显示「正在生成 320 / 1000」，否则上千张的打包过程会静默
/// 跑几分钟，用户以为卡死了。
typedef PackProgress = void Function(int done, int total);

/// PDF 打包器（B5 + 视频支持）。
///
/// ## 为什么必须降采样（上千张会 OOM）
///
/// 最早的实现是「逐张 `readAsBytes()` → `pw.MemoryImage(原图字节)`」：
/// - `pdf` 包会把每张图的**原始字节**一直留在文档里，直到 `save()`；
/// - `save()` 还要再拼出一份完整 PDF 字节。
///
/// 5000 万像素的手机照片单张 5~8MB，1000 张就是 5~8GB——必然 OOM。
/// 现在按页数自适应降采样（见 [_targetEdge]）并统一转成 JPEG，单页
/// 控制在 60~120KB，1000 页的文档体积约 60~120MB，峰值内存约两倍于此，
/// 中端机可以扛住。
///
/// 优先走 photo_manager 的原生缩略图（在 native 层解码 + JPEG 编码，
/// Dart 侧不碰原图，内存几乎不涨）；只有 path 类型引用才退到
/// `image` 包在 Dart 里解码、缩放、重编码。
class PdfPacker {
  const PdfPacker._();

  /// 页数硬上限（防呆，不用于限制正常使用）。
  ///
  /// 1000 页是明确要支持的规模；这里留到 5000 页只是为了避免用户误选
  /// 整个相册（十万张）时把手机拖死。
  static const int kMaxPages = 5000;

  /// 按总页数选择长边像素。
  ///
  /// 页数越多，单页分辨率越低——PDF 每页就是一整版图，A4 @ 72dpi 约
  /// 595pt 宽，720px 已经接近 96dpi，打印/翻阅都够看。反之页数少时
  /// 保留更高分辨率，避免「导出 10 张却糊成一片」。
  static int _targetEdge(int total) {
    if (total <= 30) return 1800;
    if (total <= 100) return 1400;
    if (total <= 300) return 1100;
    if (total <= 600) return 900;
    return 720;
  }

  /// 把 [photos] 中的**图片**逐张渲染为单页 PDF，返回写入临时目录的文件。
  ///
  /// 一页都没渲染出来（全是视频 / 全是失效引用）时抛 [StateError]，
  /// 避免写出 0 页的无效 PDF。
  static Future<File> build(
    List<Photo> photos,
    Directory tmpDir, {
    PackProgress? onProgress,
  }) async {
    final List<Photo> images =
        photos.where((Photo photo) => !photo.isVideo).toList();
    // 0 页兜底：pdf 包的 save() 不校验页数，空文档会写出一个打不开的
    // 0 页 PDF，故在开工前就抛，由 UI 层提示用户。
    if (images.isEmpty) {
      throw StateError('所选内容没有可用图片，无法生成 PDF');
    }

    final int total = images.length > kMaxPages ? kMaxPages : images.length;
    final int edge = _targetEdge(total);
    final pw.Document doc = pw.Document();

    int pages = 0;
    int processed = 0;
    for (final Photo photo in images) {
      if (pages >= kMaxPages) break;
      processed++;
      onProgress?.call(processed, total);

      final Uint8List? jpeg = await _loadJpeg(photo, edge);
      if (jpeg == null) continue; // 视频 / 失效引用 / 解码失败：跳过

      doc.addPage(
        pw.Page(
          build: (pw.Context context) => pw.Center(
            child: pw.Image(
              pw.MemoryImage(jpeg),
              // contain：竖图/横图都完整显示，不裁切。
              fit: pw.BoxFit.contain,
            ),
          ),
        ),
      );
      pages++;

      // 每 8 页让出一次事件循环：上千页的纯 CPU 循环会把 UI 线程占满，
      // 进度条根本刷不出来，用户只会看到「点了没反应然后突然完成」。
      if (pages % 8 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    if (pages == 0) {
      throw StateError('所选内容没有可用图片，无法生成 PDF');
    }

    final String fileName =
        'photos_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final File output = File(p.join(tmpDir.path, fileName));
    final Uint8List data = await doc.save();
    await output.writeAsBytes(data);
    return output;
  }

  /// 取一张照片的 JPEG 字节（长边不超过 [edge]）。
  ///
  /// 返回 null 表示这张图不可用（引用失效 / 解码失败），调用方跳过它即可。
  static Future<Uint8List?> _loadJpeg(Photo photo, int edge) async {
    // ① uri 引用：走 photo_manager 原生缩略图（原生解码 + JPEG 编码，
    //    Dart 侧不加载原图，这是上千张能跑下来的关键路径）。
    if (photo.mediaRef.isUri) {
      try {
        final pm.AssetEntity? entity =
            await pm.AssetEntity.fromId(photo.mediaRef.value);
        if (entity != null) {
          final Uint8List? data = await entity.thumbnailDataWithSize(
            pm.ThumbnailSize(edge, edge),
            quality: 82,
          );
          if (data != null && data.isNotEmpty) return data;
        }
      } catch (_) {
        // 原生侧失败：落到下面的文件路径再试一次。
      }
    }

    // ② path 引用（或上面的原生缩略图失败）：本地文件解码 → 缩放 → JPEG。
    try {
      final File? file = await photo.resolveFile();
      if (file == null) return null;
      final Uint8List raw = await file.readAsBytes();
      if (raw.isEmpty) return null;
      final img.Image? decoded = img.decodeImage(raw);
      if (decoded == null) return null;
      final int longest =
          decoded.width > decoded.height ? decoded.width : decoded.height;
      final img.Image scaled = longest > edge
          ? img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? edge : null,
              height: decoded.height > decoded.width ? edge : null,
              interpolation: img.Interpolation.average,
            )
          : decoded;
      return Uint8List.fromList(img.encodeJpg(scaled, quality: 80));
    } catch (_) {
      return null;
    }
  }
}
