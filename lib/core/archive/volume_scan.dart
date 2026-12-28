/// 卷的发现、扫描与清单读写。
///
/// 本文件为**纯 Dart**，不依赖 Flutter。
///
/// ## 两条核心纪律
///
/// 1. **不重组用户目录**：本层只读取用户已经存在的目录结构并索引，
///    绝不创建 `年/年-月/` 之类的整理目录，也不移动任何文件。
/// 2. **清单只追加增量**：扫描时只补缺失条目，不删除仍然存在的文件记录；
///    文件真的消失时才从清单移除（由 `retainWhere` 完成）。
library;

import 'dart:io';

import 'archive_schema.dart';
import 'atomic_io.dart';
import 'dir_manifest.dart';
import 'quick_hash.dart';
import 'volume_meta.dart';

/// 一个已发现的卷：元信息 + 当前绝对根路径。
class VolumeRef {
  final VolumeMeta meta;

  /// 卷根目录的绝对路径（可能随时变化，不可持久化到清单内）。
  final String rootPath;

  const VolumeRef({required this.meta, required this.rootPath});

  String get volumeId => meta.volumeId;
  String get name => meta.name;

  /// 元信息目录。
  String get metaDirPath => ArchivePaths.normalize(
        '${ArchivePaths.normalize(rootPath)}/${ArchiveSchema.metaDirName}',
      );

  /// 形态化的 `library.json` 路径。
  String get libraryFilePath =>
      '${metaDirPath}/${ArchiveSchema.libraryFileName}';
}

/// 扫描到的一个媒体文件。
class ScannedFile {
  final String fileName;
  final String absPath;

  /// 相对卷根的路径（`/` 分隔）。
  final String relPath;
  final int size;
  final String kind;

  const ScannedFile({
    required this.fileName,
    required this.absPath,
    required this.relPath,
    required this.size,
    required this.kind,
  });
}

/// 卷的发现与扫描。
class VolumeScanner {
  VolumeScanner._();

  /// 递归发现 [rootDir] 下所有卷（含 `<某目录>/.workphotos/library.json` 的目录）。
  ///
  /// 用于"馆藏区"自动发现，以及用户重装/换机后重建索引。
  /// 遇到已识别的卷就**停止向下递归**（卷内嵌套卷没有意义）。
  static Future<List<VolumeRef>> discover(Directory rootDir,
      {int maxDepth = 6}) async {
    final List<VolumeRef> found = <VolumeRef>[];
    if (!await rootDir.exists()) return found;
    await _walk(rootDir, rootDir.path, 0, maxDepth, found);
    return found;
  }

  static Future<void> _walk(
    Directory dir,
    String rootPath,
    int depth,
    int maxDepth,
    List<VolumeRef> out,
  ) async {
    if (depth > maxDepth) return;

    // 先判断本目录是否是一个卷。
    final VolumeRef? self = await tryLoad(dir.path);
    if (self != null) {
      out.add(self);
      return; // 卷内不再继续找嵌套卷
    }

    List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } catch (_) {
      return; // 无权限 / 已卸载 → 跳过
    }

    for (final FileSystemEntity e in entries) {
      if (e is! Directory) continue;
      final String name = ArchivePaths.baseName(e.path);
      // 跳过归档自身的元目录与系统目录，避免无谓遍历。
      if (name == ArchiveSchema.metaDirName) continue;
      if (name.startsWith(r'$')) continue;
      if (name == 'System Volume Information') continue;
      await _walk(e, rootPath, depth + 1, maxDepth, out);
    }
  }

  /// 尝试把 [dirPath] 当作卷读取；不是卷则返回 null。
  static Future<VolumeRef?> tryLoad(String dirPath) async {
    final String libraryPath = '${ArchivePaths.normalize(dirPath)}'
        '/${ArchiveSchema.metaDirName}/${ArchiveSchema.libraryFileName}';
    final File file = File(libraryPath);
    if (!await file.exists()) return null;
    final Map<String, Object?>? raw = await AtomicJson.read(file);
    if (raw == null) return null;
    final VolumeMeta? meta = VolumeMeta.fromJson(
      raw,
      fallbackName: ArchivePaths.baseName(ArchivePaths.normalize(dirPath)),
    );
    if (meta == null) return null;
    return VolumeRef(meta: meta, rootPath: ArchivePaths.normalize(dirPath));
  }

  /// 在 [dirPath] 新建一个卷（写 `library.json`）。
  ///
  /// 若该目录已是卷，直接返回已有卷（不重复创建），由调用方决定是否提示。
  static Future<VolumeRef> ensureVolume(
    String dirPath, {
    required String name,
    required String volumeId,
    String? note,
  }) async {
    final VolumeRef? existing = await tryLoad(dirPath);
    if (existing != null) return existing;

    final String now = ArchiveTime.now();
    final VolumeMeta meta = VolumeMeta(
      volumeId: volumeId,
      name: name.trim().isEmpty
          ? ArchivePaths.baseName(ArchivePaths.normalize(dirPath))
          : name.trim(),
      createdAt: now,
      updatedAt: now,
      note: note,
    );
    final VolumeRef ref =
        VolumeRef(meta: meta, rootPath: ArchivePaths.normalize(dirPath));
    await AtomicJson.write(File(ref.libraryFilePath), meta.toJson());
    return ref;
  }

  /// 保存卷元信息（同时刷新 updatedAt）。
  static Future<void> saveMeta(VolumeRef ref, VolumeMeta meta) async {
    final VolumeMeta stamped = meta.copyWith(updatedAt: ArchiveTime.now());
    await AtomicJson.write(File(ref.libraryFilePath), stamped.toJson());
  }

  /// 扫描卷内全部媒体文件（递归，跳过 `.workphotos` 元目录）。
  ///
  /// 返回按绝对路径排序的稳定列表，便于自检与增量比对。
  static Future<List<ScannedFile>> scanMedia(VolumeRef ref) async {
    final List<ScannedFile> out = <ScannedFile>[];
    final Directory root = Directory(ref.rootPath);
    if (!await root.exists()) return out;

    await for (final FileSystemEntity e
        in root.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final String norm = ArchivePaths.normalize(e.path);
      // 跳过归档元数据目录内的文件。
      if (norm.contains('/${ArchiveSchema.metaDirName}/')) continue;
      final String kind = MediaKind.of(norm) ?? '';
      if (kind.isEmpty) continue;

      final String? rel = ArchivePaths.toRelative(ref.rootPath, norm);
      if (rel == null || rel.isEmpty) continue;

      int size = 0;
      try {
        size = await e.length();
      } catch (_) {
        continue;
      }

      out.add(ScannedFile(
        fileName: ArchivePaths.baseName(norm),
        absPath: norm,
        relPath: rel,
        size: size,
        kind: kind,
      ));
    }
    out.sort((ScannedFile a, ScannedFile b) => a.relPath.compareTo(b.relPath));
    return out;
  }

  /// 读取某个目录的清单（不存在则返回空清单）。
  static Future<DirManifest> loadManifest(String dirPath) async {
    final File f = File(
        '${ArchivePaths.normalize(dirPath)}/${ArchiveSchema.manifestFileName}');
    final Map<String, Object?>? raw = await AtomicJson.read(f);
    if (raw == null) return DirManifest.empty();
    return DirManifest.fromJson(raw);
  }

  /// 保存某个目录的清单（原子写）。
  static Future<void> saveManifest(String dirPath, DirManifest manifest) async {
    final File f = File(
        '${ArchivePaths.normalize(dirPath)}/${ArchiveSchema.manifestFileName}');
    await AtomicJson.write(f, manifest.toJson());
  }

  /// 把扫描结果转成清单条目（只算轻量元数据，【不】计算 quickHash）。
  ///
  /// quickHash 计算成本较高（每张约 20ms），由调用方按需批量触发，
  /// 以便显示进度并支持取消。
  static ManifestItem itemFromScan(ScannedFile f, {DateTime? fallbackShotAt}) =>
      ManifestItem(
        file: f.fileName,
        size: f.size,
        kind: f.kind,
        shotAt: fallbackShotAt,
      );

  /// 批量为条目补算 quickHash（带进度回调，便于 UI 显示与取消）。
  ///
  /// [shouldCancel] 返回 true 时提前结束，已算好的条目正常返回。
  static Future<List<ManifestItem>> fillQuickHashes(
    List<ScannedFile> files,
    Map<String, ManifestItem> byRelPath, {
    required String volumeRoot,
    void Function(int done, int total)? onProgress,
    bool Function()? shouldCancel,
  }) async {
    final List<ManifestItem> out = <ManifestItem>[];
    final int total = files.length;
    int done = 0;
    for (final ScannedFile f in files) {
      if (shouldCancel?.call() == true) break;
      final ManifestItem? base = byRelPath[f.relPath];
      final String? qh = await QuickHash.ofFile(File(f.absPath));
      final ManifestItem item = (base ?? itemFromScan(f)).copyWith(
        quickHash: qh,
        size: f.size,
        kind: f.kind,
      );
      out.add(item);
      done++;
      onProgress?.call(done, total);
    }
    return out;
  }
}
