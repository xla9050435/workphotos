/// 入藏匹配引擎：把交接包里的档案记录对到磁盘上的真实文件。
///
/// 本文件为**纯 Dart**，不依赖 Flutter，可独立运行验证。
///
/// ## 三类匹配结果，绝不静默将就
///
/// | 结果 | 判定 | 处理 |
/// |---|---|---|
/// | 强匹配 strong | quickHash 完全一致 | 直接写入分类/已用/备注 |
/// | 中匹配 medium | 文件名 + 大小一致（内容可能被重新编码） | 写入但标注 `matchConfidence=medium`，UI 浅色提示 |
/// | 待确认 ambiguous | 同一指纹/同一名字命中多个文件 | 交由用户决定，不自动选 |
///
/// 剩下两类也要如实报告：
/// - 有文件无档案：多出来的文件（正常，照常入藏，只是没有分类）；
/// - 有档案无文件：照片没传过来（或传输工具改了名/压缩了）。
///
/// **档案系统里"错了但不知道"是最坏的结果**，所以宁可多报也不自动凑合。
library;

import 'dir_manifest.dart';
import 'relay_package.dart';
import 'volume_meta.dart';
import 'volume_scan.dart';

/// 匹配质量。
enum MatchQuality {
  /// 内容指纹完全一致。
  strong,

  /// 文件名 + 大小一致，内容可能被重新编码。
  medium,
}

/// 一次成功匹配。
class MatchedPair {
  final ScannedFile file;
  final RelayItem record;
  final MatchQuality quality;

  const MatchedPair({
    required this.file,
    required this.record,
    required this.quality,
  });
}

/// 待确认（一对多）。
class AmbiguousGroup {
  final RelayItem record;

  /// 可能对应的候选文件（多于一个）。
  final List<ScannedFile> candidates;

  /// 命中原因：`quickHash` 或 `nameSize`。
  final String reason;

  const AmbiguousGroup({
    required this.record,
    required this.candidates,
    required this.reason,
  });
}

/// 匹配结果汇总。
class MatchOutcome {
  final List<MatchedPair> strong;
  final List<MatchedPair> medium;
  final List<AmbiguousGroup> ambiguous;

  /// 磁盘上有、但交接包里没有对应档案的文件。
  final List<ScannedFile> filesWithoutRecord;

  /// 交接包里有、但磁盘上找不到对应文件的记录。
  final List<RelayItem> recordsWithoutFile;

  const MatchOutcome({
    this.strong = const <MatchedPair>[],
    this.medium = const <MatchedPair>[],
    this.ambiguous = const <AmbiguousGroup>[],
    this.filesWithoutRecord = const <ScannedFile>[],
    this.recordsWithoutFile = const <RelayItem>[],
  });

  int get totalFiles =>
      strong.length +
      medium.length +
      ambiguous.fold<int>(0, (int s, AmbiguousGroup g) => s + g.candidates.length) +
      filesWithoutRecord.length;

  int get totalRecords =>
      strong.length + medium.length + ambiguous.length + recordsWithoutFile.length;

  /// 自动可用的匹配数（强 + 中）。
  int get autoMatched => strong.length + medium.length;

  /// 匹配率（按档案记录口径），用于给用户一个直观判断。
  double get matchRate {
    if (totalRecords == 0) return 0;
    return autoMatched / totalRecords;
  }

  /// 生成给人看的一句话诊断（UI 直接展示）。
  ///
  /// 特别地：若匹配率极低且有大量 `recordsWithoutFile`，最可能的原因是
  /// **用户用微信/QQ 传了照片**（会压缩并改名，导致指纹全变）。这条提示必须出现，
  /// 否则用户只会觉得"软件坏了"。
  String diagnose() {
    if (totalRecords == 0) return '交接包里没有档案记录。';
    final int rate = (matchRate * 100).round();
    final StringBuffer buf = StringBuffer('匹配率 $rate%（强匹配 ${strong.length}，'
        '可能匹配 ${medium.length}，待确认 ${ambiguous.length}）。');
    if (rate < 60 && recordsWithoutFile.length > totalRecords * 0.4) {
      buf.write(' 大量档案找不到对应文件 —— 若你是用微信/QQ 发送的照片，'
          '图片会被压缩并改名，指纹已改变，无法自动匹配。'
          '请改用 LocalSend、虾传或数据线传输原图。');
    } else if (ambiguous.isNotEmpty) {
      buf.write(' 有 ${ambiguous.length} 条记录对应多个候选文件，请逐条确认。');
    }
    return buf.toString();
  }
}

/// 匹配引擎。
class MatchEngine {
  MatchEngine._();

  /// 执行匹配。
  ///
  /// [files] 必须已计算好 [ScannedFile] 对应的 quickHash，通过 [hashByRelPath]
  /// 传入（键为 `relPath`）。未提供指纹的文件只能参与"文件名 + 大小"匹配。
  static MatchOutcome run({
    required List<ScannedFile> files,
    required RelayPackage pkg,
    Map<String, String?> hashByRelPath = const <String, String?>{},
  }) {
    // 索引 1：quickHash → 文件
    final Map<String, List<ScannedFile>> byHash = <String, List<ScannedFile>>{};
    // 索引 2：(小写文件名|大小) → 文件
    final Map<String, List<ScannedFile>> byNameSize =
        <String, List<ScannedFile>>{};

    for (final ScannedFile f in files) {
      final String? qh = hashByRelPath[f.relPath];
      if (qh != null && qh.isNotEmpty) {
        byHash.putIfAbsent(qh, () => <ScannedFile>[]).add(f);
      }
      final String key = _nameSizeKey(f.fileName, f.size);
      byNameSize.putIfAbsent(key, () => <ScannedFile>[]).add(f);
    }

    final List<MatchedPair> strong = <MatchedPair>[];
    final List<MatchedPair> medium = <MatchedPair>[];
    final List<AmbiguousGroup> ambiguous = <AmbiguousGroup>[];
    final List<RelayItem> missing = <RelayItem>[];

    // 已被占用的文件（避免同一条记录与同一个文件被重复匹配）。
    final Set<String> consumed = <String>{};

    for (final RelayItem item in pkg.items) {
      final List<ScannedFile>? hashHits = byHash[item.quickHash];
      if (hashHits != null && hashHits.isNotEmpty) {
        final List<ScannedFile> free = hashHits
            .where((ScannedFile f) => !consumed.contains(f.relPath))
            .toList();
        if (free.length == 1) {
          consumed.add(free.single.relPath);
          strong.add(MatchedPair(
            file: free.single,
            record: item,
            quality: MatchQuality.strong,
          ));
          continue;
        }
        if (free.length > 1) {
          ambiguous.add(AmbiguousGroup(
            record: item,
            candidates: free,
            reason: 'quickHash',
          ));
          for (final ScannedFile f in free) {
            consumed.add(f.relPath);
          }
          continue;
        }
        // 指纹命中但都已被占用 → 落到下面的名字匹配，或记为缺失。
      }

      final List<ScannedFile>? nameHits =
          byNameSize[_nameSizeKey(item.fileName, item.size)];
      if (nameHits != null && nameHits.isNotEmpty) {
        final List<ScannedFile> free = nameHits
            .where((ScannedFile f) => !consumed.contains(f.relPath))
            .toList();
        if (free.length == 1) {
          consumed.add(free.single.relPath);
          medium.add(MatchedPair(
            file: free.single,
            record: item,
            quality: MatchQuality.medium,
          ));
          continue;
        }
        if (free.length > 1) {
          ambiguous.add(AmbiguousGroup(
            record: item,
            candidates: free,
            reason: 'nameSize',
          ));
          for (final ScannedFile f in free) {
            consumed.add(f.relPath);
          }
          continue;
        }
      }

      missing.add(item);
    }

    final List<ScannedFile> extra = files
        .where((ScannedFile f) => !consumed.contains(f.relPath))
        .toList();

    return MatchOutcome(
      strong: strong,
      medium: medium,
      ambiguous: ambiguous,
      filesWithoutRecord: extra,
      recordsWithoutFile: missing,
    );
  }

  /// 把匹配结果转成清单条目（供写入 `.workphotos.json`）。
  ///
  /// [existing] 里同名的条目会被保留其原有字段（如已经算好的全量 hash），
  /// 只覆盖来自档案记录的字段。
  static List<ManifestItem> buildItems(
    MatchOutcome outcome, {
    Map<String, ManifestItem> existing = const <String, ManifestItem>{},
    String deviceName = '手机',
    String? relayedAt,
  }) {
    final List<ManifestItem> out = <ManifestItem>[];
    final String stamp = relayedAt ?? DateTime.now().toUtc().toIso8601String();

    void add(MatchedPair p, MatchQuality q) {
      final ManifestItem? base = existing[p.file.relPath];
      final RelayItem r = p.record;
      out.add((base ?? ManifestItem(
                file: p.file.fileName,
                size: p.file.size,
                kind: p.file.kind,
              ))
          .copyWith(
        size: p.file.size,
        kind: p.file.kind,
        shotAt: r.shotAt,
        width: r.width,
        height: r.height,
        durationMs: r.durationMs,
        categories: r.categories.map(CategoryKey.normalize).toList(),
        used: r.used,
        note: r.note,
        title: r.title,
        sourceAlbum: r.sourceAlbum,
        origin: <String, Object?>{
          'device': 'phone',
          if (r.phoneAssetId != null) 'phoneAssetId': r.phoneAssetId,
          'relayedAt': stamp,
          'deviceName': deviceName,
        },
        matchConfidence: q == MatchQuality.strong ? 'high' : 'medium',
      ));
    }

    for (final MatchedPair p in outcome.strong) {
      add(p, MatchQuality.strong);
    }
    for (final MatchedPair p in outcome.medium) {
      add(p, MatchQuality.medium);
    }
    return out;
  }

  /// 收集交接包里出现的全部分类 key（含自动补建所需的中间层）。
  static Set<String> collectCategoryKeys(RelayPackage pkg) {
    final Set<String> keys = <String>{};
    for (final CategoryNode n in pkg.categories) {
      final String k = CategoryKey.normalize(n.key);
      if (k.isEmpty) continue;
      for (final String a in CategoryKey.ancestorsOf(k)) {
        keys.add(a);
      }
      keys.add(k);
    }
    for (final RelayItem item in pkg.items) {
      for (final String c in item.categories) {
        final String k = CategoryKey.normalize(c);
        if (k.isEmpty) continue;
        for (final String a in CategoryKey.ancestorsOf(k)) {
          keys.add(a);
        }
        keys.add(k);
      }
    }
    return keys;
  }

  static String _nameSizeKey(String name, int size) =>
      '${name.toLowerCase()}|$size';
}
