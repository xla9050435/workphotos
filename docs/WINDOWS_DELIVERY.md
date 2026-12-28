# Windows 端交付说明

> 版本：v1.3.1+43 → 增加 Windows 平台与多卷宗档案馆模型（DB v6）
> 交付时间：2026-10-31

---

## 一、这次做了什么

把原本 Android-only 的 work_photos 扩成**双端协作**：

| | 手机端 | 电脑端（Windows） |
|---|---|---|
| 角色 | 引用库 + 采集端 | **实体档案例库** |
| 主界面 | 相册（不变） | **馆藏**（卷宗列表） |
| 数据 | SQLite 权威 | **磁盘 manifest 权威**，SQLite 只是可删的缓存 |

核心是三条：

1. **多卷宗档案馆模型**：没有"总照片库"。每个文件夹是一个独立卷宗，软件只索引、不搬迁、不重组你的目录。
2. **分类写在文件夹里**：每张照片的分类/已用/备注写在它所在目录的 `.workphotos.json`；卷的身份在 `.workphotos/library.json`。拷贝文件夹到任何电脑都能读出来。
3. **交接包（不自建传输协议）**：照片用你已有的工具传（LocalSend / 虾传 / 数据线），档案关系用一个几百 KB 的 `.wprelay` 包带过去，电脑端按内容指纹自动对上。

---

## 二、怎么构建

**双击项目根目录的 `build_windows.bat`**。

它会先检查前置条件（符号链接权限），然后依次执行 `pub get` → `build_runner` → `build windows --release`。

产物：`build\windows\x64\runner\Release\work_photos.exe`

### 如果脚本提示 BLOCKER

Flutter 构建 Windows 时需要为插件创建**目录符号链接**，这要求二选一：

- 用**管理员身份**打开终端再运行；或
- 打开**开发者模式**：设置 → 系统 → 开发者选项 → 开发人员模式 = 开。

（本次开发环境是受限沙箱，没有这两项权限，所以构建步骤是在沙箱外验证不了的——见第五节。）

---

## 三、功能怎么用

### 3.1 入藏一个项目文件夹

1. 打开软件，默认进入「馆藏」页
2. 点右下角「**入藏新卷**」
3. 选一个已经放着照片的文件夹（比如 `D:\客户\2024 某某大厦`）
4. 给卷宗起个名字（默认用文件夹名）
5. 等待扫描完成

**软件不会移动、重命名或删除任何文件**，只会在每个目录里写一个 `.workphotos.json`，在卷根写 `.workphotos/library.json`。

### 3.2 从手机把分类带过来

**手机端：**
1. 「我的 → 导出交接包（传到电脑）」
2. 点「导出交接包」→ 生成 `.wprelay`（几百 KB，只有分类和备注）
3. 点「分享出去」，发给电脑

**照片本身另外传**（用 LocalSend / 虾传 / 数据线都行），传到电脑上那个卷的文件夹里。

> ⚠️ **不要用微信/QQ 的「相册」发照片**——会压缩并改名，导致内容指纹全变，分类匹配不上。要走即时通讯请打包成 ZIP。

**电脑端：**
1. 馆藏页 → 卷卡片右上角菜单 → 「**应用交接包…**」
2. 选那个 `.wprelay` 文件
3. 弹窗会告诉你匹配率、强匹配多少、可能匹配多少、哪些没对上

匹配分三档：
- **强匹配**：内容指纹完全一致 → 分类直接写入
- **可能匹配**：文件名+大小一致（说明文件被重新编码过）→ 写入但标 `matchConfidence: medium`
- **待确认**：一个指纹对应多个文件 → 不自动选，列给你

如果匹配率异常低，弹窗会主动提示"可能是文件被压缩过"。

### 3.3 其他

- **重新扫描**：卷卡片菜单 → 重新扫描（磁盘上新增了照片时用）
- **重新定位**：卷文件夹被改名/移动后，指向新路径（会校验卷身份，防止指错）
- **从馆藏移除**：只移除索引，**不删文件**

---

## 四、磁盘上长什么样

```
D:\客户\2024 某某大厦\              ← 你自己的文件夹，结构由你决定
├── .workphotos\
│   └── library.json               ← 卷身份(UUID)、卷名、分类快照
├── 01 现场勘察\
│   ├── IMG_0001.JPG
│   ├── IMG_0002.JPG
│   └── .workphotos.json           ← 本目录清单：分类/已用/备注/指纹
└── 02 施工过程\
    └── .workphotos.json
```

`catalog.db` **不在**卷里——它在 `%APPDATA%\work_photos\`，是可随时删除重建的索引。

**铁律：删掉 catalog.db 不丢任何档案信息。** 重启后扫描各卷的 manifest 就能完整重建。

---

## 五、验证状态（说实话）

### 已验证 ✅

| 项 | 方式 | 结果 |
|---|---|---|
| 归档核心库 | `dart run tool/archive_selftest.dart` | **82 项全部通过** |
| 全部源码静态分析 | `dart analyze lib` | **0 error**（仅 1 条无害 info） |
| drift 代码生成 | `dart run build_runner build` | 成功，含新表与新列 |
| Windows `File.rename` 覆盖行为 | 实机测试 | **可覆盖**（与设计文档里的旧假设相反，已修正） |
| 卷创建/发现/失联判定 | 自检覆盖 | 通过 |
| quickHash 稳定性与碰撞 | 自检覆盖 | 通过 |
| 交接包序列化往返 | 自检覆盖 | 通过 |
| 三类匹配（强/中/待确认） | 自检覆盖 | 通过 |
| "删索引可重建"不变式 | 自检覆盖 | 通过 |

### 未验证 ❌

**Windows 可执行文件没能在这个环境里构建出来。** 三个环境级阻碍（都与代码无关）：

1. **目录符号链接权限**：沙箱无管理员、未开开发者模式，`mklink /D` 返回失败（`/J` junction 可用，但 Flutter 用的是 symlink）。
2. **`permission_handler_windows` 需要 nuget**：它的 CMakeLists 用 `FetchContent` 下载 `Microsoft.Windows.ImplementationLibrary`，受限网络下失败。
3. **VS 版本**：本机是 VS 2019 Community，Flutter 3.47 官方要求 VS 2022（不过 CMake 3.20 已能正常配置，未必是硬阻碍）。

因此：**UI 层（馆藏页、卷内浏览、交接包导出页）只经过静态分析，没有在真实窗口里跑过。** 首次构建后需要人工过一遍这些路径。

---

## 六、代码改动清单

### 新增文件

**归档核心（纯 Dart，可独立测试）**
```
lib/core/archive/archive_schema.dart   常量、路径工具、文件名清洗、时间戳
lib/core/archive/quick_hash.dart       quickHash 与全量 SHA-256
lib/core/archive/atomic_io.dart        原子写 + 崩溃恢复
lib/core/archive/volume_meta.dart      卷元信息(library.json) + 分类路径 key
lib/core/archive/dir_manifest.dart     目录清单(.workphotos.json)
lib/core/archive/volume_scan.dart      卷发现、媒体扫描
lib/core/archive/relay_package.dart    交接包(.wprelay)
lib/core/archive/match_engine.dart     入藏匹配（强/中/待确认）
lib/core/archive/uuid.dart             卷身份生成
```

**数据层**
```
lib/data/db/tables/volumes.dart        卷索引表
lib/data/repositories/archive_repository.dart  卷索引仓储
```

**服务层**
```
lib/services/archive_service.dart      入藏、应用交接包、状态刷新
lib/services/relay_export_service.dart 手机端交接包导出
```

**界面**
```
lib/providers/archive_provider.dart
lib/features/library/archive_page.dart        馆藏页（桌面端首页）
lib/features/library/volume_detail_page.dart  卷内浏览
lib/features/me/relay_export_page.dart        交接包导出页
```

**工具**
```
tool/archive_selftest.dart             归档层自检（82 项）
build_windows.bat                      一键构建脚本
```

### 修改文件

| 文件 | 改动 |
|---|---|
| `pubspec.yaml` | 新增 `crypto`、`file_selector` |
| `lib/data/db/tables/photos.dart` | 新增 `volumeId` / `relPath` / `relayState` 三列 + `RelayState` 常量 |
| `lib/data/db/app_database.dart` | schemaVersion 5→6，新增 volumes 表与 v6 迁移分支 |
| `lib/data/db/daos/photo_dao.dart` | `watchByFilter` 支持 `volumeId` |
| `lib/data/repositories/photo_repository.dart` | 同上（透传） |
| `lib/providers/photo_provider.dart` | `PhotoFilter` 增加 `volumeId` + `copyWith` |
| `lib/features/library/photo_grid_page.dart` | 支持 `volumeId` 过滤与自定义标题 |
| `lib/routing/app_router.dart` | 新增 `/archive` 与 `/archive/:id`，首屏按平台切换 |
| `lib/widgets/app_scaffold.dart` | 桌面端首项「馆藏」、移动端「相册」 |
| `lib/features/me/me_page.dart` | 新增「导出交接包」入口 |
| `windows/` | 新增平台工程（`flutter create --platforms=windows`） |

---

## 七、已知限制

1. **拍摄时间**：Windows 端暂时用**文件修改时间**近似。真正的 EXIF `DateTimeOriginal` 还没接（需要 `exif` 包），对"按天分组"影响不大但不够精确。
2. **`relayState=1` 只表示"已导出交接包"**，不表示电脑已收到——本方案没有回执通道。UI 文案已按此措辞。
3. **视频缩略图**：Windows 端尚未实现，视频在网格里会显示占位图标。播放仍走 Android 的 `video_player`（Windows 上不可用，需要换 `media_kit`），这一项还没做。
4. **`photo_manager` 仍被 12 个文件直接 import**：Windows 端**不要走这些代码路径**（导入页、系统相册浏览），否则运行时会因找不到原生实现而报错。本次用"平台判断"绕开了主路径，但**没有做完整的 MediaSource 抽象层**（那是原计划的 M1，工作量最大的部分）。
5. **卷封面缩略图未实现**：卷卡片目前只显示名称/张数/路径。

---

## 八、下一步建议

按优先级：

1. **先构建一次并跑通 UI**（这是唯一没验证的部分）
2. **完成 MediaSource 抽象**（M1）——目前 Windows 端能用是因为绕开了 photo_manager，但没有彻底隔离，导入页在桌面端仍会炸
3. 视频播放换 `media_kit`
4. EXIF 拍摄时间
5. 卷封面缩略图

---

*本交付为可用代码 + 可执行自检，Windows 产物需在具备符号链接权限的终端构建。*
