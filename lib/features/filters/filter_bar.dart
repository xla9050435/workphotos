import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/data/models/category.dart';
import 'package:work_photos/data/models/used_status.dart';
import 'package:work_photos/providers/category_provider.dart';
import 'package:work_photos/providers/photo_provider.dart';

/// 网格筛选条（B6）。
///
/// 选择"分类（含全部）"、"已用 / 未用 / 全部"状态、"按日期"与"星期几"，
/// 写入 [gridFilterProvider]；[PhotoGridPage] 据此作为 [photoListProvider] 的
/// family 参数过滤网格。各筛选条件相互独立、可叠加（取交集）。
class FilterBar extends ConsumerWidget {
  const FilterBar({super.key});

  /// 星期几标签（周一至周日），索引 i 对应 [DateTime.weekday] = i+1。
  static const List<String> _weekdayLabels = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PhotoFilter filter = ref.watch(gridFilterProvider);
    // 分类芯片用**树序**（父在前、子紧随其后），与分类管理页 / 归入分类弹层
    // 完全一致；用扁平排序会出现「苹果 → 香蕉 → 苹果-子」这种父子被打散的
    // 顺序，和分类页对不上。
    final List<Category> cats = ref.watch(treeOrderedCategoryListProvider);
    // 原始流：仅用于 loading / error 判定——treeOrderedCategoryListProvider
    // 把二者都压成空列表，直接用它判空会在冷启动/出错时误渲染成「无分类」。
    final AsyncValue<List<Category>> catsAsync =
        ref.watch(categoryListProvider);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: <Widget>[
          // 三个分类芯片互斥，唯一真相是 (categoryId, onlyUncategorized) 的组合：
          // - 全部分类：categoryId == null && !onlyUncategorized
          // - 某个分类：categoryId == id   && !onlyUncategorized
          // - 未分类  ：categoryId == null &&  onlyUncategorized
          // 判据里必须同时看两个字段，否则「未分类」选中时「全部分类」也会
          // 一起高亮（两者 categoryId 都是 null）。
          _chip(
            '全部分类',
            filter.categoryId == null && !filter.onlyUncategorized,
            () => _setCategory(ref, null),
          ),
          _chip(
            '未分类',
            filter.categoryId == null && filter.onlyUncategorized,
            () => _setCategory(ref, null, onlyUncategorized: true),
          ),
          // 加载中 / 加载失败：不渲染分类芯片（避免闪「无分类」或空白）。
          if (catsAsync.isLoading || catsAsync.hasError)
            const SizedBox.shrink()
          else
            for (final Category c in cats)
              _chip(
                c.name,
                // 具体分类要求 onlyUncategorized == false：切到某个分类时
                // 必须同时清掉「未分类」，两者不会同时高亮。
                filter.categoryId == c.id && !filter.onlyUncategorized,
                () => _setCategory(ref, c.id),
              ),
          const VerticalDivider(width: 16),
          _chip('全部状态', filter.status == null,
              () => _setStatus(ref, null)),
          _chip('已用', filter.status == UsedStatus.used,
              () => _setStatus(ref, UsedStatus.used)),
          _chip('未用', filter.status == UsedStatus.unused,
              () => _setStatus(ref, UsedStatus.unused)),
          const VerticalDivider(width: 16),
          // 日期与星期几（1 + 7 个 chip）低频且占位大，收进底部抽屉，
          // 避免整条筛选栏被拉成 15+ 个 chip、找"周三"要横滑很久。
          _moreFilterChip(context, ref, filter),
        ],
      ),
    );
  }

  /// 「日期 / 星期」入口：把低频的两个维度收进底部抽屉。
  ///
  /// 有激活条件时 chip 高亮并标出数量，避免"筛选生效了但看不出在哪"。
  Widget _moreFilterChip(
      BuildContext context, WidgetRef ref, PhotoFilter filter) {
    final int active =
        (filter.date != null ? 1 : 0) + (filter.weekday != null ? 1 : 0);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        avatar: const Icon(Icons.tune, size: 18),
        label: Text(active == 0 ? '日期 / 星期' : '日期 / 星期 · $active'),
        selected: active > 0,
        onSelected: (_) => _showMoreFilters(context, ref),
      ),
    );
  }

  Future<void> _showMoreFilters(BuildContext context, WidgetRef ref) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      // 挂根 Navigator：否则多选态下打开筛选抽屉按返回会先清空选中，
      // 而且弹层盖不住底部导航栏（见 AppScaffold 里的说明）。
      useRootNavigator: true,
      builder: (BuildContext ctx) => Consumer(
        builder: (BuildContext ctx, WidgetRef r, Widget? _) {
          final PhotoFilter f = r.watch(gridFilterProvider);
          final ThemeData theme = Theme.of(ctx);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('按日期与星期筛选', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  // 二者互斥，必须写出来：否则用户会以为能叠加，筛出空列表
                  // 时完全不知道是被自己的组合条件挡掉的。
                  Text(
                    '「具体日期」与「星期几」二选一，选了其中一个会自动清掉另一个。',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  Text('具体日期', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[_dateChip(ctx, r, f)],
                  ),
                  const SizedBox(height: 20),
                  Text('星期几（每周重复）', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      for (int i = 0; i < _weekdayLabels.length; i++)
                        _weekdayChip(
                            r, f, i + 1, '周${_weekdayLabels[i]}'),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: <Widget>[
                      TextButton.icon(
                        icon: const Icon(Icons.filter_alt_off, size: 18),
                        label: const Text('清除'),
                        onPressed: () {
                          _setDate(r, null);
                          _setWeekday(r, null);
                        },
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('完成'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => onTap(),
      ),
    );
  }

  /// 日期筛选芯片：未选时显示"按日期"，选中后显示 M/D 并再次点击清除。
  Widget _dateChip(BuildContext context, WidgetRef ref, PhotoFilter filter) {
    final String label =
        filter.date == null ? '按日期' : '${filter.date!.month}/${filter.date!.day}';
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: filter.date != null,
        onSelected: (_) async {
          if (filter.date != null) {
            _setDate(ref, null);
            return;
          }
          final DateTime? picked = await showDatePicker(
            context: context,
            initialDate: DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime.now(),
          );
          if (picked != null) _setDate(ref, picked);
        },
      ),
    );
  }

  Widget _weekdayChip(
      WidgetRef ref, PhotoFilter filter, int weekday, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: filter.weekday == weekday,
        onSelected: (_) =>
            _setWeekday(ref, filter.weekday == weekday ? null : weekday),
      ),
    );
  }

  // —— 以下各 setter 在更新单一字段时保留其它筛选条件 ——

  /// 设置分类维度：「全部分类」/「未分类」/「某个分类」三态互斥。
  ///
  /// 统一在这里落「未分类」开关，避免每个调用点各写一遍导致状态组合非法
  /// （例如 categoryId=null 但 onlyUncategorized 没被清掉）。
  /// - `categoryId == null && !onlyUncategorized` → 全部分类
  /// - `categoryId == null && onlyUncategorized` → 未分类
  /// - `categoryId != null` → 某个分类（onlyUncategorized 恒为 false）
  void _setCategory(WidgetRef ref, int? categoryId,
      {bool onlyUncategorized = false}) {
    final PhotoFilter f = ref.read(gridFilterProvider);
    ref.read(gridFilterProvider.notifier).state = PhotoFilter(
      categoryId: categoryId,
      status: f.status,
      date: f.date,
      weekday: f.weekday,
      onlyUncategorized: onlyUncategorized,
    );
  }

  void _setStatus(WidgetRef ref, UsedStatus? status) {
    final PhotoFilter f = ref.read(gridFilterProvider);
    ref.read(gridFilterProvider.notifier).state = PhotoFilter(
      categoryId: f.categoryId,
      status: status,
      date: f.date,
      weekday: f.weekday,
      onlyUncategorized: f.onlyUncategorized,
    );
  }

  /// 设置具体日期，**并清掉星期筛选**。
  ///
  /// 「具体日期」与「星期几」语义互斥：同时生效意味着「某年某月某日 **且**
  /// 那天是周一」，除了那一天恰好是周一，结果恒为空。用户看到的是「筛完
  /// 一张照片都没有」，而两个 Chip 都亮着——很难想到是自己组合出的矛盾条件。
  /// 所以选一个就清掉另一个，并在抽屉文案里写明。
  void _setDate(WidgetRef ref, DateTime? date) {
    final PhotoFilter f = ref.read(gridFilterProvider);
    ref.read(gridFilterProvider.notifier).state = PhotoFilter(
      categoryId: f.categoryId,
      status: f.status,
      date: date,
      // 只有「真的选了日期」才清星期；清除日期（date == null）时不动星期，
      // 否则点「清除」会把两个都抹掉（抽屉里另有「清除」按钮干这件事）。
      weekday: date == null ? f.weekday : null,
      onlyUncategorized: f.onlyUncategorized,
    );
  }

  /// 设置星期筛选，**并清掉具体日期**（互斥原因见 [_setDate]）。
  void _setWeekday(WidgetRef ref, int? weekday) {
    final PhotoFilter f = ref.read(gridFilterProvider);
    ref.read(gridFilterProvider.notifier).state = PhotoFilter(
      categoryId: f.categoryId,
      status: f.status,
      date: weekday == null ? f.date : null,
      weekday: weekday,
      onlyUncategorized: f.onlyUncategorized,
    );
  }
}
