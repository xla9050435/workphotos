import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart' as pm;

import 'package:work_photos/core/utils/media_ref.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/services/media_availability.dart';

/// 缩略图内存缓存（T4.1 / R6）。
///
/// 全应用共享的简单 LRU（LinkedHashMap 插入序实现：get 触碰重插，
/// put 后裁剪最旧）。跨页命中——相册网格 / 搜索结果 / 重新进入页面
/// 时不重复向 photo_manager 请求缩略图字节，提升滚动流畅度与
/// 缓存命中率（验收目标 ≥90%）。
class ThumbnailMemoryCache {
  ThumbnailMemoryCache._();

  /// 容量（条）。缩略图 200px 见方 ≈ 200*200*4 bytes ≈ 160KB，
  /// 400 条 ≈ 64MB 上限，主流中端机可接受。
  static const int _kCapacity = 400;

  static final Map<String, Uint8List> _map = <String, Uint8List>{};

  static Uint8List? get(String key) {
    final Uint8List? value = _map.remove(key);
    if (value != null) _map[key] = value; // 触碰：移到最新端
    return value;
  }

  static void put(String key, Uint8List bytes) {
    _map.remove(key);
    _map[key] = bytes;
    while (_map.length > _kCapacity) {
      _map.remove(_map.keys.first); // 淘汰最旧
    }
  }
}

/// 缩略图占位控件（引用失效 / 加载失败时展示）。
class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '图片加载失败',
      child: Container(
        color: scheme.surfaceContainerHighest,
        child: Center(
          child: Icon(Icons.broken_image, color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// 缩略图成功态（memory 字节 / 本地文件两分支共用样式）。
class _ThumbnailImage extends StatelessWidget {
  final Uint8List? bytes;
  final File? file;
  final double size;

  const _ThumbnailImage({this.bytes, this.file, required this.size});

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary：网格滚动时外层重建不会连带重绘已解码的位图；
    // filterQuality.low 让缩放采样更便宜（缩略图本身已按展示尺寸取，肉眼无差）。
    return RepaintBoundary(
      child: Semantics(
        label: '照片缩略图',
        image: true,
        child: bytes != null
            ? Image.memory(bytes!,
                fit: BoxFit.cover, filterQuality: FilterQuality.low)
            : Image.file(file!,
                fit: BoxFit.cover,
                // 解码降采样：解码宽度不超过展示尺寸，避免整图进内存。
                cacheWidth: (size * 2).toInt(),
                filterQuality: FilterQuality.low),
      ),
    );
  }
}

/// 基于 [pm.AssetEntity] 的缩略图组件（用于导入页相册浏览）。
///
/// 设计：[initState] 仅发起一次缩略图加载，结果经 [ThumbnailMemoryCache]
/// 共享（命中直接渲染，不再请求 photo_manager）；加载中显示浅灰底色块。
class Thumbnail extends StatefulWidget {
  final pm.AssetEntity entity;
  final double size;

  const Thumbnail({super.key, required this.entity, this.size = 200});

  @override
  State<Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<Thumbnail> {
  Uint8List? _bytes;
  bool _failed = false;

  /// 加载代次（同 [_PhotoThumbnailState._loadToken]）：防止列表复用 Element
  /// 时旧照片的缩略图后返回、覆盖新照片的图。
  int _loadToken = 0;

  String get _cacheKey => 'a:${widget.entity.id}:${widget.size.toInt()}';

  @override
  void initState() {
    super.initState();
    final Uint8List? cached = ThumbnailMemoryCache.get(_cacheKey);
    if (cached != null) {
      _bytes = cached; // 缓存命中：同步渲染，零请求
      return;
    }
    _load();
  }

  @override
  void didUpdateWidget(Thumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Element 被复用到另一张照片时（无 key 的列表场景），
    // 必须重置状态并重新加载，否则会显示上一张的缩略图（串图）。
    if (oldWidget.entity.id != widget.entity.id ||
        oldWidget.size != widget.size) {
      final Uint8List? cached = ThumbnailMemoryCache.get(_cacheKey);
      setState(() {
        _bytes = cached;
        _failed = false;
      });
      if (cached == null) _load();
    }
  }

  Future<void> _load() async {
    final int token = ++_loadToken;
    final String key = _cacheKey;
    try {
      final Uint8List? bytes = await widget.entity.thumbnailDataWithSize(
        pm.ThumbnailSize(widget.size.toInt(), widget.size.toInt()),
        quality: 80,
      );
      if (!mounted || token != _loadToken) return; // 已换资产 / 已卸载
      setState(() {
        if (bytes == null) {
          _failed = true;
        } else {
          _bytes = bytes;
          ThumbnailMemoryCache.put(key, bytes);
        }
      });
    } catch (_) {
      if (mounted && token == _loadToken) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    if (_failed) {
      return Semantics(
        label: '图片加载失败',
        child: Container(
          color: scheme.surfaceContainerHighest,
          child: Center(
            child: Icon(Icons.broken_image, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    if (_bytes == null) {
      // 加载中：浅灰底色块，避免转圈。
      return Container(color: scheme.surfaceContainer);
    }
    return _ThumbnailImage(bytes: _bytes, size: widget.size);
  }
}

/// 基于领域模型 [Photo] 的缩略图组件（用于照片网格 / 搜索结果）。
///
/// 设计决策 D2 / B4：uri 类型引用存储的是 [pm.AssetEntity.id]，
/// 通过 [pm.AssetEntity.fromId] 解析实体再取缩略图（结果进
/// [ThumbnailMemoryCache] 跨页共享）；
/// path 类型直接以 [Image.file] 展示并降采样解码（T4.1 补齐，
/// 原先该类型恒为占位图）；解析失败展示占位图，不影响角标逻辑。
///
/// 额外职责：一旦**确定**源文件不存在（uri 取不到实体 / 路径文件不存在），
/// 顺手向 [mediaAvailabilityProvider] 上报，相册页据此把这张照片从列表里
/// 摘掉——用户要的是「文件没了的照片不显示」，而不是一排破图占位块。
/// 注意只在「文件不存在」时上报：`thumbnailDataWithSize` 返回 null（解码
/// 失败等）属于渲染问题，不能据此判定文件丢了。
class PhotoThumbnail extends ConsumerStatefulWidget {
  final Photo photo;
  final double size;

  const PhotoThumbnail({super.key, required this.photo, this.size = 200});

  @override
  ConsumerState<PhotoThumbnail> createState() => _PhotoThumbnailState();
}

class _PhotoThumbnailState extends ConsumerState<PhotoThumbnail> {
  Uint8List? _bytes;
  File? _file;
  bool _failed = false;

  /// 加载代次：每次发起新加载 +1，异步返回时只在代次仍是最新才提交结果。
  ///
  /// 没有它会出现「串图」：列表滚动时 Element 被复用到另一张照片上，
  /// `didUpdateWidget` 发起新请求；若**旧照片**的请求后返回（缩略图解码
  /// 耗时差异很大），它会把旧图写进 `_bytes`，用户看到第 30 张的位置显示
  /// 第 12 张的照片——而且滚动回来还可能再变一次。
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PhotoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 同一 Element 位置换成另一张照片时必须重置并重载，否则残留上一张的
    // 字节/文件（串图）。正常情况下调用点已用 key 规避，这里是双保险。
    if (oldWidget.photo.id != widget.photo.id ||
        oldWidget.photo.mediaRef != widget.photo.mediaRef ||
        oldWidget.size != widget.size) {
      setState(() {
        _bytes = null;
        _file = null;
        _failed = false;
      });
      _load();
    }
  }

  Future<void> _load() async {
    final int token = ++_loadToken;
    try {
      final MediaRef ref = widget.photo.mediaRef;
      if (ref.isUri) {
        final String cacheKey = 'u:${ref.value}:${widget.size.toInt()}';
        final Uint8List? cached = ThumbnailMemoryCache.get(cacheKey);
        if (cached != null) {
          if (mounted && token == _loadToken) {
            setState(() => _bytes = cached);
          }
          return;
        }
        final pm.AssetEntity? entity = await pm.AssetEntity.fromId(ref.value);
        if (!mounted || token != _loadToken) return; // 已换照片 / 已卸载
        if (entity == null) {
          // 权限正常但实体取不到 = 这张照片在系统相册里已经不存在了。
          _reportMissing();
          setState(() => _failed = true);
          return;
        }
        final Uint8List? bytes = await entity.thumbnailDataWithSize(
          pm.ThumbnailSize(widget.size.toInt(), widget.size.toInt()),
          quality: 80,
        );
        if (!mounted || token != _loadToken) return;
        setState(() => _bytes = bytes);
        if (bytes != null) ThumbnailMemoryCache.put(cacheKey, bytes);
        return;
      }
      // path 类型（B5 补齐 / T4.1 降采样）：直接展示本地文件。
      final File? f = await widget.photo.resolveFile();
      if (!mounted || token != _loadToken) return;
      if (f == null) {
        _reportMissing();
        setState(() => _failed = true);
        return;
      }
      // `exists()` 是第二次异步等待：回来之后必须**重新**确认 mounted 与
      // 代次，否则这段代码会在已销毁的 State 上 setState（红屏
      // "setState() called after dispose()"）。
      final bool exists = await f.exists();
      if (!mounted || token != _loadToken) return;
      if (!exists) {
        _reportMissing();
        setState(() => _failed = true);
      } else {
        setState(() => _file = f);
      }
    } catch (_) {
      // 异常（平台通道报错、权限抖动）**不**上报失效：宁可留一张占位图，
      // 也不要因为一次偶发异常把照片从相册里藏起来。
      if (mounted && token == _loadToken) setState(() => _failed = true);
    }
  }

  /// 上报「这张照片的源文件已失效」，让相册页把它过滤掉。
  void _reportMissing() {
    ref.read(mediaAvailabilityProvider.notifier).markMissing(widget.photo.id);
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const _Placeholder();
    }
    if (_bytes == null && _file == null) {
      final ColorScheme scheme = Theme.of(context).colorScheme;
      return Container(color: scheme.surfaceContainer);
    }
    return _ThumbnailImage(bytes: _bytes, file: _file, size: widget.size);
  }
}
