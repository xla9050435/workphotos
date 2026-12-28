import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:work_photos/data/backup/backup_service.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/db/tables/categories.dart';
import 'package:work_photos/data/db/tables/photos.dart';
import 'package:work_photos/services/media_relink.dart';

/// 迁移桥：由应用外部目录（`Android/data/<pkg>/files/wp_migrate.json`）里的
/// 一次性命令文件触发的备份导出 / 合并导入。
///
/// 用途：换机时把旧机 App 的标记数据（分类、已用状态、备注、标题、关联）
/// 合并到新机。只读写本 App 的数据库，不触碰系统相册或其他应用的数据。
///
/// 导入时的关键点：旧机备份里的 `refValue`（MediaStore `_id`）在新机上会
/// 重排，不能直接落库——按元数据（类型/宽高/时长/拍摄时间）在本机媒体库
/// 重新定位到唯一匹配的资产后再写入，找不到唯一匹配的条目跳过并记账。
class MigrationBridge {
  MigrationBridge._();

  static const String cmdName = 'wp_migrate.json';
  static const String resultName = 'wp_migrate_result.json';
  static const String exportName = 'wp_export.json';

  /// 启动时调用：若外部目录存在命令文件则执行一次并写入结果后删除命令。
  static Future<void> runIfNeeded(AppDatabase db) async {
    try {
      final Directory? ext = await getExternalStorageDirectory();
      if (ext == null) return;
      final File cmd = File(p.join(ext.path, cmdName));
      if (!await cmd.exists()) return;
      final String raw = await cmd.readAsString();
      final Map<String, Object?> m = jsonDecode(raw) as Map<String, Object?>;
      final String action = (m['action'] as String?) ?? '';
      final File result = File(p.join(ext.path, resultName));
      Map<String, Object?> out;
      try {
        switch (action) {
          case 'export':
            out = await _export(db, ext);
          case 'import':
            out = await _import(db, ext, m);
          case 'ping':
            out = <String, Object?>{'ok': true};
          default:
            out = <String, Object?>{'ok': false, 'error': 'unknown action: $action'};
        }
      } catch (e, st) {
        out = <String, Object?>{'ok': false, 'error': '$e', 'trace': '$st'};
      }
      out['action'] = action;
      out['at'] = DateTime.now().toIso8601String();
      await result.writeAsString(const JsonEncoder.withIndent('  ').convert(out));
      try {
        await cmd.delete();
      } catch (_) {}
    } catch (_) {
      // 桥是旁路功能：任何失败都不能影响正常启动。
    }
  }

  static Future<Map<String, Object?>> _export(
      AppDatabase db, Directory ext) async {
    final ({File file, int photos, int categories, int links}) r =
        await BackupService(db).export();
    // 用 writeAsString 新建文件（而不是 copy）：copy 会保留备份文件的
    // 0600 权限，adb shell 读不到；新建文件继承目录的 setgid 组，可被读取。
    final File out = File(p.join(ext.path, exportName));
    if (await out.exists()) await out.delete();
    await out.writeAsString(await r.file.readAsString());
    return <String, Object?>{
      'ok': true,
      'photos': r.photos,
      'categories': r.categories,
      'links': r.links,
      'file': out.path,
    };
  }

  static Future<Map<String, Object?>> _import(
      AppDatabase db, Directory ext, Map<String, Object?> cmd) async {
    final String srcName = (cmd['source'] as String?) ?? 'wp_source.json';
    final String? mapName = cmd['map'] as String?;
    final bool overwrite = cmd['overwriteMarks'] != false;
    // 可选的显式引用映射（旧机 refValue → 本机 MediaStore id）。由电脑端
    // 用文件名/大小/拍摄时间对齐后生成；有映射的条目不再走元数据启发式匹配。
    Map<String, String> refMap = <String, String>{};
    if (mapName != null) {
      final File mapFile = File(p.join(ext.path, mapName));
      if (await mapFile.exists()) {
        final Map<String, Object?> mm =
            jsonDecode(await mapFile.readAsString()) as Map<String, Object?>;
        mm.forEach((String k, Object? v) {
          if (v is String) refMap[k] = v;
        });
      }
    }
    final File src = File(p.join(ext.path, srcName));
    if (!await src.exists()) {
      return <String, Object?>{'ok': false, 'error': 'source not found: ${src.path}'};
    }
    final Map<String, Object?> data =
        jsonDecode(await src.readAsString()) as Map<String, Object?>;
    final List<Object?> photos = (data['photos'] as List<Object?>?) ?? const <Object?>[];
    final List<Object?> categories =
        (data['categories'] as List<Object?>?) ?? const <Object?>[];
    final List<Object?> links = (data['links'] as List<Object?>?) ?? const <Object?>[];

    // 本机媒体库索引：按元数据找回每张照片在本机的 MediaStore id。
    // 有显式映射时按需才加载（枚举全库很慢）。
    MediaRelinkIndex? index;

    int inserted = 0;
    int updated = 0;
    int skipped = 0;
    int unmatched = 0;
    int linksAdded = 0;
    int categoriesAdded = 0;
    final List<Map<String, Object?>> unmatchedSamples = <Map<String, Object?>>[];

    await db.transaction(() async {
      final Map<String, int> existingIdByKey = <String, int>{};
      final List<QueryRow> refRows = await db
          .customSelect('SELECT id, media_ref_type, media_ref_value FROM photos')
          .get();
      for (final QueryRow row in refRows) {
        existingIdByKey['${row.read<String>('media_ref_type')}:'
            '${row.read<String>('media_ref_value')}'] = row.read<int>('id');
      }

      final Map<String, String> oldKeyToNewKey = <String, String>{};
      final Map<String, int> photoIdByKey = <String, int>{};

      for (final Object? item in photos) {
        final Map<String, Object?> m = item! as Map<String, Object?>;
        final String refType = (m['refType'] as String?) ?? 'uri';
        final String oldRef = (m['refValue'] as String?) ?? '';
        if (oldRef.isEmpty) continue;
        final String mediaType = (m['mediaType'] as String?) ?? 'image';
        final bool isVideo = mediaType == 'video';
        final DateTime? takenAt = DateTime.tryParse((m['shotAt'] as String?) ?? '');
        final int? width = m['width'] as int?;
        final int? height = m['height'] as int?;
        final int? durationMs = m['durationMs'] as int?;

        MediaAssetRef? match;
        final String? mappedId = refMap[oldRef];
        if (mappedId != null) {
          match = MediaAssetRef(
            id: mappedId,
            takenAt: takenAt ?? DateTime.fromMillisecondsSinceEpoch(0),
            isVideo: isVideo,
            width: width ?? 0,
            height: height ?? 0,
            durationMs: durationMs ?? 0,
          );
        } else {
          final MediaRelinkIndex idx =
              index ??= await MediaRelinkIndexReader.read();
          match = idx.find(
            isVideo: isVideo,
            takenAt: takenAt,
            width: width,
            height: height,
            durationMs: durationMs,
          );
        }
        final String oldKey = '$refType:$oldRef';
        if (match == null) {
          unmatched++;
          if (unmatchedSamples.length < 30) {
            unmatchedSamples.add(<String, Object?>{
              'refValue': oldRef,
              'mediaType': mediaType,
              'shotAt': m['shotAt'],
              'width': width,
              'height': height,
            });
          }
          continue;
        }
        final String newKey = '$refType:${match.id}';
        oldKeyToNewKey[oldKey] = newKey;

        final int usedRaw = (m['usedStatus'] as int?) ?? 0;
        final int used = usedRaw.clamp(0, 1);
        final int? existingId = existingIdByKey[newKey];
        if (existingId != null) {
          if (overwrite) {
            await (db.update(db.photos)..where((Photos t) => t.id.equals(existingId)))
                .write(PhotosCompanion(
              title: Value(m['title'] as String?),
              usedStatus: Value(used),
              note: Value(m['note'] as String?),
              sourceAlbum: Value(m['sourceAlbum'] as String?),
              mediaType: Value(mediaType),
              durationMs: Value(durationMs),
              width: Value(width),
              height: Value(height),
              shotAt: Value(takenAt),
              updatedAt: Value(DateTime.now()),
            ));
            updated++;
          } else {
            skipped++;
          }
          photoIdByKey[newKey] = existingId;
        } else {
          final int newId = await db.photoDao.insert(PhotosCompanion.insert(
            mediaRefValue: match.id,
            mediaRefType: refType,
            title: Value(m['title'] as String?),
            usedStatus: Value(used),
            note: Value(m['note'] as String?),
            sourceAlbum: Value(m['sourceAlbum'] as String?),
            mediaType: Value(mediaType),
            durationMs: Value(durationMs),
            width: Value(width),
            height: Value(height),
            shotAt: Value(takenAt),
            createdAt: DateTime.tryParse((m['createdAt'] as String?) ?? '') ??
                DateTime.now(),
            updatedAt: DateTime.now(),
          ));
          existingIdByKey[newKey] = newId;
          photoIdByKey[newKey] = newId;
          inserted++;
        }
      }

      // 分类合并（与 BackupService.restore 同口径：id+名称一致→复用，同名→复用，
      // 否则新建；只给本次新建的分类补父级，不动本地已有分类的层级）。
      final List<CategoryRow> existingCats = await db.categoryDao.getAll();
      final Map<int, CategoryRow> existingById = <int, CategoryRow>{
        for (final CategoryRow row in existingCats) row.id: row,
      };
      final Map<String, int> nameToId = <String, int>{
        for (final CategoryRow row in existingCats) row.name: row.id,
      };
      final List<Map<String, Object?>> catItems = <Map<String, Object?>>[
        for (final Object? item in categories) item! as Map<String, Object?>,
      ];
      final Map<int, int> oldCatIdToLocal = <int, int>{};
      final Set<int> createdIds = <int>{};
      for (final Map<String, Object?> m in catItems) {
        final String name = m['name']! as String;
        final Object? rawOldId = m['id'];
        final int? oldId = rawOldId is int ? rawOldId : null;
        if (oldId != null && existingById[oldId]?.name == name) {
          oldCatIdToLocal[oldId] = oldId;
          nameToId.putIfAbsent(name, () => oldId);
          continue;
        }
        final int? sameName = nameToId[name];
        if (sameName != null) {
          if (oldId != null) oldCatIdToLocal[oldId] = sameName;
          continue;
        }
        final int newId = await db.categoryDao.insert(CategoriesCompanion.insert(
          name: name,
          colorHex: (m['colorHex'] as String?) ?? '#4CAF50',
          iconName: (m['iconName'] as String?) ?? 'folder',
          createEntityFolder: const Value(false),
          sortOrder: Value((m['sortOrder'] as int?) ?? 0),
          createdAt: DateTime.now(),
        ));
        nameToId[name] = newId;
        if (oldId != null) oldCatIdToLocal[oldId] = newId;
        createdIds.add(newId);
        categoriesAdded++;
      }
      for (final Map<String, Object?> m in catItems) {
        final Object? rawSelfId = m['id'];
        final int? selfOldId = rawSelfId is int ? rawSelfId : null;
        final int selfId =
            (selfOldId != null ? oldCatIdToLocal[selfOldId] : null) ??
                nameToId[m['name']! as String]!;
        if (!createdIds.contains(selfId)) continue;
        final Object? rawParentId = m['parentId'];
        final int? parentOldId = rawParentId is int ? rawParentId : null;
        final int? parentId = parentOldId != null
            ? oldCatIdToLocal[parentOldId]
            : (m['parentName'] as String?) == null
                ? null
                : nameToId[m['parentName'] as String];
        await (db.update(db.categories)
              ..where((Categories c) => c.id.equals(selfId)))
            .write(CategoriesCompanion(parentId: Value(parentId)));
      }

      // 关联：来源 refKey → 本机 refKey → 本机 photoId。
      for (final Object? item in links) {
        final List<Object?> pair = item! as List<Object?>;
        final String? oldRefKey = pair.isNotEmpty ? pair[0] as String? : null;
        final String? catName = pair.length > 1 ? pair[1] as String? : null;
        if (oldRefKey == null) continue;
        final String? newKey = oldKeyToNewKey[oldRefKey];
        final int? photoId = newKey == null ? null : photoIdByKey[newKey];
        int? categoryId;
        if (pair.length > 2) {
          final Object? rawCatId = pair[2];
          if (rawCatId is int) categoryId = oldCatIdToLocal[rawCatId];
        }
        categoryId ??= catName == null ? null : nameToId[catName];
        if (photoId == null || categoryId == null) continue;
        final int n = await db.photoCategoryDao.assign(photoId, categoryId);
        if (n > 0) linksAdded++;
      }
    });

    return <String, Object?>{
      'ok': true,
      'sourcePhotos': photos.length,
      'sourceCategories': categories.length,
      'sourceLinks': links.length,
      'inserted': inserted,
      'updated': updated,
      'skipped': skipped,
      'unmatched': unmatched,
      'categoriesAdded': categoriesAdded,
      'linksAdded': linksAdded,
      'unmatchedSamples': unmatchedSamples,
    };
  }
}
