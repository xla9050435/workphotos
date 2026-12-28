/// 卷宗的元信息模型（磁盘上为 `<卷根>/.workphotos/library.json`）。
///
/// 本文件为**纯 Dart**，不依赖 Flutter。
///
/// ## 为什么卷需要自己的元信息文件
///
/// 用户的要求是"每次存储单独一个文件夹，没有总的相册库"。于此，每个文件夹
/// 就是一个**独立卷宗**，必须能自我描述：
/// - 它是谁（[VolumeMeta.volumeId]，UUID，卷改名/移动/换盘后依然认得出）；
/// - 它叫什么（[VolumeMeta.name]，默认取文件夹名，可改）；
/// - 它涉及哪些分类（[VolumeMeta.categorySnapshot]，脱离本软件也能读懂）。
///
/// 分类树的**权威**在 App 侧（全局统一），卷内这份只是只读快照——
/// 冲突时以全局为准，下次写入卷时刷新。
library;

import 'archive_schema.dart';

/// 分类节点（用于卷内快照）。
///
/// 跨机器标识一律用**路径 key**（如 `工作/项目A/现场`），而不是自增 id：
/// id 换机器必然错位；裸名称无法区分同名节点（`2024/活动` vs `2025/活动`）。
class CategoryNode {
  /// 从根到自身的路径，用 `/` 连接。这是唯一稳定的跨机标识。
  final String key;

  /// 父节点 key；根节点为 null。可由 [key] 推导，但显式存储便于手改与校验。
  final String? parent;

  /// 颜色（`#RRGGBB`）。
  final String colorHex;

  /// 图标名（Material icon 名，便于脱离 App 时仍能理解语义）。
  final String iconName;

  /// 同级排序。
  final int sortOrder;

  const CategoryNode({
    required this.key,
    required this.parent,
    required this.colorHex,
    required this.iconName,
    required this.sortOrder,
  });

  /// 叶子名（路径最后一段）。
  String get leaf => CategoryKey.leafOf(key);

  /// 层级深度（根为 0）。
  int get depth => CategoryKey.depthOf(key);

  Map<String, Object?> toJson() => <String, Object?>{
        'key': key,
        if (parent != null) 'parent': parent,
        'colorHex': colorHex,
        'iconName': iconName,
        'sortOrder': sortOrder,
      };

  /// 容错解析：缺字段用默认值，绝不因为一个坏节点让整卷读不出来。
  factory CategoryNode.fromJson(Map<String, Object?> raw) {
    final String key = (raw['key'] as String? ?? '').trim();
    return CategoryNode(
      key: key,
      parent: (raw['parent'] as String?)?.trim(),
      colorHex: raw['colorHex'] as String? ?? '#4CAF50',
      iconName: raw['iconName'] as String? ?? 'folder',
      sortOrder: (raw['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }

  CategoryNode copyWith({
    String? key,
    String? parent,
    String? colorHex,
    String? iconName,
    int? sortOrder,
  }) =>
      CategoryNode(
        key: key ?? this.key,
        parent: parent ?? this.parent,
        colorHex: colorHex ?? this.colorHex,
        iconName: iconName ?? this.iconName,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}

/// 分类路径 key 的工具方法（不依赖任何存储）。
class CategoryKey {
  CategoryKey._();

  static const String separator = '/';

  /// 父 key；根节点返回 null。
  static String? parentOf(String key) {
    final int i = key.lastIndexOf(separator);
    if (i <= 0) return null;
    return key.substring(0, i);
  }

  /// 叶子名。
  static String leafOf(String key) {
    final int i = key.lastIndexOf(separator);
    return i < 0 ? key : key.substring(i + 1);
  }

  /// 深度：`a` = 0，`a/b` = 1，`a/b/c` = 2。
  static int depthOf(String key) {
    if (key.isEmpty) return 0;
    return separator.allMatches(key).length;
  }

  /// 从根到自身的所有上级 key（不含自身），用于自动补建缺失的中间层。
  ///
  /// `工作/项目A/现场` → `['工作', '工作/项目A']`
  static List<String> ancestorsOf(String key) {
    final List<String> out = <String>[];
    String? cur = parentOf(key);
    while (cur != null && cur.isNotEmpty) {
      out.insert(0, cur);
      cur = parentOf(cur);
    }
    return out;
  }

  /// 清洗单个层级名：去掉分隔符与前后的空白，避免破坏路径结构。
  static String sanitizeSegment(String segment) =>
      segment.replaceAll(separator, '_').trim();

  /// 规范化整条路径：逐段清洗、丢弃空段。
  static String normalize(String key) {
    final Iterable<String> parts = key
        .split(separator)
        .map(sanitizeSegment)
        .where((String s) => s.isNotEmpty);
    return parts.join(separator);
  }

  /// 判断 [key] 是否是 [ancestor] 或其后代（用于分类子树过滤）。
  static bool isUnder(String key, String ancestor) =>
      key == ancestor || key.startsWith('$ancestor$separator');
}

/// 卷宗元信息（`library.json`）。
class VolumeMeta {
  /// 当前写出的 schema 版本。
  static const String schema = ArchiveSchema.librarySchema;

  /// 卷的永久身份（UUID v4）。卷改名、移动、跨盘拷贝后仍然认得出。
  final String volumeId;

  /// 卷名（默认为文件夹名，可改）。
  final String name;

  /// 创建时间（UTC ISO8601）。
  final String createdAt;

  /// 最后更新时间（UTC ISO8601）。
  final String updatedAt;

  /// 卷备注（如"甲方：某某置业；对接人：张工"）。
  final String? note;

  /// 本卷涉及到的分类节点（只读快照，供脱离 App 时理解语义）。
  final List<CategoryNode> categorySnapshot;

  /// 卷内分类视图过滤：非 null 时，该卷的 UI 只显示这些分支下的分类。
  ///
  /// 底层仍是全局唯一的一棵分类树（跨卷汇总可用），此字段只影响显示，
  /// 用于避免"卷 A 里看到卷 B 才用的分类"的视觉噪音。
  final List<String>? categoryScope;

  /// 解析时遇到的未知顶层字段（写回时保留，避免旧版本抹掉新版本数据）。
  final Map<String, Object?> _unknown;

  VolumeMeta({
    required this.volumeId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.categorySnapshot = const <CategoryNode>[],
    this.categoryScope,
    Map<String, Object?> unknown = const <String, Object?>{},
  }) : _unknown = unknown;

  static const Set<String> _knownKeys = <String>{
    'schema', 'volumeId', 'name', 'createdAt', 'updatedAt',
    'note', 'categorySnapshot', 'categoryScope',
  };

  Map<String, Object?> toJson() {
    final Map<String, Object?> out = <String, Object?>{};
    // 先放未知字段：保证它们不会因为本版本不认识而被丢弃。
    for (final MapEntry<String, Object?> e in _unknown.entries) {
      if (!_knownKeys.contains(e.key)) out[e.key] = e.value;
    }
    out['schema'] = schema;
    out['volumeId'] = volumeId;
    out['name'] = name;
    out['createdAt'] = createdAt;
    out['updatedAt'] = updatedAt;
    if (note != null && note!.isNotEmpty) out['note'] = note;
    out['categorySnapshot'] =
        categorySnapshot.map((CategoryNode n) => n.toJson()).toList();
    if (categoryScope != null) out['categoryScope'] = categoryScope;
    return out;
  }

  /// 从 JSON 构造；[fallbackName] 在文件缺 name 时兜底（通常是文件夹名）。
  ///
  /// 缺 `volumeId` 时返回 null —— 没有身份的文档不能当作卷使用，
  /// 调用方应视为"这不是一个卷"。
  static VolumeMeta? fromJson(
    Map<String, Object?> raw, {
    String fallbackName = '未命名卷',
  }) {
    final String? id = raw['volumeId'] as String?;
    if (id == null || id.trim().isEmpty) return null;

    final List<CategoryNode> snapshot = <CategoryNode>[];
    final Object? rawSnapshot = raw['categorySnapshot'];
    if (rawSnapshot is List) {
      for (final Object? item in rawSnapshot) {
        if (item is Map) {
          snapshot.add(CategoryNode.fromJson(item.cast<String, Object?>()));
        }
      }
    }

    List<String>? scope;
    final Object? rawScope = raw['categoryScope'];
    if (rawScope is List) {
      scope = rawScope.whereType<String>().toList();
    }

    final Map<String, Object?> unknown = <String, Object?>{};
    for (final MapEntry<String, Object?> e in raw.entries) {
      if (!_knownKeys.contains(e.key)) unknown[e.key] = e.value;
    }

    return VolumeMeta(
      volumeId: id,
      name: (raw['name'] as String?)?.trim().isNotEmpty == true
          ? (raw['name'] as String).trim()
          : fallbackName,
      createdAt: raw['createdAt'] as String? ?? ArchiveTime.now(),
      updatedAt: raw['updatedAt'] as String? ?? ArchiveTime.now(),
      note: raw['note'] as String?,
      categorySnapshot: snapshot,
      categoryScope: scope,
      unknown: unknown,
    );
  }

  VolumeMeta copyWith({
    String? name,
    String? updatedAt,
    String? note,
    List<CategoryNode>? categorySnapshot,
    List<String>? categoryScope,
    bool clearScope = false,
  }) =>
      VolumeMeta(
        volumeId: volumeId,
        name: name ?? this.name,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        note: note ?? this.note,
        categorySnapshot: categorySnapshot ?? this.categorySnapshot,
        categoryScope: clearScope ? null : (categoryScope ?? this.categoryScope),
        unknown: _unknown,
      );
}
