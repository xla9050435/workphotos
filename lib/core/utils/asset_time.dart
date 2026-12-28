import 'package:photo_manager/photo_manager.dart' as pm;

/// 资产「拍摄/内容时间」的唯一口径：导入页分组排序、筛选、写入 shotAt、
/// 详情信息面板等所有展示照片时间的地方都用它，不要再直接用
/// [pm.AssetEntity.createDateTime]。
///
/// ## 为什么 `createDateTime` 不够用
///
/// photo_manager 3.x 的 Android 实现（`CursorExtensions.kt` 的
/// `toAssetEntity`）是这么算的：
///
/// ```kotlin
/// var tmpTime = getLong(DATE_TAKEN) / 1000          // 拍摄时间（EXIF）
/// if (tmpTime == 0L) tmpTime = getLong(DATE_ADDED)  // 为空时回退「入库时间」
/// ```
///
/// `DATE_TAKEN` 对相机照片是拍摄时刻，但**截图、微信/QQ/Twitter 保存的图**
/// 经常没有 EXIF（`DATE_TAKEN` 为 NULL）。这些文件一旦被重新入库/重扫
/// （从备份恢复、回收站恢复、换机迁移、媒体库重建等），`DATE_ADDED`
/// 会变成「今天」→ `createDateTime` 跟着变成最新日期：
/// 旧照片全被归到今天的日期分组里，原日期分组里反而找不到。
///
/// 真正的原始时间还在文件 mtime（MediaStore `DATE_MODIFIED` →
/// [pm.AssetEntity.modifiedDateTime]）以及文件名里（`Screenshot_2025-07-24-…`、
/// `wx_camera_1671841680…`）。
///
/// ## 判据
///
/// 只有当 [pm.AssetEntity.createDateTime] **明显晚于** mtime（>1 天）时才
/// 认定它落到了「DATE_ADDED 回退」分支，改用 [pm.AssetEntity.modifiedDateTime]：
///
/// - 正常相机照片：DATE_TAKEN ≈ 文件 mtime（相差秒级）→ 用 createDateTime；
/// - 编辑/修图后的照片：mtime 晚于拍摄时间 → createDateTime 更早 → 仍用
///   createDateTime（保留真实拍摄时间）；
/// - 重新入库的无 EXIF 旧图：createDateTime = 入库日，远晚于 mtime（原始
///   日期）→ 用 mtime，恢复真实拍摄日期。
///
/// [pm.AssetEntity.modifiedDateTime] 为 0（异常/无法读取）时不做替换。
DateTime assetTakenTime(pm.AssetEntity entity) {
  final DateTime created = entity.createDateTime;
  final DateTime modified = entity.modifiedDateTime;
  final bool hasModified = modified.millisecondsSinceEpoch > 0 &&
      modified.year > 1970; // epoch 0 = 缺失，不能当真实时间
  if (!hasModified) return created;

  // createDateTime 本身缺失（epoch 0 / 秒级 0）：用 mtime 兜底。
  if (created.millisecondsSinceEpoch <= 0 ||
      created.year <= 1970 ||
      created.millisecondsSinceEpoch < 1000 * 1000) {
    return modified;
  }

  // create 比 mtime 晚了超过 1 天：create 只可能是 DATE_ADDED（入库时间）。
  if (created.difference(modified) > const Duration(days: 1)) {
    return modified;
  }
  return created;
}
