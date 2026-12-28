import 'dart:io';

import 'package:drift/drift.dart';

import 'package:work_photos/core/archive/archive_schema.dart';
import 'package:work_photos/core/archive/atomic_io.dart';
import 'package:work_photos/core/archive/dir_manifest.dart';
import 'package:work_photos/core/archive/match_engine.dart';
import 'package:work_photos/core/archive/quick_hash.dart';
import 'package:work_photos/core/archive/relay_package.dart';
import 'package:work_photos/core/archive/uuid.dart';
import 'package:work_photos/core/archive/volume_scan.dart';
import 'package:work_photos/core/utils/media_ref.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/volumes.dart';
import 'package:work_photos/data/repositories/archive_repository.dart';

/// 入藏结果（供 UI 展示与日志）。
class ImportResult {
  final VolumeRef volume;

  /// 扫描到的媒体文件数。
  final int scanned;

  /// 本次新写入索引的照片数。
  final int added;

  /// 复用已有记录（文件名与大小未变）的数量。
  final int unchanged;

  /// 写入失败的目录（如只读、被占用）。
  final List<String> failedDirs;

  const ImportResult({
    required this.volume,
    required this.scanned,
    required this.added,
    required this.unchanged,
    this.failedDirs = const <String>[],
  });

  bool get ok => failedDirs.isEmpty;
}

/// 应用交接包的结果。
class RelayApplyResult {
  final VolumeRef volume;
  final MatchOutcome outcome;

  /// 实际写入清单的条目数（强 + 中匹配）。
  final int written;

  const RelayApplyResult({
    required this.volume,
    required this.outcome,
    required this.written,
  });
}

/// 归档业务编排层：把磁盘（真相）与数据库（索引缓存）对齐。
///
/// 所有写入都遵循同一条纪律：**先把清单原子写完，再更新数据库索引**。
/// 反过来做的话，进程中途崩溃会留下"数据库说有分类、磁盘上没有"的错位，
/// 而这种错位在档案系统里是灾难（用户会认为分类丢了）。
class ArchiveService {
  final AppDatabase _db;
  final ArchiveRepository _repo;

  ArchiveService(this._db) : _repo = ArchiveRepository(_db);

  ArchiveRepository get repository => _repo;

  /// 入藏一个文件夹为卷（或在已有卷上重扫）。
  ///
  /// - 若该目录已含 `.workphotos/library.json`，沿用其 volumeId（不重建），
  ///   这样"重扫"、"重新定位"都是幂等的；
  /// - 否则生成新 volumeId 并写入 library.json。
  ///
  /// [onProgress] 用于展示 quickHash 计算的进度（每张约 20ms，几千张需要几秒）。
  Future<ImportResult> importFolder(
    String dirPath, {
    required String name,
    String? note,
    void Function(int done, int total)? onProgress,
    bool Function()? shouldCancel,
  }) async {
    final String norm = ArchivePaths.normalize(dirPath);
    final Directory dir = Directory(norm);
    if (!await dir.exists()) {
      throw FileSystemException('文件夹不存在', norm);
    }

    // ① 确认/创建卷。
    final VolumeRef? existing = await VolumeScanner.tryLoad(norm);
    final VolumeRef volume = existing ??
        await VolumeScanner.ensureVolume(
          norm,
          name: name.trim().isEmpty ? ArchivePaths.baseName(norm) : name,
          volumeId: generateVolumeId(),
          note: note,
        );

    // ② 扫描媒体文件（不重组目录，只索引）。
    final List<ScannedFile> files = await VolumeScanner.scanMedia(volume);

    // 按所在目录分组——清单是"一目录一文件"。
    final Map<String, List<ScannedFile>> byDir = <String, List<ScannedFile>>{};
    for (final ScannedFile f in files) {
      final String relDir = ArchivePaths.parentOf(f.relPath);
      final String absDir = relDir.isEmpty
          ? volume.rootPath
          : ArchivePaths.fromRelative(volume.rootPath, relDir);
      byDir.putIfAbsent(absDir, () => <ScannedFile>[]).add(f);
    }

    int added = 0;
    int unchanged = 0;
    final List<String> failedDirs = <String>[];

    int done = 0;
    final int total = files.length;

    // ③ 逐目录写清单。某目录失败不影响其它目录（例如个别子目录只读）。
    for (final MapEntry<String, List<ScannedFile>> entry in byDir.entries) {
      if (shouldCancel?.call() == true) break;
      try {
        final DirManifest existingManifest =
            await VolumeScanner.loadManifest(entry.key);

        final List<ManifestItem> next = <ManifestItem>[];
        for (final ScannedFile f in entry.value) {
          if (shouldCancel?.call() == true) break;

          final ManifestItem? old = existingManifest.findByFile(f.fileName);
          // 文件大小未变且已有指纹 → 完全复用，不重复读盘。
          if (old != null && old.size == f.size && old.quickHash != null) {
            next.add(old.copyWith(kind: f.kind));
            unchanged++;
            done++;
          } else {
            final String? qh = await QuickHash.ofFile(File(f.absPath));
            DateTime? shotAt = old?.shotAt;
            // 没记录过拍摄时间时，退回文件修改时间（已知限制：不是真正 EXIF
            // 拍摄时间，但对"按天分组"是可接受的近似，且稳定不跳变）。
            shotAt ??= await _lastModified(f.absPath);
            next.add(ManifestItem(
              file: f.fileName,
              quickHash: qh,
              hash: old?.hash,
              size: f.size,
              kind: f.kind,
              shotAt: shotAt,
              width: old?.width,
              height: old?.height,
              durationMs: old?.durationMs,
              categories: old?.categories ?? const <String>[],
              used: old?.used ?? false,
              usedAt: old?.usedAt,
              title: old?.title,
              note: old?.note,
              sourceAlbum: old?.sourceAlbum,
              origin: old?.origin,
              desktopTags: old?.desktopTags ?? const <String>[],
              matchConfidence: old?.matchConfidence,
            ));
            added++;
            done++;
          }
          onProgress?.call(done, total);
        }

        await VolumeScanner.saveManifest(
          entry.key,
          DirManifest(updatedAt: ArchiveTime.now(), items: next),
        );
      } catch (e) {
        failedDirs.add('${entry.key} → $e');
      }
    }

    // ④ 清单写完后，才同步数据库索引。
    await _syncVolumeToIndex(volume, files);

    return ImportResult(
      volume: volume,
      scanned: files.length,
      added: added,
      unchanged: unchanged,
      failedDirs: failedDirs,
    );
  }

  /// 应用交接包：把手机带来的分类/已用/备注对到本卷的文件上。
  ///
  /// [packageFile] 为 `.wprelay` 文件路径，[dirPath] 为照片所在目录（通常是卷根）。
  Future<RelayApplyResult> applyRelayPackage({
    required String dirPath,
    required File packageFile,
    void Function(int done, int total)? onProgress,
  }) async {
    final String norm = ArchivePaths.normalize(dirPath);
    final VolumeRef? volume = await VolumeScanner.tryLoad(norm);
    if (volume == null) {
      throw FileSystemException('目标目录还不是一个卷，请先入藏', norm);
    }

    final Map<String, Object?>? raw = await AtomicJson.read(packageFile);
    if (raw == null) {
      throw FileSystemException('交接包无法解析（文件损坏或格式不符）',
          packageFile.path);
    }
    final RelayPackage? pkg = RelayPackage.fromJson(raw);
    if (pkg == null) {
      throw const FileSystemException('交接包版本高于当前软件支持的版本，请升级后再试');
    }

    // ① 扫描并计算指纹（指纹是匹配主键）。
    final List<ScannedFile> files = await VolumeScanner.scanMedia(volume);
    final Map<String, String?> hashes = <String, String?>{};
    int i = 0;
    for (final ScannedFile f in files) {
      hashes[f.relPath] = await QuickHash.ofFile(File(f.absPath));
      i++;
      onProgress?.call(i, files.length);
    }

    // ② 匹配。
    final MatchOutcome outcome =
        MatchEngine.run(files: files, pkg: pkg, hashByRelPath: hashes);

    // ③ 按目录写清单（先把匹配结果落到磁盘，再更新索引）。
    final Map<String, List<ManifestItem>> itemsByDir =
        <String, List<ManifestItem>>{};
    final List<ManifestItem> built = MatchEngine.buildItems(
      outcome,
      deviceName: pkg.deviceName,
    );
    for (final ManifestItem item in built) {
      final ScannedFile? f = files.cast<ScannedFile?>().firstWhere(
            (ScannedFile? x) => x != null && x.fileName == item.file,
            orElse: () => null,
          );
      if (f == null) continue;
      final String relDir = ArchivePaths.parentOf(f.relPath);
      final String absDir = relDir.isEmpty
          ? volume.rootPath
          : ArchivePaths.fromRelative(volume.rootPath, relDir);
      itemsByDir.putIfAbsent(absDir, () => <ManifestItem>[]).add(item);
    }

    for (final MapEntry<String, List<ManifestItem>> e in itemsByDir.entries) {
      final DirManifest current = await VolumeScanner.loadManifest(e.key);
      await VolumeScanner.saveManifest(e.key, current.merge(e.value));
    }

    // ④ 同步索引（含新出现的分类节点）。
    await _syncVolumeToIndex(volume, files);

    return RelayApplyResult(
      volume: volume,
      outcome: outcome,
      written: built.length,
    );
  }

  /// 刷新卷状态：正常 / 离线 / 失联。返回是否仍可写入。
  ///
  /// 判据：根目录不存在 → 失联；存在但 `.workphotos` 不可写 → 只读。
  Future<int> refreshStatus(int volumeLocalId) async {
    final VolumeRow? row = await _repo.findById(volumeLocalId);
    if (row == null) return VolumeStatus.missing;

    final Directory dir = Directory(row.rootPath);
    if (!await dir.exists()) {
      await _repo.setStatus(volumeLocalId, VolumeStatus.missing);
      return VolumeStatus.missing;
    }
    final Directory meta = Directory(
        '${ArchivePaths.normalize(row.rootPath)}/${ArchiveSchema.metaDirName}');
    try {
      if (!await meta.exists()) await meta.create(recursive: true);
      final File probe = File('${meta.path}/.wprobe');
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
    } catch (_) {
      await _repo.setStatus(volumeLocalId, VolumeStatus.readOnly);
      return VolumeStatus.readOnly;
    }
    await _repo.setStatus(volumeLocalId, VolumeStatus.ok);
    await _repo.touch(volumeLocalId);
    return VolumeStatus.ok;
  }

  // ── 内部 ─────────────────────────────────────────────────────────

  /// 把磁盘上的真相同步到数据库索引。
  ///
  /// 策略：以 `relPath` 为自然键，缺失的插入、已有的更新卷归属与路径。
  /// 移出卷的照片**不在这里删除**（用户可能只是转移了位置），
  /// 由显式的"清理失效记录"操作处理。
  Future<void> _syncVolumeToIndex(
    VolumeRef volume,
    List<ScannedFile> files,
  ) async {
    final int localId = await _repo.upsert(
      volumeId: volume.volumeId,
      name: volume.name,
      rootPath: volume.rootPath,
      note: volume.meta.note,
    );

    // 已有记录：relPath → photoId
    final List<PhotoRow> existingRows = await (_db.select(_db.photos)
          ..where(($PhotosTable t) => t.volumeId.equals(localId)))
        .get();
    final Map<String, int> byRelPath = <String, int>{};
    for (final PhotoRow r in existingRows) {
      if (r.relPath != null) byRelPath[r.relPath!] = r.id;
    }

    final DateTime now = DateTime.now();
    await _db.batch((Batch b) {
      for (final ScannedFile f in files) {
        final String absPath = f.absPath;
        final int? existingId = byRelPath[f.relPath];
        if (existingId != null) {
          b.update(
            _db.photos,
            PhotosCompanion(
              mediaRefValue: Value(absPath),
              mediaRefType: Value(MediaRefType.path.value),
              volumeId: Value(localId),
              relPath: Value(f.relPath),
              updatedAt: Value(now),
            ),
            where: ($PhotosTable t) => t.id.equals(existingId),
          );
        } else {
          b.insert(
            _db.photos,
            PhotosCompanion.insert(
              mediaRefValue: absPath,
              mediaRefType: MediaRefType.path.value,
              mediaType: Value(f.kind),
              volumeId: Value(localId),
              relPath: Value(f.relPath),
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
      }
    });
  }

  Future<DateTime?> _lastModified(String path) async {
    try {
      return await File(path).lastModified();
    } catch (_) {
      return null;
    }
  }
}
