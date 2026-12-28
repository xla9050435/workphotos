/// 归档文档的原子读写与崩溃恢复。
///
/// 本文件为**纯 Dart**，不依赖 Flutter。
///
/// ## 为什么必须原子写
///
/// `.workphotos.json` 是档案关系的**唯一真相**。如果写到一半断电/崩溃，
/// 留下一个截断的 JSON，这个目录的分类就全部丢失（甚至整个卷无法读取）。
///
/// 做法：写 `xxx.json.tmp` → flush → `rename` 覆盖正式文件。
/// rename 在同一文件系统内是原子操作，要么旧文件完整、要么新文件完整。
///
/// ## Windows 的实测结论（重要）
///
/// 2026-10-31 在目标机器实测（Flutter 3.47.6 / Dart 3.13.5 / Windows 11）：
/// - `File.rename()` **可以**覆盖已存在的目标文件（Dart 内部已按
///   `MOVEFILE_REPLACE_EXISTING` 语义实现），不会像早期设想那样失败；
/// - 但**目标文件被其他句柄占用时会抛 errno=5（拒绝访问）**，
///   例如用户正用记事本打开该 json、或杀软正在扫描。
///
/// 因此这里不做"先删再改名"（那会制造一个真空窗口，反而失去原子性），
/// 而是**带退避的重试**：占用通常是瞬时的，重试几次即可成功。
library;

import 'dart:convert';
import 'dart:io';

/// JSON 文档的原子读写。
class AtomicJson {
  AtomicJson._();

  /// 覆盖写临时文件后缀。
  static const String tmpSuffix = '.tmp';

  /// 原子写入 JSON 文档。
  ///
  /// [data] 会以 2 空格缩进序列化（便于用户用记事本直接查看与手改——
  /// 这是"档案数据留在文件夹本地"的产品要求）。
  ///
  /// 失败时抛出 [FileSystemException]，由调用方决定是否提示用户。
  static Future<void> write(File target, Map<String, Object?> data) async {
    final Directory dir = target.parent;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final String text = const JsonEncoder.withIndent('  ').convert(data);
    final File tmp = File('${target.path}$tmpSuffix');

    // flush: true 让内容真正落到 OS 缓冲之后，再 rename；否则断电可能得到空文件。
    await tmp.writeAsString(text, flush: true);

    await _replaceWithRetry(tmp, target);
  }

  /// 同 [_replaceWithRetry] 的同步版本（自检脚本与同步上下文使用）。
  static void writeSync(File target, Map<String, Object?> data) {
    final Directory dir = target.parent;
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final String text = const JsonEncoder.withIndent('  ').convert(data);
    final File tmp = File('${target.path}$tmpSuffix');
    tmp.writeAsStringSync(text, flush: true);
    _replaceWithRetrySync(tmp, target);
  }

  /// 读取 JSON 文档，带崩溃恢复。
  ///
  /// 恢复顺序：
  /// 1. 正式文件存在且能解析 → 用它；
  /// 2. 正式文件缺失/损坏，但 `.tmp` 能解析 → 用 `.tmp`（说明崩溃发生在 rename 之前），
  ///    并顺手把它提升为正式文件；
  /// 3. 都不行 → 返回 null（调用方按"无此文档"处理，绝不抛异常让整卷加载失败）。
  static Future<Map<String, Object?>?> read(File target) async {
    final Map<String, Object?>? primary = await _tryRead(target);
    if (primary != null) return primary;

    final File tmp = File('${target.path}$tmpSuffix');
    final Map<String, Object?>? recovered = await _tryRead(tmp);
    if (recovered == null) return null;

    // 恢复成功：把 tmp 提升为正式文件。失败也不要紧，下次仍能读 tmp。
    try {
      await tmp.rename(target.path);
    } catch (_) {
      // 目标被占用等情况：保留 tmp，不影响本次返回。
    }
    return recovered;
  }

  /// 同步读取（带同样的恢复逻辑）。
  static Map<String, Object?>? readSync(File target) {
    final Map<String, Object?>? primary = _tryReadSync(target);
    if (primary != null) return primary;
    final File tmp = File('${target.path}$tmpSuffix');
    final Map<String, Object?>? recovered = _tryReadSync(tmp);
    if (recovered == null) return null;
    try {
      tmp.renameSync(target.path);
    } catch (_) {
      // 忽略。
    }
    return recovered;
  }

  /// 清理残留的 `.tmp`（启动时调用；已被 [read] 恢复的不会被误删，
  /// 因为恢复会把 tmp 改名走）。
  static Future<int> cleanupStaleTmp(Directory dir) async {
    if (!await dir.exists()) return 0;
    int removed = 0;
    await for (final FileSystemEntity e in dir.list(followLinks: false)) {
      if (e is File && e.path.endsWith(tmpSuffix)) {
        try {
          await e.delete();
          removed++;
        } catch (_) {
          // 被占用则跳过。
        }
      }
    }
    return removed;
  }

  // ── 内部 ─────────────────────────────────────────────────────────

  static Future<Map<String, Object?>?> _tryRead(File file) async {
    try {
      if (!await file.exists()) return null;
      final String raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) return decoded;
      if (decoded is Map) return decoded.cast<String, Object?>();
      return null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, Object?>? _tryReadSync(File file) {
    try {
      if (!file.existsSync()) return null;
      final String raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) return decoded;
      if (decoded is Map) return decoded.cast<String, Object?>();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 把 [tmp] 原子替换为 [target]，遇到瞬时占用时退避重试。
  static Future<void> _replaceWithRetry(
    File tmp,
    File target, {
    int attempts = 6,
  }) async {
    for (int i = 0; i < attempts; i++) {
      try {
        await tmp.rename(target.path);
        return;
      } catch (_) {
        // 40/80/120/160/200ms 递增退避：占用多为杀软扫描或编辑器短暂持有。
        await Future<void>.delayed(Duration(milliseconds: 40 * (i + 1)));
      }
    }
    throw FileSystemException(
      '原子替换失败，目标可能正被其他程序占用（已重试 $attempts 次）',
      target.path,
    );
  }

  static void _replaceWithRetrySync(File tmp, File target, {int attempts = 6}) {
    Object? last;
    for (int i = 0; i < attempts; i++) {
      try {
        tmp.renameSync(target.path);
        return;
      } catch (e) {
        last = e;
        sleep(Duration(milliseconds: 40 * (i + 1)));
      }
    }
    throw FileSystemException(
      '原子替换失败，目标可能正被其他程序占用（已重试 $attempts 次，最后错误：$last）',
      target.path,
    );
  }
}
