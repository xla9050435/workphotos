import 'package:drift/drift.dart';

import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/photo_category.dart';

part 'photo_category_dao.g.dart';

/// 照片-分类多对多关联数据访问对象（DAO）。
///
/// 设计决策 D1：一张照片可归属多个分类。
@DriftAccessor(tables: [PhotoCategory])
class PhotoCategoryDao extends DatabaseAccessor<AppDatabase>
    with _$PhotoCategoryDaoMixin {
  /// 构造时绑定所属数据库。
  PhotoCategoryDao(super.db);

  /// 全量关联（T4.3 备份导出用）。
  Future<List<PhotoCategoryRow>> all() => select(photoCategory).get();

  /// 建立关联（重复忽略）。
  ///
  /// 使用 [InsertMode.insertOrIgnore]，当 (photoId, categoryId) 命中联合主键
  /// 冲突时静默忽略，实现"重复忽略"。
  /// 归入分类（已存在则忽略）。返回本次**真正插入**的行数：0 表示该关联本就存在。
  ///
  /// 不能用 `insert(...)` 的返回值判断：drift 的 runInsert 返回
  /// `last_insert_rowid()`，而 `INSERT OR IGNORE` 被忽略时该值**不会归零**，
  /// 仍是同一条连接上上一次成功插入的 rowid（恒 > 0），会把"已存在"误判成
  /// "新增"。`changes()` 才是本次语句实际影响的行数（忽略=0，插入=1）。
  Future<int> assign(int photoId, int categoryId) async {
    await into(photoCategory).insert(
      PhotoCategoryCompanion.insert(
        photoId: photoId,
        categoryId: categoryId,
        assignedAt: DateTime.now(),
      ),
      mode: InsertMode.insertOrIgnore,
    );
    final QueryRow row =
        await customSelect('SELECT changes() AS c').getSingle();
    return row.read<int>('c');
  }

  /// 解除一条关联。
  Future<void> unassign(int photoId, int categoryId) =>
      (delete(photoCategory)
            ..where((pc) =>
                pc.photoId.equals(photoId) &
                pc.categoryId.equals(categoryId)))
          .go();

  /// 按照片查询其所属分类 id 列表。
  Future<List<int>> byPhoto(int photoId) =>
      (select(photoCategory)..where((pc) => pc.photoId.equals(photoId)))
          .map((row) => row.categoryId)
          .get();

  /// 批量查询多张照片各自的分类 id（`photo_id → [category_id...]`）。
  ///
  /// 供删除撤销的快照使用：原本对每张照片各查一次，选中 300 张就是 300 条
  /// 独立查询、300 次往返。这里压成一条 `IN (...)`（每批 500 以避开 SQLite
  /// 的绑定变量上限），结果按照片分组返回；没有分类的照片不会出现在 map 里
  /// （调用方用 `?? const []` 处理即可）。
  Future<Map<int, List<int>>> byPhotoIds(List<int> photoIds) async {
    final Map<int, List<int>> out = <int, List<int>>{};
    if (photoIds.isEmpty) return out;
    final List<int> ids = photoIds.toSet().toList();
    const int chunkSize = 500;
    for (int i = 0; i < ids.length; i += chunkSize) {
      final int end =
          (i + chunkSize) > ids.length ? ids.length : i + chunkSize;
      final List<PhotoCategoryRow> rows = await (select(photoCategory)
            ..where((pc) => pc.photoId.isIn(ids.sublist(i, end))))
          .get();
      for (final PhotoCategoryRow row in rows) {
        (out[row.photoId] ??= <int>[]).add(row.categoryId);
      }
    }
    return out;
  }

  /// 按分类查询其下照片 id 列表。
  Future<List<int>> byCategory(int categoryId) =>
      (select(photoCategory)..where((pc) => pc.categoryId.equals(categoryId)))
          .map((row) => row.photoId)
          .get();

  /// 删除某分类的全部关联（删除分类前调用）。
  Future<int> deleteByCategory(int categoryId) =>
      (delete(photoCategory)..where((pc) => pc.categoryId.equals(categoryId)))
          .go();

  /// 删除某照片的全部关联（删除照片前调用）。
  Future<int> deleteByPhoto(int photoId) =>
      (delete(photoCategory)..where((pc) => pc.photoId.equals(photoId))).go();
}
