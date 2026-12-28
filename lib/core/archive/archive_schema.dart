/// 归档层常量、路径约定与文件名清洗。
///
/// 本文件为**纯 Dart**（不依赖 Flutter），可被 `dart run` 独立执行与验证，
/// 也被 UI 层与 DB 层共用。归档格式的全部"魔法字符串"集中在此，避免散落。
///
/// 设计依据：`decision_local_archive_and_relay.md` v2、`design_relay_phone_to_pc.md` v2。
library;

import 'dart:io';

/// 归档格式的 schema 标识与磁盘布局常量。
class ArchiveSchema {
  ArchiveSchema._();

  /// 目录清单文件名（放在每个含照片的目录里）。
  static const String manifestFileName = '.workphotos.json';

  /// 卷元信息目录名（放在卷根）。
  static const String metaDirName = '.workphotos';

  /// 卷元信息文件名（在 [metaDirName] 内）。
  static const String libraryFileName = 'library.json';

  /// 只读锁文件名（在 [metaDirName] 内）。
  static const String lockFileName = 'lock';

  /// 交接包扩展名。
  static const String relayExtension = '.wprelay';

  /// 当前支持的三种文档 schema。
  static const String manifestSchema = 'workphotos.manifest/1';
  static const String librarySchema = 'workphotos.volume/1';
  static const String relaySchema = 'workphotos.relay/1';

  /// 未知 major 版本时的行为：只读不写。各文档的 major 号从 schema 末段解析。
  static int majorOf(String schema) {
    final int i = schema.lastIndexOf('/');
    if (i < 0) return 0;
    return int.tryParse(schema.substring(i + 1)) ?? 0;
  }
}

/// 媒体类型判定与扩展名白名单。
class MediaKind {
  MediaKind._();

  static const String image = 'image';
  static const String video = 'video';

  /// 图片扩展名（小写，含点）。
  static const Set<String> imageExts = <String>{
    '.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp',
    '.heic', '.heif', '.tif', '.tiff', '.avif', '.dng', '.raw', '.cr2', '.nef',
  };

  /// 视频扩展名（小写，含点）。
  static const Set<String> videoExts = <String>{
    '.mp4', '.m4v', '.mov', '.avi', '.mkv', '.wmv', '.flv',
    '.webm', '.3gp', '.mts', '.m2ts', '.mpg', '.mpeg', '.ts',
  };

  /// 按扩展名判定媒体类型；非媒体文件返回 null。
  static String? of(String path) {
    final String ext = ArchivePaths.extensionOf(path);
    if (imageExts.contains(ext)) return image;
    if (videoExts.contains(ext)) return video;
    return null;
  }

  static bool isMedia(String path) => of(path) != null;
}

/// 路径工具：扩展名、相对路径、文件名清洗、长路径前缀。
class ArchivePaths {
  ArchivePaths._();

  /// 取小写扩展名（含点）；无扩展名返回空串。
  static String extensionOf(String path) {
    final String name = baseName(path);
    final int dot = name.lastIndexOf('.');
    if (dot <= 0) return '';
    return name.substring(dot).toLowerCase();
  }

  /// 取最后一段文件名（同时支持 `/` 与 `\`，兼容 Windows 与 POSIX 输入）。
  static String baseName(String path) {
    final int a = path.lastIndexOf('/');
    final int b = path.lastIndexOf('\\');
    final int i = a > b ? a : b;
    return i < 0 ? path : path.substring(i + 1);
  }

  /// 去掉最后一段后的父目录。
  static String parentOf(String path) {
    final int a = path.lastIndexOf('/');
    final int b = path.lastIndexOf('\\');
    final int i = a > b ? a : b;
    return i <= 0 ? path : path.substring(0, i);
  }

  /// 把绝对路径 [abs] 转成相对于 [root] 的路径，统一用 `/` 分隔。
  ///
  /// 返回 null 表示 [abs] 不在 [root] 之下（跨盘 / 未规范化）。
  /// 相对路径是归档的硬约定：卷根被移动时只需改 root，条目全部仍有效。
  static String? toRelative(String root, String abs) {
    final String r = normalize(root);
    final String a = normalize(abs);
    final String rp = r.endsWith('/') ? r : '$r/';
    if (a == r) return '';
    if (!a.startsWith(rp)) return null;
    return a.substring(rp.length);
  }

  /// 把相对路径 [rel] 拼到 [root] 上，返回本地绝对路径。
  static String fromRelative(String root, String rel) {
    if (rel.isEmpty) return normalize(root);
    final String r = normalize(root);
    final String joined = r.endsWith('/') ? '$r$rel' : '$r/$rel';
    return normalize(joined);
  }

  /// 统一分隔符为 `/`、折叠重复分隔符、去掉末尾分隔符（保留盘符根 `C:`）。
  static String normalize(String path) {
    String p = path.replaceAll('\\', '/');
    final bool driveRoot = p.length == 2 && p[1] == ':';
    while (p.contains('//')) {
      p = p.replaceAll('//', '/');
    }
    if (p.length > 1 && p.endsWith('/') && !driveRoot) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  /// 清洗 Windows 下非法的文件名字符，返回可落盘的名字。
  ///
  /// Windows 禁止 `\ / : * ? " < > |`，且不允许文件名以空格或点结尾。
  /// 中文与 emoji 一律保留（NTFS 为 UTF-16，原生支持）。
  static String sanitizeFileName(String name) {
    String s = name;
    for (final String ch in <String>['\\', '/', ':', '*', '?', '"', '<', '>', '|']) {
      s = s.replaceAll(ch, '_');
    }
    // 控制字符（0x00-0x1F）替换为下划线。
    final StringBuffer buf = StringBuffer();
    for (final int unit in s.codeUnits) {
      buf.write(unit < 0x20 ? '_' : String.fromCharCode(unit));
    }
    s = buf.toString();
    // Windows 不允许结尾的空格与点。
    while (s.isNotEmpty && (s.endsWith(' ') || s.endsWith('.'))) {
      s = s.substring(0, s.length - 1);
    }
    if (s.isEmpty) s = '_';
    // 保留设备名（CON/PRN/AUX/NUL/COM1-9/LPT1-9）加前缀避免非法。
    final String stem = s.contains('.') ? s.substring(0, s.indexOf('.')) : s;
    const Set<String> reserved = <String>{
      'CON', 'PRN', 'AUX', 'NUL',
      'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
      'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
    };
    if (reserved.contains(stem.toUpperCase())) s = '_$s';
    return s;
  }

  /// 为超长路径加 `\\?\` 前缀（Windows 的 260 字符限制绕过）。
  ///
  /// 仅当路径为绝对路径、长度超过 [threshold] 且尚未带前缀时添加。
  /// 注意：加了前缀后所有分隔符必须是反斜杠，且不能含 `.`/`..` 段。
  static String withLongPrefix(String path, {int threshold = 240}) {
    if (!Platform.isWindows) return path;
    if (path.startsWith('\\\\?\\')) return path;
    if (path.length <= threshold) return path;
    final String norm = path.replaceAll('/', '\\');
    if (norm.length < 3 || norm[1] != ':') return path;
    return '\\\\?\\$norm';
  }
}

/// ISO8601 时间戳工具：统一存 UTC（带 `Z`），避免本地时区歧义。
class ArchiveTime {
  ArchiveTime._();

  /// 当前时间，UTC ISO8601 带毫秒与 Z。
  static String now() => DateTime.now().toUtc().toIso8601String();

  /// 把任意 [DateTime] 序列化为 UTC ISO8601。
  static String? encode(DateTime? t) => t?.toUtc().toIso8601String();

  /// 解析 ISO8601；非法或 null 返回 null（不抛异常，脏数据不应让整页失败）。
  static DateTime? decode(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }
}
