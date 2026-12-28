import 'package:drift/drift.dart';

/// volumes 表定义（v6 新增，多卷宗档案馆模型）。
///
/// ## 定位
///
/// 本表是**索引缓存**，不是真相。真相在磁盘上每个卷根的
/// `<卷根>/.workphotos/library.json`（见 `lib/core/archive/volume_meta.dart`）。
///
/// 删掉本表（甚至整个数据库）不会丢失任何档案信息：启动时扫描馆藏区、
/// 读取各卷的 library.json 即可完整重建。这条不变式是整个归档设计的地基。
///
/// ## 为什么还要这张表
///
/// 卷数量可能有几十上百个、照片十万级。每次启动都全盘扫描馆藏区太慢，
/// 所以用本表做"秒开"缓存：启动先读它渲染馆藏页，再后台异步校验各卷
/// 的 mtime，只有变化的卷才重扫。
@DataClassName('VolumeRow')
@TableIndex(name: 'idx_volumes_ext_id', columns: {#volumeId})
class Volumes extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 卷的永久身份（UUID），与 `library.json` 里的 `volumeId` 一一对应。
  ///
  /// 注意：**不设为 UNIQUE**。用户可能把同一个卷目录复制一份，此时磁盘上
  /// 会出现两个相同 volumeId 的目录。业务上要能识别"疑似副本"并让用户选择
  /// （视为同一卷的另一位置 / 另存为新卷），因此允许重复存储并由逻辑层裁决。
  TextColumn get volumeId => text()();

  /// 卷名（默认取文件夹名，可改）。
  TextColumn get name => text()();

  /// 卷根目录的绝对路径。
  ///
  /// 这是**本机有效**的信息，不进 manifest（否则卷移动就失效）。
  TextColumn get rootPath => text()();

  /// 卷备注（甲方、对接人等）。
  TextColumn get note => text().nullable()();

  /// 状态：0=正常、1=离线（盘未接入）、2=失联（路径不存在）、3=只读。
  ///
  /// 非 0 状态时**禁止任何写入**，UI 需明确提示，不能静默失败。
  IntColumn get status => integer().withDefault(const Constant(0))();

  /// 最后成功访问时间（用于排序与"很久没动过的卷"提示）。
  DateTimeColumn get lastSeenAt => dateTime()();

  DateTimeColumn get createdAt => dateTime()();
}

/// 卷状态的取值常量（与 [Volumes.status] 对应）。
class VolumeStatus {
  VolumeStatus._();

  /// 正常可读写。
  static const int ok = 0;

  /// 离线：如移动硬盘未接入、NAS 未挂载。
  static const int offline = 1;

  /// 失联：记录的路径不存在（可能被改名/移动/删除）。
  static const int missing = 2;

  /// 只读：如光盘、只读共享。可浏览不可写分类。
  static const int readOnly = 3;

  static String label(int status) {
    switch (status) {
      case ok:
        return '正常';
      case offline:
        return '离线';
      case missing:
        return '失联';
      case readOnly:
        return '只读';
      default:
        return '未知';
    }
  }
}
