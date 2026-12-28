/// 交接包模型（`.wprelay`）。
///
/// 本文件为**纯 Dart**，不依赖 Flutter。
///
/// ## 交接包解决什么问题
///
/// 照片字节是通用的——任何工具（LocalSend / 虾传 / USB）都能传。
/// 但"这张属于哪个项目、哪道工序、是否已交付、备注是什么"只有本软件认识。
///
/// 于是把一次交接拆成两类东西：
/// - **照片字节** → 用户的现成工具负责，本软件不参与；
/// - **档案关系** → 本文件定义的交接包，纯 JSON，512 张约 150–300 KB，
///   用系统分享随手发走即可（体积小到走即时通讯也毫无压力）。
///
/// 两者**不必同通道、不必同时、不必同批次**，电脑端靠 [quickHash] 对上号。
///
/// ## 为什么带 quickHash 而不是全量 hash
///
/// 手机端对 512 张算全量 SHA-256 要读完整文件（1.5 GB+），耗时以分钟计；
/// 算 quickHash 只需读 `大小 + 首尾各 64KB`，约 20ms/张。
/// 对一小组照片而言碰撞概率可忽略（见 `quick_hash.dart` 的说明）。
library;

import 'archive_schema.dart';
import 'volume_meta.dart';

/// 交接包中的单条档案记录。
class RelayItem {
  /// 内容指纹（`qh1:...`），电脑端匹配的主键。
  final String quickHash;

  /// 原始文件名，仅作匹配辅助与落位参考。
  final String fileName;

  /// 字节数。
  final int size;

  /// `image` | `video`。
  final String kind;

  /// 拍摄时间（UTC）。
  final DateTime? shotAt;

  final int? width;
  final int? height;
  final int? durationMs;

  /// 分类路径 key 列表（多对多）。
  final List<String> categories;

  /// 已用 / 未用。
  final bool used;

  /// 备注。
  final String? note;

  /// 标题。
  final String? title;

  /// 来源相册。
  final String? sourceAlbum;

  /// 手机端 AssetEntity.id，仅溯源用，**不作匹配依据**（跨设备会重复）。
  final String? phoneAssetId;

  const RelayItem({
    required this.quickHash,
    required this.fileName,
    required this.size,
    required this.kind,
    this.shotAt,
    this.width,
    this.height,
    this.durationMs,
    this.categories = const <String>[],
    this.used = false,
    this.note,
    this.title,
    this.sourceAlbum,
    this.phoneAssetId,
  });

  Map<String, Object?> toJson() => <String, Object?>{
        'quickHash': quickHash,
        'fileName': fileName,
        'size': size,
        'kind': kind,
        if (shotAt != null) 'shotAt': ArchiveTime.encode(shotAt),
        if (width != null) 'width': width,
        if (height != null) 'height': height,
        if (durationMs != null) 'durationMs': durationMs,
        'categories': categories,
        'used': used,
        if (note != null && note!.isNotEmpty) 'note': note,
        if (title != null && title!.isNotEmpty) 'title': title,
        if (sourceAlbum != null && sourceAlbum!.isNotEmpty)
          'sourceAlbum': sourceAlbum,
        if (phoneAssetId != null) 'phoneAssetId': phoneAssetId,
      };

  /// 容错解析：无有效 quickHash 或文件名的条目直接丢弃（无法参与匹配）。
  static RelayItem? fromJson(Map<String, Object?> raw) {
    final String? qh = raw['quickHash'] as String?;
    final String? name = raw['fileName'] as String?;
    if (qh == null || qh.isEmpty) return null;
    if (name == null || name.isEmpty) return null;

    final List<String> cats = <String>[];
    final Object? rawCats = raw['categories'];
    if (rawCats is List) {
      for (final Object? c in rawCats) {
        if (c is String && c.trim().isNotEmpty) {
          cats.add(CategoryKey.normalize(c));
        }
      }
    }

    return RelayItem(
      quickHash: qh,
      fileName: name,
      size: (raw['size'] as num?)?.toInt() ?? 0,
      kind: raw['kind'] as String? ?? MediaKind.image,
      shotAt: ArchiveTime.decode(raw['shotAt']),
      width: (raw['width'] as num?)?.toInt(),
      height: (raw['height'] as num?)?.toInt(),
      durationMs: (raw['durationMs'] as num?)?.toInt(),
      categories: cats,
      used: raw['used'] as bool? ?? false,
      note: raw['note'] as String?,
      title: raw['title'] as String?,
      sourceAlbum: raw['sourceAlbum'] as String?,
      phoneAssetId: raw['phoneAssetId']?.toString(),
    );
  }
}

/// 交接包。
class RelayPackage {
  static const String schema = ArchiveSchema.relaySchema;

  /// 导出时间（UTC）。
  final String exportedAt;

  /// 设备名（溯源，不参与匹配）。
  final String deviceName;

  /// 分类定义快照（路径 key → 颜色/图标/排序），供电脑端自动补建分类节点。
  final List<CategoryNode> categories;

  /// 档案记录。
  final List<RelayItem> items;

  final Map<String, Object?> _unknown;

  RelayPackage({
    required this.exportedAt,
    required this.deviceName,
    this.categories = const <CategoryNode>[],
    this.items = const <RelayItem>[],
    Map<String, Object?> unknown = const <String, Object?>{},
  }) : _unknown = unknown;

  static const Set<String> _knownKeys = <String>{
    'schema', 'exportedAt', 'device', 'photoCount', 'categories', 'items',
  };

  Map<String, Object?> toJson() {
    final Map<String, Object?> out = <String, Object?>{};
    for (final MapEntry<String, Object?> e in _unknown.entries) {
      if (!_knownKeys.contains(e.key)) out[e.key] = e.value;
    }
    out['schema'] = schema;
    out['exportedAt'] = exportedAt;
    out['device'] = <String, Object?>{'name': deviceName};
    out['photoCount'] = items.length;
    out['categories'] =
        categories.map((CategoryNode n) => n.toJson()).toList();
    out['items'] = items.map((RelayItem i) => i.toJson()).toList();
    return out;
  }

  static RelayPackage? fromJson(Map<String, Object?> raw) {
    final String? sch = raw['schema'] as String?;
    // 版本闸门：高于当前支持的 major 直接拒绝，避免半解析后写坏档案。
    if (sch != null && ArchiveSchema.majorOf(sch) > ArchiveSchema.majorOf(schema)) {
      return null;
    }

    final List<RelayItem> items = <RelayItem>[];
    final Object? rawItems = raw['items'];
    if (rawItems is List) {
      for (final Object? e in rawItems) {
        if (e is Map) {
          final RelayItem? item = RelayItem.fromJson(e.cast<String, Object?>());
          if (item != null) items.add(item);
        }
      }
    }

    final List<CategoryNode> cats = <CategoryNode>[];
    final Object? rawCats = raw['categories'];
    if (rawCats is List) {
      for (final Object? e in rawCats) {
        if (e is Map) {
          cats.add(CategoryNode.fromJson(e.cast<String, Object?>()));
        }
      }
    }

    String deviceName = '手机';
    final Object? rawDevice = raw['device'];
    if (rawDevice is Map) {
      final Object? n = rawDevice['name'];
      if (n is String && n.trim().isNotEmpty) deviceName = n.trim();
    }

    final Map<String, Object?> unknown = <String, Object?>{};
    for (final MapEntry<String, Object?> e in raw.entries) {
      if (!_knownKeys.contains(e.key)) unknown[e.key] = e.value;
    }

    return RelayPackage(
      exportedAt: raw['exportedAt'] as String? ?? ArchiveTime.now(),
      deviceName: deviceName,
      categories: cats,
      items: items,
      unknown: unknown,
    );
  }
}
