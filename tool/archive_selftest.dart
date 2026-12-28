// 归档核心库自检程序（M1.5a 验收）。
//
// 运行方式（在项目根目录）：
//   dart run tool/archive_selftest.dart
//
// 覆盖：quickHash 稳定性、原子写与崩溃恢复、卷创建/发现、媒体扫描、
// 交接包匹配（强/中/未匹配）、清单未知字段保留、路径与文件名清洗。
//
// 本程序不依赖 Flutter，可在任何装了 Dart 的环境直接跑，作为归档层的回归基线。

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:work_photos/core/archive/archive_schema.dart';
import 'package:work_photos/core/archive/atomic_io.dart';
import 'package:work_photos/core/archive/dir_manifest.dart';
import 'package:work_photos/core/archive/match_engine.dart';
import 'package:work_photos/core/archive/quick_hash.dart';
import 'package:work_photos/core/archive/relay_package.dart';
import 'package:work_photos/core/archive/volume_meta.dart';
import 'package:work_photos/core/archive/volume_scan.dart';

int _pass = 0;
int _fail = 0;
final List<String> _failures = <String>[];

void check(String name, bool ok, [String? detail]) {
  if (ok) {
    _pass++;
    stdout.writeln('  [PASS] $name');
  } else {
    _fail++;
    _failures.add(name + (detail == null ? '' : ' → $detail'));
    stdout.writeln('  [FAIL] $name${detail == null ? '' : ' → $detail'}');
  }
}

Future<void> section(String title, Future<void> Function() body) async {
  stdout.writeln('\n== $title ==');
  try {
    await body();
  } catch (e, st) {
    _fail++;
    _failures.add('$title 异常: $e');
    stdout.writeln('  [FAIL] 抛出异常: $e');
    stdout.writeln(st.toString().split('\n').take(4).join('\n'));
  }
}

Uint8List randomBytes(int n, int seed) {
  final Random r = Random(seed);
  final Uint8List b = Uint8List(n);
  for (int i = 0; i < n; i++) {
    b[i] = r.nextInt(256);
  }
  return b;
}

Future<void> main() async {
  stdout.writeln('=== work_photos 归档核心库自检 ===');
  stdout.writeln('平台: ${Platform.operatingSystem}  Dart: ${Platform.version}');

  final Directory root = Directory.systemTemp.createTempSync('wp_selftest_');
  stdout.writeln('临时目录: ${root.path}');

  try {
    await section('1. quickHash 稳定性', () => _testQuickHash(root));
    await section('2. 原子写与崩溃恢复', () => _testAtomicIo(root));
    await section('3. 路径与文件名清洗', () => _testPaths());
    await section('4. 卷创建与发现', () => _testVolume(root));
    await section('5. 媒体扫描与清单', () => _testScan(root));
    await section('6. 交接包解析', () => _testRelayParsing());
    await section('7. 入藏匹配（强/中/未匹配）', () => _testMatch(root));
    await section('8. 清单未知字段保留', () => _testUnknownKeys());
    await section('9. 删索引后可重建（核心不变式）', () => _testRebuild(root));
  } finally {
    try {
      root.deleteSync(recursive: true);
    } catch (_) {}
  }

  stdout.writeln('\n=== 结果：通过 $_pass 项，失败 $_fail 项 ===');
  if (_fail > 0) {
    stdout.writeln('失败明细：');
    for (final String f in _failures) {
      stdout.writeln('  - $f');
    }
    exitCode = 1;
  } else {
    stdout.writeln('全部通过。');
  }
}

Future<void> _testQuickHash(Directory root) async {
  final Directory d = Directory('${root.path}/qh')..createSync(recursive: true);

  // 大文件（>128KB）走首尾采样分支。
  final File a = File('${d.path}/a.bin')
    ..writeAsBytesSync(randomBytes(300 * 1024, 1));
  final File aCopy = File('${d.path}/acopy.bin')
    ..writeAsBytesSync(a.readAsBytesSync());
  final File b = File('${d.path}/b.bin')
    ..writeAsBytesSync(randomBytes(300 * 1024, 2));

  final String? qa = await QuickHash.ofFile(a);
  final String? qa2 = await QuickHash.ofFile(aCopy);
  final String? qb = await QuickHash.ofFile(b);

  check('quickHash 格式合法', QuickHash.isValid(qa), qa);
  check('同内容不同文件名 → 相同 quickHash', qa == qa2, '$qa vs $qa2');
  check('不同内容 → 不同 quickHash', qa != qb, '$qa vs $qb');

  // 小文件（<128KB）走整体读取分支。
  final File s1 = File('${d.path}/s1.bin')..writeAsBytesSync(<int>[1, 2, 3, 4, 5]);
  final File s2 = File('${d.path}/s2.bin')..writeAsBytesSync(<int>[1, 2, 3, 4, 5]);
  final File s3 = File('${d.path}/s3.bin')..writeAsBytesSync(<int>[1, 2, 3, 4, 6]);
  final String? qs1 = await QuickHash.ofFile(s1);
  final String? qs2 = await QuickHash.ofFile(s2);
  final String? qs3 = await QuickHash.ofFile(s3);
  check('小文件同内容 → 相同 quickHash', qs1 == qs2);
  check('小文件 1 字节差异 → 不同 quickHash', qs1 != qs3);

  // 空文件不应崩溃。
  final File empty = File('${d.path}/empty.bin')..writeAsBytesSync(<int>[]);
  final String? qe = await QuickHash.ofFile(empty);
  check('空文件可计算', QuickHash.isValid(qe), qe);

  // 不存在的文件返回 null 而不是抛异常。
  final String? qmiss = await QuickHash.ofFile(File('${d.path}/nope.bin'));
  check('文件不存在返回 null（不抛异常）', qmiss == null);

  // 全量 hash 与 quickHash 不同命名空间。
  final String? full = await FullHash.ofFile(a);
  check('fullHash 前缀正确', full != null && full.startsWith('sha256:'), full);
}

Future<void> _testAtomicIo(Directory root) async {
  final Directory d = Directory('${root.path}/atomic')..createSync(recursive: true);
  final File target = File('${d.path}/doc.json');

  // 基本读写。
  await AtomicJson.write(target, <String, Object?>{'v': 1, 'name': '第一版'});
  final Map<String, Object?>? r1 = await AtomicJson.read(target);
  check('写入后可读回', r1 != null && r1['v'] == 1, r1?.toString());

  // 覆盖写（Windows 上 rename 覆盖已存在文件）。
  await AtomicJson.write(target, <String, Object?>{'v': 2, 'name': '第二版'});
  final Map<String, Object?>? r2 = await AtomicJson.read(target);
  check('覆盖写成功（Windows rename 覆盖）', r2 != null && r2['v'] == 2, r2?.toString());

  // 不应留下 .tmp 残留。
  final bool tmpLeft = File('${target.path}.tmp').existsSync();
  check('写入完成后无 .tmp 残留', !tmpLeft);

  // 模拟崩溃：正式文件损坏 + .tmp 完好 → 应能从 .tmp 恢复。
  target.writeAsStringSync('{"broken": tru');
  File('${target.path}.tmp').writeAsStringSync(
      jsonEncode(<String, Object?>{'v': 99, 'name': '从tmp恢复'}));
  final Map<String, Object?>? recovered = await AtomicJson.read(target);
  check('正式文件损坏时从 .tmp 恢复',
      recovered != null && recovered['v'] == 99, recovered?.toString());

  // 两者都坏 → 返回 null，不抛异常。
  target.writeAsStringSync('!!!');
  File('${target.path}.tmp').writeAsStringSync('???');
  final Map<String, Object?>? both = await AtomicJson.read(target);
  check('全部损坏时返回 null（不抛异常）', both == null);

  // 清理残留 tmp。
  File('${target.path}.tmp').writeAsStringSync('x');
  final int removed = await AtomicJson.cleanupStaleTmp(d);
  check('可清理残留 .tmp', removed >= 1, 'removed=$removed');
}

Future<void> _testPaths() async {
  check('扩展名识别 jpg',
      MediaKind.of('D:/photos/IMG_001.JPG') == MediaKind.image);
  check('扩展名识别 mp4',
      MediaKind.of('D:/photos/VID.mp4') == MediaKind.video);
  check('非媒体文件返回 null', MediaKind.of('D:/photos/readme.txt') == null);

  // 相对路径（归档的硬约定）。
  final String? rel =
      ArchivePaths.toRelative('D:/archive/vol1', 'D:/archive/vol1/a/b/1.jpg');
  check('相对路径计算', rel == 'a/b/1.jpg', rel);
  check('跨卷不在根下返回 null',
      ArchivePaths.toRelative('D:/archive/vol1', 'E:/other/1.jpg') == null);

  final String joined =
      ArchivePaths.fromRelative('D:/archive/vol1', 'a/b/1.jpg');
  check('相对路径还原', joined == 'D:/archive/vol1/a/b/1.jpg', joined);

  // 反斜杠输入也能正确归一。
  final String? rel2 =
      ArchivePaths.toRelative(r'D:\archive\vol1', r'D:\archive\vol1\x\2.jpg');
  check('反斜杠路径归一', rel2 == 'x/2.jpg', rel2);

  // 文件名清洗。
  final String clean = ArchivePaths.sanitizeFileName('a:b*c?d"e<f>g|h.jpg');
  check('非法字符被替换', !clean.contains(RegExp(r'[<>:"|?*]')), clean);
  final String trailing = ArchivePaths.sanitizeFileName('name   ...');
  check('结尾空格与点被去除',
      !trailing.endsWith(' ') && !trailing.endsWith('.'), '"$trailing"');
  final String cn = ArchivePaths.sanitizeFileName('现场照片-3号点位.jpg');
  check('中文文件名保持不变', cn == '现场照片-3号点位.jpg', cn);
  final String con = ArchivePaths.sanitizeFileName('CON.jpg');
  check('Windows 保留名被规避', con != 'CON.jpg', con);

  // 分类路径 key。
  check('父 key', CategoryKey.parentOf('工作/项目A/现场') == '工作/项目A');
  check('根 key 无父', CategoryKey.parentOf('工作') == null);
  check('层级深度', CategoryKey.depthOf('工作/项目A/现场') == 2);
  check('祖先链',
      CategoryKey.ancestorsOf('a/b/c').join(',') == 'a,a/b',
      CategoryKey.ancestorsOf('a/b/c').join(','));
  check('子树判定', CategoryKey.isUnder('工作/项目A/现场', '工作/项目A'));
  check('子树判定反例', !CategoryKey.isUnder('工作/项目B', '工作/项目A'));
}

Future<void> _testVolume(Directory root) async {
  final String volPath = '${root.path}/馆藏/2024某某大厦';
  Directory(volPath).createSync(recursive: true);

  final VolumeRef vol = await VolumeScanner.ensureVolume(
    volPath,
    name: '2024 某某大厦',
    volumeId: 'b7d1c4a2-3f6e-4a90-91c2-5e8a7f3b2d10',
  );
  check('卷创建成功', vol.volumeId.isNotEmpty);
  check('library.json 已落盘', File(vol.libraryFilePath).existsSync());
  check('卷名正确', vol.name == '2024 某某大厦', vol.name);

  // 重复 ensure 不应重建（返回同一个 volumeId）。
  final VolumeRef again = await VolumeScanner.ensureVolume(
    volPath,
    name: '改个名字',
    volumeId: 'different-id',
  );
  check('已是卷时 ensureVolume 返回原有卷（不重建）',
      again.volumeId == vol.volumeId, again.volumeId);

  // 发现：从馆藏根能找到这个卷。
  final List<VolumeRef> found =
      await VolumeScanner.discover(Directory('${root.path}/馆藏'));
  check('从上级目录发现卷', found.length == 1, 'found=${found.length}');
  check('发现结果带正确 volumeId',
      found.isNotEmpty && found.first.volumeId == vol.volumeId);

  // 非卷目录不应被识别。
  final VolumeRef? notVol =
      await VolumeScanner.tryLoad('${root.path}/馆藏');
  check('普通目录不被当成卷', notVol == null);
}

Future<void> _testScan(Directory root) async {
  final String volPath = '${root.path}/scan-vol';
  final Directory sub = Directory('$volPath/01 现场勘察');
  sub.createSync(recursive: true);
  Directory('$volPath/02 施工过程').createSync(recursive: true);

  File('$volPath/01 现场勘察/IMG_0001.JPG')
      .writeAsBytesSync(randomBytes(1000, 11));
  File('$volPath/01 现场勘察/IMG_0002.JPG')
      .writeAsBytesSync(randomBytes(2000, 12));
  File('$volPath/02 施工过程/VID_0003.MP4')
      .writeAsBytesSync(randomBytes(3000, 13));
  File('$volPath/02 施工过程/readme.txt').writeAsStringSync('非媒体');
  // 元目录内的文件必须被跳过。
  Directory('$volPath/${ArchiveSchema.metaDirName}').createSync(recursive: true);
  File('$volPath/${ArchiveSchema.metaDirName}/library.json')
      .writeAsStringSync('{}');

  final VolumeRef vol = await VolumeScanner.ensureVolume(
    volPath,
    name: '扫描测试',
    volumeId: 'scan-vol-id',
  );

  final List<ScannedFile> files = await VolumeScanner.scanMedia(vol);
  check('扫描到 3 个媒体文件（跳过 txt 与元目录）', files.length == 3,
      'count=${files.length}');
  check('相对路径正确',
      files.any((ScannedFile f) => f.relPath == '01 现场勘察/IMG_0001.JPG'),
      files.map((ScannedFile f) => f.relPath).join(' | '));
  check('视频类型识别',
      files.any((ScannedFile f) => f.kind == MediaKind.video));

  // 写清单 → 读回。
  final DirManifest empty = await VolumeScanner.loadManifest(sub.path);
  check('无清单时返回空清单', empty.items.isEmpty);

  final DirManifest m = empty.merge(<ManifestItem>[
    ManifestItem(
      file: 'IMG_0001.JPG',
      size: 1000,
      kind: MediaKind.image,
      categories: <String>['工作/项目A/现场'],
      used: true,
      note: '3号点位',
    ),
  ]);
  await VolumeScanner.saveManifest(sub.path, m);

  final DirManifest back = await VolumeScanner.loadManifest(sub.path);
  check('清单写入后读回 1 条', back.items.length == 1);
  check('分类路径 key 保留',
      back.items.first.categories.join(',') == '工作/项目A/现场',
      back.items.first.categories.join(','));
  check('已用状态保留', back.items.first.used);
  check('备注保留', back.items.first.note == '3号点位');
  check('清单文件确实写在该目录',
      File('${sub.path}/${ArchiveSchema.manifestFileName}').existsSync());
}

Future<void> _testRelayParsing() async {
  final RelayPackage pkg = RelayPackage(
    exportedAt: ArchiveTime.now(),
    deviceName: 'HAIOUOU-Phone',
    categories: <CategoryNode>[
      const CategoryNode(
        key: '工作/项目A',
        parent: '工作',
        colorHex: '#1565C0',
        iconName: 'folder',
        sortOrder: 0,
      ),
    ],
    items: <RelayItem>[
      RelayItem(
        quickHash: QuickHash.ofBytes(<int>[1, 2, 3]),
        fileName: 'IMG_0001.JPG',
        size: 3,
        kind: MediaKind.image,
        categories: const <String>['工作/项目A/现场'],
        used: true,
        phoneAssetId: '12345',
      ),
    ],
  );

  final Map<String, Object?> json = pkg.toJson();
  check('交接包序列化含 schema', json['schema'] == ArchiveSchema.relaySchema);
  check('交接包含 photoCount', json['photoCount'] == 1);

  // 经过一次 JSON 文本往返。
  final Map<String, Object?> round =
      jsonDecode(jsonEncode(json)) as Map<String, Object?>;
  final RelayPackage? back = RelayPackage.fromJson(round);
  check('交接包可往返解析', back != null);
  check('条目数保持', back?.items.length == 1, '${back?.items.length}');
  check('已用状态保持', back?.items.first.used == true);
  check('分类路径保持',
      back?.items.first.categories.join(',') == '工作/项目A/现场');

  // 缺 quickHash 的条目应被丢弃而非崩溃。
  final RelayPackage? bad = RelayPackage.fromJson(<String, Object?>{
    'schema': ArchiveSchema.relaySchema,
    'items': <Object?>[
      <String, Object?>{'fileName': 'x.jpg'},
    ],
  });
  check('缺 quickHash 的条目被丢弃', bad != null && bad.items.isEmpty);

  // 高版本 schema 应拒绝。
  final RelayPackage? future = RelayPackage.fromJson(<String, Object?>{
    'schema': 'workphotos.relay/99',
    'items': <Object?>[],
  });
  check('高版本 schema 被拒绝（只读不写保护）', future == null);
}

Future<void> _testMatch(Directory root) async {
  final String volPath = '${root.path}/match-vol';
  final Directory d = Directory(volPath)..createSync(recursive: true);

  // 三张文件：A 指纹可匹配、B 仅名字+大小可匹配（模拟被重编码）、C 无档案。
  final List<int> contentA = List<int>.generate(500, (int i) => i % 256);
  final List<int> contentB = List<int>.generate(600, (int i) => (i * 3) % 256);
  final List<int> contentC = List<int>.generate(700, (int i) => (i * 7) % 256);
  File('$volPath/A.jpg').writeAsBytesSync(contentA);
  File('$volPath/B.jpg').writeAsBytesSync(contentB);
  File('$volPath/C.jpg').writeAsBytesSync(contentC);

  final VolumeRef vol = await VolumeScanner.ensureVolume(
    volPath,
    name: '匹配测试',
    volumeId: 'match-vol-id',
  );
  final List<ScannedFile> files = await VolumeScanner.scanMedia(vol);
  check('匹配测试扫描到 3 个文件', files.length == 3, '${files.length}');

  // 计算实际指纹，用于构造交接包。
  final Map<String, String?> hashes = <String, String?>{};
  for (final ScannedFile f in files) {
    hashes[f.relPath] = await QuickHash.ofFile(File(f.absPath));
  }
  final String hashA = hashes['A.jpg']!;

  final RelayPackage pkg = RelayPackage(
    exportedAt: ArchiveTime.now(),
    deviceName: 'test-phone',
    items: <RelayItem>[
      // 强匹配：指纹正确。
      RelayItem(
        quickHash: hashA,
        fileName: 'A.jpg',
        size: contentA.length,
        kind: MediaKind.image,
        categories: const <String>['工作/项目A/现场'],
        used: true,
        note: '强匹配条目',
      ),
      // 中匹配：名字与大小对，但指纹故意给错（模拟重新编码）。
      RelayItem(
        quickHash: 'qh1:00000000000000000000000000000000',
        fileName: 'B.jpg',
        size: contentB.length,
        kind: MediaKind.image,
        categories: const <String>['工作/项目B'],
      ),
      // 无对应文件。
      RelayItem(
        quickHash: 'qh1:11111111111111111111111111111111',
        fileName: 'missing.jpg',
        size: 123,
        kind: MediaKind.image,
        categories: const <String>['工作/丢失'],
      ),
    ],
  );

  final MatchOutcome outcome =
      MatchEngine.run(files: files, pkg: pkg, hashByRelPath: hashes);

  check('强匹配 1 条', outcome.strong.length == 1, '${outcome.strong.length}');
  check('强匹配指向 A.jpg',
      outcome.strong.isNotEmpty && outcome.strong.first.file.fileName == 'A.jpg');
  check('中匹配 1 条', outcome.medium.length == 1, '${outcome.medium.length}');
  check('中匹配指向 B.jpg',
      outcome.medium.isNotEmpty && outcome.medium.first.file.fileName == 'B.jpg');
  check('有档案无文件 1 条', outcome.recordsWithoutFile.length == 1,
      '${outcome.recordsWithoutFile.length}');
  check('有文件无档案 1 条（C.jpg）', outcome.filesWithoutRecord.length == 1,
      outcome.filesWithoutRecord.map((ScannedFile f) => f.fileName).join(','));
  check('自动匹配数 = 2', outcome.autoMatched == 2);

  // 诊断文案：低匹配率时应提示"可能被压缩"。
  final String diag = outcome.diagnose();
  check('诊断文案包含匹配率', diag.contains('匹配率'), diag);

  // 转清单条目：强匹配应标 high，中匹配标 medium。
  final List<ManifestItem> items =
      MatchEngine.buildItems(outcome, deviceName: 'test-phone');
  check('生成 2 条清单条目', items.length == 2, '${items.length}');
  final ManifestItem strongItem =
      items.firstWhere((ManifestItem i) => i.file == 'A.jpg');
  check('强匹配标记 confidence=high', strongItem.matchConfidence == 'high',
      strongItem.matchConfidence);
  check('强匹配带上分类', strongItem.categories.isNotEmpty);
  check('强匹配带上已用状态', strongItem.used);
  check('强匹配带备注', strongItem.note == '强匹配条目');
  check('记录溯源来源', strongItem.origin?['device'] == 'phone');

  // 分类 key 收集（含中间层）。
  final Set<String> keys = MatchEngine.collectCategoryKeys(pkg);
  check('收集分类 key 含祖先',
      keys.contains('工作') && keys.contains('工作/项目A') && keys.contains('工作/项目A/现场'),
      keys.join(','));

  // 一档多候选 → 待确认，不自动选。
  final RelayPackage dupPkg = RelayPackage(
    exportedAt: ArchiveTime.now(),
    deviceName: 'dup',
    items: <RelayItem>[
      RelayItem(
        quickHash: hashA,
        fileName: 'A.jpg',
        size: contentA.length,
        kind: MediaKind.image,
      ),
    ],
  );
  File('$volPath/A_copy.jpg').writeAsBytesSync(contentA);
  final List<ScannedFile> files2 = await VolumeScanner.scanMedia(vol);
  final String hashACopy =
      (await QuickHash.ofFile(File('$volPath/A_copy.jpg')))!;
  final Map<String, String?> hashes2 = <String, String?>{
    ...hashes,
    'A_copy.jpg': hashACopy,
  };
  final MatchOutcome dup =
      MatchEngine.run(files: files2, pkg: dupPkg, hashByRelPath: hashes2);
  check('同指纹两文件 → 待确认而非自动选',
      dup.ambiguous.length == 1 && dup.strong.isEmpty,
      'ambiguous=${dup.ambiguous.length} strong=${dup.strong.length}');
}

Future<void> _testUnknownKeys() async {
  // 模拟"更新版本写入了本版本不认识的字段"。
  final Map<String, Object?> raw = <String, Object?>{
    'schema': ArchiveSchema.manifestSchema,
    'updatedAt': '2026-10-31T00:00:00.000Z',
    'futureField': '必须保留',
    'items': <Object?>[
      <String, Object?>{
        'file': 'a.jpg',
        'size': 10,
        'kind': 'image',
        'categories': <String>['工作'],
        'used': false,
        'futureItemField': 42,
      },
    ],
  };

  final DirManifest m = DirManifest.fromJson(raw);
  final Map<String, Object?> out = m.toJson();
  check('清单级未知字段被保留', out['futureField'] == '必须保留',
      out['futureField']?.toString());

  final List<Object?> items = out['items']! as List<Object?>;
  final Map<String, Object?> item0 = items.first! as Map<String, Object?>;
  check('条目级未知字段被保留', item0['futureItemField'] == 42,
      item0['futureItemField']?.toString());
  check('已知字段正常序列化', item0['file'] == 'a.jpg');

  // 卷元信息同理。
  final VolumeMeta? vol = VolumeMeta.fromJson(<String, Object?>{
    'schema': ArchiveSchema.librarySchema,
    'volumeId': 'id-1',
    'name': '卷',
    'futureVolField': true,
  });
  check('卷元信息未知字段被保留',
      vol?.toJson()['futureVolField'] == true);
}

Future<void> _testRebuild(Directory root) async {
  // 场景：卷里已有照片与分类清单，然后"索引数据库"被删除，需能完整重建。
  // 归档层的"索引"就是各目录的 .workphotos.json 汇总，这里验证汇总可重现。
  final String volPath = '${root.path}/rebuild-vol';
  Directory('$volPath/a').createSync(recursive: true);
  Directory('$volPath/b').createSync(recursive: true);
  File('$volPath/a/1.jpg').writeAsBytesSync(randomBytes(100, 21));
  File('$volPath/b/2.jpg').writeAsBytesSync(randomBytes(200, 22));

  final VolumeRef vol = await VolumeScanner.ensureVolume(
    volPath,
    name: '重建测试',
    volumeId: 'rebuild-vol-id',
  );

  await VolumeScanner.saveManifest('$volPath/a', DirManifest.empty().merge(
    <ManifestItem>[
      ManifestItem(
        file: '1.jpg',
        size: 100,
        kind: MediaKind.image,
        categories: <String>['甲/一'],
        used: true,
      ),
    ],
  ));
  await VolumeScanner.saveManifest('$volPath/b', DirManifest.empty().merge(
    <ManifestItem>[
      ManifestItem(
        file: '2.jpg',
        size: 200,
        kind: MediaKind.image,
        categories: <String>['乙/二'],
        note: '备注要能重建',
      ),
    ],
  ));

  // 模拟"重建"：重新扫描全部目录并读回清单，汇总分类数量。
  final List<ScannedFile> files = await VolumeScanner.scanMedia(vol);
  int rebuiltCategories = 0;
  int rebuiltUsed = 0;
  String? rebuiltNote;
  final Map<String, int> byDir = <String, int>{};
  for (final ScannedFile f in files) {
    final String dirPath = '$volPath/${ArchivePaths.parentOf(f.relPath)}';
    final DirManifest m = await VolumeScanner.loadManifest(dirPath);
    byDir[dirPath] = (byDir[dirPath] ?? 0) + m.items.length;
    for (final ManifestItem i in m.items) {
      rebuiltCategories += i.categories.length;
      if (i.used) rebuiltUsed++;
      if (i.note != null) rebuiltNote = i.note;
    }
  }

  check('重建后 2 个目录各有清单', byDir.length == 2, '${byDir.length}');
  check('重建后分类共 2 条', rebuiltCategories == 2, '$rebuiltCategories');
  check('重建后已用状态 1 条', rebuiltUsed == 1, '$rebuiltUsed');
  check('重建后备注保持', rebuiltNote == '备注要能重建', rebuiltNote);

  // 卷元信息也能从磁盘重新解析。
  final VolumeRef? reload = await VolumeScanner.tryLoad(volPath);
  check('卷元信息可重新解析', reload?.volumeId == 'rebuild-vol-id');

  // 磁盘上应当只有 .workphotos 元数据 + 媒体文件，没有任何额外整理目录。
  final List<String> dirNames = Directory(volPath)
      .listSync()
      .whereType<Directory>()
      .map((Directory e) => ArchivePaths.baseName(e.path))
      .toList();
  check('未创建任何自动整理目录（不重组用户目录）',
      dirNames.every((String n) => n == 'a' || n == 'b' || n == ArchiveSchema.metaDirName),
      dirNames.join(','));
}
