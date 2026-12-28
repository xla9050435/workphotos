import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables/photos.dart';
import 'tables/categories.dart';
import 'tables/photo_category.dart';
import 'tables/volumes.dart';
import 'daos/photo_dao.dart';
import 'daos/category_dao.dart';
import 'daos/photo_category_dao.dart';

part 'app_database.g.dart';

/// 应用数据库（Drift 类型安全 SQLite）。
///
/// B2 起将三个 DAO（[PhotoDao] / [CategoryDao] / [PhotoCategoryDao]）注册进
/// [DriftDatabase] 注解，由 Drift 生成对应的 `photoDao` / `categoryDao` /
/// `photoCategoryDao` getter（见 `_$AppDatabase`）。
@DriftDatabase(
  tables: [Photos, Categories, PhotoCategory, Volumes],
  daos: [PhotoDao, CategoryDao, PhotoCategoryDao],
)
class AppDatabase extends _$AppDatabase {
  /// 直接打开应用文档目录下的 SQLite 文件。
  AppDatabase() : super(_openConnection());

  /// v6：多卷宗档案馆模型（新增 volumes 表 + photos 三列）。
  @override
  int get schemaVersion => 6;

  /// 判断 [table] 是否已有 [column] 列（迁移幂等用）。
  ///
  /// SQLite 没有 `ADD COLUMN IF NOT EXISTS`，drift 的 `addColumn` 也不是
  /// 幂等的，只能先查 `PRAGMA table_info` 再决定是否执行。
  Future<bool> _hasColumn(String table, String column) async {
    final List<QueryRow> rows =
        await customSelect('PRAGMA table_info($table)').get();
    return rows.any(
      (QueryRow r) => r.read<String>('name') == column,
    );
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          // createAll 会一并创建 @TableIndex 声明的索引（含新装的 v3）。
          await m.createAll();
          // 表达式索引（新装路径）：显示时间 = COALESCE(shot_at, created_at)。
          // 相册 / 搜索的 ORDER BY 用的就是这个表达式，SQLite 只有**表达式
          // 索引**才能命中（单列 idx_photos_shot_at 命不中）。
          // 与下面 onUpgrade 的 v5 分支必须成对存在，否则会出现
          // 「新装快、老库升级后慢」的诡异差异。
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_photos_display_time '
            'ON photos (COALESCE(shot_at, created_at) DESC);',
          );
          // v6 的卷索引：新装路径也必须建，否则会出现「新装慢、升级快」
          // 的反向差异（与上一条同理，两条路径必须成对存在）。
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_photos_volume '
            'ON photos (volume_id);',
          );
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // 所有 addColumn 都先探列再执行：迁移不可重入会导致灾难性后果
          // ——schema 版本号只在迁移**成功后**才写入，而 drift 不把
          // beforeOpen/onUpgrade 包在事务里。若迁移中途进程被杀，下次启动
          // 会从旧版本重跑，未加保护的 addColumn 直接抛
          // 「duplicate column name」→ 数据库永久打不开。
          // v1 → v2：新增 photos.note 备注列。
          if (from < 2 && !await _hasColumn('photos', 'note')) {
            await m.addColumn(photos, photos.note);
          }
          // v2 → v3（R6/T4.1）：photos.created_at 排序索引。
          // CREATE INDEX IF NOT EXISTS 保证重复执行幂等。
          if (from < 3) {
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_photos_created_at '
              'ON photos (created_at);',
            );
          }
          // v3 → v4（视频支持）：photos 新增 media_type / duration_ms /
          // width / height 四列。media_type 带默认值 'image'，
          // 历史数据自动按图片处理；其余三列可空。
          if (from < 4) {
            if (!await _hasColumn('photos', 'media_type')) {
              await m.addColumn(photos, photos.mediaType);
            }
            if (!await _hasColumn('photos', 'duration_ms')) {
              await m.addColumn(photos, photos.durationMs);
            }
            if (!await _hasColumn('photos', 'width')) {
              await m.addColumn(photos, photos.width);
            }
            if (!await _hasColumn('photos', 'height')) {
              await m.addColumn(photos, photos.height);
            }
          }
          // v4 → v5（拍摄时间）：photos 新增 shot_at 列（可空，来源
          // AssetEntity.createDateTime）+ 两个索引（shot_at 单列、
          // COALESCE(shot_at, created_at) 表达式）。老数据 shot_at 为 null，
          // 所有查询用 COALESCE(shot_at, created_at) 兜底，表现与升级前一致。
          // 注意：@TableIndex 只在 onCreate 建索引，升级路径不会自动补建，
          // 必须在这里显式 createIndex（IF NOT EXISTS 保证重复执行幂等）。
          if (from < 5) {
            if (!await _hasColumn('photos', 'shot_at')) {
              await m.addColumn(photos, photos.shotAt);
            }
            await m.createIndex(Index(
              'idx_photos_shot_at',
              'CREATE INDEX IF NOT EXISTS idx_photos_shot_at '
                  'ON photos (shot_at);',
            ));
            // 排序实际用的是 COALESCE(shot_at, created_at)，SQLite 必须
            // 表达式索引才命中；与 onCreate 中的同名语句保持一致。
            await m.createIndex(Index(
              'idx_photos_display_time',
              'CREATE INDEX IF NOT EXISTS idx_photos_display_time '
                  'ON photos (COALESCE(shot_at, created_at) DESC);',
            ));
          }
          // v5 → v6（多卷宗档案馆模型）：新增 volumes 表，photos 新增
          // volume_id / rel_path / relay_state 三列。
          //
          // 历史数据（手机端引用式，mediaRefType='uri'）一律保持
          // volume_id 为 NULL —— UI 归入「未入藏」分组，由用户手工入藏。
          // **不做任何自动推测**：照片属于哪个卷没有可靠依据，猜错会污染档案。
          if (from < 6) {
            await m.createTable(volumes);
            if (!await _hasColumn('photos', 'volume_id')) {
              await m.addColumn(photos, photos.volumeId);
            }
            if (!await _hasColumn('photos', 'rel_path')) {
              await m.addColumn(photos, photos.relPath);
            }
            if (!await _hasColumn('photos', 'relay_state')) {
              await m.addColumn(photos, photos.relayState);
            }
            // 卷内浏览、跨卷检索的主查询路径。
            await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_photos_volume '
              'ON photos (volume_id);',
            );
          }
        },
      );

  // ===== 调试 / 特殊场景便捷访问器 =====
  // 常规查询请走 DAO；以下保留给 DebugHome 等场景。

  /// 插入一条照片记录，返回自增主键。
  Future<int> insertPhoto(PhotosCompanion companion) =>
      into(photos).insert(companion);

  /// 获取全部照片。
  Future<List<PhotoRow>> getAllPhotos() => select(photos).get();

  /// 照片总数。
  /// 照片总数（SQL COUNT，不把行读进内存）。
  Future<int> countPhotos() async {
    final Expression<int> count = photos.id.count();
    final TypedResult row =
        await (selectOnly(photos)..addColumns(<Expression<Object>>[count]))
            .getSingle();
    return row.read(count) ?? 0;
  }

  /// 插入一条分类记录，返回自增主键。
  Future<int> insertCategory(CategoriesCompanion companion) =>
      into(categories).insert(companion);

  /// 获取全部分类。
  Future<List<CategoryRow>> getAllCategories() => select(categories).get();

  /// 分类总数。
  /// 分类总数（SQL COUNT）。
  Future<int> countCategories() async {
    final Expression<int> count = categories.id.count();
    final TypedResult row =
        await (selectOnly(categories)..addColumns(<Expression<Object>>[count]))
            .getSingle();
    return row.read(count) ?? 0;
  }

  // photoDao / categoryDao / photoCategoryDao getter 由 Drift 生成的
  // `_$AppDatabase` 自动提供，无需手写。
}

/// 在应用文档目录中创建（后台线程）SQLite 连接。
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'photo_manager.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
