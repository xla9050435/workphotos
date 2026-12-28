# AI / 开发者交接文档 · work_photos

> 生成时间：2026-10-31
> 适用对象：接手本项目的 AI Agent 或开发者
> 阅读顺序建议：**第 0 → 1 → 2 → 3 节必读（约 10 分钟）**，其余按需查阅。

---

## 0. 30 秒摘要

| 项 | 值 |
|---|---|
| 项目 | `work_photos` —— Android 优先的**照片逻辑分类** App（Flutter） |
| 工程路径 | `D:\work_photos`（**必须纯英文路径**，中文路径会让 Gradle 挂） |
| 当前版本 | `pubspec.yaml` = **1.3.1+43** |
| 源码规模 | `lib/` 下 87 个 `.dart`（含 4 个 `*.g.dart` 生成文件） |
| 构建状态 | `flutter analyze --no-pub` → **0 issue**；`flutter build apk --release` → 通过，**68.3 MB**（71,596,277 字节） |
| ⚠️ **最大风险** | **Git HEAD 停在 v1.3.1+24，工作区是 v1.3.1+43：19 个版本的改动全部未提交（67 个变更路径 + 10 个未跟踪文件）。** |
| 真机验证 | 部分完成。设备：小米 MI 6（sagit / Android 9 / 1080x1920 / density 480） |

**接手第一件事：先决定是否提交这批未提交的改动（见 §2.2），再做任何新改动。**

---

## 1. 项目定位与核心铁律

面向「工作时需要把照片分类整理」的人：把系统相册里的照片用**逻辑分类**组织起来，
标记已用/未用，然后批量分享、打包 PDF/ZIP 发出去。

### 铁律 1：永不复制、永不上传（D2 / D4）

数据库只存 `AssetEntity.id`（或本地文件路径），**不存图片字节、不建图片副本、不做云同步**。
真实文件始终留在系统相册。详见 `lib/core/utils/media_ref.dart`。

> 任何「把图片拷到 App 私有目录」的实现都属于破坏性设计，不要做。

### 铁律 2：本期只做逻辑归类（D2）

分类是数据库里的多对多关系，**不创建真实文件系统目录**。
`categories.createEntityFolder` 字段是给未来留的，当前不使用。

### 已确认的产品决策（D1–D5）

- **D1** 一张照片可属于多个分类（多对多）。
- **D2** 只做逻辑归类，不建真实文件夹。
- **D3** 不做云同步；`photos.sync_state` 字段预留。
- **D4** 仅 Android（代码结构未强绑平台，未来可扩）。
- **D5** 打包 PDF 只含图片与文件名，无备注/日期/水印。

---

## 2. 当前状态（必读）

### 2.1 版本与构建

```
pubspec.yaml:        version: 1.3.1+43
android applicationId: com.example.work_photos   ← 仍是 example 占位！
APK:                 build/app/outputs/flutter-apk/app-release.apk  (68.3 MB)
```

- `com.example.work_photos` **不是可发布的应用 ID**。上架/正式分发前必须改成真实域名反写
  （改 `android/app/build.gradle.kts`，注意同时会影响已装机用户的升级路径——包名一变就是新应用）。
- APK 体积 68.3 MB 属正常（Flutter 三 ABI + 原生库）。

### 2.2 ⚠️ Git 未提交状态（最高优先级风险）

```
HEAD:  29c3f38  "chore: bump version to v1.3.1+24"  (2026-10-19)
工作区: 1.3.1+43
差异:   67 个变更路径，+3674 / -2007 行；另有 10 个未跟踪文件
stash:  空
分支:   仅 main（origin/main 同源）
```

也就是说 **+25 → +43 共 19 个构建版本的成果只存在于工作区**，包括：

- 新增文件（未跟踪，最危险——`git checkout` 不会救回来）：
  `lib/services/media_availability.dart`、`lib/features/library/delete_flow.dart`、
  `lib/widgets/year_scrubber.dart`、`docs/`、`tool/verify_sql.py`、`legacy/`
- 删除的文件：`README_B1.md`、`SCRIPTS_QA.md`、`lib/core/errors.dart`、`setup_b1.bat`
  （部分内容迁到 `docs/` 与 `legacy/`）
- 全部业务代码修改

**建议动作**：接手后第一件事先 `git add -A && git commit`（或至少先打一个备份分支/压缩包），
再动代码。仓库根已有一次历史备份 `photo_manager_backup_20261019.zip`（在上级工作区目录）。

### 2.3 最近一次改动的验证边界（重要）

最新功能「多选拖动整行/整列」（2026-10-26 晚）的验证状态是：

- ✅ `flutter analyze --no-pub` → 0 issue
- ❌ **没有重新构建 APK**（现存 APK 时间戳 10-26 18:46，早于该改动）
- ❌ **没有真机验证**

接手后若要确认这个功能，需重新构建并上机测。

---

## 3. 环境与命令（本机实测可用）

### 3.1 工具链位置

| 工具 | 路径 |
|---|---|
| Flutter | `D:\flutter`（`D:\flutter\bin\flutter.bat`） |
| Dart SDK | `D:\flutter\bin\cache\dart-sdk\bin\dart.exe` |
| JDK | `D:\jdk-17.0.14+7` |
| Android SDK | 由 `build_and_run.bat` 里的 `ANDROID_SDK_DIR` 指定 |
| adb（可用版） | `D:\369VR V1.1.5\third_party\scrcpy-win64\adb.exe`（36.0.0）<br>⚠️ SDK 自带的 35.0.2 连不上 MI 6，别用 |

### 3.2 常用命令（agent 内可直接跑）

```bash
cd /d/work_photos
export PATH="/d/flutter/bin:/d/flutter/bin/cache/dart-sdk/bin:$PATH"

# 静态检查（约 7-10 秒）
flutter analyze --no-pub

# 发布构建（约 2.5 分钟；冷缓存约 21 分钟）
flutter build apk --release
```

### 3.3 构建的三条硬规则（踩过坑，别省）

1. **发布构建绝对不要加 `--no-pub`。**
   改过依赖后必须让工具按 release 变体重新生成 `GeneratedPluginRegistrant.java`。
   加 `--no-pub` 会沿用 `pub get` 那份含 dev 插件（`integration_test`）的版本 →
   编译报找不到 `IntegrationTestPlugin`；若为了绕开而手删注册文件 → **APK 能开但黑屏一直转圈**
   （所有插件都没注册，权限检查的 Future 永不完成）。
   自检：`grep -c integration_test android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` 应为 `0`。
2. **`flutter analyze` 可以加 `--no-pub`**，前提是依赖已解析。
   清过 Pub 缓存后直接 analyze 会报**两千多条假错误**（`SharedPreferences 未定义` 之类），
   先 `flutter pub get` 即可。
3. **`flutter test` 当前跑不了**：`sqlite3` 的 native assets build hook 超时（exit 143），
   是环境/网络问题不是代码问题。要验证 SQL 逻辑，用
   `C:\Users\19629\.workbuddy\binaries\python\envs\default\Scripts\python.exe` 跑纯 Python + sqlite3
   （现成脚本：`tool/verify_sql.py`）。

### 3.4 一键脚本（给最终用户用，不是给开发用）

- `build_and_run.bat` —— 从零跑通：环境体检 → doctor → create → 注入权限 → pub get → build_runner → run
- `build_apk.bat` —— 打 release APK（传 `debug` 参数可打 debug）
- `setup_github_remote.bat` —— 配置 GitHub 远端

> 改这些 `.bat` 前**必读** `docs/DEVELOPMENT.md` 第 7.4 节：全文必须纯 ASCII、
> 所有 flutter/dart 调用必须加 `call`、单行 < 255 字符、CRLF 换行、不要用裸 `find`。

---

## 4. 代码地图

```
lib/
├── main.dart                  # runZonedGuarded 兜底异步异常 → _bootstrap → ProviderScope(注入 db)
├── app.dart                   # 外层 MaterialApp：home = PermissionGate（权限闸门）
├── routing/app_router.dart    # go_router：4 分支 Shell + /search + /photo/:id；RouterApp = 内层 MaterialApp.router
├── core/
│   ├── app_theme.dart         # 亮/暗双主题，由 settings.themeSeedHex 种子色生成
│   ├── constants.dart         # 全局常量（kBatchLimit 等）
│   ├── theme_mode_controller.dart
│   └── utils/                 # media_ref(引用模型) / video_mime / duration_format / media_count_label / perf_tracker / color_contrast
├── data/
│   ├── db/                    # Drift(sqflite)：app_database.dart + tables/ + daos/
│   ├── models/                # photo / category / used_status / media_type / import_item
│   ├── repositories/          # photo_repository / category_repository
│   ├── backup/backup_service.dart   # 备份导出/导入（格式 v2，兼容 v1）
│   └── metrics/usage_log.dart       # 线下参与度埋点
├── providers/                 # Riverpod：database / photo / category / selection
├── services/
│   ├── media_availability.dart  # 文件失效检测（相册页隐藏已删除的照片）
│   ├── camera_launcher.dart / app_native.dart / update_checker.dart
├── features/
│   ├── permission/            # PermissionGate：授权后 pushReplacement → RouterApp
│   ├── library/               # ★相册网格 photo_grid_page + photo_grid_item + multi_select_bar + delete_flow
│   ├── import/                # 只读相册浏览 album_browser + import_page/controller + quick_import_sheet + asset_viewer/info
│   ├── classify/              # 分类 CRUD + 树排序 + 归入分类弹层 assign_category_sheet
│   ├── detail/                # 详情页（PhotoView + 视频）photo_detail_page / video_pane
│   ├── filters/               # 筛选条 filter_bar
│   ├── search/                # 全局搜索
│   ├── share/                 # 分享面板 + packer(PDF/ZIP) + export_service
│   ├── me/                    # 我的页/设置/备份/更新流程/heart_survey
│   ├── onboarding/            # 手势引导
│   └── debug/                 # debug_home
├── widgets/
│   ├── grid_drag_select_controller.dart  # ★★ 多选拖拽连选状态机（最复杂的单文件）
│   ├── app_scaffold.dart                 # ★ 底部导航 + 返回键三层处理
│   ├── back_blocker.dart                 # 按分支隔离的返回拦截
│   ├── thumbnail.dart                    # 缩略图（含失效回报）
│   ├── continuous_grid_delegate.dart     # 连续列数布局（捏合）
│   ├── pinch_column_tracker.dart         # 双指捏合改列数
│   ├── year_scrubber.dart                # 右侧年月滚动条
│   └── status_badge / status_views
└── l10n/generated/            # gen-l10n 生成，勿手改
```

### 4.1 启动链路

```
main()
 └ runZonedGuarded(_bootstrap)
     ├ WidgetsFlutterBinding.ensureInitialized()
     ├ PerfTracker.install() / UsageLog.log('app_open')
     ├ AppDatabase()
     └ runApp(ProviderScope(overrides:[appDatabaseProvider], child: App))
         └ MaterialApp(home: PermissionGate)          ← 外层
             └ 授权成功 → pushReplacement(RouterApp)
                 └ MaterialApp.router(go_router)      ← 内层
```

> ⚠️ **本工程有两层 MaterialApp**。任何 `Navigator.of(context, rootNavigator: true)`
> 拿到的都是**最外层**。所有 `showModalBottomSheet` 都已补 `useRootNavigator: true`，
> 否则弹层盖不住底部导航栏，多选态按返回会先清空选中。

### 4.2 路由表

| 路径 | 页面 | 说明 |
|---|---|---|
| `/grid` | PhotoGridPage | 开屏默认页，相册网格 |
| `/category` | CategoryPage | 分类管理（树） |
| `/import` | ImportPage | 只读相册浏览 + 导入 |
| `/me` | MePage | 设置/备份/关于 |
| `/search` | SearchPage | 全局搜索（Shell 外） |
| `/photo/:id` | PhotoDetailPage | 详情页（Shell 外，无底栏）；`extra: {ids, index}` 支持左右滑 |

`appRouterProvider` 里有 `ref.onDispose(router.dispose)`——**不要删**，否则每次
ProviderScope 重建都会多注册一个返回键 observer，出现 "GoRouter was not disposed" 泄漏。

---

## 5. 数据模型

Drift（SQLite）。三张表：

```
photos                       categories                    photo_category
├ id (PK, autoinc)           ├ id (PK, autoinc)            ├ photoId      → photos.id
├ mediaRefValue (TEXT)       ├ name                        ├ categoryId   → categories.id
├ mediaRefType (TEXT)        ├ colorHex / iconName         └ assignedAt
├ title                      ├ createEntityFolder (预留, 未用)
├ usedStatus (0/1)           ├ parentId (自引用，树)  ★
├ note                       ├ sortOrder (拖拽顺序)
├ sourceAlbum                └ createdAt
├ syncState (预留云同步)
├ mediaType ('image'/'video')
├ durationMs / width / height
├ shotAt (拍摄时间)
└ createdAt / updatedAt
```

### 关键不变量

1. **`photos` 不存任何图片字节**，只有引用。
2. **`categories.parentId` 构成树**，可能出现脏数据/环。已有防环处理：
   `categoryDescendantIds` 带 `visited` 集合（否则成环会死循环卡死 UI）。
3. **排序稳定性**：`CategoryDao` 的排序必须补 `id` 兜底。`sortOrder` 重复时
   SQLite 返回顺序不稳定，分类会莫名换位。
4. **搜索 SQL**：分类条件全部下沉为子查询，不能 join `photo_category`——否则
   一张照片多行，`LIMIT` 语义被破坏（要 300 条可能只剩几十张）。
   `tool/verify_sql.py` 里有 10 项验证（子树/环/去重/limit）。
5. **备份格式 v2**：分类与关联带原始 id，修复了同名分类互相串的问题；仍兼容 v1。

---

## 6. 五个「不看会踩坑」的机制

### 6.1 多选拖拽连选（`grid_drag_select_controller.dart`）

相册页与导入页共用同一套状态机，通过构造参数注入差异（命中测试、选中集、滚动控制器）。

**行为约定（对齐 Google 相册 / iOS 相册）**：

- **长按 400ms 门槛**（`kLongPressDelay`）后继续拖动，才进入连选。
  未达门槛前位移超 18px（`kDragStartThreshold`）→ 取消长按计时器，本次按下不再连选
  （= 滚动意图）。这条修掉了「多选态下想滚动却把已选中的逐个取消」。
- 轴向判定**只做一次并锁定**：
  - 横向主导 → `horizontal` → **选中整列**（垂直带）
  - 纵向主导且起点命中网格项 → `verticalColumn` → **选中整行**（水平带）
  - 起点在空白处 → `scroll`，完全交给列表
- **整带选择**通过宿主提供的 `bandHits` 回调实现：返回与命中格同 `rect.top`（行）
  或同 `rect.left`（列）的全部项，容差 `bandEpsilon = 1.0`。
  同一带用 `_lastBandPos` + `_lastBandVertical` 去重，避免反复 toggle 成闪烁。
- 带内**双向 toggle**：按各格当前状态切换（未选→选中、已选→取消），拖回即取消。
- **起手格不参与 toggle**，只做「未选则加入」——否则长按回调刚选中就被 toggle 掉。
- **插值采样** 20px 步长，防快速拖动跳格漏选。
- **边缘自动滚动**：距视口上下边 80px 内启动 16ms 定时器，最高 12px/tick。
  自动滚动 tick 传的是**虚拟坐标**（新偏移下指针对应的旧布局位置），
  处理完必须把 `_lastSamplePos` 还原成真实指针位置——否则下一次真实 move 会沿
  一条不存在的斜线再刷一遍，把刚选中的取消掉（历史上出过「无规律忽明忽暗」）。
- 进入连选时 `_freezeScroll()`（`jumpTo(pixels)`）**刹住已开始的惯性**。
  只换 `NeverScrollableScrollPhysics` 只能约束新手势，已经跑起来的 ballistic 会继续。

**坑**：Dart 分析器**不能收窄实例字段的 nullable**。写 `if (bandHits != null) { bandHits(...) }`
会报 `unchecked_use_of_nullable_value`，必须先 `final bandHitsFn = bandHits;` 取局部变量。

**未验证**：整行/整列（`bandHits`）是 2026-10-26 新增，只过了 analyze，**没上真机**。

### 6.2 返回键三层处理

```
① AppScaffold 的 BackButtonListener  (lib/widgets/app_scaffold.dart)
   └ 有弹层 → 先 pop 最外层弹层
   └ 非首 tab → navigationShell.goBranch(0) 回相册（选中集保留）
② BackBlocker（按路由分支隔离）
   └ 多选态 → 清空选中并消费本次返回
   └ 详情页全屏 → 先退全屏（PopScope canPop: !_fullscreen）
③ 都不消费 → 交给系统，退出 App
```

**历史事故（务必保持现状）**：
- `handlePopRoute` 对抛异常的 observer 是 **catch + reportError，然后照样
  `SystemNavigator.pop()` 退出 App**。所以返回键 handler **绝对不能抛异常**。
  `AppScaffold` 的回调已包 try/catch 返回 false，`main()` 已包 `runZonedGuarded`。
- 不能用 `StatefulNavigationShell.of(context)` —— `AppScaffold` 本身是 Shell builder
  返回的 widget，在 InheritedWidget scope **之外**，`of` 内部 `!` 会抛空指针 →
  用户看到「按返回直接退出」。必须用构造参数传进来的 `navigationShell` 实例。
- **不要靠隐藏固定高度的栏来禁用功能**。多选态曾把 `AppBar.bottom` 设为 `null`，
  AppBar 矮 48dp → 整页上跳 61px，手指正按着的照片跑了。
  现在改成同高占位的 `_SelectionHintBar`。

### 6.3 文件失效检测（`media_availability.dart`）

相册页显示的照片可能已在系统里被删。纯数据库流不会知道，渲染时才发现是破图。

- `MediaAvailability extends StateNotifier<Set<int>>`，state = 已确认失效的 photoId。
- **主动校验** `verify(photos, batch: 40)`：每批 40 条，并发 6，结果按 `type:value`
  缓存，不重复查。
- **权限守卫**：先 `PhotoManager.getPermissionState()`（只读不弹框），
  `!ps.hasAccess` 直接返回。否则权限被收回时 `fromId` 对所有 id 都返回 null，
  会把整个相册判成「全部失效」而清空。
- **异常按可用**，宁可多一张占位图也不误藏照片。
- **被动回报** `markMissing`：缩略图确认文件不存在时上报。
- 相册页用 `ref.listen` 把新失效 id 从 `selectionProvider` 摘掉
  （否则「已选 5 项但只看得到 3 张」）。

**已知限制**：App 运行中权限被系统收回 → 被动回报会把整页暂时判成失效（看起来清空），
重启 App 恢复。属可接受取舍。

### 6.4 打包导出（PDF / ZIP）

- PDF：按页数自适应长边（≤30→1800 / ≤100→1400 / ≤300→1100 / ≤600→900 / 其余→720），
  硬上限 5000 页。uri 引用走 `photo_manager.thumbnailDataWithSize`（原生解码，Dart 不碰原图）；
  path 引用走 `image` 包解码+缩放+`encodeJpg`。每 8 页让出一次事件循环。
- ZIP：`ZipFileEncoder` **流式写盘**（曾经全量 Archive + encode，1000×5MB 必 OOM），
  `STORE` 级别跳过 deflate（媒体本身已压缩），每 20 个让出事件循环。
- `SharePanel` 显示「正在处理 X / N」+ 进度条（1% 节流），`_run` 有 catch。

### 6.5 分享面板的 pop 竞态

`SharePanel` 挂根 Navigator，分享是异步：`await Share.shareXFiles(...)` → `pop()`。
若用户在此期间按返回先 pop 掉面板，分享完成后 `context.mounted` **仍为 true**
（disposal 异步），再 pop 一次就移除了 Shell 路由 → **App 退出**。

修法：`_popped` 一次性守卫 + `_popSelf()`（带 `canPop()` 检查）。
**所有 `Navigator.of(context).pop()` 都必须走它**，新增代码不要直接调 `pop()`。

---

## 7. 近期改动时间线（v1.3.1+39 → +43）

| 版本 | 内容 |
|---|---|
| +39 | 真机验证通过。修 `StatefulNavigationShell.of(context)` 空指针；非首 tab 返回先回相册 |
| +40 | **详情页布局重构**：删掉整个 `_SwipeLayer`（140 行），图片固定占屏 56%、元信息独立滚动、轻点切全屏（`PhotoView.onTapUp`） |
| +41 | 修「长按进多选整页上跳」：多选态用同高 `_SelectionHintBar` 替换筛选条 |
| +42 | **`media_availability`**：隐藏源文件已失效的照片（见 §6.3） |
| +43 | 分类芯片改**树序**：新增 `treeOrderedCategoryListProvider`；`sortedCategoryListProvider` 补警示注释 |
| （未提交） | **多选拖动整行/整列**：`bandHits` 机制（见 §6.1）——已 analyze，未构建未上机 |

---

## 8. 已知问题与待办

### 8.1 待修（明确的功能缺陷）

1. **分类被删后筛选条件残留**：`gridFilterProvider.categoryId` 指向已删除分类 →
   网格被筛空，但筛选条上没有对应高亮芯片，用户无从定位。需要「分类列表变化时
   校验并清理 filter」。
2. **`applicationId` 仍是 `com.example.work_photos`**，上架前必须改。

### 8.2 待验证（改动已合入但没上机）

1. 多选拖动**整行/整列**（`bandHits`）——需重新构建 APK + 人工手指验证。
   `adb shell input swipe` 构造不出「按住 400ms 再拖」，必须人工测。
2. 双指**捏合改列数**（`pinch_column_tracker`）。
3. 右侧**年月滚动条**（`year_scrubber`）。
4. **万张级相册**的实际流畅度与 PDF 千页耗时/内存峰值。

### 8.3 已知取舍（判定为可接受，暂不动）

- 右侧 24dp 年月滚动条会吃掉最右列部分点击区（Google 相册同样取舍；
  改 `translucent` 会导致拖滚动条同时触发连选）。
- 万张级性能瓶颈：命中测试仍对可见项线性扫描、页面级 `watch(selectionProvider)`
  （未全部改 `select()`）、`_buildGroups` 每帧重排。属结构性优化，
  需要改布局反算 + 拆分 `select`。
- `pdf/zip` 打包仍无硬内存上限（已改流式，大幅缓解）。

### 8.4 环境限制

- `flutter test` 不可用（sqlite3 native build hook 超时）。
- 真机 MI 6 经常断连；`adb devices` 为空时需要重新插拔/重启 adb server。

---

## 9. 调试手册

### 9.1 真机截图（Windows + Git Bash，命令必须这样写）

```bash
ADB="/d/369VR V1.1.5/third_party/scrcpy-win64/adb.exe"

# 唤醒 + 解锁（设备休眠时 screencap 全黑）
"$ADB" shell input keyevent 224
"$ADB" shell wm dismiss-keyguard

# 截图：必须加 MSYS_NO_PATHCONV=1，否则 Git Bash 会把 /sdcard 改写成 PortableGit 路径
MSYS_NO_PATHCONV=1 "$ADB" exec-out screencap -p > C:/Users/19629/WorkBuddy/工作照片（软件）/_local/screenshots/x.png
```

> **不要用 `adb pull /sdcard/...`** —— 会被 Git Bash 路径改写出错。

### 9.2 日志位置

| 文件 | 内容 |
|---|---|
| `build_run.log` | `build_and_run.bat` 每次运行完整输出（覆盖写） |
| `build_apk.log` | `build_apk.bat` 输出（独立文件） |
| `_analyze*.txt` / `_build_*.log` | 历次 agent 会话留下的检查/构建日志，可参考格式 |
| logcat | `"$ADB" logcat -d | grep -E "E/flutter|MissingPluginException"` |

### 9.3 排错速查

| 症状 | 原因 / 处理 |
|---|---|
| 按返回直接退出 App | 返回键 handler 抛了异常（见 §6.2）；查 logcat 的 `Null check operator` |
| APK 能装能开但**黑屏转圈** | `GeneratedPluginRegistrant.java` 缺失 → 用 `flutter build apk --release`（不带 `--no-pub`）重来 |
| 编译报找不到 `IntegrationTestPlugin` | 同上，注册文件是 dev-inclusive 版本 |
| analyze 报两千多条「未定义」 | 依赖没解析，先 `flutter pub get` |
| 相册页出现破图占位 | `media_availability` 的 `verify` 没跑到，或权限被收回 |
| 多选拖动「忽明忽暗」 | 检查 `_lastSamplePos` 是否被虚拟坐标污染（§6.1） |
| 多选态点一下筛选条选中全没了 | 筛选条应在多选态被同高占位替换 |

---

## 10. 编码约定（照做，别创新）

1. **注释写中文，且写「为什么」不写「是什么」。** 现有代码里大量注释是在记录
   踩过的坑（「为什么不能用 X」「早期版本这样写导致 Y」）。改代码时**不要删这些注释**，
   它们比代码本身更有价值。
2. **最小变更原则**：只改必要的地方，不做顺手重构。
3. **所有 `showModalBottomSheet` 必须带 `useRootNavigator: true`**（两层 MaterialApp）。
4. **所有 pop 走 `_popSelf` 模式**（一次性守卫 + `canPop`），至少在异步流程里必须。
5. **异步回调里访问 `context` / `setState` 前必须检查 `mounted`**。
6. **新 Provider 优先用 `select()` 收窄依赖**，避免整页重建。
7. **`lib/l10n/generated/` 与 `*.g.dart` 是生成文件，不要手改**。
   改数据库表结构后必须跑 `dart run build_runner build --delete-conflicting-outputs`。
8. **列表/网格新增 key 时注意 prune**：`_itemKeys` 只 `putIfAbsent` 会随滚动无界增长
   （导入页已补 prune，相册页同理）。
9. **发布构建不带 `--no-pub`**（§3.3）。

---

## 11. 接手 Checklist

按顺序做，前两步别跳：

- [ ] **1. 备份/提交未提交的 19 个版本改动**（§2.2）。建议：
      `git add -A && git commit -m "chore: checkpoint v1.3.1+43 (uncommitted work from +25~+43)"`
      或至少 `git stash create` / 打 zip。
- [ ] **2. 跑一次基线验证**：`flutter pub get`（如缓存被清过）→ `flutter analyze --no-pub`
      → `flutter build apk --release`（约 2.5 分钟）。
- [ ] **3. 装 APK 上真机**，确认历史已验证项没回归（§7 的 +39 结论可作为验收基线）。
- [ ] **4. 重点验证新功能**：多选竖滑整行、横滑整列（§8.2 第 1 项）。
- [ ] **5. 再动新需求**。

### 推荐的首次阅读顺序

1. `docs/AI_HANDOFF.md`（本文）→ 2. `docs/DEVELOPMENT.md`（历史设计与脚本约束）
→ 3. `pubspec.yaml` → 4. `lib/main.dart` + `lib/app.dart` + `lib/routing/app_router.dart`
→ 5. `lib/data/db/tables/*.dart` + `lib/data/repositories/*.dart`
→ 6. `lib/widgets/grid_drag_select_controller.dart`（最复杂，通读注释）
→ 7. `lib/features/library/photo_grid_page.dart`（最大的页面文件）

---

## 12. 参考资料索引

| 文档 | 位置 | 内容 |
|---|---|---|
| `docs/DEVELOPMENT.md` | 本仓库 | 完整项目说明、D1–D5 决策、构建脚本踩坑（7.4 节）、目录结构 |
| `docs/google-photos-interaction-gap.md` | 本仓库 | 与 Google 相册的交互差异分析 |
| `docs/SCRIPTS_QA.md` | 本仓库 | 脚本审查清单与本机验收步骤 |
| `design_work_photos_optimization.md` | 上级工作区 | 优化设计稿 |
| `prd_work_photos_optimization.md` | 上级工作区 | 优化 PRD |
| `tool/verify_sql.py` | 本仓库 | 搜索 SQL 的 10 项验证脚本（纯 Python + sqlite3） |
| `legacy/` | 本仓库 | 已废弃脚本（`setup_b1.bat`）历史参考 |
| 更新检查源 | — | `https://api.github.com/repos/xla9050435/workphotos/releases/latest` |

---

*本文档由 AI 依据仓库当前实际状态（源码、git 状态、构建产物、历史会话记录）生成。
若与代码不符，以代码为准，并回来修正本文档。*
