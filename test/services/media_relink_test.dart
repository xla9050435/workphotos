import 'package:flutter_test/flutter_test.dart';

import 'package:work_photos/services/media_relink.dart';

/// 换机 / 媒体库重建后的引用重绑匹配测试。
///
/// 背景：`AssetEntity.id` 是 Android MediaStore 的 `_id`（设备本地自增主键），
/// 换机后全部重排。重绑只能靠元数据（拍摄时间 / 类型 / 宽高 / 时长）找唯一
/// 匹配，**宁可返回 null 让照片继续隐藏，也不能绑错**。
void main() {
  final DateTime t0 = DateTime(2026, 5, 1, 10, 0, 0);

  MediaAssetRef asset({
    required String id,
    DateTime? takenAt,
    bool isVideo = false,
    int width = 4000,
    int height = 3000,
    int durationMs = 0,
  }) {
    return MediaAssetRef(
      id: id,
      takenAt: takenAt ?? t0,
      isVideo: isVideo,
      width: width,
      height: height,
      durationMs: durationMs,
    );
  }

  group('MediaRelinkIndex.find', () {
    test('拍摄时间唯一 → 返回新 id', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '101'),
        asset(id: '102', takenAt: t0.add(const Duration(hours: 1))),
      ]);
      final MediaAssetRef? hit = index.find(
        isVideo: false,
        takenAt: t0,
        width: 4000,
        height: 3000,
      );
      expect(hit?.id, '101');
    });

    test('拍摄时间差 1 秒以内仍匹配（秒级存储 + 搬家挪动 mtime）', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '201', takenAt: t0.add(const Duration(seconds: 1))),
      ]);
      final MediaAssetRef? hit =
          index.find(isVideo: false, takenAt: t0, width: 4000, height: 3000);
      expect(hit?.id, '201');
    });

    test('拍摄时间差超过容差 → 不匹配', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '301', takenAt: t0.add(const Duration(seconds: 5))),
      ]);
      expect(
        index.find(isVideo: false, takenAt: t0, width: 4000, height: 3000),
        isNull,
      );
    });

    test('同秒有多个候选 → 返回 null（不猜，避免绑错）', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '401'),
        asset(id: '402'),
      ]);
      expect(
        index.find(isVideo: false, takenAt: t0, width: 4000, height: 3000),
        isNull,
      );
    });

    test('同秒候选可用宽高区分 → 仍能唯一匹配', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '501', width: 4000, height: 3000),
        asset(id: '502', width: 1920, height: 1080),
      ]);
      final MediaAssetRef? hit =
          index.find(isVideo: false, takenAt: t0, width: 1920, height: 1080);
      expect(hit?.id, '502');
    });

    test('宽高允许对调（EXIF 旋转方向差异）', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '601', width: 3000, height: 4000),
      ]);
      final MediaAssetRef? hit =
          index.find(isVideo: false, takenAt: t0, width: 4000, height: 3000);
      expect(hit?.id, '601');
    });

    test('图片与视频不混绑', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '701', isVideo: true, durationMs: 8000),
      ]);
      expect(
        index.find(isVideo: false, takenAt: t0, width: 4000, height: 3000),
        isNull,
      );
    });

    test('视频时长超出容差 → 不匹配，容差内 → 匹配', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '801', isVideo: true, durationMs: 8000),
      ]);
      expect(
        index.find(
            isVideo: true, takenAt: t0, width: 4000, height: 3000, durationMs: 8000),
        isNotNull,
      );
      expect(
        index.find(
            isVideo: true, takenAt: t0, width: 4000, height: 3000, durationMs: 20000),
        isNull,
      );
    });

    test('数据库没有拍摄时间（老数据）→ 不猜，返回 null', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '901'),
      ]);
      expect(
        index.find(isVideo: false, takenAt: null, width: 4000, height: 3000),
        isNull,
      );
    });

    test('assetCount 统计正确', () {
      final MediaRelinkIndex index = MediaRelinkIndex.fromAssets(<MediaAssetRef>[
        asset(id: '1'),
        asset(id: '2', takenAt: t0.add(const Duration(seconds: 10))),
      ]);
      expect(index.assetCount, 2);
    });
  });

  group('mediaAssetMatches', () {
    test('同类型/同尺寸/同时间 → true', () {
      final MediaAssetRef a = asset(id: '1');
      expect(
        mediaAssetMatches(
          asset: a,
          isVideo: false,
          takenAt: t0,
          width: 4000,
          height: 3000,
        ),
        isTrue,
      );
    });

    test('记录缺少宽高时只按类型与时间判断', () {
      final MediaAssetRef a = asset(id: '1');
      expect(
        mediaAssetMatches(asset: a, isVideo: false, takenAt: t0),
        isTrue,
      );
    });

    test('宽高不符 → false', () {
      final MediaAssetRef a = asset(id: '1');
      expect(
        mediaAssetMatches(
          asset: a,
          isVideo: false,
          takenAt: t0,
          width: 100,
          height: 100,
        ),
        isFalse,
      );
    });
  });
}
