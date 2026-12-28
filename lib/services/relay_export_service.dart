import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:work_photos/core/archive/archive_schema.dart';
import 'package:work_photos/core/archive/atomic_io.dart';
import 'package:work_photos/core/archive/quick_hash.dart';
import 'package:work_photos/core/archive/relay_package.dart';
import 'package:work_photos/core/archive/volume_meta.dart';
import 'package:work_photos/core/utils/media_ref.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/photos.dart';

/// 交接包导出统计。
class RelayExportResult {
  final File file;

  /// 实际写入包的条数。
  final int exported;

  /// 因取不到原图（如仍在云端、权限被收回）而跳过的条数。
  final int skipped;

  /// 跳过的照片 id（供 UI 列出原因）。
  final List<int> skippedIds;

  const RelayExportResult({
    required this.file,
    required this.exported,
    required this.skipped,
    this.skippedIds = const <int>[],
  });

  /// 交接包体积（字节）。UI 上展示"只有几百 KB"，让用户理解这个小包
  /// 可以随手发，而照片本身才需要走重传输通道。
  Future<int> sizeBytes() async => await file.exists() ? file.length() : 0;
}

/// 交接包导出（手机端）。
///
/// ## 为什么只打元数据，不打包照片
///
/// 照片字节体积大但完全通用——任何工具（LocalSend / 虾传 / USB）都能传；
/// 而"这张属哪个项目、是否已交付、备注"只有本软件认识。
/// 把两者分开：照片交给用户的现成工具，元数据用这个小包带走。
///
/// 包内不含照片，512 张约 150–300 KB，可以直接走即时通讯发送
/// （不是图片，不会触发压缩）。
class RelayExportService {
  final AppDatabase _db;

  RelayExportService(this._db);

  /// 导出交接包。
  ///
  /// [photoIds] 为 null 时导出**全部尚未导出**的照片（`relayState != 1`）。
  /// [onProgress] 报告 quickHash 计算进度（每张约 20ms）。
  Future<RelayExportResult> export({
    List<int>? photoIds,
    String deviceName = '手机',
    void Function(int done, int total)? onProgress,
    bool Function()? shouldCancel,
  }) async {
    final List<PhotoRow> photos = await _selectPhotos(photoIds);

    // 分类树一次性读入，构建 id → 路径 key 映射与 id → 行 的映射。
    final List<CategoryRow> allCats = await _db.categoryDao.getAll();
    final Map<int, String> catPathById = _buildCategoryPaths(allCats);
    final Map<String, CategoryRow> catRowByPath = <String, CategoryRow>{};
    for (final CategoryRow r in allCats) {
      final String? path = catPathById[r.id];
      if (path != null && path.isNotEmpty) catRowByPath[path] = r;
    }

    final Map<int, List<String>> catsByPhoto = await _linksByPhoto(catPathById);

    final List<RelayItem> items = <RelayItem>[];
    final List<int> skipped = <int>[];
    final Set<String> usedCategoryKeys = <String>{};
    int done = 0;

    for (final PhotoRow row in photos) {
      if (shouldCancel?.call() == true) break;
      done++;

      final MediaRef ref =
          MediaRef.from(row.mediaRefValue, row.mediaRefType);
      final File? file = await ref.resolveFile();
      if (file == null) {
        // 取不到原图（云端未下载 / 权限被收回 / 文件已删）→ 跳过但如实计数。
        skipped.add(row.id);
        onProgress?.call(done, photos.length);
        continue;
      }

      final String? qh = await QuickHash.ofFile(file);
      if (qh == null) {
        skipped.add(row.id);
        onProgress?.call(done, photos.length);
        continue;
      }

      final int size = await _safeLength(file);
      if (size <= 0) {
        skipped.add(row.id);
        onProgress?.call(done, photos.length);
        continue;
      }

      final List<String> cats = (catsByPhoto[row.id] ?? const <String>[])
          .map(CategoryKey.normalize)
          .where((String s) => s.isNotEmpty)
          .toList();

      // 快照自包含：分类本身 + 全部祖先层（否则脱离 App 看不出层级）。
      for (final String c in cats) {
        usedCategoryKeys.add(c);
        usedCategoryKeys.addAll(CategoryKey.ancestorsOf(c));
      }

      items.add(RelayItem(
        quickHash: qh,
        fileName: p.basename(file.path),
        size: size,
        kind: row.mediaType,
        shotAt: row.shotAt ?? row.createdAt,
        width: row.width,
        height: row.height,
        durationMs: row.durationMs,
        categories: cats,
        used: row.usedStatus == 1,
        note: row.note,
        title: row.title,
        sourceAlbum: row.sourceAlbum,
        phoneAssetId: row.mediaRefValue,
      ));
      onProgress?.call(done, photos.length);
    }

    final List<CategoryNode> snapshot = <CategoryNode>[];
    for (final String key in usedCategoryKeys) {
      final CategoryRow? r = catRowByPath[key];
      if (r == null) continue;
      snapshot.add(CategoryNode(
        key: key,
        parent: CategoryKey.parentOf(key),
        colorHex: r.colorHex,
        iconName: r.iconName,
        sortOrder: r.sortOrder,
      ));
    }
    snapshot.sort((CategoryNode a, CategoryNode b) => a.key.compareTo(b.key));

    final RelayPackage pkg = RelayPackage(
      exportedAt: ArchiveTime.now(),
      deviceName: deviceName,
      categories: snapshot,
      items: items,
    );

    final Directory dir = await _outputDir();
    final String stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .substring(0, 19);
    File target = File(
        p.join(dir.path, '交接包_$stamp${ArchiveSchema.relayExtension}'));
    int seq = 1;
    while (await target.exists()) {
      target = File(p.join(
          dir.path, '交接包_${stamp}_$seq${ArchiveSchema.relayExtension}'));
      seq++;
    }
    await AtomicJson.write(target, pkg.toJson());

    // 只把**真正进了包**的照片标记为已导出；跳过的保持未导出，便于重试。
    final Set<int> exportedIds = <int>{};
    for (final RelayItem it in items) {
      for (final PhotoRow r in photos) {
        if (r.mediaRefValue == it.phoneAssetId) {
          exportedIds.add(r.id);
          break;
        }
      }
    }
    await _markExported(exportedIds.toList());

    return RelayExportResult(
      file: target,
      exported: items.length,
      skipped: skipped.length,
      skippedIds: skipped,
    );
  }

  Future<Directory> _outputDir() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory(p.join(docs.path, 'work_photos_relay'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<List<PhotoRow>> _selectPhotos(List<int>? ids) async {
    if (ids != null && ids.isNotEmpty) {
      return (_db.select(_db.photos)
            ..where(($PhotosTable t) => t.id.isIn(ids)))
          .get();
    }
    return (_db.select(_db.photos)
          ..where(($PhotosTable t) => t.relayState.equals(RelayState.none))
          ..orderBy(<OrderClauseGenerator<$PhotosTable>>[
            ($PhotosTable t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
          ]))
        .get();
  }

  Future<void> _markExported(List<int> ids) async {
    if (ids.isEmpty) return;
    await (_db.update(_db.photos)
          ..where(($PhotosTable t) => t.id.isIn(ids)))
        .write(const PhotosCompanion(relayState: Value(RelayState.exported)));
  }

  Future<int> _safeLength(File f) async {
    try {
      return await f.length();
    } catch (_) {
      return 0;
    }
  }

  /// 分类 id → 路径 key。含环检测：脏的 parentId 不应让整次导出死循环。
  Map<int, String> _buildCategoryPaths(List<CategoryRow> rows) {
    final Map<int, CategoryRow> byId = <int, CategoryRow>{
      for (final CategoryRow r in rows) r.id: r,
    };
    final Map<int, String> cache = <int, String>{};

    String resolve(int id, Set<int> visiting) {
      final String? hit = cache[id];
      if (hit != null) return hit;
      if (visiting.contains(id)) return '';
      final CategoryRow? r = byId[id];
      if (r == null) return '';
      visiting.add(id);
      final String self = CategoryKey.sanitizeSegment(r.name);
      final int? pid = r.parentId;
      String path = self;
      if (pid != null) {
        final String parent = resolve(pid, visiting);
        if (parent.isNotEmpty) path = '$parent/$self';
      }
      visiting.remove(id);
      cache[id] = path;
      return path;
    }

    for (final CategoryRow r in rows) {
      resolve(r.id, <int>{});
    }
    return cache;
  }

  /// photoId → 分类路径 key 列表（多对多）。
  Future<Map<int, List<String>>> _linksByPhoto(
    Map<int, String> catPathById,
  ) async {
    final List<PhotoCategoryRow> links = await _db.photoCategoryDao.all();
    final Map<int, List<String>> out = <int, List<String>>{};
    for (final PhotoCategoryRow l in links) {
      final String? path = catPathById[l.categoryId];
      if (path == null || path.isEmpty) continue;
      out.putIfAbsent(l.photoId, () => <String>[]).add(path);
    }
    return out;
  }
}
