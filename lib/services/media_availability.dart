import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart' as pm;

import 'package:work_photos/core/utils/media_ref.dart';
import 'package:work_photos/data/db/app_database.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/providers/database_provider.dart';
import 'package:work_photos/services/media_relink.dart';

/// 照片「源文件是否还存在」的会话级状态（失效照片 id 集合）。
///
/// ## 为什么需要它
///
/// 本 App 是**引用式**管理：`photos` 表里只存引用（`AssetEntity.id` 或绝对
/// 路径），不拷贝字节。用户从系统相册/文件管理器删掉原文件后，数据库那行
/// 还在，`photoListProvider` 又是纯 SQL 流、不校验文件是否存在，于是网格里
/// 只剩一排「破图」占位块。产品要求：**文件已经没有的照片干脆不显示**
/// （不是显示占位图，也不删数据库记录——文件若将来恢复，记录还能再用）。
///
/// ## 两条互相补位的通道
///
/// 1. **主动校验**（[verify]）：列表数据变化时，按 `batch` 条一批、并发 6 条
///    去问平台「这些引用还在不在」。只查「还没校验过」的（[_verifiedOk] /
///    [_verifiedMissing] 去重），避免一次把几千张全查一遍。
/// 2. **被动回报**（[markMissing]）：缩略图渲染时已经确定文件不存在
///    （`AssetEntity.fromId` 返回 null / 文件不存在）就顺手报上来，
///    滚动到哪校验到哪，不必等主动校验走到那里。
///
/// 两者都只往 [state] 里加「失效 id」，相册页按它过滤，改动范围最小。
///
/// ## 换机 / 媒体库重建后的引用重绑（[media_relink.dart]）
///
/// `AssetEntity.id` 在 Android 上是 MediaStore 的 `_id`——**设备本地自增
/// 主键**。换手机（或恢复备份、清除媒体存储）后 MediaStore 重建，所有照片
/// 的 `_id` 都会重排：数据库里存的旧 id 要么查不到实体（fromId 返回 null），
/// 要么更糟——撞上了别的照片的 id（fromId 返回另一张图）。
///
/// 若不做处理，[verify] 会把每条旧引用都判成「文件已删」，整个相册被过滤成
/// 空态（用户看到「照片一打开都在，然后一张张消失」）。所以：
///
/// - 校验时不能只看 `entity != null`，还要用元数据（拍摄时间 / 类型 / 宽高 /
///   时长）核对取回来的实体**是不是同一张**（[mediaAssetMatches]）；
/// - 核对失败不直接判死，先按元数据在当前媒体库里找唯一匹配并**改写数据库
///   引用**（[MediaRelinkIndex]），找到就当作可用——分类、已用状态等业务
///   数据全部保留，用户不需要重新导入。
class MediaAvailability extends StateNotifier<Set<int>> {
  MediaAvailability({AppDatabase? db})
      : _db = db,
        super(const <int>{});

  /// 数据库（用于重绑时改写 media_ref_value）。为 null 时只做校验不重绑
  /// （单测可以不带库直接构造）。
  final AppDatabase? _db;

  /// 每批校验条数上限（默认 40）。
  ///
  /// 取值权衡：太小则大相册要很久才能把失效率降下来；太大则列表一变化就
  /// 卡一批平台调用（`AssetEntity.fromId` 是 MethodChannel 往返）。
  static const int defaultBatch = 40;

  /// 并发上限。photo_manager 的调用会串到平台线程，6 条既能压住 RTT 又不会
  /// 把 MethodChannel 塞爆。
  static const int _concurrency = 6;

  /// 已校验过、**确认可用**的引用键（`type:value`）。
  final Set<String> _verifiedOk = <String>{};

  /// 已校验过、**确认失效**的引用键。
  final Set<String> _verifiedMissing = <String>{};

  /// 当前媒体库的重绑索引（懒构建，整个会话复用一份；构建失败缓存 null）。
  Future<MediaRelinkIndex?>? _indexFuture;

  /// 本次会话是否已做过「换机 / 媒体库重建」检测（只做一次）。
  bool _massCheckDone = false;

  /// 引用键：用引用值与类型做键（同一张照片换 id 就是另一个引用）。
  String _keyOf(Photo photo) =>
      '${photo.mediaRef.type.value}:${photo.mediaRef.value}';

  /// 上报「这张照片的源文件已失效」。
  ///
  /// 缩略图组件在确定文件不存在时调用；重复上报幂等。
  void markMissing(int? photoId) {
    if (photoId == null) return;
    if (state.contains(photoId)) return;
    if (!mounted) return;
    state = <int>{...state, photoId};
  }

  /// 上报「这张照片可用」（例如用户重新把文件放回来了）。
  void markPresent(int? photoId) {
    if (photoId == null) return;
    if (!state.contains(photoId)) return;
    if (!mounted) return;
    state = <int>{...state}..remove(photoId);
  }

  /// 懒加载重绑索引。失败时返回 null（本次会话不再反复重试，
  /// 避免每张失效照片都触发一次全库扫描）。
  Future<MediaRelinkIndex?> _index() {
    return _indexFuture ??= MediaRelinkIndexReader.read()
        .then<MediaRelinkIndex?>((MediaRelinkIndex i) => i)
        .catchError((Object _) => null);
  }

  /// 校验一批「还没校验过」的照片（从列表头部往后取，头部是最新的照片）。
  ///
  /// 失败/异常一律按**可用**处理：宁可多显示一张占位图，也不要因为一次平台
  /// 异常把用户的照片藏起来——「照片莫名消失」比「一张破图」严重得多。
  Future<void> verify(List<Photo> photos, {int batch = defaultBatch}) async {
    if (photos.isEmpty || batch <= 0) return;
    if (!mounted) return;

    // 权限守卫（必须有）：权限被收回时，`AssetEntity.fromId` 对**所有** id
    // 都会返回 null（拿不到实体）。若照常校验，会把整个相册一次性判成
    // 「全部失效」——用户看到相册凭空清空，比破图可怕得多。
    // 只有在拿到完整/部分访问权限时才认为 null 代表「文件真的没了」。
    try {
      // 只**读**当前权限状态（`getPermissionState` 不会弹系统授权框，
      // 和 `requestPermissionExtend` 不同）——这里是后台校验，不能打扰用户。
      // 选项沿用默认值：Android 请求「图片 + 视频」（RequestType.common），
      // 与本 App 的媒体类型一致。
      final pm.PermissionState ps = await pm.PhotoManager.getPermissionState(
        requestOption: const pm.PermissionRequestOption(),
      );
      if (!ps.hasAccess) return;
    } catch (_) {
      return; // 连权限都问不到：本次不校验
    }

    // 换机 / 媒体库重建检测（会话内只做一次）。
    //
    // 抽样前几条引用：若**全部**对不上（取不到实体，或取到的实体元数据与
    // 记录不符），就是整个媒体库的 id 重排了，此时按元数据做一次全库重绑，
    // 而不是把几千条记录逐批判成「已删除」。
    if (!_massCheckDone) {
      _massCheckDone = true;
      final bool relinked = await _relinkAfterDeviceChange(photos);
      if (!mounted) return;
      if (relinked) return; // 写库会触发列表流重建，下一轮 verify 再按新引用校验
    }

    // 挑出本批待校验项（跳过已校验过的引用）。
    final List<Photo> todo = <Photo>[];
    for (final Photo p in photos) {
      if (todo.length >= batch) break;
      final String key = _keyOf(p);
      if (_verifiedOk.contains(key) || _verifiedMissing.contains(key)) continue;
      todo.add(p);
    }
    if (todo.isEmpty) return;

    // 并发 6 条：用「共享游标 + worker」池，避免 40 次串行 await。
    // 游标自增与取值之间没有 await，Dart 单线程模型下不会被其它 worker
    // 插进来抢同一个下标。
    int cursor = 0;
    Future<void> worker() async {
      while (cursor < todo.length) {
        final Photo p = todo[cursor];
        cursor++;
        final String? resolved = await _resolve(p);
        _record(p, resolved);
      }
    }

    await Future.wait(<Future<void>>[
      for (int i = 0; i < _concurrency; i++) worker(),
    ]);
  }

  /// 判断一条引用当前是否**确实指向同一张照片**（能取到实体且元数据吻合）。
  ///
  /// 光看 `entity != null` 不够：换机后旧 id 可能撞上别的照片的 id，
  /// `fromId` 会成功返回另一张图，显示出来就是「照片全变了」。
  Future<bool> _isRefAlive(Photo photo) async {
    try {
      if (!photo.mediaRef.isUri) {
        return await File(photo.mediaRef.value).exists();
      }
      final pm.AssetEntity? e =
          await pm.AssetEntity.fromId(photo.mediaRef.value);
      if (e == null) return false;
      return mediaAssetMatches(
        asset: MediaAssetRef.fromEntity(e),
        isVideo: photo.isVideo,
        takenAt: photo.shotAt,
        width: photo.width,
        height: photo.height,
        durationMs: photo.durationMs,
      );
    } catch (_) {
      return true; // 异常按可用处理
    }
  }

  /// 换机 / 媒体库重建时，按元数据把全部失效引用重绑到新机的媒体库 id。
  ///
  /// 返回 true 表示确实改写了一批引用（调用方应等列表流刷新后再校验）。
  Future<bool> _relinkAfterDeviceChange(List<Photo> photos) async {
    final AppDatabase? db = _db;
    if (db == null) return false;

    // 抽样前 5 条 uri 引用；全部对不上才认定是「换机 / 媒体库重建」，
    // 否则只是个别文件被删，走逐条校验即可。
    final List<Photo> sample = <Photo>[];
    for (final Photo p in photos) {
      if (!p.mediaRef.isUri) continue;
      sample.add(p);
      if (sample.length >= 5) break;
    }
    if (sample.isEmpty) return false;

    int broken = 0;
    for (final Photo p in sample) {
      if (!await _isRefAlive(p)) broken++;
    }
    if (broken < sample.length) return false;

    final MediaRelinkIndex? index = await _index();
    if (index == null) return false;

    int relinked = 0;
    try {
      final List<PhotoRow> rows = await db.photoDao.all();
      for (final PhotoRow row in rows) {
        if (row.mediaRefType != 'uri') continue;
        final MediaAssetRef? match = index.find(
          isVideo: row.mediaType == 'video',
          takenAt: row.shotAt,
          width: row.width,
          height: row.height,
          durationMs: row.durationMs,
        );
        if (match == null || match.id == row.mediaRefValue) continue;
        await db.photoDao.updateMediaRefValue(row.id, match.id);
        relinked++;
      }
    } catch (_) {
      return false;
    }

    if (relinked > 0) {
      // 引用已全部改写：清掉旧的校验缓存与失效标记，让列表按新引用重新渲染。
      _verifiedOk.clear();
      _verifiedMissing.clear();
      if (mounted) state = const <int>{};
      return true;
    }
    return false;
  }

  /// 校验单条引用：返回**最终可用**的引用值（可能因重绑而变），失效返回 null。
  Future<String?> _resolve(Photo photo) async {
    final MediaRef ref = photo.mediaRef;
    if (!ref.isUri) {
      try {
        return await File(ref.value).exists() ? ref.value : null;
      } catch (_) {
        return ref.value; // 校验异常按可用处理
      }
    }
    try {
      final pm.AssetEntity? entity = await pm.AssetEntity.fromId(ref.value);
      if (entity != null &&
          mediaAssetMatches(
            asset: MediaAssetRef.fromEntity(entity),
            isVideo: photo.isVideo,
            takenAt: photo.shotAt,
            width: photo.width,
            height: photo.height,
            durationMs: photo.durationMs,
          )) {
        return ref.value;
      }
      // 取不到实体，或取到的不是同一张（换机后 id 重排 / 撞车）：
      // 尝试按元数据在当前媒体库里找唯一匹配，找到就改写数据库引用。
      final MediaRelinkIndex? index = await _index();
      final MediaAssetRef? match = index?.find(
        isVideo: photo.isVideo,
        takenAt: photo.shotAt,
        width: photo.width,
        height: photo.height,
        durationMs: photo.durationMs,
      );
      if (match != null) {
        final int? photoId = photo.id;
        if (photoId != null) {
          await _db?.photoDao.updateMediaRefValue(photoId, match.id);
        }
        return match.id;
      }
      return null;
    } catch (_) {
      return ref.value; // 校验异常按可用处理（见 verify 的说明）
    }
  }

  /// 记录校验结果，必要时更新 [state]。
  void _record(Photo photo, String? resolved) {
    final String key = _keyOf(photo);
    if (resolved != null) {
      _verifiedOk.add(key);
      _verifiedMissing.remove(key);
      // 重绑后引用变了：新键也记成已校验，避免下一轮又把它当成新照片重查。
      if (resolved != photo.mediaRef.value) {
        _verifiedOk.add('${photo.mediaRef.type.value}:$resolved');
      }
    } else {
      _verifiedMissing.add(key);
      _verifiedOk.remove(key);
    }
    final int? id = photo.id;
    if (id == null) return;
    if (resolved != null) {
      markPresent(id);
    } else {
      markMissing(id);
    }
  }
}

/// 失效照片 id 集合（相册页按它过滤展示）。
///
/// 只在相册页与缩略图组件之间流转：本 Provider 不写数据库、不发网络请求，
/// 纯内存状态，App 重启后重新校验。
final mediaAvailabilityProvider =
    StateNotifierProvider<MediaAvailability, Set<int>>((ref) {
  final AppDatabase db = ref.watch(appDatabaseProvider);
  return MediaAvailability(db: db);
});
