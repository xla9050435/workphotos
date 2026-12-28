/// 目录清单模型（磁盘上为每个含照片目录的 `.workphotos.json`）。
///
/// 本文件为**纯 Dart**，不依赖 Flutter。
///
/// ## 这是整个归档体系的原子单元
///
/// 为什么是"一个目录一个清单"，而不是"每张照片一个 sidecar"或"全局一个大文件"：
/// - 每张一个 sidecar：十万张照片会生成十万个小文件，NTFS 元数据膨胀、
///   网盘同步与备份慢到不可用、资源管理器打开卡顿；
/// - 全局一个大文件：任意一次写入都要重写全库，冲突无法合并，单点损坏即全毁；
/// - **一目录一清单**：文件数 = 目录数（百级），复制整个文件夹即带走分类，
///   损坏只影响一个目录，且人类可读、可手改。
///
/// 条目按**文件名**索引（不是完整路径）：清单跟着目录走，目录改名/移动都不失效；
/// 真正的身份是 [ManifestItem.quickHash]。
library;

import 'archive_schema.dart';

/// 单张照片/视频在清单中的记录。
class ManifestItem {
  /// 文件名（本目录内唯一）。不是完整路径——清单随目录移动而无需改写。
  final String file;

  /// 内容身份（全量 SHA-256，`sha256:...`）。可为 null（尚未计算）。
  final String? hash;

  /// 快速指纹（`qh1:...`），交接包匹配的主键。
  final String? quickHash;

  /// 字节数。
  final int size;

  /// `image` | `video`。
  final String kind;

  /// 拍摄时间（UTC）。缺失为 null，展示时回退导入时间。
  final DateTime? shotAt;

  /// 像素宽高。
  final int? width;
  final int? height;

  /// 视频时长（毫秒）；图片为 null。
  final int? durationMs;

  /// **多对多**分类归属，元素为分类路径 key（如 `工作/项目A/现场`）。
  ///
  /// 用路径 key 而非 id/裸名：id 跨机错位，裸名无法区分同名节点。
  final List<String> categories;

  /// 是否已使用（交付状态）。这是本软件的核心业务字段，必须进清单。
  final bool used;

  /// 标记为已用的时间。
  final DateTime? usedAt;

  /// 标题（可空）。
  final String? title;

  /// 用户备注。
  final String? note;

  /// 来源相册名（溯源）。
  final String? sourceAlbum;

  /// 溯源信息（来自手机时的 device / phoneAssetId / relayedAt）。
  final Map<String, Object?>? origin;

  /// 电脑端本地补充的标签，**永不回写手机**（与 [categories] 分开存放，
  /// 避免双向同步时互相覆盖）。
  final List<String> desktopTags;

  /// 匹配置信度：`high`（内容指纹命中）/ `medium`（文件名+大小命中）/ null。
  ///
  /// medium 说明文件可能被重新编码过，UI 上应以浅色角标提示。
  final String? matchConfidence;

  /// 原始 JSON 中的未知字段（写回时保留，避免旧版本抹掉新版本数据）。
  final Map<String, Object?> _unknown;

  ManifestItem({
    required this.file,
    this.hash,
    this.quickHash,
    required this.size,
    required this.kind,
    this.shotAt,
    this.width,
    this.height,
    this.durationMs,
    this.categories = const <String>[],
    this.used = false,
    this.usedAt,
    this.title,
    this.note,
    this.sourceAlbum,
    this.origin,
    this.desktopTags = const <String>[],
    this.matchConfidence,
    Map<String, Object?> unknown = const <String, Object?>{},
  }) : _unknown = unknown;

  static const Set<String> _knownKeys = <String>{
    'file', 'hash', 'quickHash', 'size', 'kind', 'shotAt',
    'width', 'height', 'durationMs', 'categories', 'used', 'usedAt',
    'title', 'note', 'sourceAlbum', 'origin', 'desktopTags', 'matchConfidence',
  };

  /// 序列化。null 值一律省略以减小体积；`used` 与 `categories` 即使为空也写出，
  /// 让"明确未使用/未分类"与"字段缺失"可区分。
  Map<String, Object?> toJson() {
    final Map<String, Object?> out = <String, Object?>{};
    for (final MapEntry<String, Object?> e in _unknown.entries) {
      if (!_knownKeys.contains(e.key)) out[e.key] = e.value;
    }
    out['file'] = file;
    if (hash != null) out['hash'] = hash;
    if (quickHash != null) out['quickHash'] = quickHash;
    out['size'] = size;
    out['kind'] = kind;
    if (shotAt != null) out['shotAt'] = ArchiveTime.encode(shotAt);
    if (width != null) out['width'] = width;
    if (height != null) out['height'] = height;
    if (durationMs != null) out['durationMs'] = durationMs;
    out['categories'] = categories;
    out['used'] = used;
    if (usedAt != null) out['usedAt'] = ArchiveTime.encode(usedAt);
    if (title != null && title!.isNotEmpty) out['title'] = title;
    if (note != null && note!.isNotEmpty) out['note'] = note;
    if (sourceAlbum != null && sourceAlbum!.isNotEmpty) {
      out['sourceAlbum'] = sourceAlbum;
    }
    if (origin != null && origin!.isNotEmpty) out['origin'] = origin;
    if (desktopTags.isNotEmpty) out['desktopTags'] = desktopTags;
    if (matchConfidence != null) out['matchConfidence'] = matchConfidence;
    return out;
  }

  /// 容错解析。缺 `file` 返回 null（无文件名的条目无法定位，只能丢弃）。
  static ManifestItem? fromJson(Map<String, Object?> raw) {
    final String? name = (raw['file'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;

    final List<String> cats = <String>[];
    final Object? rawCats = raw['categories'];
    if (rawCats is List) {
      for (final Object? c in rawCats) {
        if (c is String && c.trim().isNotEmpty) cats.add(c.trim());
      }
    }

    final List<String> tags = <String>[];
    final Object? rawTags = raw['desktopTags'];
    if (rawTags is List) {
      for (final Object? t in rawTags) {
        if (t is String && t.trim().isNotEmpty) tags.add(t.trim());
      }
    }

    Map<String, Object?>? origin;
    final Object? rawOrigin = raw['origin'];
    if (rawOrigin is Map) {
      origin = rawOrigin.cast<String, Object?>();
    }

    final Map<String, Object?> unknown = <String, Object?>{};
    for (final MapEntry<String, Object?> e in raw.entries) {
      if (!_knownKeys.contains(e.key)) unknown[e.key] = e.value;
    }

    return ManifestItem(
      file: name,
      hash: raw['hash'] as String?,
      quickHash: raw['quickHash'] as String?,
      size: (raw['size'] as num?)?.toInt() ?? 0,
      kind: raw['kind'] as String? ?? MediaKind.image,
      shotAt: ArchiveTime.decode(raw['shotAt']),
      width: (raw['width'] as num?)?.toInt(),
      height: (raw['height'] as num?)?.toInt(),
      durationMs: (raw['durationMs'] as num?)?.toInt(),
      categories: cats,
      used: raw['used'] as bool? ?? false,
      usedAt: ArchiveTime.decode(raw['usedAt']),
      title: raw['title'] as String?,
      note: raw['note'] as String?,
      sourceAlbum: raw['sourceAlbum'] as String?,
      origin: origin,
      desktopTags: tags,
      matchConfidence: raw['matchConfidence'] as String?,
      unknown: unknown,
    );
  }

  ManifestItem copyWith({
    String? file,
    String? hash,
    String? quickHash,
    int? size,
    String? kind,
    DateTime? shotAt,
    int? width,
    int? height,
    int? durationMs,
    List<String>? categories,
    bool? used,
    DateTime? usedAt,
    String? title,
    String? note,
    String? sourceAlbum,
    Map<String, Object?>? origin,
    List<String>? desktopTags,
    String? matchConfidence,
  }) =>
      ManifestItem(
        file: file ?? this.file,
        hash: hash ?? this.hash,
        quickHash: quickHash ?? this.quickHash,
        size: size ?? this.size,
        kind: kind ?? this.kind,
        shotAt: shotAt ?? this.shotAt,
        width: width ?? this.width,
        height: height ?? this.height,
        durationMs: durationMs ?? this.durationMs,
        categories: categories ?? this.categories,
        used: used ?? this.used,
        usedAt: usedAt ?? this.usedAt,
        title: title ?? this.title,
        note: note ?? this.note,
        sourceAlbum: sourceAlbum ?? this.sourceAlbum,
        origin: origin ?? this.origin,
        desktopTags: desktopTags ?? this.desktopTags,
        matchConfidence: matchConfidence ?? this.matchConfidence,
        unknown: _unknown,
      );
}

/// 一个目录的清单。
class DirManifest {
  static const String schema = ArchiveSchema.manifestSchema;

  /// 最后更新时间（UTC ISO8601）。
  final String updatedAt;

  /// 条目列表。按 [ManifestItem.file] 去重。
  final List<ManifestItem> items;

  final Map<String, Object?> _unknown;

  DirManifest({
    required this.updatedAt,
    this.items = const <ManifestItem>[],
    Map<String, Object?> unknown = const <String, Object?>{},
  }) : _unknown = unknown;

  static const Set<String> _knownKeys = <String>{'schema', 'updatedAt', 'items'};

  /// 空清单（目录里暂时没有可归档的媒体）。
  factory DirManifest.empty() =>
      DirManifest(updatedAt: ArchiveTime.now());

  Map<String, Object?> toJson() {
    final Map<String, Object?> out = <String, Object?>{};
    for (final MapEntry<String, Object?> e in _unknown.entries) {
      if (!_knownKeys.contains(e.key)) out[e.key] = e.value;
    }
    out['schema'] = schema;
    out['updatedAt'] = updatedAt;
    out['items'] = items.map((ManifestItem i) => i.toJson()).toList();
    return out;
  }

  /// 容错解析：坏条目直接跳过，不让一条脏数据毁掉整个目录的分类。
  static DirManifest fromJson(Map<String, Object?> raw) {
    final List<ManifestItem> items = <ManifestItem>[];
    final Object? rawItems = raw['items'];
    if (rawItems is List) {
      for (final Object? e in rawItems) {
        if (e is Map) {
          final ManifestItem? item =
              ManifestItem.fromJson(e.cast<String, Object?>());
          if (item != null) items.add(item);
        }
      }
    }
    final Map<String, Object?> unknown = <String, Object?>{};
    for (final MapEntry<String, Object?> e in raw.entries) {
      if (!_knownKeys.contains(e.key)) unknown[e.key] = e.value;
    }
    return DirManifest(
      updatedAt: raw['updatedAt'] as String? ?? ArchiveTime.now(),
      items: items,
      unknown: unknown,
    );
  }

  /// 按文件名查条目（Windows 不区分大小写，这里统一小写比较）。
  ManifestItem? findByFile(String fileName) {
    final String key = fileName.toLowerCase();
    for (final ManifestItem i in items) {
      if (i.file.toLowerCase() == key) return i;
    }
    return null;
  }

  /// 返回加入/替换 [item] 后的新清单（按文件名替换，保持顺序）。
  DirManifest upsert(ManifestItem item) {
    final List<ManifestItem> next = <ManifestItem>[];
    bool replaced = false;
    final String key = item.file.toLowerCase();
    for (final ManifestItem i in items) {
      if (i.file.toLowerCase() == key) {
        next.add(item);
        replaced = true;
      } else {
        next.add(i);
      }
    }
    if (!replaced) next.add(item);
    return DirManifest(
      updatedAt: ArchiveTime.now(),
      items: next,
      unknown: _unknown,
    );
  }

  /// 批量合并：同名的用 [incoming] 覆盖，其余保留。
  DirManifest merge(Iterable<ManifestItem> incoming) {
    final Map<String, ManifestItem> byKey = <String, ManifestItem>{};
    final List<String> order = <String>[];
    for (final ManifestItem i in items) {
      final String k = i.file.toLowerCase();
      if (!byKey.containsKey(k)) order.add(k);
      byKey[k] = i;
    }
    for (final ManifestItem i in incoming) {
      final String k = i.file.toLowerCase();
      if (!byKey.containsKey(k)) order.add(k);
      byKey[k] = i;
    }
    return DirManifest(
      updatedAt: ArchiveTime.now(),
      items: <ManifestItem>[for (final String k in order) byKey[k]!],
      unknown: _unknown,
    );
  }

  /// 只保留仍然存在的文件（[exists] 由调用方提供文件名判定）。
  DirManifest retainWhere(bool Function(String fileName) exists) => DirManifest(
        updatedAt: ArchiveTime.now(),
        items: items
            .where((ManifestItem i) => exists(i.file))
            .toList(growable: false),
        unknown: _unknown,
      );
}
