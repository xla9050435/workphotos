import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/data/db/app_database.dart';
// appDatabaseProvider 定义于 providers/database_provider.dart。
import 'package:work_photos/providers/database_provider.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/data/models/used_status.dart';
import 'package:work_photos/data/repositories/photo_repository.dart';

/// 照片仓储 Provider。
final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  final AppDatabase db = ref.watch(appDatabaseProvider);
  return PhotoRepository(db);
});

/// 照片列表过滤条件。
///
/// 作为 [photoListProvider] 的 family 键，需实现相等性。
///
/// - [categoryId] / [status]：分类与已用状态（仓储层 SQL 过滤）；
/// - [date] / [weekday]：按拍摄日期（同天）或星期几过滤（仓储层 Dart 过滤，
///   因数据库无星期列，且 [date] 需忽略时分秒比较，统一在映射后处理）。
class PhotoFilter {
  final int? categoryId;
  final UsedStatus? status;
  final DateTime? date;
  final int? weekday;

  /// 仅看「未归入任何分类」的照片。
  ///
  /// 与 [categoryId] **互斥**：`onlyUncategorized == true` 时 [categoryId]
  /// 必须为 null（"未分类"与"某个分类"不可能同时成立）。筛选条三个芯片
  /// （全部分类 / 某个分类 / 未分类）的唯一真相就是这两个字段的组合：
  /// - 全部分类：`categoryId == null && !onlyUncategorized`
  /// - 某个分类：`categoryId == id && !onlyUncategorized`
  /// - 未分类：  `categoryId == null &&  onlyUncategorized`
  final bool onlyUncategorized;

  /// 仅看某卷内的照片（v6 多卷宗）。null = 不按卷过滤（全馆/未入藏混合视图）。
  ///
  /// 由「馆藏 → 某卷」把 `volumes.id` 传进来；手机端没有卷概念，恒为 null。
  final int? volumeId;

  const PhotoFilter({
    this.categoryId,
    this.status,
    this.date,
    this.weekday,
    this.onlyUncategorized = false,
    this.volumeId,
  });

  /// 复制并覆盖部分字段（用于"在全局筛选条件上叠加卷过滤"）。
  PhotoFilter copyWith({int? volumeId}) => PhotoFilter(
        categoryId: categoryId,
        status: status,
        date: date,
        weekday: weekday,
        onlyUncategorized: onlyUncategorized,
        volumeId: volumeId ?? this.volumeId,
      );

  /// 日期的「天」粒度键（忽略时分秒），用于在 [==] / [hashCode] 中比较。
  static int? _dayKey(DateTime? d) =>
      d == null ? null : d.year * 10000 + d.month * 100 + d.day;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PhotoFilter &&
          categoryId == other.categoryId &&
          status == other.status &&
          _dayKey(date) == _dayKey(other.date) &&
          weekday == other.weekday &&
          onlyUncategorized == other.onlyUncategorized &&
          volumeId == other.volumeId;

  @override
  int get hashCode =>
      categoryId.hashCode ^
      status.hashCode ^
      _dayKey(date).hashCode ^
      weekday.hashCode ^
      onlyUncategorized.hashCode ^
      volumeId.hashCode;
}

/// 照片列表（流式），按 [filter] 过滤。
///
/// autoDispose：切换分类/筛选会不断产生新的 family 成员，不释放的话
/// 每个成员都会常驻一条 drift 查询流订阅。网格页 `ref.watch` 期间保持存活，
/// 离开后自动回收；其他页面若需取数，必须 `watch` 同一个 filter 实例
/// （`gridFilterProvider`）而不是临时构造一个新的 `PhotoFilter()`。
final photoListProvider =
    StreamProvider.autoDispose.family<List<Photo>, PhotoFilter>((ref, filter) {
  final PhotoRepository repo = ref.watch(photoRepositoryProvider);
  return repo.watchByFilter(
    categoryId: filter.categoryId,
    status: filter.status,
    date: filter.date,
    weekday: filter.weekday,
    onlyUncategorized: filter.onlyUncategorized,
    volumeId: filter.volumeId,
  );
});

/// 网格页当前过滤条件（UI 可切换 全部 / 已用 / 未用）。
final gridFilterProvider =
    StateProvider<PhotoFilter>((ref) => const PhotoFilter());

/// 已导入的媒体引用值集合（导入页用来标注「已导入」与「只看未导入」）。
///
/// 直接观察 photos 表而不是 photoListProvider：后者带日期/分类等筛选，
/// 不能代表「库里全部已导入项」。
final importedRefsProvider = StreamProvider<Set<String>>((ref) {
  final AppDatabase db = ref.watch(appDatabaseProvider);
  return db.photoDao.watchImportedRefValues();
});

/// 单张照片详情（按 id）。供 [PhotoDetailPage] 使用；标记已用后
/// 由页面 [ref.invalidate] 触发刷新。
///
/// 用 autoDispose：详情页关闭后释放该 id 的缓存，否则浏览过的每张照片
/// 都会在容器里永久驻留一条记录（按 id 无界增长）。
final photoDetailProvider =
    FutureProvider.autoDispose.family<Photo?, int>((ref, int id) {
  final PhotoRepository repo = ref.watch(photoRepositoryProvider);
  return repo.futureById(id);
});
