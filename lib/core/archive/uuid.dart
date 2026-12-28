import 'dart:math';

/// 生成 UUID v4（卷身份用）。
///
/// 不引入 `uuid` 包：只需要这一个函数，而随机数来源已有 `Random.secure()`。
/// 卷身份必须是 UUID 而不是自增 id 或路径哈希 —— 卷会被改名、移动、跨盘拷贝，
/// 只有随机 UUID 能稳定标识"这还是同一个卷"。
String generateVolumeId() {
  final Random r = Random.secure();
  final List<int> b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // variant 10
  final String hex =
      b.map((int x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// 判断字符串是否是形态合法的 UUID（仅用于读取外部数据时的防御，不做严格校验）。
bool looksLikeUuid(String s) =>
    RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
            r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
        .hasMatch(s);
