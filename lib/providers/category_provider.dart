import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:work_photos/data/db/app_database.dart';
// appDatabaseProvider 定义于 providers/database_provider.dart。
import 'package:work_photos/providers/database_provider.dart';
import 'package:work_photos/data/models/category.dart';
import 'package:work_photos/data/repositories/category_repository.dart';
import 'package:work_photos/features/classify/category_sort.dart';
import 'package:work_photos/features/me/settings_provider.dart';

/// 分类仓储 Provider。
final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  final AppDatabase db = ref.watch(appDatabaseProvider);
  return CategoryRepository(db);
});

/// 分类列表（流式，实时刷新；数据库顺序 = 手动拖拽的 sortOrder）。
final categoryListProvider = StreamProvider<List<Category>>((ref) {
  final CategoryRepository repo = ref.watch(categoryRepositoryProvider);
  return repo.watchAll();
});

/// 当前分类排序模式（跟随设置，跨会话持久化）。
final categorySortModeProvider = Provider<String>((ref) {
  return ref.watch(settingsProvider).categorySortMode;
});

/// 按当前排序模式排好的分类列表（**扁平**排序：整体排一次，父子关系会被
/// 打散）。只适合「只需要这个集合」的场景，例如分类表单里的父级下拉候选。
///
/// ⚠️ 凡是**给人看的列表**（筛选条芯片、搜索页芯片、管理页、各类弹层），
/// 都应该用 [treeOrderedCategoryListProvider]——否则同一条分类在不同页面
/// 的首尾顺序会对不上。
final sortedCategoryListProvider = Provider<List<Category>>((ref) {
  final List<Category> flat =
      ref.watch(categoryListProvider).valueOrNull ?? const <Category>[];
  return sortCategories(flat, ref.watch(categorySortModeProvider));
});

/// 分类的**树序**视图：父在前、子紧随其后（DFS 展开），每层按当前排序模式排。
///
/// 与分类页（category_page.dart）、归入分类弹层（assign_category_sheet.dart）、
/// 快速导入弹层（quick_import_sheet.dart）用的是同一个 [treeOrdered]，
/// 保证「同一个分类在任何地方出现的相对顺序都一致」。
///
/// 缺陷背景：相册页筛选条与搜索页原先用 [sortedCategoryListProvider]（扁平
/// 排序），有子分类时顺序会和分类页对不上——例如分类页是
/// 「苹果 → 苹果-子 → 香蕉」，筛选条却是「苹果 → 香蕉 → 苹果-子」，
/// 用户会以为筛选条里少了/多了分类。
final treeOrderedCategoryListProvider = Provider<List<Category>>((ref) {
  final List<Category> flat =
      ref.watch(categoryListProvider).valueOrNull ?? const <Category>[];
  return treeOrdered(flat, sortMode: ref.watch(categorySortModeProvider));
});
