import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart' as pm;
import 'package:photo_view/photo_view.dart';

import 'package:work_photos/core/utils/asset_time.dart';
import 'package:work_photos/data/models/photo.dart';
import 'package:work_photos/features/classify/assign_category_sheet.dart';
import 'package:work_photos/features/detail/video_pane.dart';
import 'package:work_photos/features/library/delete_flow.dart';
import 'package:work_photos/features/share/share_panel.dart';
import 'package:work_photos/providers/photo_provider.dart';
import 'package:work_photos/widgets/status_badge.dart';
import 'package:work_photos/widgets/thumbnail.dart';

/// 照片详情页（B5）。
///
/// 大图查看：优先经 [MediaRef.resolveFile] 取原图，用 [PhotoView] 支持缩放。
/// 支持：
/// - **左右滑动切换**：通过 [photoIds] + [initialIndex] 以 [PageView] 在
///   同一筛选上下文的照片间横向浏览（默认单张模式退化为长度为 1 的列表）。
/// - **轻点全屏**：轻点图片进入/退出全屏；全屏态隐藏 AppBar 与元信息栏，
///   仅显示图片，右上角另有「退出全屏」按钮。
/// - **元信息独立滚动**：图片区固定占上半屏，元信息在下方自己的滚动区里
///   上下滑动查看（不再挤压图片、也不再跟手平移图片）。
/// 顶部展示当前序号「i / n」。
class PhotoDetailPage extends ConsumerStatefulWidget {
  final int photoId;
  final List<int>? photoIds;
  final int? initialIndex;

  const PhotoDetailPage({
    super.key,
    required this.photoId,
    this.photoIds,
    this.initialIndex,
  });

  @override
  ConsumerState<PhotoDetailPage> createState() => _PhotoDetailPageState();
}

class _PhotoDetailPageState extends ConsumerState<PhotoDetailPage> {
  late List<int> _ids;
  late int _currentIndex;
  late PageController _pageController;
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    // 外部可能传入空列表（深链/异常 extra）；空列表会让下面的 clamp
    // 出现 lowerLimit > upperLimit 而抛 ArgumentError，故退化为单张模式。
    final List<int>? incoming = widget.photoIds;
    _ids = (incoming == null || incoming.isEmpty)
        ? <int>[widget.photoId]
        : incoming;
    _currentIndex = widget.initialIndex ??
        (_ids.contains(widget.photoId)
            ? _ids.indexOf(widget.photoId)
            : 0);
    _currentIndex = _currentIndex.clamp(0, _ids.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _toggleFullscreen() => setState(() => _fullscreen = !_fullscreen);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 全屏态下返回 = **退出全屏**，而不是直接退回相册列表。
      //
      // 主流相册（Google 相册 / iOS 相册）都是这个层级：全屏查看是一层
      // "放大"，返回先收起它。原来的 `canPop: true` 会一路退回列表，用户
      // 丢失当前浏览位置，还得重新滚回来找那张照片。
      canPop: !_fullscreen,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return; // 已经 pop 了（非全屏态）：无需干预
        if (_fullscreen) {
          setState(() => _fullscreen = false); // 消费本次返回：退出全屏
        } else {
          context.pop();
        }
      },
      child: Scaffold(
        appBar: _fullscreen
            ? null
            : AppBar(
                // 显式返回按钮：保证点按返回回到相册列表，而非退出软件。
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: '返回',
                  onPressed: () => context.pop(),
                ),
                title: Text('${_currentIndex + 1} / ${_ids.length}'),
                // —— 顶部只留「返回 / 序号 / 全屏」（对齐 Google 相册）——
                //
                // 分享、归入分类、标为已用、删除全部下沉到底部 [_ActionBar]：
                // 单张查看时用户的拇指在屏幕下半部，破坏性操作（删除）尤其
                // 不该待在容易被误触的右上角。顶部因此只剩纯导航/视图控制。
                //
                // 注意 host 已不再 watch photoDetailProvider：AppBar 不再需要
                // 照片数据（原删除/分享按钮才需要），照片内容由 [_PhotoPage]
                // 各自 watch。多 watch 一份只会让 AppBar 跟着无谓重建。
                actions: <Widget>[
                  IconButton(
                    icon: const Icon(Icons.fullscreen),
                    tooltip: '全屏',
                    onPressed: _toggleFullscreen,
                  ),
                ],
              ),
        body: PageView.builder(
          controller: _pageController,
          itemCount: _ids.length,
          onPageChanged: (int i) => setState(() => _currentIndex = i),
          itemBuilder: (BuildContext ctx, int i) => _PhotoPage(
            photoId: _ids[i],
            fullscreen: _fullscreen,
            onToggleFullscreen: _toggleFullscreen,
          ),
        ),
      ),
    );
  }
}

/// 单张照片页（PageView 的一项）。
class _PhotoPage extends ConsumerStatefulWidget {
  final int photoId;
  final bool fullscreen;
  final VoidCallback onToggleFullscreen;

  const _PhotoPage({
    required this.photoId,
    required this.fullscreen,
    required this.onToggleFullscreen,
  });

  @override
  ConsumerState<_PhotoPage> createState() => _PhotoPageState();
}

class _PhotoPageState extends ConsumerState<_PhotoPage> {
  /// PhotoView 缩放状态控制器（外置以保证全屏切换时缩放状态不丢）。
  ///
  /// 另一处用途：轻点切全屏前判断「当前是否已放大」——放大态下的轻点是
  /// 继续看细节，不该被当成"切换视图"的指令。
  final PhotoViewScaleStateController _scaleStateController =
      PhotoViewScaleStateController();

  @override
  void dispose() {
    _scaleStateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<Photo?> photoAsync =
        ref.watch(photoDetailProvider(widget.photoId));
    return photoAsync.when(
      data: (Photo? photo) {
        if (photo == null) {
          return const Center(child: Text('照片不存在或已失效'));
        }
        return _Body(
          photo: photo,
          fullscreen: widget.fullscreen,
          onToggleFullscreen: widget.onToggleFullscreen,
          scaleStateController: _scaleStateController,
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('加载失败：$e')),
    );
  }
}

/// 详情页主体：大图 + 元数据栏。
class _Body extends ConsumerStatefulWidget {
  final Photo photo;
  final bool fullscreen;
  final VoidCallback onToggleFullscreen;
  final PhotoViewScaleStateController scaleStateController;

  const _Body({
    required this.photo,
    required this.fullscreen,
    required this.onToggleFullscreen,
    required this.scaleStateController,
  });

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  /// 原图解析结果只算一次。
  ///
  /// 若写成 `FutureBuilder(future: photo.resolveFile())`，每次 rebuild
  /// （例如点「标为已用」触发 invalidate）都会重新发起一次文件解析，
  /// 界面还会闪回一次转圈。
  late Future<File?> _fileFuture;

  /// 分类归属的版本号：底部操作栏「归入分类」写库成功后 +1，
  /// [_MetaBar] 里的分类区块据此重新拉取自己的分类列表。
  ///
  /// 为什么不用 `ref.invalidate(photoDetailProvider)`：那个 provider 只管照片
  /// 本身（已用状态、备注等），分类区块是 [_CategoryBar] 自己用 Future 拉的
  /// 一份独立数据，invalidate 照片 provider 并不会让它重查——表现为「归入
  /// 分类后，底部弹层里已经打勾了，页面上那排分类标签还是旧的」。
  int _categoriesRevision = 0;

  void _bumpCategoriesRevision() {
    if (!mounted) return;
    setState(() => _categoriesRevision++);
  }

  @override
  void initState() {
    super.initState();
    _fileFuture = widget.photo.resolveFile();
  }

  @override
  void didUpdateWidget(_Body oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photo.id != widget.photo.id ||
        oldWidget.photo.mediaRef != widget.photo.mediaRef) {
      _fileFuture = widget.photo.resolveFile();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (BuildContext ctx, BoxConstraints c) {
        // 图片区高度：**固定占位**，绝不让元信息把它挤小（对齐 Google 相册：
        // 图片占大头、信息在下方独立滚动）。改之前元信息是不滚动的 Column
        // 子项，内容一多就把 Expanded 里的图片压成一条——用户反馈的
        // 「照片不是很大」正是这个原因。
        // - 全屏：占满 body；
        // - 非全屏：固定 56%，同时保证下方至少留 200 给元信息（它自己可滚）。
        //   clamp 的 lower 必须 ≤ upper，否则直接抛 ArgumentError；upper 用
        //   max(120, …) 兜底，横屏/分屏这种极矮机身也不会崩。
        final double imgH = widget.fullscreen
            ? c.maxHeight
            : (c.maxHeight * 0.56)
                .clamp(120.0, math.max(120.0, c.maxHeight - 200.0));
        return Column(
          children: <Widget>[
            SizedBox(
              height: imgH,
              // 图片区整块黑底 + ClipRect：
              // 1) 与下方浅色元信息区形成硬分界，不再「照片和字融为一体」；
              // 2) 不做圆角——和全屏态保持一致，整块黑更干净。
              child: ColoredBox(
                color: Colors.black,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      // 视频：不经 PhotoView，直接进播放面板。
                      //
                      // 视频分支刻意放在 FutureBuilder **外层**——VideoPane
                      // 内部自己会 resolveFile，套在 FutureBuilder 里会让每次
                      // rebuild 都多发起一次文件解析（IO 往返）。
                      // 视频不参与「轻点切全屏」：轻点继续由播放器自己处理
                      // （切播放/暂停），否则点画面想暂停会变成退出全屏。
                      if (widget.photo.isVideo)
                        VideoPane(photo: widget.photo)
                      else
                        _buildImage(scheme),
                      // 全屏态退出按钮：body 已无 AppBar，用 SafeArea 避开状态栏。
                      if (widget.fullscreen)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: SafeArea(
                            bottom: false,
                            child: IconButton(
                              icon: Icon(Icons.fullscreen_exit,
                                  color: scheme.onSurface),
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    scheme.surface.withValues(alpha: 0.6),
                              ),
                              tooltip: '退出全屏',
                              onPressed: widget.onToggleFullscreen,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (!widget.fullscreen)
              // 图片与信息之间的分隔线（图片区已是纯黑，这条线是第二重分界）。
              Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
            if (!widget.fullscreen)
              // 元信息：**独立滚动**。用 Expanded 只吃「图片区与操作栏之间」
              // 剩下的空间，绝不反向挤压图片。
              Expanded(
                child: ColoredBox(
                  color: scheme.surface,
                  child: SingleChildScrollView(
                    child: _MetaBar(
                      photo: widget.photo,
                      categoriesRevision: _categoriesRevision,
                    ),
                  ),
                ),
              ),
            // 底部操作栏（分享 / 归入分类 / 标为已用 / 删除）。
            // 顺序：元信息在上、操作在下——与 Google 相册一致（先看清这张
            // 照片的信息，再做动作）。全屏态不显示，与元信息同一套规则。
            if (!widget.fullscreen)
              _ActionBar(
                photo: widget.photo,
                onAssignDone: _bumpCategoriesRevision,
              ),
          ],
        );
      },
    );
  }

  /// 图片区内容：解析原图 → PhotoView（自带双指缩放/双击缩放/平移）。
  Widget _buildImage(ColorScheme scheme) {
    return FutureBuilder<File?>(
      future: _fileFuture,
      builder: (BuildContext ctx, AsyncSnapshot<File?> snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final File? file = snap.data;
        if (file == null) {
          // 失效引用降级：展示缩略图占位。
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // 注意：widget.photo 是运行时传入的值，不是编译期常量，故不能用 const。
                PhotoThumbnail(photo: widget.photo, size: 400),
                const SizedBox(height: 8),
                Text('源文件缺失，已降级显示缩略图占位',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
          );
        }
        // 用 PhotoViewGestureDetectorScope(axis: horizontal) 包裹：
        // 这样当图片完全适配屏幕（未放大）时，PhotoView 的水平手势
        // 会让给外层 PageView 做左右滑动切换；只有放大后才独占手势。
        // 双指捏合（>1 pointer）始终由 PhotoView 认领，不会误触 PageView。
        return PhotoViewGestureDetectorScope(
          axis: Axis.horizontal,
          child: PhotoView(
            imageProvider: FileImage(file),
            scaleStateController: widget.scaleStateController,
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            // 初始与最小缩放都用 contained：进页面必须**完整看到整张图**，
            // 不裁切；也不能缩到比「适配屏幕」更小（否则会露出大片黑边）。
            minScale: PhotoViewComputedScale.contained,
            initialScale: PhotoViewComputedScale.contained,
            // 轻点 = 进/退全屏。
            //
            // 用 PhotoView 自带的 onTapUp，而不是在外面套 GestureDetector：
            // PhotoView 的缩放/平移识别器会在手势竞技场里胜出，外层 tap 常常
            // 收不到事件；这里的回调本来就挂在它自己的手势识别器上，天然共存。
            // 放大态（用户已缩放到细节）轻点不切全屏，避免看细节时误退出。
            onTapUp: (BuildContext ctx, TapUpDetails details,
                PhotoViewControllerValue value) {
              final PhotoViewScaleState state =
                  widget.scaleStateController.scaleState;
              if (state != PhotoViewScaleState.initial) return;
              widget.onToggleFullscreen();
            },
          ),
        );
      },
    );
  }
}

/// 详情页底部操作栏（对齐 Google 相册：操作放在拇指可及的底部）。
///
/// 为什么不在 AppBar：单张查看时用户的拇指在屏幕下半部，把「删除」这类
/// 破坏性操作放在右上角容易被误触，也不符合 Android/Material 的拇指区原则。
/// 顶部因此只留「返回 / 序号 / 全屏」，全部内容操作收敛到这里。
class _ActionBar extends ConsumerWidget {
  final Photo photo;

  /// 分类归属写库成功后回调：让上方的分类标签区块重新加载。
  final VoidCallback? onAssignDone;

  const _ActionBar({required this.photo, this.onAssignDone});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        // 与内容区分隔的细分隔线（outlineVariant 是 M3 的「低对比度分隔」）。
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      // 底部安全区：详情页 body 没有 bottomNavigationBar，若不垫开，
      // 图标下的小字会被系统手势条/导航栏压住。
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _item(
                context,
                Icons.share_outlined,
                '分享',
                () => SharePanel.show(context, <Photo>[photo]),
              ),
              _item(
                context,
                Icons.folder_outlined,
                '归入分类',
                () async {
                  final int? id = photo.id;
                  if (id == null) return;
                  final bool changed =
                      await AssignCategorySheet.show(context, <int>[id]);
                  // 只有真的写入过才刷新，避免每次关掉面板都白跑一次查询。
                  if (changed) onAssignDone?.call();
                },
              ),
              _item(
                context,
                photo.isUsed ? Icons.check_circle : Icons.check_circle_outline,
                // 文案与多选操作栏保持一致（那边是「标为未用」），
                // 同一动作不要在不同页面叫两个名字。
                photo.isUsed ? '标为未用' : '标为已用',
                () async {
                  if (photo.id == null) return;
                  await ref
                      .read(photoRepositoryProvider)
                      .markUsed(photo.id!, !photo.isUsed);
                  // 跨 async gap 后用 context/ref 前必须确认仍挂载：
                  // 用户可能在写库期间就返回了列表。
                  if (context.mounted) {
                    ref.invalidate(photoDetailProvider(photo.id!));
                  }
                },
              ),
              _item(
                context,
                Icons.delete_outline,
                '删除',
                () async {
                  // 与多选删除共用同一套确认对话框与提示文案。
                  final bool deleted = await confirmAndDeletePhotos(
                    context,
                    ref,
                    <Photo>[photo],
                    clearSelection: false,
                  );
                  if (deleted && context.mounted) context.pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 单个操作：图标在上、小字在下，整块（含文字）可点。
  ///
  /// 触控目标：IconButton 自带 48x48 最小命中区（M3 要求），文字本身不进
  /// 命中区，因此外层再套一层 [InkWell] 把「图标 + 文字」整块变成热点——
  /// 点文字也能触发，且有统一的水波纹反馈。
  ///
  /// 两层都挂 [onTap] 不会重复触发：InkWell 与 IconButton 的 tap 识别器在
  /// 同一根指针的手势竞技场里，内层（IconButton）先加入竞技场并在抬起时
  /// 胜出，外层 InkWell 的 onTap 不再执行；点在文字/留白处时则由外层接管。
  Widget _item(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              icon: Icon(icon),
              iconSize: 24,
              tooltip: label,
              color: scheme.onSurfaceVariant,
              onPressed: onTap,
            ),
            // 小字：11sp 保证 4 个操作在窄屏上也能一行排开。
            Text(
              label,
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// 元数据栏：已用状态角标 + id/来源相册 + 分类 + 拍摄信息 + 备注区块。
///
/// 只承载**信息展示**（与编辑入口：分类编辑、备注），不做批量/内容操作——
/// 那些统一在底部 [_ActionBar]。
class _MetaBar extends ConsumerWidget {
  final Photo photo;

  /// 分类归属版本号（由 [_BodyState] 在底部操作栏写库成功后递增），
  /// 透传给 [_CategoryBar] 触发重新加载。
  final int categoriesRevision;

  const _MetaBar({required this.photo, this.categoriesRevision = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      // 元信息左右 16、底部 12（滚动到末尾时留一点余量，不让最后一行贴边）。
      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              StatusBadge(isUsed: photo.isUsed),
              const SizedBox(width: 12),
              // 「标为已用 / 取消已用」已下沉到底部 [_ActionBar]，这里只留
              // 标识与来源信息。Expanded 让两行文字占满剩余宽度（去掉按钮后
              // 不会留下多余空隙）。
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('ID: ${photo.id}', style: theme.textTheme.bodyMedium),
                    Text(
                      '来源相册: ${photo.sourceAlbum ?? '—'}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          // 状态行与下一区块之间只留 12（视觉上属于同一组头部信息）。
          const SizedBox(height: 12),
          // 所属分类：展示或编辑照片所属分类。
          _CategoryBar(photo: photo, revision: categoriesRevision),
          // 区块之间统一 24 的分隔线。
          Divider(height: 24, thickness: 1, color: theme.colorScheme.outlineVariant),
          // 详细信息：拍摄时间 / 尺寸 / 文件大小 / 类型 / 路径（解析 AssetEntity 与原文件）。
          _MetaInfo(photo: photo),
          Divider(height: 24, thickness: 1, color: theme.colorScheme.outlineVariant),
          // 备注区块：展示或编辑照片备注（层级浅，单条纯文本）。
          _NoteBlock(
            photo: photo,
            onChanged: (String? text) async {
              if (photo.id == null) return;
              await ref
                  .read(photoRepositoryProvider)
                  .updateNote(photo.id!, text);
              if (context.mounted) {
                ref.invalidate(photoDetailProvider(photo.id!));
              }
            },
          ),
        ],
      ),
    );
  }
}

/// 字节数格式化为可读字符串（B / KB / MB / GB）。
String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final double kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final double mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(2)} GB';
}

/// 解析出的照片元数据（部分字段可能为 null）。
class _MetaDetail {
  final String? date;
  final String? dimension;
  final String? size;
  final String? mime;
  final String? path;
  const _MetaDetail({this.date, this.dimension, this.size, this.mime, this.path});
}

/// 详细信息区块：解析 [AssetEntity] 与原文件，展示拍摄时间 / 尺寸 / 大小 / 类型 / 路径。
class _MetaInfo extends StatefulWidget {
  final Photo photo;

  const _MetaInfo({required this.photo});

  @override
  State<_MetaInfo> createState() => _MetaInfoState();
}

class _MetaInfoState extends State<_MetaInfo> {
  /// 元信息（拍摄时间/尺寸/大小/路径）只解析一次，避免每次 rebuild
  /// 都重新读 AssetEntity 与文件、并让信息区闪回转圈。
  late Future<_MetaDetail?> _future;

  @override
  void initState() {
    super.initState();
    _future = _resolve();
  }

  @override
  void didUpdateWidget(_MetaInfo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photo.id != widget.photo.id ||
        oldWidget.photo.mediaRef != widget.photo.mediaRef) {
      _future = _resolve();
    }
  }

  Future<_MetaDetail?> _resolve() async {
    String? date, dim, size, mime, path;
    try {
      final pm.AssetEntity? entity = widget.photo.mediaRef.isUri
          ? await pm.AssetEntity.fromId(widget.photo.mediaRef.value)
          : null;
      if (entity != null) {
        mime = entity.mimeType;
        final DateTime dt = assetTakenTime(entity);
        String p2(int n) => n.toString().padLeft(2, '0');
        date =
            '${dt.year}-${p2(dt.month)}-${p2(dt.day)} ${p2(dt.hour)}:${p2(dt.minute)}';
        dim = '${entity.width} × ${entity.height}';
      }
      final File? file = await widget.photo.resolveFile();
      if (file != null) {
        path = file.path;
        size = _formatBytes(await file.length());
      }
    } catch (_) {
      // 解析失败静默降级，信息区块不显示即可。
    }
    return _MetaDetail(date: date, dimension: dim, size: size, mime: mime, path: path);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return FutureBuilder<_MetaDetail?>(
      future: _future,
      builder: (BuildContext ctx, AsyncSnapshot<_MetaDetail?> snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final _MetaDetail? d = snap.data;
        final List<List<String>> rows = <List<String>>[
          if (d?.date != null) <String>['拍摄时间', d!.date!],
          // 视频时长（导入时入库，无需解析实体）。
          if (widget.photo.isVideo && widget.photo.durationLabel != null)
            <String>['时长', widget.photo.durationLabel!],
          if (d?.dimension != null) <String>['尺寸', d!.dimension!],
          if (d?.size != null) <String>['文件大小', d!.size!],
          if (d?.mime != null) <String>['类型', d!.mime!],
          if (d?.path != null) <String>['路径', d!.path!],
        ];
        if (rows.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _sectionTitle(context, Icons.info_outline, '详细信息'),
            const SizedBox(height: 8),
            // 键值对：左列标签定宽 72（各行列对齐），右列 Expanded 支持长路径
            // 多行换行；相邻两行之间固定 6 的间距（第一行不加）。
            for (int i = 0; i < rows.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 72,
                      child: Text(
                        rows[i][0],
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    Expanded(
                      child: Text(rows[i][1], style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// 元信息区块小标题：图标 + 统一排版的标题文字。
///
/// 「详细信息 / 所属分类 / 备注」三处共用，保证字号与颜色一致
/// （titleSmall + onSurfaceVariant，与正文形成层级但不喧宾夺主）。
Widget _sectionTitle(BuildContext context, IconData icon, String text) {
  final ThemeData theme = Theme.of(context);
  final ColorScheme scheme = theme.colorScheme;
  return Row(
    children: <Widget>[
      Icon(icon, size: 18, color: scheme.onSurfaceVariant),
      const SizedBox(width: 6),
      Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

/// 所属分类区块：展示照片当前归属的分类，并提供编辑入口。
///
/// 点击可拉起 [AssignCategorySheet] 修改归属；归属变化后自动刷新本详情页。
class _CategoryBar extends ConsumerStatefulWidget {
  final Photo photo;

  /// 分类归属版本号：变化时重新拉取本区块的分类列表。
  ///
  /// 外部（底部操作栏的「归入分类」）写库后无法直接调用本 State 的方法，
  /// 用版本号传信号比 GlobalKey 更省事，也不会因为 widget 重建顺序变化失效。
  final int revision;

  const _CategoryBar({required this.photo, this.revision = 0});

  @override
  ConsumerState<_CategoryBar> createState() => _CategoryBarState();
}

class _CategoryBarState extends ConsumerState<_CategoryBar> {
  /// 当前所属分类列表（id + 名称）。
  List<({int id, String name})> _categories = const <({int id, String name})>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void didUpdateWidget(_CategoryBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 底部操作栏改了归属，或左右滑动切到了另一张照片：重新拉分类列表。
    if (oldWidget.revision != widget.revision ||
        oldWidget.photo.id != widget.photo.id) {
      _loadCategories();
    }
  }

  Future<void> _loadCategories() async {
    if (widget.photo.id == null) return;
    final list = await ref
        .read(photoRepositoryProvider)
        .categoriesOfPhotoWithNames(widget.photo.id!);
    if (mounted) {
      setState(() {
        _categories = list;
        _loading = false;
      });
    }
  }

  /// 分类变更后刷新本区块（由 [AssignCategorySheet] 完成写库后触发）。
  void _onChanged() {
    if (widget.photo.id != null && mounted) {
      _loadCategories();
      // 同时让详情页整体刷新（标记已用等状态联动）。
      ref.invalidate(photoDetailProvider(widget.photo.id!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            // 小标题：与「详细信息 / 备注」统一排版。
            Expanded(child: _sectionTitle(context, Icons.folder, '所属分类')),
            TextButton.icon(
              icon: const Icon(Icons.edit, size: 18),
              label: const Text('编辑分类'),
              onPressed: () => _showAssign(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // 分类加载态 / 空态 / 有分类态：整体作为单个列表项，避免 collection-for
        // 与 if/else 表达式链在列表上下文里的解析歧义。
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_categories.isEmpty)
          Text('未归入任何分类',
              style: TextStyle(color: scheme.onSurfaceVariant))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final ({int id, String name}) cat in _categories)
                _CategoryChip(
                  name: cat.name,
                  onRemove: () async {
                    if (widget.photo.id == null) return;
                    await ref
                        .read(photoRepositoryProvider)
                        .unassignCategory(widget.photo.id!, cat.id);
                    _onChanged();
                  },
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _showAssign(BuildContext context) async {
    if (widget.photo.id == null) return;
    await AssignCategorySheet.show(context, <int>[widget.photo.id!]);
    _onChanged();
  }
}

/// 单个分类标签（带移除按钮）。
class _CategoryChip extends StatelessWidget {
  final String name;
  final VoidCallback onRemove;

  const _CategoryChip({required this.name, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Chip(
      label: Text(name),
      deleteIcon: const Icon(Icons.close, size: 16),
      onDeleted: onRemove,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: scheme.outlineVariant),
    );
  }
}

/// 照片备注区块：展示已有备注（浅色卡片），并提供编辑入口。
///
/// 层级浅：仅一个文本框，不做多级标签树（第四轮打磨需求）。
class _NoteBlock extends StatelessWidget {
  final Photo photo;
  final ValueChanged<String?> onChanged;

  const _NoteBlock({required this.photo, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            // 小标题：与「详细信息 / 所属分类」统一排版。
            Expanded(child: _sectionTitle(context, Icons.note, '备注')),
            TextButton.icon(
              icon: const Icon(Icons.edit, size: 18),
              label: const Text('编辑备注'),
              onPressed: () => _showEdit(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (photo.note != null && photo.note!.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(photo.note!),
          )
        else
          Text('暂无备注', style: TextStyle(color: scheme.onSurfaceVariant)),
      ],
    );
  }

  Future<void> _showEdit(BuildContext context) async {
    final TextEditingController controller =
        TextEditingController(text: photo.note ?? '');
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('编辑备注'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入照片备注（纯文本）',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null) {
      onChanged(result.isEmpty ? null : result);
    }
  }
}
