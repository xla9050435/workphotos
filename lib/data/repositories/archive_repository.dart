import 'package:drift/drift.dart';

import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/volumes.dart';

/// 卷宗索引仓储（多卷宗档案馆模型，v6）。
///
/// ## 重要：这里是缓存，不是真相
///
/// 真相在磁盘上每个卷根的 `<卷根>/.workphotos/library.json`。
/// 本仓储只维护"秒开用的索引"，任何时候都可以清空并按磁盘重建。
/// 因此这里的写入失败**不应**被当成数据丢失来处理，只需提示重扫。
class ArchiveRepository {
  final AppDatabase _db;

  ArchiveRepository(this._db);

  /// 列出全部卷，按最后访问时间倒序（最近用过的排前面）。
  Future<List<VolumeRow>> listAll() =>
      (_db.select(_db.volumes)
            ..orderBy(<OrderClauseGenerator<$VolumesTable>>[
              ($VolumesTable t) => OrderingTerm(
                    expression: t.lastSeenAt,
                    mode: OrderingMode.desc,
                  ),
            ]))
          .get();

  /// 按卷的永久身份查（可能有多条：用户把同一卷目录复制了一份）。
  Future<List<VolumeRow>> findByVolumeId(String volumeId) =>
      (_db.select(_db.volumes)
            ..where(($VolumesTable t) => t.volumeId.equals(volumeId)))
          .get();

  /// 按本地 id 查。
  Future<VolumeRow?> findById(int id) => (_db.select(_db.volumes)
        ..where(($VolumesTable t) => t.id.equals(id)))
          .getSingleOrNull();

  /// 按根路径查（用于"这个文件夹是不是已经入藏过了"）。
  ///
  /// Windows 路径大小写不敏感，这里用 `COLLATE NOCASE` 比较，
  /// 避免 `D:\A` 与 `d:\a` 被当成两个卷。
  Future<VolumeRow?> findByRootPath(String rootPath) async {
    final List<VolumeRow> rows = await (_db.select(_db.volumes)
          ..where(($VolumesTable t) =>
              t.rootPath.lower().equals(rootPath.toLowerCase())))
        .get();
    if (rows.isEmpty) return null;
    // 再按忽略大小写精确过滤一次，避免 collate 组合查询的边界问题。
    final String target = rootPath.toLowerCase();
    for (final VolumeRow r in rows) {
      if (r.rootPath.toLowerCase() == target) return r;
    }
    return rows.first;
  }

  /// 新增或更新一个卷（以 volumeId 为业务键）。
  ///
  /// 返回本地 id。已存在则更新路径/名称/备注并刷新 lastSeenAt。
  Future<int> upsert({
    required String volumeId,
    required String name,
    required String rootPath,
    String? note,
    int status = VolumeStatus.ok,
  }) async {
    final List<VolumeRow> existing = await findByVolumeId(volumeId);
    final DateTime now = DateTime.now();

    // 同 volumeId 且同路径 → 更新；同 volumeId 不同路径 → 视为"卷移动了"或副本，
    // 这里更新第一条并保留其余（副本由 UI 另行提示，不在这里合并）。
    for (final VolumeRow r in existing) {
      if (r.rootPath.toLowerCase() == rootPath.toLowerCase()) {
        await (_db.update(_db.volumes)..where(($VolumesTable t) => t.id.equals(r.id)))
            .write(VolumesCompanion(
          name: Value(name),
          note: Value(note),
          status: Value(status),
          lastSeenAt: Value(now),
        ));
        return r.id;
      }
    }

    if (existing.isNotEmpty) {
      // 同一卷换了位置：更新主记录（这是"重新定位"的正常路径）。
      final VolumeRow first = existing.first;
      await (_db.update(_db.volumes)..where(($VolumesTable t) => t.id.equals(first.id)))
          .write(VolumesCompanion(
        name: Value(name),
        rootPath: Value(rootPath),
        note: Value(note),
        status: Value(status),
        lastSeenAt: Value(now),
      ));
      return first.id;
    }

    return _db.into(_db.volumes).insert(VolumesCompanion.insert(
          volumeId: volumeId,
          name: name,
          rootPath: rootPath,
          note: Value(note),
          status: Value(status),
          lastSeenAt: now,
          createdAt: now,
        ));
  }

  /// 只更新状态（离线 / 失联 / 只读）。
  ///
  /// 状态变化不刷新 lastSeenAt —— 那个字段记录的是"最后一次成功访问"。
  Future<void> setStatus(int id, int status) async {
    await (_db.update(_db.volumes)..where(($VolumesTable t) => t.id.equals(id)))
        .write(VolumesCompanion(status: Value(status)));
  }

  /// 刷新 lastSeenAt（成功访问一次卷后调用）。
  Future<void> touch(int id) async {
    await (_db.update(_db.volumes)..where(($VolumesTable t) => t.id.equals(id)))
        .write(VolumesCompanion(lastSeenAt: Value(DateTime.now())));
  }

  /// 从索引中移除一个卷。
  ///
  /// **绝不删除磁盘文件**。同时把该卷下的照片索引标为"未入藏"
  /// （volumeId 置 null），照片记录本身保留 —— 用户可能只是暂时不想看到这个卷。
  Future<void> removeFromIndex(int id) async {
    await _db.transaction(() async {
      await (_db.update(_db.photos)
            ..where(($PhotosTable t) => t.volumeId.equals(id)))
          .write(const PhotosCompanion(volumeId: Value(null)));
      await (_db.delete(_db.volumes)..where(($VolumesTable t) => t.id.equals(id)))
          .go();
    });
  }

  /// 统计某卷的照片数量。
  Future<int> countPhotos(int volumeId) async {
    final Expression<int> c = _db.photos.id.count();
    final TypedResult row = await (_db.selectOnly(_db.photos)
          ..addColumns(<Expression<Object>>[c])
          ..where(_db.photos.volumeId.equals(volumeId)))
        .getSingle();
    return row.read(c) ?? 0;
  }

  /// 各卷的照片数量（一次查询拿全部，避免馆藏页 N+1）。
  Future<Map<int, int>> countPhotosByVolume() async {
    final Expression<int> c = _db.photos.id.count();
    final List<TypedResult> rows = await (_db.selectOnly(_db.photos)
          ..addColumns(<Expression<Object>>[c, _db.photos.volumeId])
          ..where(_db.photos.volumeId.isNotNull())
          ..groupBy(<Expression<Object>>[_db.photos.volumeId]))
        .get();
    final Map<int, int> out = <int, int>{};
    for (final TypedResult r in rows) {
      final int? vid = r.read(_db.photos.volumeId);
      if (vid == null) continue;
      out[vid] = r.read(c) ?? 0;
    }
    return out;
  }

  /// 未入藏的照片数量（历史引用式数据，或用户手动移出卷的照片）。
  Future<int> countUnarchived() async {
    final Expression<int> c = _db.photos.id.count();
    final TypedResult row = await (_db.selectOnly(_db.photos)
          ..addColumns(<Expression<Object>>[c])
          ..where(_db.photos.volumeId.isNull()))
        .getSingle();
    return row.read(c) ?? 0;
  }
}
