import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/repositories/archive_repository.dart';
import 'package:work_photos/providers/database_provider.dart';
import 'package:work_photos/services/archive_service.dart';

/// 归档业务服务（入藏、应用交接包、状态刷新）。
final archiveServiceProvider = Provider<ArchiveService>((ref) {
  final AppDatabase db = ref.watch(appDatabaseProvider);
  return ArchiveService(db);
});

/// 卷索引仓储。
final archiveRepositoryProvider = Provider<ArchiveRepository>((ref) {
  return ref.watch(archiveServiceProvider).repository;
});

/// 馆藏列表（全部卷，按最后访问倒序）。
///
/// 这是"缓存视图"：真正的真相在各卷的 `library.json`。
/// 若索引与磁盘不一致，用馆藏页的「刷新」重建（见 [ArchiveService]）。
final volumeListProvider = FutureProvider<List<VolumeRow>>((ref) async {
  return ref.watch(archiveRepositoryProvider).listAll();
});

/// 各卷照片数量（一次查询拿全部，避免馆藏页 N+1）。
final volumePhotoCountsProvider =
    FutureProvider<Map<int, int>>((ref) async {
  return ref.watch(archiveRepositoryProvider).countPhotosByVolume();
});

/// 未入藏照片数（历史引用式数据，或用户把照片移出了卷）。
///
/// 产品要求：这类照片**不自动猜测归属**，只在馆藏页给出提示入口，
/// 由用户手工入藏——猜错会污染档案。
final unarchivedPhotoCountProvider = FutureProvider<int>((ref) async {
  return ref.watch(archiveRepositoryProvider).countUnarchived();
});

/// 单个卷（按本地 id）。供卷内页读取卷名等信息。
final volumeByIdProvider =
    FutureProvider.family<VolumeRow?, int>((ref, int localId) async {
  return ref.watch(archiveRepositoryProvider).findById(localId);
});
