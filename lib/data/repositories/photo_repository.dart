import 'package:drift/drift.dart';
import 'package:photo_manager/photo_manager.dart' as pm;

import 'package:work_photos/core/utils/media_ref.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/models/import_item.dart';
import 'package:work_photos/data/models/media_type.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/data/models/used_status.dart';

/// 删除前的照片快照，用于「撤销删除」。
///
/// 只保存恢复所需的最小信息：
/// - [row]：photos 表原始行（**含原 id**）。恢复后 id 必须保持不变，否则
///   photo_category 的关联、以及用户心智里的「就是那张照片」都会指向一个
///   不存在的 id；
/// - [categoryIds]：删除前所属的分类 id 列表。删除时 [PhotoDao.deleteByIds]
///   会把关联行一并清掉，不单独存下来就恢复不了归属。
///
/// 只在「仅删除导入数据」模式下生成：该模式只移除本软件的引用记录、设备
/// 原图仍在，记录可以完整重建；「删除文件」模式下设备原图已被永久删除，
/// 恢复半条记录没有意义，因此不提供撤销。
class DeletedPhotoSnapshot {
  /// photos 表原始行（含 id / 时间戳 / 已用状态 / 备注等全部字段）。
  final PhotoRow row;

  /// 删除前归属的分类 id 列表（可为空）。
  final List<int> categoryIds;

  const DeletedPhotoSnapshot({required this.row, required this.categoryIds});
}

/// 照片业务仓储层。
///
/// 承接 UI 与数据库之间的编排：引用式导入、分类关联、已用状态标记，
/// 以及对照片数据的流式观察。
class PhotoRepository {
  final AppDatabase _db;

  /// 构造时注入 [AppDatabase]（来自 [appDatabaseProvider]）。
  PhotoRepository(this._db);

  /// 引用式批量导入，**返回成功插入的照片 id 列表**。
  ///
  /// 为什么加这个「返回 ids」的版本，而不是直接改 [importFromAlbum] 原签名：
  /// 原方法返回 `int`（导入条数），被多处调用（相册导入确认、快速导入等）；
  /// 改签名会波及所有调用点。新增一个独立方法、让原方法委托它取 length，
  /// 既满足「导入后立即拿到 photo id 去分配分类」的新需求，又保证现有
  /// 调用点零改动、行为不变。
  Future<List<int>> importFromAlbumIds(List<ImportItem> items,
      {String? album}) async {
    if (items.isEmpty) return <int>[];
    // 整体放进一个事务：几千张照片逐条 insert 时若每条各自提交，
    // 每次都触发一次 fsync（慢一个数量级），且中途失败会留下半批数据。
    // 同时先查一遍已存在的 mediaRef，跳过重复导入（同一张照片导入两次
    // 不应产生两条记录）。
    return _db.transaction<List<int>>(() async {
      final Set<String> existing = await _db.photoDao.existingRefValues(
        <String>[for (final ImportItem it in items) it.ref.value],
      );
      final List<int> ids = <int>[];
      final DateTime now = DateTime.now();
      for (final ImportItem item in items) {
        final MediaRef ref = item.ref;
        if (existing.contains(ref.value)) continue; // 已导入过，跳过
        final int id = await _db.photoDao.insert(
          PhotosCompanion.insert(
            mediaRefValue: ref.value,
            mediaRefType: ref.type.value,
            usedStatus: const Value(0),
            sourceAlbum: Value(album),
            mediaType: Value(item.mediaType.value),
            durationMs: Value(item.durationMs),
            width: Value(item.width),
            height: Value(item.height),
            // 拍摄时间（AssetEntity.createDateTime）；null 时查询走
            // COALESCE(shot_at, created_at) 兜底。
            shotAt: Value(item.shotAt),
            createdAt: now,
            updatedAt: now,
          ),
        );
        if (id > 0) {
          ids.add(id);
          existing.add(ref.value); // 同一批内的重复项也只插入一次
        }
      }
      return ids;
    });
  }

  /// 引用式批量导入（返回条数）。委托 [importFromAlbumIds]，保持原签名不变。
  Future<int> importFromAlbum(List<ImportItem> items, {String? album}) async =>
      (await importFromAlbumIds(items, album: album)).length;

  /// 将照片归入某分类（重复忽略）。
  Future<void> assignCategory(int photoId, int categoryId) async {
    await _db.photoCategoryDao.assign(photoId, categoryId);
  }

  /// 批量归入多个分类（笛卡尔积，幂等）。
  ///
  /// 导入后统一分配分类时用：N 张照片 × M 个分类若各自独立 `await`，
  /// 会产生 N×M 次独立提交（每次都 fsync），导入几百张会明显卡顿。
  Future<void> assignMultiple(List<int> photoIds, List<int> categoryIds) {
    if (photoIds.isEmpty || categoryIds.isEmpty) return Future<void>.value();
    return _db.transaction(() async {
      for (final int pid in photoIds) {
        for (final int cid in categoryIds) {
          await _db.photoCategoryDao.assign(pid, cid);
        }
      }
    });
  }

  /// 将照片移出某分类。
  Future<void> unassignCategory(int photoId, int categoryId) =>
      _db.photoCategoryDao.unassign(photoId, categoryId);

  /// 标记照片为已用 / 未用。
  Future<void> markUsed(int photoId, bool used) =>
      _db.photoDao.markUsed(photoId, used);

  /// 批量标记已用 / 未用（单条 UPDATE，只触发一次变更通知）。
  Future<int> markUsedMany(List<int> photoIds, bool used) =>
      _db.photoDao.markUsedMany(photoIds, used);

  /// 更新照片备注（纯文本，可空）。
  Future<void> updateNote(int photoId, String? note) =>
      _db.photoDao.updateNote(photoId, note);

  /// 删除已导入的照片（「相册」多选删除入口）。
  ///
  /// - [photos]：待删除的照片领域模型（携带各自的 [MediaRef]）。
  /// - [deleteFiles]：true 时同时删除设备相册中的原始文件
  ///   （仅对 uri 类型引用生效，调用 [pm.PhotoManager.editor.deleteWithIds]）；
  ///   false 时仅删除本应用的引用数据，设备原图保留。
  /// 返回删除结果统计：引用数据删除数 / 设备文件删除成功数 / 失败数。
  ///
  /// ## 设备文件删除失败时**不删**对应记录
  ///
  /// 旧实现无条件把所有 id 从库里删掉，只是把失败数写进提示里。问题是：
  /// 用户选的是「删除文件」，文件其实还在设备相册里，记录却没了——照片
  /// 从此在软件里消失、文件还占着空间，而且没有办法重试（记录已不存在）。
  /// 现在按 [pm.PhotoManager.editor.deleteWithIds] 的返回值精确匹配：
  /// 只有设备文件确实删掉的（以及本来就没有设备文件引用的）才移除记录，
  /// 失败的留在库里，用户可以再删一次。
  ///
  /// 平台调用本身也可能抛异常（权限被撤、相册服务异常）。这里兜住异常并
  /// 当作「全部失败」，避免删到一半既报错又留下不一致状态。
  Future<({int dbDeleted, int deviceDeleted, int deviceFailed})> deletePhotos(
    List<Photo> photos, {
    required bool deleteFiles,
  }) async {
    int deviceDeleted = 0;
    int deviceFailed = 0;

    // 可安全移除记录的 id：没有设备文件引用的（path 类型）恒可移除。
    final Set<int> removable = <int>{
      for (final Photo p in photos)
        if (p.id != null && !p.mediaRef.isUri) p.id!,
    };

    if (deleteFiles) {
      // uri 类型引用的 value 即 AssetEntity.id，可直接交给 photo_manager 删除。
      final Map<String, int> deviceIdToPhotoId = <String, int>{
        for (final Photo p in photos)
          if (p.id != null && p.mediaRef.isUri) p.mediaRef.value: p.id!,
      };
      final List<String> deviceIds = deviceIdToPhotoId.keys.toList();
      if (deviceIds.isNotEmpty) {
        List<String> ok = const <String>[];
        try {
          ok = await pm.PhotoManager.editor.deleteWithIds(deviceIds);
        } catch (_) {
          // 平台异常：全部记为失败，记录一律保留（见方法注释）。
          ok = const <String>[];
        }
        final Set<String> okSet = ok.toSet();
        deviceDeleted = okSet.length;
        deviceFailed = deviceIds.length - okSet.length;
        for (final MapEntry<String, int> e in deviceIdToPhotoId.entries) {
          if (okSet.contains(e.key)) removable.add(e.value);
        }
      }
    } else {
      // 仅删数据：所有有 id 的记录都移除，设备原图保留。
      for (final Photo p in photos) {
        if (p.id != null) removable.add(p.id!);
      }
    }

    final List<int> ids = removable.toList();
    final int dbDeleted =
        ids.isEmpty ? 0 : await _db.photoDao.deleteByIds(ids);
    return (
      dbDeleted: dbDeleted,
      deviceDeleted: deviceDeleted,
      deviceFailed: deviceFailed,
    );
  }

  /// 查询某照片当前归属的分类 id 列表。
  Future<List<int>> categoriesOfPhoto(int photoId) =>
      _db.photoCategoryDao.byPhoto(photoId);

  /// 删除前抓取快照（「仅删数据」模式的撤销用）。
  ///
  /// **必须在 [deletePhotos] 之前调用**：删除会把 photos 行与 photo_category
  /// 关联一起清掉，之后 `byId` / `byPhoto` 都只能拿到空结果。
  ///
  /// 跳过 id 为空（未入库）与库里已不存在的项：这类照片没有可恢复的内容。
  Future<List<DeletedPhotoSnapshot>> snapshotForUndo(
      List<Photo> photos) async {
    final List<int> ids = <int>[
      for (final Photo p in photos)
        if (p.id != null) p.id!,
    ];
    if (ids.isEmpty) return <DeletedPhotoSnapshot>[];

    // 两条批量查询搞定（原本是 2N 条：每张照片各查一次行、一次分类）。
    // 选中 500 张时是 1000 次数据库往返，全部发生在用户点了「删除」之后、
    // 删除真正开始之前——表现为确认框关掉后界面卡住一两秒。
    final List<PhotoRow> rows = await _db.photoDao.byIds(ids);
    final Map<int, List<int>> catsByPhoto =
        await _db.photoCategoryDao.byPhotoIds(ids);

    // 按传入顺序输出，保证撤销后恢复的先后与删除前一致（同一时刻删除的
    // 一批照片，恢复时的 id 顺序不影响展示，但顺序稳定便于排查）。
    final Map<int, PhotoRow> byId = <int, PhotoRow>{
      for (final PhotoRow r in rows) r.id: r,
    };
    final List<DeletedPhotoSnapshot> out = <DeletedPhotoSnapshot>[];
    final Set<int> seen = <int>{};
    for (final int id in ids) {
      if (!seen.add(id)) continue; // 同一张照片被传了两次：只取一份
      final PhotoRow? row = byId[id];
      if (row == null) continue;
      out.add(DeletedPhotoSnapshot(
        row: row,
        categoryIds: catsByPhoto[id] ?? const <int>[],
      ));
    }
    return out;
  }

  /// 按快照恢复被删的照片（撤销删除）。
  ///
  /// 幂等：照片行用 [InsertMode.insertOrReplace] 写回，连点两次「撤销」不会
  /// 因主键冲突失败（第二次就是同一行的覆盖写）；分类关联走
  /// [PhotoCategoryDao.assign] 的 `INSERT OR IGNORE`，重复补同样幂等。
  ///
  /// 整体一个事务：避免出现「照片行已写回、分类关联中途失败」的半恢复状态
  /// （用户会看到照片回来了但分类全丢了），也把 N 次写的提交合并成一次。
  ///
  /// 关于 [PhotoRow.toCompanion] 的参数名与语义（重要，别照抄成
  /// `includePrimaryKey`）：drift 生成的是 `toCompanion(bool nullToAbsent)`。
  /// - 主键 id **无论传什么都会带上**（生成代码里恒为 `id: Value(id)`），
  ///   所以恢复出来的行一定保持原 id；
  /// - 传 `false`：可空列显式写成 `Value(null)`，即**按删除前的原值 1:1
  ///   写回**（这正是恢复要的）；传 `true` 则会把 null 列写成
  ///   `Value.absent()`，让列落到表默认值。
  Future<void> restoreFromSnapshot(List<DeletedPhotoSnapshot> snapshots) {
    if (snapshots.isEmpty) return Future<void>.value();
    return _db.transaction(() async {
      for (final DeletedPhotoSnapshot s in snapshots) {
        await _db.into(_db.photos).insert(
              s.row.toCompanion(false),
              mode: InsertMode.insertOrReplace,
            );
        for (final int cid in s.categoryIds) {
          await _db.photoCategoryDao.assign(s.row.id, cid);
        }
      }
    });
  }

  /// 查询某照片当前归属的分类详情列表（含名称）。
  ///
  /// 供详情页展示「所属分类」使用。返回空列表表示未归入任何分类。
  Future<List<({int id, String name})>> categoriesOfPhotoWithNames(
      int photoId) async {
    final List<int> ids = await _db.photoCategoryDao.byPhoto(photoId);
    if (ids.isEmpty) return <({int id, String name})>[];
    final List<CategoryRow> rows = await _db.categoryDao.getAll();
    final Map<int, String> nameOf = <int, String>{
      for (final CategoryRow r in rows) r.id: r.name,
    };
    return <({int id, String name})>[
      for (final int id in ids)
        (id: id, name: nameOf[id] ?? '未知'),
    ];
  }

  /// 按 id 取单张照片（不存在返回 null）。供详情页 [PhotoDetailPage] 使用。
  Future<Photo?> futureById(int id) async {
    final PhotoRow? row = await _db.photoDao.byId(id);
    return row == null ? null : _toPhoto(row);
  }

  /// 流式观察照片列表，支持按分类 / 已用状态 / 日期 / 星期几过滤。
  ///
  /// 排序与日期语义均以「展示时间」为准（拍摄时间优先，缺失回退导入
  /// 时间，即 [Photo.displayTime] 与 SQL 侧 COALESCE 同义）：
  /// - [date]：取 [Photo.displayTime] 的同天（忽略时分秒）；
  /// - [weekday]：取 [Photo.displayTime.weekday]（1=周一 … 7=周日）相等。
  /// - [onlyUncategorized]：仅「未归入任何分类」的照片，与 [categoryId]
  ///   互斥（由 [PhotoFilter] 的组合规则保证），过滤在 SQL 侧完成，
  ///   这样与已用状态 / 分页 / 排序同一条语句生效。
  Stream<List<Photo>> watchByFilter({
    int? categoryId,
    UsedStatus? status,
    DateTime? date,
    int? weekday,
    bool onlyUncategorized = false,
    int? volumeId,
  }) {
    final int? usedValue = status?.value;
    return _db.photoDao
        .watchByFilter(
          categoryId: categoryId,
          usedStatus: usedValue,
          onlyUncategorized: onlyUncategorized,
          volumeId: volumeId,
        )
        .map((List<PhotoRow> rows) {
      List<Photo> list = rows.map(_toPhoto).toList();
      if (date != null) {
        list = list
            .where((Photo p) => _isSameDay(p.displayTime, date))
            .toList();
      }
      if (weekday != null) {
        list = list
            .where((Photo p) => p.displayTime.weekday == weekday)
            .toList();
      }
      return list;
    });
  }

  /// 全局搜索（R9）：关键词（名称/备注/来源相册/分类名）+ 分类 + 日期范围。
  ///
  /// 关键词除匹配照片自身文本字段外，还匹配**分类名**（命中分类的照片
  /// 全部纳入结果）；分类名匹配在 Dart 侧完成（分类总量小，无需 SQL），
  /// 照片文本匹配与日期过滤由 DAO 在 SQL 侧完成。
  Future<List<Photo>> search({
    String? keyword,
    int? categoryId,
    DateTime? dateFrom,
    DateTime? dateTo,
  }) async {
    final String? kw = (keyword == null || keyword.trim().isEmpty)
        ? null
        : keyword.trim();
    List<int> nameMatched = const <int>[];
    if (kw != null) {
      final List<CategoryRow> cats = await _db.categoryDao.getAll();
      final String lower = kw.toLowerCase();
      nameMatched = <int>[
        for (final CategoryRow c in cats)
          if (c.name.toLowerCase().contains(lower)) c.id,
      ];
    }
    final List<PhotoRow> rows = await _db.photoDao.search(
      keyword: kw,
      nameMatchedCategoryIds: nameMatched,
      categoryId: categoryId,
      dateFrom: dateFrom,
      dateTo: dateTo,
    );
    return rows.map(_toPhoto).toList();
  }

  /// 两个时间戳是否同年月日（忽略时分秒）。
  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 数据库行 → 领域模型。
  Photo _toPhoto(PhotoRow row) {
    return Photo(
      id: row.id,
      mediaRef: MediaRef.from(row.mediaRefValue, row.mediaRefType),
      title: row.title,
      usedStatus: UsedStatusX.fromValue(row.usedStatus),
      sourceAlbum: row.sourceAlbum,
      note: row.note,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      mediaType: MediaType.fromValue(row.mediaType),
      durationMs: row.durationMs,
      width: row.width,
      height: row.height,
      shotAt: row.shotAt,
    );
  }
}
