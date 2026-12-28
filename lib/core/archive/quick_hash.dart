/// 内容指纹：quickHash（快速）与 fullHash（完整）的实现。
///
/// 本文件为**纯 Dart**，不依赖 Flutter。
///
/// ## 为什么要两种哈希
///
/// 交接包需要给"每一张照片"一个身份，让电脑端能对上号。但：
/// - 手机端对 512 张照片算**全量** SHA-256 要读完整文件（1.5GB+），耗时以分钟计；
/// - 只算 `size + 首 64KB + 尾 64KB` 的摘要，约 **20ms/张**，512 张十秒搞定。
///
/// 对一小组照片而言，`大小相同 + 首尾 128KB 相同` 几乎必然就是同一文件，
/// 碰撞概率可忽略。因此：
/// - **quickHash**：交接包导出、入藏匹配时使用（主力）。
/// - **fullHash**：仅在需要严格校验时使用（后续做全量对账时）。
///
/// 两者都用版本前缀（`qh1:` / `sh256:`），便于将来换算法而不会误判为同一身份。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// quickHash 的计算与格式。
///
/// 格式：`qh1:` + SHA-256(size + head + tail) 的**前 32 个十六进制字符**。
class QuickHash {
  QuickHash._();

  /// 算法版本前缀。换算法时必须改这个前缀，否则新旧指纹会被认为是同一套。
  static const String prefix = 'qh1:';

  /// 单侧采样窗口：64 KB。
  static const int window = 64 * 1024;

  /// 输出摘要取前多少位十六进制字符（16 字节 = 128 bit）。
  static const int hexLength = 32;

  /// 计算文件的 quickHash。
  ///
  /// 读不到文件（不存在 / 无权限 / 被占用）时返回 null，由调用方决定如何处理
  /// —— 归档层的约定是「失败不抛异常，让上层降级」。
  static Future<String?> ofFile(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final int size = await raf.length();

      final BytesBuilder builder = BytesBuilder(copy: false);

      // ① 文件长度（8 字节小端）：先喂长度，区分"内容相同但长度不同"的极端情况。
      final ByteData sizeBytes = ByteData(8)..setInt64(0, size, Endian.little);
      builder.add(sizeBytes.buffer.asUint8List());

      // ② 头尾采样。
      if (size <= window * 2) {
        // 小文件：整体读一遍即为全部内容，避免首尾重叠重复计算。
        builder.add(await raf.read(size));
      } else {
        builder.add(await raf.read(window));
        await raf.setPosition(size - window);
        builder.add(await raf.read(window));
      }

      final Digest digest = sha256.convert(builder.takeBytes());
      return '$prefix${digest.toString().substring(0, hexLength)}';
    } catch (_) {
      return null;
    } finally {
      try {
        await raf?.close();
      } catch (_) {
        // 关闭失败无补救意义，忽略。
      }
    }
  }

  /// 从已读入的内存字节计算（供自检与单元测试使用）。
  static String ofBytes(List<int> bytes) {
    final BytesBuilder builder = BytesBuilder(copy: false);
    final ByteData sizeBytes = ByteData(8)..setInt64(0, bytes.length, Endian.little);
    builder.add(sizeBytes.buffer.asUint8List());
    if (bytes.length <= window * 2) {
      builder.add(bytes);
    } else {
      builder.add(bytes.sublist(0, window));
      builder.add(bytes.sublist(bytes.length - window));
    }
    final Digest digest = sha256.convert(builder.takeBytes());
    return '$prefix${digest.toString().substring(0, hexLength)}';
  }

  /// 判断一个字符串是否是合法的 quickHash（用于解析外部数据时的防御）。
  static bool isValid(Object? raw) {
    if (raw is! String || !raw.startsWith(prefix)) return false;
    if (raw.length != prefix.length + hexLength) return false;
    final String hex = raw.substring(prefix.length);
    return RegExp(r'^[0-9a-f]+$').hasMatch(hex);
  }
}

/// 全量 SHA-256（流式计算，不把整个文件读进内存）。
///
/// 大视频可达数 GB，必须用流式转换，否则直接 OOM。
class FullHash {
  FullHash._();

  static const String prefix = 'sha256:';

  /// 流式计算文件全量哈希；失败返回 null。
  ///
  /// 用自定义 Sink 收集单次摘要（`crypto` 未公开导出 `DigestSink`，
  /// 而引入 `package:convert` 只为一个收集器不划算）。
  static Future<String?> ofFile(File file) async {
    try {
      final _DigestCollector sink = _DigestCollector();
      final ByteConversionSink input = sha256.startChunkedConversion(sink);
      await for (final List<int> chunk in file.openRead()) {
        input.add(chunk);
      }
      input.close();
      final Digest? d = sink.value;
      if (d == null) return null;
      return '$prefix$d';
    } catch (_) {
      return null;
    }
  }
}

/// 只接受一次摘要的 Sink（`sha256` 的 chunked 转换恰好只产生一个结果）。
class _DigestCollector implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
