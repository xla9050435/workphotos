import 'package:photo_manager/photo_manager.dart' as pm;

import 'package:work_photos/core/utils/asset_time.dart';

/// 重绑匹配所需的资产最小信息集。
///
/// 单独抽出来是为了让索引与匹配逻辑可以脱离 photo_manager 做纯 Dart 单测
/// （[pm.AssetEntity] 无法在普通单测里构造）。
class MediaAssetRef {
  final String id;
  final DateTime takenAt;
  final bool isVideo;
  final int width;
  final int height;
  final int durationMs;

  const MediaAssetRef({
    required this.id,
    required this.takenAt,
    required this.isVideo,
    required this.width,
    required this.height,
    required this.durationMs,
  });

  /// 从 photo_manager 实体提取（拍摄时间口径与导入时一致，见 [assetTakenTime]）。
  factory MediaAssetRef.fromEntity(pm.AssetEntity e) {
    final bool isVideo = e.type == pm.AssetType.video;
    return MediaAssetRef(
      id: e.id,
      takenAt: assetTakenTime(e),
      isVideo: isVideo,
      width: e.width,
      height: e.height,
      durationMs: isVideo ? e.videoDuration.inMilliseconds : 0,
    );
  }
}

/// 拍摄时间容差：手机搬家复制文件可能把 mtime 挪动一两秒；
/// 数据库里 shot_at 也只存到秒（毫秒被截断）。
const int _kTakenToleranceSeconds = 2;

/// 判断一条资产是否与目标照片元数据一致。
///
/// 只做「可能是同一张」的必要条件检验：类型、宽高（允许 EXIF 旋转导致的对调）、
/// 视频时长、拍摄时间。全部字段缺失时（老数据没有 shot_at / 宽高）只能要求
/// 类型一致——调用方据此自行决定是否信任。
bool mediaAssetMatches({
  required MediaAssetRef asset,
  required bool isVideo,
  DateTime? takenAt,
  int? width,
  int? height,
  int? durationMs,
}) {
  if (asset.isVideo != isVideo) return false;
  if (width != null && height != null && asset.width > 0 && asset.height > 0) {
    final bool same =
        (asset.width == width && asset.height == height) ||
            (asset.width == height && asset.height == width);
    if (!same) return false;
  }
  if (isVideo && durationMs != null && asset.durationMs > 0 && durationMs > 0) {
    if ((asset.durationMs - durationMs).abs() > 1000) return false;
  }
  if (takenAt != null) {
    final int diff = (asset.takenAt.millisecondsSinceEpoch -
            takenAt.millisecondsSinceEpoch)
        .abs();
    if (diff > _kTakenToleranceSeconds * 1000) return false;
  }
  return true;
}

/// 按拍摄时间分桶的媒体库索引（用于换机 / 媒体库重建后的引用重绑）。
class MediaRelinkIndex {
  final Map<int, List<MediaAssetRef>> _bySecond;

  MediaRelinkIndex._(this._bySecond);

  factory MediaRelinkIndex.fromAssets(Iterable<MediaAssetRef> assets) {
    final Map<int, List<MediaAssetRef>> bySecond = <int, List<MediaAssetRef>>{};
    for (final MediaAssetRef asset in assets) {
      final int key = asset.takenAt.millisecondsSinceEpoch ~/ 1000;
      (bySecond[key] ??= <MediaAssetRef>[]).add(asset);
    }
    return MediaRelinkIndex._(bySecond);
  }

  /// 资产总数（调试/测试用）。
  int get assetCount =>
      _bySecond.values.fold<int>(0, (int sum, List<MediaAssetRef> l) => sum + l.length);

  /// 找**唯一**匹配的资产。
  ///
  /// 找不到、或有多个候选同时匹配（同秒连拍、同尺寸）→ 返回 null。
  /// 宁可不绑让那张照片继续隐藏，也不能绑错把别人的照片顶上来。
  MediaAssetRef? find({
    required bool isVideo,
    DateTime? takenAt,
    int? width,
    int? height,
    int? durationMs,
  }) {
    if (takenAt == null) return null; // 没有可靠键，不猜
    final int base = takenAt.millisecondsSinceEpoch ~/ 1000;
    MediaAssetRef? hit;
    for (int d = -_kTakenToleranceSeconds;
        d <= _kTakenToleranceSeconds;
        d++) {
      final List<MediaAssetRef>? bucket = _bySecond[base + d];
      if (bucket == null) continue;
      for (final MediaAssetRef asset in bucket) {
        if (!mediaAssetMatches(
          asset: asset,
          isVideo: isVideo,
          takenAt: takenAt,
          width: width,
          height: height,
          durationMs: durationMs,
        )) {
          continue;
        }
        if (hit != null) return null; // 多于一个候选：不猜
        hit = asset;
      }
    }
    return hit;
  }
}

/// 从当前设备的系统媒体库里枚举全部资产，建立重绑索引。
///
/// 只在检测到「引用大面积失效」（换机 / 恢复备份后 MediaStore 重建）时调用，
/// 不在正常启动路径上，避免每次开 App 都扫一遍图库。
class MediaRelinkIndexReader {
  MediaRelinkIndexReader._();

  static const int _pageSize = 500;

  static Future<MediaRelinkIndex> read() async {
    final List<MediaAssetRef> assets = <MediaAssetRef>[];
    final List<pm.AssetPathEntity> paths =
        await pm.PhotoManager.getAssetPathList(
      type: pm.RequestType.common,
      onlyAll: true,
    );
    for (final pm.AssetPathEntity path in paths) {
      int page = 0;
      while (true) {
        final List<pm.AssetEntity> batch =
            await path.getAssetListPaged(page: page, size: _pageSize);
        if (batch.isEmpty) break;
        for (final pm.AssetEntity e in batch) {
          final bool isVideo = e.type == pm.AssetType.video;
          assets.add(MediaAssetRef(
            id: e.id,
            takenAt: assetTakenTime(e),
            isVideo: isVideo,
            width: e.width,
            height: e.height,
            durationMs: isVideo ? e.videoDuration.inMilliseconds : 0,
          ));
        }
        if (batch.length < _pageSize) break;
        page++;
      }
    }
    return MediaRelinkIndex.fromAssets(assets);
  }
}
