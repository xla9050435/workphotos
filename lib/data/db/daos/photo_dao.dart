import 'package:drift/drift.dart';

import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/photos.dart';
import 'package:work_photos/data/db/tables/photo_category.dart';

part 'photo_dao.g.dart';

/// 排序 / 日期筛选取用的「展示时间」表达式：优先拍摄时间（shot_at），
/// 缺失时回退导入时间（created_at）。
///
/// 必须用 COALESCE 而不是直接按 shot_at 排：老数据 shot_at 为 null，
/// 直接排序会让它们全部沉到列表末尾（NULL 在倒序里排最后），
/// 与领域模型 Photo.displayTime 的语义也不一致。
Expression<DateTime> _shotOrCreated(Photos t) =>
    coalesce<DateTime>(<Expression<DateTime>>[t.shotAt, t.createdAt]);

/// 照片数据访问对象（DAO）。
///
/// 负责照片表的复杂查询（按分类 / 已用状态 / 组合过滤）与写操作。
/// 多对多关联通过 join [PhotoCategory] 实现（设计决策 D1）。
@DriftAccessor(tables: [Photos, PhotoCategory])
class PhotoDao extends DatabaseAccessor<AppDatabase>
    with _$PhotoDaoMixin {
  /// 构造时绑定所属数据库。
  PhotoDao(super.db);

  /// 「未归入任何分类」条件：`photos.id NOT IN (SELECT photo_id FROM ...)`。
  ///
  /// 为什么用 NOT IN 子查询，而不是 `LEFT JOIN photo_category + IS NULL`：
  /// - 分类路径（`categoryId != null`）本身已经 `innerJoin` 了 photo_category，
  ///   一张照片属于 N 个分类就产生 N 行；再 LEFT JOIN 一次会把行数乘成 N×M，
  ///   必须 `DISTINCT`/去重才能还原，而 drift 的 joined 查询是
  ///   `row.readTable(photos)` 逐行映射——**重复行会直接变成重复的网格项**
  ///   （用户看到同一张照片出现多次），后续还要在 DAO 外层去重，容易漏；
  /// - 子查询不改变外层结果集的行数（每张照片仍是一行），因此不影响既有的
  ///   `ORDER BY COALESCE(shot_at, created_at) DESC` 与 `limit`，也不需要
  ///   在任何调用点做去重；
  /// - 性能上 NOT IN 与 LEFT JOIN + IS NULL 在本数据量级等价（两表都只有
  ///   索引列参与），但前者语义更直白。
  ///
  /// 流式刷新：子查询是写进**同一个** [GenerationContext] 的
  /// （`_InSelectExpression._writeValues` → `_select.writeInto(context)`，
  /// 而 `writeResultSet` 会把子查询的 FROM 表加进 `context.watchedTables`），
  /// 所以 photo_category 一变，网格流会自动重算——不需要手动 invalidate。
  Expression<bool> _uncategorized() => photos.id.isNotInQuery(
        selectOnly(photoCategory)
          ..addColumns(<Expression<Object>>[photoCategory.photoId]),
      );

  /// 「属于 [categoryId] **及其所有后代分类**」的过滤条件（读时展开）。
  ///
  /// 为什么要含后代：分类树是用户可编辑的多层结构，`CategoryDao.updateParentForIds`
  /// 只改 `categories.parent_id`，**不会**给照片补关联行。如果筛选父分类时只
  /// 精确匹配它自己，那么「把 A 挂到 B 下面」之后，选 B 看不到 A 里的照片——
  /// 这正是用户报的问题。在读取时把子树展开，数据保持原样、不需要迁移，
  /// 用户以后再拖拽调整层级也自动跟着生效。
  ///
  /// 实现要点：
  /// - 递归 CTE 从 [categoryId] 出发，沿 `parent_id` 向下收集所有后代 id；
  /// - 用 `UNION` 而**不是** `UNION ALL`：万一脏数据把分类连成环（A 的父是 B、
  ///   B 的父是 A，或自己指向自己），`UNION ALL` 会无限递归、查询永不返回；
  ///   `UNION` 会去重并自动收敛。已用 SQLite 实测过成环场景，能正常结束；
  /// - [categoryId] 是内部 int（来自 `PhotoFilter.categoryId`，非用户输入），
  ///   直接内插到 SQL 里不构成注入风险。
  ///
  /// 注意必须声明 [watchedTables]：CTE 里的 `categories` 是**裸 SQL**，drift
  /// 无法从语法上得知这条查询依赖分类表。不登记的话，用户移动分类后
  /// [watchByFilter] 的流不会重算——`StatefulShellRoute.indexedStack` 会保活
  /// 相册页、provider 也不重建，用户会看到「照片还是没跟过来」，必须重启才对。
  /// `categories` 表没有注册在本 DAO 的 `@DriftAccessor` 里（注册它需要重跑
  /// build_runner 生成 `.g.dart`），这里改用 `attachedDatabase.categories`
  /// 拿同一个表实例——同一个 `TableInfo`，SQL 表名一致，也能作为 watch 依赖。
  Expression<bool> _inCategorySubtree(int categoryId) => CustomExpression<bool>(
        'photo_category.category_id IN ('
        'WITH RECURSIVE st(id) AS ('
        'SELECT $categoryId '
        'UNION '
        'SELECT c.id FROM categories c JOIN st ON c.parent_id = st.id'
        ') SELECT id FROM st)',
        // 参数类型是 Iterable<TableInfo<Table, dynamic>>，直接给表实例即可。
        watchedTables: <TableInfo>[attachedDatabase.categories],
      );

  /// 按 id 去重，保留首次出现的顺序。
  ///
  /// 「属于 B 及其后代」会让同一张照片命中多行：它可能既挂在子分类 A 下、
  /// 又直接挂在父分类 B 下（历史数据、或用户后来手动补挂都可能造成）。
  /// 不过滤的话网格里会出现同一张照片的多个瓦片。行已按展示时间倒序返回，
  /// 取每组第一条即可保持原有排序。
  List<PhotoRow> _distinctById(List<PhotoRow> rows) {
    final Set<int> seen = <int>{};
    final List<PhotoRow> out = <PhotoRow>[];
    for (final PhotoRow r in rows) {
      if (seen.add(r.id)) out.add(r);
    }
    return out;
  }

  /// 「照片属于某分类子树」的子查询条件：`photos.id IN (SELECT photo_id …)`。
  ///
  /// 与 [_inCategorySubtree] 的差别在于**不在主查询里 join 关联表**。
  /// join 版的副作用是同一张照片会因为命中多个分类而产出多行：
  /// - 需要额外去重（[_distinctById]）；
  /// - 更关键的是 `LIMIT` 作用在**去重之前**——搜索「300 条」时若前 300 行
  ///   里大量是同一张照片的重复行，最终返回的可能只有几十张，用户看到的是
  ///   「搜到了但列表很短」。改成子查询后主查询始终一照片一行，`LIMIT`
  ///   语义才和用户预期一致。
  ///
  /// 子查询里同样用 `UNION` 收敛分类环（见 [_inCategorySubtree] 的说明）。
  Expression<bool> _photoInCategorySubtree(int categoryId) =>
      CustomExpression<bool>(
        'photos.id IN ('
        'SELECT pc.photo_id FROM photo_category pc WHERE pc.category_id IN ('
        'WITH RECURSIVE st(id) AS ('
        'SELECT $categoryId '
        'UNION '
        'SELECT c.id FROM categories c JOIN st ON c.parent_id = st.id'
        ') SELECT id FROM st))',
        watchedTables: <TableInfo>[
          attachedDatabase.categories,
          photoCategory,
        ],
      );

  /// 「照片属于给定分类集合之一」的子查询条件（用于搜索命中分类名）。
  Expression<bool> _photoInAnyCategory(List<int> categoryIds) {
    // categoryIds 全是内部 int（来自分类表主键），直接内插不构成注入风险；
    // 用 `isIn` 走不了子查询，这里手写 IN 列表。
    final String list = categoryIds.join(',');
    return CustomExpression<bool>(
      'photos.id IN (SELECT pc.photo_id FROM photo_category pc '
      'WHERE pc.category_id IN ($list))',
      watchedTables: <TableInfo>[photoCategory],
    );
  }

  /// 插入一条照片记录，返回自增主键。
  Future<int> insert(PhotosCompanion companion) =>
      into(photos).insert(companion);

  /// 查询全部照片。
  Future<List<PhotoRow>> all() => select(photos).get();

  /// 按主键取一条照片记录（不存在返回 null）。供详情页 [PhotoRepository.futureById] 使用。
  Future<PhotoRow?> byId(int id) =>
      (select(photos)..where((p) => p.id.equals(id))).getSingleOrNull();

  /// 按主键批量取照片记录（不存在的 id 直接缺席，不报错）。
  ///
  /// 每批 500 以避开 SQLite 默认 999 个绑定变量的上限——删除 1000 张以上时
  /// 一次性 `IN (...)` 会直接抛 "too many SQL variables"。
  Future<List<PhotoRow>> byIds(List<int> ids) async {
    if (ids.isEmpty) return <PhotoRow>[];
    final List<PhotoRow> out = <PhotoRow>[];
    final List<int> unique = ids.toSet().toList();
    const int chunkSize = 500;
    for (int i = 0; i < unique.length; i += chunkSize) {
      final int end =
          (i + chunkSize) > unique.length ? unique.length : i + chunkSize;
      out.addAll(await (select(photos)
            ..where((p) => p.id.isIn(unique.sublist(i, end))))
          .get());
    }
    return out;
  }

  /// 组合过滤：可选分类（**含其所有后代分类**）+ 可选已用状态。
  Future<List<PhotoRow>> byFilter({int? categoryId, int? usedStatus}) {
    if (categoryId != null) {
      final query = select(photos).join([
        innerJoin(
          photoCategory,
          photoCategory.photoId.equalsExp(photos.id),
        ),
      ]);
      Expression<bool> filter = _inCategorySubtree(categoryId);
      if (usedStatus != null) {
        filter = filter & photos.usedStatus.equals(usedStatus);
      }
      query.where(filter);
      // 「含后代」会带来重复行（照片同时挂在父子两个分类下时），按 id 去重。
      return query
          .map((row) => row.readTable(photos))
          .get()
          .then(_distinctById);
    }
    final query = select(photos);
    if (usedStatus != null) {
      query.where((p) => p.usedStatus.equals(usedStatus));
    }
    return query.get();
  }

  /// [byFilter] 的流式版本，供 Repository 实时刷新（相册网格的唯一数据源）。
  ///
  /// 排序：`COALESCE(shot_at, created_at)` 倒序（最新拍摄在前），同一秒
  /// 连拍 / 同批导入再按 id 倒序兜底，保证顺序稳定不抖动。
  ///
  /// [onlyUncategorized]：仅「未归入任何分类」的照片（筛选条「未分类」）。
  /// 与 [categoryId] 语义互斥；若调用方同时传了两者，结果是空集
  /// （显式与运算，而不是悄悄忽略其中一个条件）。
  Stream<List<PhotoRow>> watchByFilter({
    int? categoryId,
    int? usedStatus,
    bool onlyUncategorized = false,
    int? volumeId,
  }) {
    if (categoryId != null && onlyUncategorized) {
      // categoryId 与 onlyUncategorized 语义互斥：同时成立时结果必为空集，
      // 直接返回空流，避免写出「INNER JOIN + NOT IN 全部」这类矛盾 SQL。
      return Stream.value(<PhotoRow>[]);
    }
    if (categoryId != null) {
      final query = select(photos).join([
        innerJoin(
          photoCategory,
          photoCategory.photoId.equalsExp(photos.id),
        ),
      ]);
      Expression<bool> filter = _inCategorySubtree(categoryId);
      if (usedStatus != null) {
        filter = filter & photos.usedStatus.equals(usedStatus);
      }
      if (onlyUncategorized) {
        filter = filter & _uncategorized();
      }
      // v6：卷内浏览（volumeId 由「馆藏 → 某卷」传入）。
      if (volumeId != null) {
        filter = filter & photos.volumeId.equals(volumeId);
      }
      query.where(filter);
      query.orderBy(<OrderingTerm>[
        OrderingTerm(
            expression: _shotOrCreated(photos), mode: OrderingMode.desc),
        OrderingTerm(expression: photos.id, mode: OrderingMode.desc),
      ]);
      // 「含后代」会让同一张照片命中多行（父子分类都挂了它），必须去重，
      // 否则网格里同一张照片会出现多次。去重放在 watch 之后、交给仓储层之前，
      // 保证 UI 拿到的 List<PhotoRow> 已经是唯一的。
      return query
          .map((row) => row.readTable(photos))
          .watch()
          .map(_distinctById);
    }
    final query = select(photos);
    Expression<bool>? cond;
    if (usedStatus != null) {
      cond = photos.usedStatus.equals(usedStatus);
    }
    if (onlyUncategorized) {
      // 简单分支同样要加：否则「未分类 + 已用/未用」这一类不带 categoryId
      // 的组合会静默退化成不过滤（两条路径必须口径一致）。
      final Expression<bool> un = _uncategorized();
      cond = cond == null ? un : (cond & un);
    }
    // v6：卷内浏览。两条分支必须口径一致，否则「卷内 + 未分类」会退化成
    // 不过滤卷（与上面 onlyUncategorized 的注释同理）。
    if (volumeId != null) {
      final Expression<bool> vol = photos.volumeId.equals(volumeId);
      cond = cond == null ? vol : (cond & vol);
    }
    if (cond != null) {
      // 两个 where 的签名不一样，别照抄：
      // - JoinedSelectStatement.where(Expression<bool>)  → 收裸表达式
      //   （上面 JOIN 分支与 search() 都是这种）
      // - SimpleSelectStatement.where 继承自 Query.where
      //   → 收 `Expression<bool> Function(Photos)`，只收「按表取表达式」的函数
      // 这里谓词已经用 dao 自己的 photos 实例拼好了，包一层 lambda 传进去即可。
      final Expression<bool> predicate = cond;
      query.where((p) => predicate);
    }
    query.orderBy(<OrderingTerm Function(Photos)>[
      (Photos p) =>
          OrderingTerm(expression: _shotOrCreated(p), mode: OrderingMode.desc),
      (Photos p) => OrderingTerm(expression: p.id, mode: OrderingMode.desc),
    ]);
    return query.watch();
  }

  /// 全局搜索（R9）：关键词（标题/备注/来源相册）+ 命中分类名的分类 + 日期范围。
  ///
  /// - [keyword]：子串匹配（SQLite LIKE，ASCII 大小写不敏感；通配符 %/_/\
  ///   已转义，避免用户输入被当模式解析）；
  /// - [nameMatchedCategoryIds]：名称命中关键词的分类 id 列表（由仓储层用
  ///   分类全表算出，分类表不在本 DAO 注册；与关键词之间为 OR 关系——
  ///   关键词命中照片任一文本字段 **或** 命中其任一所属分类名）；
  /// - [categoryId]：显式分类过滤（UI 下拉选择，与其它条件取交集）；
  /// - [dateFrom] / [dateTo]：拍摄日期闭区间（dateTo 含当天）。
  /// - [limit]：结果上限（防极端关键词全表返回拖垮 UI）。
  ///
  /// 实现要点：LEFT JOIN photo_category 保证无分类照片也能被关键词命中；
  /// 一张照片可属多分类会重复出现，按 id 去重（保持
  /// `COALESCE(shot_at, created_at)` 倒序）。
  Future<List<PhotoRow>> search({
    String? keyword,
    List<int> nameMatchedCategoryIds = const <int>[],
    int? categoryId,
    DateTime? dateFrom,
    DateTime? dateTo,
    int limit = 300,
  }) {
    // 不 join photo_category：分类条件一律走子查询（见
    // [_photoInCategorySubtree]）。这样主查询每张照片只出一行，`limit`
    // 才是「最多返回这么多张照片」，而不是「最多扫这么多行、去重后可能只剩
    // 几十张」。
    final query = select(photos);

    Expression<bool>? cond;
    if (keyword != null && keyword.isNotEmpty) {
      final String esc = keyword
          .replaceAll('\\', '\\\\')
          .replaceAll('%', '\\%')
          .replaceAll('_', '\\_');
      Expression<bool> kw = photos.title.like('%$esc%', escapeChar: r'\') |
          photos.note.like('%$esc%', escapeChar: r'\') |
          photos.sourceAlbum.like('%$esc%', escapeChar: r'\');
      if (nameMatchedCategoryIds.isNotEmpty) {
        kw = kw | _photoInAnyCategory(nameMatchedCategoryIds);
      }
      cond = kw;
    } else if (nameMatchedCategoryIds.isNotEmpty) {
      cond = _photoInAnyCategory(nameMatchedCategoryIds);
    }
    if (categoryId != null) {
      // 与相册网格同口径：选父分类要把所有后代分类的照片也带出来。
      final Expression<bool> cat = _photoInCategorySubtree(categoryId);
      cond = cond == null ? cat : (cond & cat);
    }
    if (dateFrom != null) {
      final DateTime from =
          DateTime(dateFrom.year, dateFrom.month, dateFrom.day);
      final Expression<bool> fromCond =
          _shotOrCreated(photos).isBiggerOrEqualValue(from);
      cond = cond == null ? fromCond : (cond & fromCond);
    }
    if (dateTo != null) {
      final DateTime toExclusive = DateTime(dateTo.year, dateTo.month,
              dateTo.day)
          .add(const Duration(days: 1));
      final Expression<bool> toCond =
          _shotOrCreated(photos).isSmallerThanValue(toExclusive);
      cond = cond == null ? toCond : (cond & toCond);
    }
    if (cond != null) query.where((_) => cond!);
    query.orderBy(<OrderClauseGenerator<$PhotosTable>>[
      (_) => OrderingTerm(
          expression: _shotOrCreated(photos), mode: OrderingMode.desc),
      (_) => OrderingTerm(expression: photos.id, mode: OrderingMode.desc),
    ]);
    query.limit(limit);
    // 主查询已按照片行输出（分类条件全部下沉为子查询），不存在重复行，
    // 这里直接映射即可；保留一次按 id 的兜底去重，防止将来有人再往主查询
    // 加 join 时静默出现重复瓦片。
    return query.get().then((List<PhotoRow> rows) => _distinctById(rows));
  }

  /// 标记照片为已用 / 未用，并刷新 [updatedAt]。
  Future<void> markUsed(int photoId, bool used) =>
      (update(photos)..where((p) => p.id.equals(photoId))).write(
        PhotosCompanion(
          usedStatus: Value(used ? 1 : 0),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// 批量标记已用 / 未用：单条 `UPDATE ... WHERE id IN (...)`。
  ///
  /// 为什么需要它：多选栏原本对选中集逐个 `await markUsed()`，每张照片一次
  /// 独立的写事务。选中 300 张就是 300 次提交、300 次变更通知，列表流会被
  /// 触发 300 轮重建，用户看到的是一行行照片慢慢消失且期间界面卡顿。
  /// 合并成一条语句后只有一次事务、一次通知。
  ///
  /// 返回受影响的行数（SQLite 的 `changes()`），便于调用方给出准确反馈。
  Future<int> markUsedMany(List<int> photoIds, bool used) async {
    if (photoIds.isEmpty) return 0;
    return (update(photos)..where((p) => p.id.isIn(photoIds))).write(
      PhotosCompanion(
        usedStatus: Value(used ? 1 : 0),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// 更新照片备注（纯文本，可空），并刷新 [updatedAt]。
  Future<void> updateNote(int photoId, String? note) =>
      (update(photos)..where((p) => p.id.equals(photoId))).write(
        PhotosCompanion(
          note: Value(note),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// 换机 / 媒体库重建后，把一条照片记录的媒体引用改写为新的
  /// `AssetEntity.id`（仅当类型为 uri 时使用）。
  ///
  /// 只改 `media_ref_value`，分类关联、已用状态、备注等业务数据原样保留。
  Future<void> updateMediaRefValue(int photoId, String newValue) =>
      (update(photos)..where((p) => p.id.equals(photoId))).write(
        PhotosCompanion(
          mediaRefValue: Value(newValue),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// 按主键批量删除照片，并清理其多对多关联（事务内）。
  ///
  /// 用于「相册」多选删除：同时移除照片记录与 [photoCategory] 关联，
  /// 保证两张表的一致性。
  /// 按主键批量删除照片，并清理其多对多关联（事务内）。
  ///
  /// 返回**实际删掉的照片行数**（不是传入的 id 数）：调用方拿它做结果提示，
  /// 用 `ids.length` 会在「部分 id 已不存在」时虚报。
  Future<int> deleteByIds(List<int> ids) {
    if (ids.isEmpty) return Future<int>.value(0);
    return transaction(() async {
      await (delete(photoCategory)..where((pc) => pc.photoId.isIn(ids))).go();
      return (delete(photos)..where((p) => p.id.isIn(ids))).go();
    });
  }

  /// 批量查询「已存在于库中的媒体引用值」。
  ///
  /// 用于导入去重：同一张照片（同一 uri / path）重复导入时跳过，
  /// 避免相册里出现完全重复的记录。
  ///
  /// 分批查询（每批 500）以规避 SQLite 的绑定变量上限（默认 999）。
  Future<Set<String>> existingRefValues(List<String> values) async {
    final Set<String> found = <String>{};
    if (values.isEmpty) return found;
    const int chunkSize = 500;
    for (int i = 0; i < values.length; i += chunkSize) {
      final int end =
          (i + chunkSize) > values.length ? values.length : i + chunkSize;
      final List<String> part = values.sublist(i, end);
      final query = selectOnly(photos)
        ..addColumns(<Expression<Object>>[photos.mediaRefValue]);
      query.where(photos.mediaRefValue.isIn(part));
      for (final TypedResult row in await query.get()) {
        final String? v = row.read(photos.mediaRefValue);
        if (v != null) found.add(v);
      }
    }
    return found;
  }

  /// 观察库中全部已导入的媒体引用值（`media_ref_value` 集合）。
  ///
  /// 导入页据此给系统相册里的每张照片标注「已导入」、支持「只看未导入」
  /// 筛选，让用户直观看到两页数量为什么不同。写入/重绑引用后自动刷新。
  Stream<Set<String>> watchImportedRefValues() async* {
    final query = selectOnly(photos)
      ..addColumns(<Expression<Object>>[photos.mediaRefValue]);
    await for (final List<TypedResult> rows in query.watch()) {
      final Set<String> values = <String>{};
      for (final TypedResult row in rows) {
        final String? v = row.read(photos.mediaRefValue);
        if (v != null) values.add(v);
      }
      yield values;
    }
  }
}
