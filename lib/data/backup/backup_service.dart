import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:work_photos/core/utils/media_ref.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/categories.dart';
import 'package:work_photos/data/models/media_type.dart';

/// 本地备份 / 恢复服务（T4.3 / R11）。
///
/// 设计决策（对齐 PRD §6）：**云端同步本期不做**（syncState 列预留不实现），
/// 仅本地备份。
///
/// 备份内容 = **元数据 JSON**（引用式架构：原图不拷贝任何字节，只备份
/// 引用关系 + 分类结构）。文件写入应用文档目录 `work_photos_backups/`
/// 子目录（应用私有存储，卸载才会清除）；分享出去由用户自行妥善保存。
///
/// 恢复语义（幂等合并）：
/// - 照片按 (mediaRefType, mediaRefValue) 自然键判重，已存在则跳过，
///   否则插入并映射新旧 id；
/// - 分类按名称判重（同名单分类取首个已存在的），两遍插入先建全部
///   分类再按名称映射父级，保证层级结构与备份一致；
/// - 关联按新 id 对重建（insertOrIgnore 幂等）。
class BackupService {
  final AppDatabase _db;

  BackupService(this._db);

  /// 备份文件存放目录（不存在则创建）。
  Future<Directory> backupDir() async {
    final Directory docs = await getApplicationDocumentsDirectory();
    final Directory dir = Directory(p.join(docs.path, 'work_photos_backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 列出现有备份文件（按修改时间倒序）。
  Future<List<File>> listBackups() async {
    final Directory dir = await backupDir();
    final List<FileSystemEntity> entities = await dir.list().toList();
    final List<(File, DateTime)> pairs = <(File, DateTime)>[];
    for (final FileSystemEntity e in entities) {
      if (e is File && e.path.endsWith('.json')) {
        try {
          pairs.add((e, await e.lastModified()));
        } catch (_) {
          // 读不到修改时间的文件跳过（如正被占用）。
        }
      }
    }
    pairs.sort(((File, DateTime) a, (File, DateTime) b) =>
        b.$2.compareTo(a.$2));
    return <File>[for (final (File, DateTime) item in pairs) item.$1];
  }

  /// 导出一份新备份，返回备份文件与统计。
  Future<({File file, int photos, int categories, int links})> export() async {
    // 三张表必须在**同一个事务**里读：分开读时，若期间用户删了一张照片
    // （photos 已读、links 未读），links 会产生指向不存在照片的悬空引用，
    // 备份里就出现了「关联照片 refKey 为 null」的脏数据；反之亦然。
    // drift 的 transaction 保证这三条 SELECT 看到同一份数据库快照。
    final ({List<PhotoRow> photos, List<CategoryRow> categories,
        List<PhotoCategoryRow> links}) snapshot =
        await _db.transaction(() async {
      final List<PhotoRow> photos = await _db.photoDao.all();
      final List<CategoryRow> categories = await _db.categoryDao.getAll();
      final List<PhotoCategoryRow> links = await _db.photoCategoryDao.all();
      return (photos: photos, categories: categories, links: links);
    });
    final List<PhotoRow> photos = snapshot.photos;
    final List<CategoryRow> categories = snapshot.categories;
    final List<PhotoCategoryRow> links = snapshot.links;

    final Map<int, String> refKeyById = <int, String>{
      for (final PhotoRow row in photos)
        row.id: '${row.mediaRefType}:${row.mediaRefValue}',
    };
    final Map<int, String> nameById = <int, String>{
      for (final CategoryRow row in categories) row.id: row.name,
    };

    final Map<String, Object?> data = <String, Object?>{
      // v2：分类与关联额外携带原始 id。
      //
      // v1 只用「分类名」当外键，同名分类（例如「活动」同时挂在 2024 与
      // 2025 下面——这是树形分类里非常常见的用法）会互相串：恢复时
      // `nameToId` 是一个 Map<String,int>，第二个同名分类直接被当成
      // 「已存在」跳过，关联也全部挂到先出现的那个上。v2 带上 id 就能
      // 精确对应；name 仍保留，用于「从 v1 备份恢复」的兜底。
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'photos': <Object?>[
        for (final PhotoRow row in photos)
          <String, Object?>{
            'refType': row.mediaRefType,
            'refValue': row.mediaRefValue,
            'title': row.title,
            'usedStatus': row.usedStatus,
            'note': row.note,
            'sourceAlbum': row.sourceAlbum,
            'mediaType': row.mediaType,
            'durationMs': row.durationMs,
            'width': row.width,
            'height': row.height,
            // 拍摄时间（ISO8601）；老数据的 null 保持为 null。
            'shotAt': row.shotAt?.toIso8601String(),
            'createdAt': row.createdAt.toIso8601String(),
            'updatedAt': row.updatedAt.toIso8601String(),
          },
      ],
      'categories': <Object?>[
        for (final CategoryRow row in categories)
          <String, Object?>{
            'id': row.id,
            'name': row.name,
            'colorHex': row.colorHex,
            'iconName': row.iconName,
            'parentId': row.parentId,
            'parentName': row.parentId == null ? null : nameById[row.parentId],
            'sortOrder': row.sortOrder,
          },
      ],
      'links': <Object?>[
        // 只导出两端都能解析到的关联。虽然上面的快照事务已经排除了并发删除
        // 导致的悬空行，历史脏数据（比如早期版本手工写库留下的孤儿关联）
        // 仍可能出现：这类行导出成 [null, null] 会让恢复端解析就崩，直接丢弃。
        for (final PhotoCategoryRow link in links)
          if (refKeyById[link.photoId] != null &&
              nameById[link.categoryId] != null)
            <Object?>[
              refKeyById[link.photoId],
              nameById[link.categoryId],
              // 第三项是分类原始 id（v2 新增）：精确对应，重名也不串。
              link.categoryId,
            ],
      ],
    };

    final String stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .substring(0, 19);
    final File file = File(p.join(
        (await backupDir()).path, 'backup_$stamp.json'));
    // 时间戳只到秒：同一秒内连点两次导出会撞名，而 writeAsString 默认覆盖，
    // 上一份备份会被静默冲掉。撞名时追加序号。
    File target = file;
    int seq = 1;
    while (await target.exists()) {
      target = File(p.join(
          (await backupDir()).path, 'backup_${stamp}_$seq.json'));
      seq++;
    }
    await target.writeAsString(
        const JsonEncoder.withIndent('  ').convert(data));
    return (
      file: target,
      photos: photos.length,
      categories: categories.length,
      links: links.length,
    );
  }

  /// 从备份文件恢复（幂等合并），返回统计。
  Future<({int photosAdded, int categoriesAdded, int linksAdded})> restore(
      File file) async {
    final String raw = await file.readAsString();
    final Map<String, Object?> data =
        jsonDecode(raw) as Map<String, Object?>;

    // 版本闸门：v2 起分类/关联额外携带原始 id（修同名分类互相串的问题）；
    // v1 备份仍按名称映射读取（兼容旧文件）。高于当前支持的版本直接拒绝，
    // 避免把不识别的结构半解析后写进库。
    final Object? rawVersion = data['version'];
    final int backupVersion = rawVersion is int ? rawVersion : 1;
    if (backupVersion > 2) {
      throw UnsupportedError(
        '备份格式版本 $backupVersion 高于当前支持的版本 2，请先升级 App 再恢复。',
      );
    }

    final List<Object?> photos =
        (data['photos'] as List<Object?>? ?? <Object?>[]);
    final List<Object?> categories =
        (data['categories'] as List<Object?>? ?? <Object?>[]);
    final List<Object?> links =
        (data['links'] as List<Object?>? ?? <Object?>[]);

    int photosAdded = 0;
    int categoriesAdded = 0;
    int linksAdded = 0;

    await _db.transaction(() async {
      // 1) 照片：按 (type, value) 自然键判重。
      // 只取「id + 自然键两列」：大库（十万行）时避免把每行都物化成
      // PhotoRow 对象，既省内存也缩短持锁时间。
      final Map<String, int> refToId = <String, int>{};
      final List<QueryRow> refRows = await _db.customSelect(
        'SELECT id, media_ref_type, media_ref_value FROM photos',
      ).get();
      for (final QueryRow row in refRows) {
        refToId['${row.read<String>('media_ref_type')}:'
            '${row.read<String>('media_ref_value')}'] = row.read<int>('id');
      }
      for (final Object? item in photos) {
        final Map<String, Object?> m = item! as Map<String, Object?>;
        final String refType = m['refType']! as String;
        // 非法引用类型直接跳过：写入后 fromValue 会抛异常，
        // 一条脏数据就能让整个相册页加载失败。
        if (refType != MediaRefType.uri.value && refType != MediaRefType.path.value) {
          continue;
        }
        final String key = '$refType:${m['refValue']}';
        if (refToId.containsKey(key)) continue;
        final Object? rawUsed = m['usedStatus'];
        final int usedRaw = rawUsed is int ? rawUsed : 0;
        final int newId = await _db.photoDao.insert(PhotosCompanion.insert(
          mediaRefValue: m['refValue']! as String,
          mediaRefType: refType,
          title: Value(m['title'] as String?),
          // usedStatus 只有 0/1 两个合法值，越界值会让读取侧崩，落库前收口。
          usedStatus: Value(usedRaw.clamp(0, 1)),
          note: Value(m['note'] as String?),
          sourceAlbum: Value(m['sourceAlbum'] as String?),
          // 视频字段：旧备份无这些键，兜底按图片恢复（mediaType 缺省
          // 'image'，时长/尺寸为 null）。
          mediaType:
              Value(m['mediaType'] as String? ?? MediaType.image.value),
          durationMs: Value(m['durationMs'] as int?),
          width: Value(m['width'] as int?),
          height: Value(m['height'] as int?),
          // 拍摄时间：旧备份没有该键 → tryParse('') 返回 null，
          // 查询时由 COALESCE(shot_at, created_at) 兜底，不报错。
          shotAt: Value(DateTime.tryParse(m['shotAt'] as String? ?? '')),
          createdAt: DateTime.tryParse(m['createdAt'] as String? ?? '') ??
              DateTime.now(),
          updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? '') ??
              DateTime.now(),
        ));
        refToId[key] = newId;
        photosAdded++;
      }

      // 2) 分类：先按「id → 名称」双重判重插入（父级暂空），第二遍映射父级。
      //
      // v2 判定顺序：先看备份里的原始 id 是否在本地存在且**名称一致**——
      // 一致说明就是同一个分类（同一台设备恢复自己的备份），直接复用；
      // 不一致说明 id 被别的分类占用了（换设备/库被重建过），退回按名称匹配。
      final List<CategoryRow> existingCats = await _db.categoryDao.getAll();
      final Map<int, CategoryRow> existingById = <int, CategoryRow>{
        for (final CategoryRow row in existingCats) row.id: row,
      };
      final Map<String, int> existingCategoryByName = <String, int>{
        for (final CategoryRow row in existingCats) row.name: row.id,
      };
      final List<Map<String, Object?>> catItems = <Map<String, Object?>>[
        for (final Object? item in categories)
          item! as Map<String, Object?>,
      ];
      final Map<String, int> nameToId = <String, int>{
        ...existingCategoryByName,
      };
      /// 备份里的分类原始 id → 本地分类 id（v1 备份没有 id，此表为空）。
      final Map<int, int> oldCatIdToLocal = <int, int>{};
      // 本次恢复真正新建的分类 id。第二遍写父级时只处理这些，
      // 绝不能改写「本地已存在」同名分类的层级——否则恢复一份备份
      // 会把用户现有的分类树（parentId）覆盖掉，造成数据损坏。
      final Set<int> createdCategoryIds = <int>{};
      for (final Map<String, Object?> m in catItems) {
        final String name = m['name']! as String;
        final Object? rawOldId = m['id'];
        final int? oldId = rawOldId is int ? rawOldId : null;

        // ① 同一个分类（id 命中且名称一致）：直接复用。
        if (oldId != null && existingById[oldId]?.name == name) {
          oldCatIdToLocal[oldId] = oldId;
          nameToId.putIfAbsent(name, () => oldId);
          continue;
        }
        // ② 本地已有同名分类：复用（合并策略，与 v1 行为一致）。
        //    注意同名可能是两个不同分类，这里只能取先出现的那个——
        //    v1 备份没有 id，无法区分，属于格式本身的局限。
        final int? sameName = nameToId[name];
        if (sameName != null) {
          if (oldId != null) oldCatIdToLocal[oldId] = sameName;
          continue;
        }
        // ③ 新建。
        final int newId = await _db.categoryDao.insert(
          CategoriesCompanion.insert(
            name: name,
            colorHex: m['colorHex'] as String? ?? '#4CAF50',
            iconName: m['iconName'] as String? ?? 'folder',
            createEntityFolder: Value(false),
            sortOrder: Value(m['sortOrder'] as int? ?? 0),
            createdAt: DateTime.now(),
          ),
        );
        nameToId[name] = newId;
        if (oldId != null) oldCatIdToLocal[oldId] = newId;
        createdCategoryIds.add(newId);
        categoriesAdded++;
      }
      for (final Map<String, Object?> m in catItems) {
        final Object? rawSelfId = m['id'];
        final int? selfOldId = rawSelfId is int ? rawSelfId : null;
        final int selfId = (selfOldId != null
                ? oldCatIdToLocal[selfOldId]
                : null) ??
            nameToId[m['name']! as String]!;
        // 已存在的分类保持本地层级不变（只补建缺失的分类）。
        if (!createdCategoryIds.contains(selfId)) continue;

        // 父级优先用 id 映射（同名的两个分类才分得清），退回名称。
        final Object? rawParentId = m['parentId'];
        final int? parentOldId = rawParentId is int ? rawParentId : null;
        final int? parentId = parentOldId != null
            ? oldCatIdToLocal[parentOldId]
            : (m['parentName'] as String?) == null
                ? null
                : nameToId[m['parentName'] as String];
        await (_db.update(_db.categories)
              ..where((Categories c) => c.id.equals(selfId)))
            .write(CategoriesCompanion(parentId: Value(parentId)));
      }

      // 3) 关联：按新 id 对重建（insertOrIgnore 幂等）。
      for (final Object? item in links) {
        final List<Object?> pair = item! as List<Object?>;
        final String? refKey = pair.isNotEmpty ? pair[0] as String? : null;
        final String? catName = pair.length > 1 ? pair[1] as String? : null;
        if (refKey == null) continue;
        final int? photoId = refToId[refKey];
        // 分类优先按 v2 的原始 id 映射（同名分类才分得清），退回按名称。
        int? categoryId;
        if (pair.length > 2) {
          final Object? rawCatId = pair[2];
          if (rawCatId is int) categoryId = oldCatIdToLocal[rawCatId];
        }
        categoryId ??= catName == null ? null : nameToId[catName];
        if (photoId == null || categoryId == null) continue;
        // assign 返回实际插入行数，已存在时返回 0——据此统计才是真实新增数。
        final int inserted =
            await _db.photoCategoryDao.assign(photoId, categoryId);
        if (inserted > 0) linksAdded++;
      }
    });

    return (
      photosAdded: photosAdded,
      categoriesAdded: categoriesAdded,
      linksAdded: linksAdded,
    );
  }

  /// 删除一份备份文件。
  Future<void> deleteBackup(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }
}
