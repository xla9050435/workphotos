// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $PhotosTable extends Photos with TableInfo<$PhotosTable, PhotoRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _mediaRefValueMeta =
      const VerificationMeta('mediaRefValue');
  @override
  late final GeneratedColumn<String> mediaRefValue = GeneratedColumn<String>(
      'media_ref_value', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _mediaRefTypeMeta =
      const VerificationMeta('mediaRefType');
  @override
  late final GeneratedColumn<String> mediaRefType = GeneratedColumn<String>(
      'media_ref_type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _usedStatusMeta =
      const VerificationMeta('usedStatus');
  @override
  late final GeneratedColumn<int> usedStatus = GeneratedColumn<int>(
      'used_status', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
      'note', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _sourceAlbumMeta =
      const VerificationMeta('sourceAlbum');
  @override
  late final GeneratedColumn<String> sourceAlbum = GeneratedColumn<String>(
      'source_album', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _syncStateMeta =
      const VerificationMeta('syncState');
  @override
  late final GeneratedColumn<int> syncState = GeneratedColumn<int>(
      'sync_state', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _mediaTypeMeta =
      const VerificationMeta('mediaType');
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
      'media_type', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('image'));
  static const VerificationMeta _durationMsMeta =
      const VerificationMeta('durationMs');
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
      'duration_ms', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _widthMeta = const VerificationMeta('width');
  @override
  late final GeneratedColumn<int> width = GeneratedColumn<int>(
      'width', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _heightMeta = const VerificationMeta('height');
  @override
  late final GeneratedColumn<int> height = GeneratedColumn<int>(
      'height', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _shotAtMeta = const VerificationMeta('shotAt');
  @override
  late final GeneratedColumn<DateTime> shotAt = GeneratedColumn<DateTime>(
      'shot_at', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _volumeIdMeta =
      const VerificationMeta('volumeId');
  @override
  late final GeneratedColumn<int> volumeId = GeneratedColumn<int>(
      'volume_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _relPathMeta =
      const VerificationMeta('relPath');
  @override
  late final GeneratedColumn<String> relPath = GeneratedColumn<String>(
      'rel_path', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _relayStateMeta =
      const VerificationMeta('relayState');
  @override
  late final GeneratedColumn<int> relayState = GeneratedColumn<int>(
      'relay_state', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        mediaRefValue,
        mediaRefType,
        title,
        usedStatus,
        note,
        sourceAlbum,
        syncState,
        mediaType,
        durationMs,
        width,
        height,
        shotAt,
        volumeId,
        relPath,
        relayState,
        createdAt,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photos';
  @override
  VerificationContext validateIntegrity(Insertable<PhotoRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('media_ref_value')) {
      context.handle(
          _mediaRefValueMeta,
          mediaRefValue.isAcceptableOrUnknown(
              data['media_ref_value']!, _mediaRefValueMeta));
    } else if (isInserting) {
      context.missing(_mediaRefValueMeta);
    }
    if (data.containsKey('media_ref_type')) {
      context.handle(
          _mediaRefTypeMeta,
          mediaRefType.isAcceptableOrUnknown(
              data['media_ref_type']!, _mediaRefTypeMeta));
    } else if (isInserting) {
      context.missing(_mediaRefTypeMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    }
    if (data.containsKey('used_status')) {
      context.handle(
          _usedStatusMeta,
          usedStatus.isAcceptableOrUnknown(
              data['used_status']!, _usedStatusMeta));
    }
    if (data.containsKey('note')) {
      context.handle(
          _noteMeta, note.isAcceptableOrUnknown(data['note']!, _noteMeta));
    }
    if (data.containsKey('source_album')) {
      context.handle(
          _sourceAlbumMeta,
          sourceAlbum.isAcceptableOrUnknown(
              data['source_album']!, _sourceAlbumMeta));
    }
    if (data.containsKey('sync_state')) {
      context.handle(_syncStateMeta,
          syncState.isAcceptableOrUnknown(data['sync_state']!, _syncStateMeta));
    }
    if (data.containsKey('media_type')) {
      context.handle(_mediaTypeMeta,
          mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta));
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
          _durationMsMeta,
          durationMs.isAcceptableOrUnknown(
              data['duration_ms']!, _durationMsMeta));
    }
    if (data.containsKey('width')) {
      context.handle(
          _widthMeta, width.isAcceptableOrUnknown(data['width']!, _widthMeta));
    }
    if (data.containsKey('height')) {
      context.handle(_heightMeta,
          height.isAcceptableOrUnknown(data['height']!, _heightMeta));
    }
    if (data.containsKey('shot_at')) {
      context.handle(_shotAtMeta,
          shotAt.isAcceptableOrUnknown(data['shot_at']!, _shotAtMeta));
    }
    if (data.containsKey('volume_id')) {
      context.handle(_volumeIdMeta,
          volumeId.isAcceptableOrUnknown(data['volume_id']!, _volumeIdMeta));
    }
    if (data.containsKey('rel_path')) {
      context.handle(_relPathMeta,
          relPath.isAcceptableOrUnknown(data['rel_path']!, _relPathMeta));
    }
    if (data.containsKey('relay_state')) {
      context.handle(
          _relayStateMeta,
          relayState.isAcceptableOrUnknown(
              data['relay_state']!, _relayStateMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PhotoRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PhotoRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      mediaRefValue: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}media_ref_value'])!,
      mediaRefType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}media_ref_type'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title']),
      usedStatus: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}used_status'])!,
      note: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}note']),
      sourceAlbum: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}source_album']),
      syncState: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sync_state'])!,
      mediaType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}media_type'])!,
      durationMs: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}duration_ms']),
      width: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}width']),
      height: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}height']),
      shotAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}shot_at']),
      volumeId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}volume_id']),
      relPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}rel_path']),
      relayState: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}relay_state'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $PhotosTable createAlias(String alias) {
    return $PhotosTable(attachedDatabase, alias);
  }
}

class PhotoRow extends DataClass implements Insertable<PhotoRow> {
  final int id;
  final String mediaRefValue;
  final String mediaRefType;
  final String? title;
  final int usedStatus;

  /// 用户备注（纯文本，可空）。第四轮打磨新增。
  final String? note;
  final String? sourceAlbum;
  final int syncState;

  /// 媒体类型：'image' | 'video'（视频支持新增，默认 image 兼容历史数据）。
  final String mediaType;

  /// 视频时长（毫秒）；图片为 null。由导入时从 AssetEntity 提取。
  final int? durationMs;

  /// 媒体宽高（像素）；解析失败为 null。视频详情页展示分辨率用。
  final int? width;
  final int? height;

  /// 拍摄时间（从 AssetEntity.createDateTime 提取）；未知为 null，
  /// 读取时一律用 COALESCE(shot_at, created_at) 兜底。
  final DateTime? shotAt;

  /// 所属卷的本地 id（对应 `volumes.id`）。null 表示**未入藏**。
  ///
  /// 手机端为引用式管理，本列恒为 null（手机没有卷的概念）；
  /// 电脑端入藏后写入。UI 把 null 的照片归入「未入藏」分组，
  /// 不做任何自动推测（猜错会污染档案）。
  ///
  /// 注意：SQLite 的 `ALTER TABLE ADD COLUMN` 不支持外键约束，
  /// 因此这里只存整数，引用完整性由业务层校验。
  final int? volumeId;

  /// 相对卷根的路径（`/` 分隔），如 `01 现场勘察/IMG_0001.JPG`。
  ///
  /// 与 [volumeId] 配合使用，取代绝对路径：卷被移动/改名/换盘时，
  /// 只需更新 `volumes.root_path` 一行，全部条目自动恢复有效。
  final String? relPath;

  /// 交接包导出状态：0=未导出、1=已导出交接包、2=导出中。
  ///
  /// **语义提醒**：`1` 的含义是"已把档案关系打包发出"，**不代表电脑已收到**
  /// （本方案不自建传输协议，没有回执通道）。所以 UI 文案必须写"已导出"，
  /// 绝不能写"已备份"。
  ///
  /// 为什么不复用已有的 `syncState`：那个字段的语义是"云同步"，
  /// 而云同步已明确不做（决策 D3）；将来若真做云端会与此冲突。
  final int relayState;
  final DateTime createdAt;
  final DateTime updatedAt;
  const PhotoRow(
      {required this.id,
      required this.mediaRefValue,
      required this.mediaRefType,
      this.title,
      required this.usedStatus,
      this.note,
      this.sourceAlbum,
      required this.syncState,
      required this.mediaType,
      this.durationMs,
      this.width,
      this.height,
      this.shotAt,
      this.volumeId,
      this.relPath,
      required this.relayState,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['media_ref_value'] = Variable<String>(mediaRefValue);
    map['media_ref_type'] = Variable<String>(mediaRefType);
    if (!nullToAbsent || title != null) {
      map['title'] = Variable<String>(title);
    }
    map['used_status'] = Variable<int>(usedStatus);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || sourceAlbum != null) {
      map['source_album'] = Variable<String>(sourceAlbum);
    }
    map['sync_state'] = Variable<int>(syncState);
    map['media_type'] = Variable<String>(mediaType);
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    if (!nullToAbsent || width != null) {
      map['width'] = Variable<int>(width);
    }
    if (!nullToAbsent || height != null) {
      map['height'] = Variable<int>(height);
    }
    if (!nullToAbsent || shotAt != null) {
      map['shot_at'] = Variable<DateTime>(shotAt);
    }
    if (!nullToAbsent || volumeId != null) {
      map['volume_id'] = Variable<int>(volumeId);
    }
    if (!nullToAbsent || relPath != null) {
      map['rel_path'] = Variable<String>(relPath);
    }
    map['relay_state'] = Variable<int>(relayState);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  PhotosCompanion toCompanion(bool nullToAbsent) {
    return PhotosCompanion(
      id: Value(id),
      mediaRefValue: Value(mediaRefValue),
      mediaRefType: Value(mediaRefType),
      title:
          title == null && nullToAbsent ? const Value.absent() : Value(title),
      usedStatus: Value(usedStatus),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      sourceAlbum: sourceAlbum == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceAlbum),
      syncState: Value(syncState),
      mediaType: Value(mediaType),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      width:
          width == null && nullToAbsent ? const Value.absent() : Value(width),
      height:
          height == null && nullToAbsent ? const Value.absent() : Value(height),
      shotAt:
          shotAt == null && nullToAbsent ? const Value.absent() : Value(shotAt),
      volumeId: volumeId == null && nullToAbsent
          ? const Value.absent()
          : Value(volumeId),
      relPath: relPath == null && nullToAbsent
          ? const Value.absent()
          : Value(relPath),
      relayState: Value(relayState),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory PhotoRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PhotoRow(
      id: serializer.fromJson<int>(json['id']),
      mediaRefValue: serializer.fromJson<String>(json['mediaRefValue']),
      mediaRefType: serializer.fromJson<String>(json['mediaRefType']),
      title: serializer.fromJson<String?>(json['title']),
      usedStatus: serializer.fromJson<int>(json['usedStatus']),
      note: serializer.fromJson<String?>(json['note']),
      sourceAlbum: serializer.fromJson<String?>(json['sourceAlbum']),
      syncState: serializer.fromJson<int>(json['syncState']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      width: serializer.fromJson<int?>(json['width']),
      height: serializer.fromJson<int?>(json['height']),
      shotAt: serializer.fromJson<DateTime?>(json['shotAt']),
      volumeId: serializer.fromJson<int?>(json['volumeId']),
      relPath: serializer.fromJson<String?>(json['relPath']),
      relayState: serializer.fromJson<int>(json['relayState']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'mediaRefValue': serializer.toJson<String>(mediaRefValue),
      'mediaRefType': serializer.toJson<String>(mediaRefType),
      'title': serializer.toJson<String?>(title),
      'usedStatus': serializer.toJson<int>(usedStatus),
      'note': serializer.toJson<String?>(note),
      'sourceAlbum': serializer.toJson<String?>(sourceAlbum),
      'syncState': serializer.toJson<int>(syncState),
      'mediaType': serializer.toJson<String>(mediaType),
      'durationMs': serializer.toJson<int?>(durationMs),
      'width': serializer.toJson<int?>(width),
      'height': serializer.toJson<int?>(height),
      'shotAt': serializer.toJson<DateTime?>(shotAt),
      'volumeId': serializer.toJson<int?>(volumeId),
      'relPath': serializer.toJson<String?>(relPath),
      'relayState': serializer.toJson<int>(relayState),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  PhotoRow copyWith(
          {int? id,
          String? mediaRefValue,
          String? mediaRefType,
          Value<String?> title = const Value.absent(),
          int? usedStatus,
          Value<String?> note = const Value.absent(),
          Value<String?> sourceAlbum = const Value.absent(),
          int? syncState,
          String? mediaType,
          Value<int?> durationMs = const Value.absent(),
          Value<int?> width = const Value.absent(),
          Value<int?> height = const Value.absent(),
          Value<DateTime?> shotAt = const Value.absent(),
          Value<int?> volumeId = const Value.absent(),
          Value<String?> relPath = const Value.absent(),
          int? relayState,
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      PhotoRow(
        id: id ?? this.id,
        mediaRefValue: mediaRefValue ?? this.mediaRefValue,
        mediaRefType: mediaRefType ?? this.mediaRefType,
        title: title.present ? title.value : this.title,
        usedStatus: usedStatus ?? this.usedStatus,
        note: note.present ? note.value : this.note,
        sourceAlbum: sourceAlbum.present ? sourceAlbum.value : this.sourceAlbum,
        syncState: syncState ?? this.syncState,
        mediaType: mediaType ?? this.mediaType,
        durationMs: durationMs.present ? durationMs.value : this.durationMs,
        width: width.present ? width.value : this.width,
        height: height.present ? height.value : this.height,
        shotAt: shotAt.present ? shotAt.value : this.shotAt,
        volumeId: volumeId.present ? volumeId.value : this.volumeId,
        relPath: relPath.present ? relPath.value : this.relPath,
        relayState: relayState ?? this.relayState,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  PhotoRow copyWithCompanion(PhotosCompanion data) {
    return PhotoRow(
      id: data.id.present ? data.id.value : this.id,
      mediaRefValue: data.mediaRefValue.present
          ? data.mediaRefValue.value
          : this.mediaRefValue,
      mediaRefType: data.mediaRefType.present
          ? data.mediaRefType.value
          : this.mediaRefType,
      title: data.title.present ? data.title.value : this.title,
      usedStatus:
          data.usedStatus.present ? data.usedStatus.value : this.usedStatus,
      note: data.note.present ? data.note.value : this.note,
      sourceAlbum:
          data.sourceAlbum.present ? data.sourceAlbum.value : this.sourceAlbum,
      syncState: data.syncState.present ? data.syncState.value : this.syncState,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      durationMs:
          data.durationMs.present ? data.durationMs.value : this.durationMs,
      width: data.width.present ? data.width.value : this.width,
      height: data.height.present ? data.height.value : this.height,
      shotAt: data.shotAt.present ? data.shotAt.value : this.shotAt,
      volumeId: data.volumeId.present ? data.volumeId.value : this.volumeId,
      relPath: data.relPath.present ? data.relPath.value : this.relPath,
      relayState:
          data.relayState.present ? data.relayState.value : this.relayState,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PhotoRow(')
          ..write('id: $id, ')
          ..write('mediaRefValue: $mediaRefValue, ')
          ..write('mediaRefType: $mediaRefType, ')
          ..write('title: $title, ')
          ..write('usedStatus: $usedStatus, ')
          ..write('note: $note, ')
          ..write('sourceAlbum: $sourceAlbum, ')
          ..write('syncState: $syncState, ')
          ..write('mediaType: $mediaType, ')
          ..write('durationMs: $durationMs, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('shotAt: $shotAt, ')
          ..write('volumeId: $volumeId, ')
          ..write('relPath: $relPath, ')
          ..write('relayState: $relayState, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      mediaRefValue,
      mediaRefType,
      title,
      usedStatus,
      note,
      sourceAlbum,
      syncState,
      mediaType,
      durationMs,
      width,
      height,
      shotAt,
      volumeId,
      relPath,
      relayState,
      createdAt,
      updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoRow &&
          other.id == this.id &&
          other.mediaRefValue == this.mediaRefValue &&
          other.mediaRefType == this.mediaRefType &&
          other.title == this.title &&
          other.usedStatus == this.usedStatus &&
          other.note == this.note &&
          other.sourceAlbum == this.sourceAlbum &&
          other.syncState == this.syncState &&
          other.mediaType == this.mediaType &&
          other.durationMs == this.durationMs &&
          other.width == this.width &&
          other.height == this.height &&
          other.shotAt == this.shotAt &&
          other.volumeId == this.volumeId &&
          other.relPath == this.relPath &&
          other.relayState == this.relayState &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class PhotosCompanion extends UpdateCompanion<PhotoRow> {
  final Value<int> id;
  final Value<String> mediaRefValue;
  final Value<String> mediaRefType;
  final Value<String?> title;
  final Value<int> usedStatus;
  final Value<String?> note;
  final Value<String?> sourceAlbum;
  final Value<int> syncState;
  final Value<String> mediaType;
  final Value<int?> durationMs;
  final Value<int?> width;
  final Value<int?> height;
  final Value<DateTime?> shotAt;
  final Value<int?> volumeId;
  final Value<String?> relPath;
  final Value<int> relayState;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const PhotosCompanion({
    this.id = const Value.absent(),
    this.mediaRefValue = const Value.absent(),
    this.mediaRefType = const Value.absent(),
    this.title = const Value.absent(),
    this.usedStatus = const Value.absent(),
    this.note = const Value.absent(),
    this.sourceAlbum = const Value.absent(),
    this.syncState = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.shotAt = const Value.absent(),
    this.volumeId = const Value.absent(),
    this.relPath = const Value.absent(),
    this.relayState = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  PhotosCompanion.insert({
    this.id = const Value.absent(),
    required String mediaRefValue,
    required String mediaRefType,
    this.title = const Value.absent(),
    this.usedStatus = const Value.absent(),
    this.note = const Value.absent(),
    this.sourceAlbum = const Value.absent(),
    this.syncState = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.shotAt = const Value.absent(),
    this.volumeId = const Value.absent(),
    this.relPath = const Value.absent(),
    this.relayState = const Value.absent(),
    required DateTime createdAt,
    required DateTime updatedAt,
  })  : mediaRefValue = Value(mediaRefValue),
        mediaRefType = Value(mediaRefType),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt);
  static Insertable<PhotoRow> custom({
    Expression<int>? id,
    Expression<String>? mediaRefValue,
    Expression<String>? mediaRefType,
    Expression<String>? title,
    Expression<int>? usedStatus,
    Expression<String>? note,
    Expression<String>? sourceAlbum,
    Expression<int>? syncState,
    Expression<String>? mediaType,
    Expression<int>? durationMs,
    Expression<int>? width,
    Expression<int>? height,
    Expression<DateTime>? shotAt,
    Expression<int>? volumeId,
    Expression<String>? relPath,
    Expression<int>? relayState,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (mediaRefValue != null) 'media_ref_value': mediaRefValue,
      if (mediaRefType != null) 'media_ref_type': mediaRefType,
      if (title != null) 'title': title,
      if (usedStatus != null) 'used_status': usedStatus,
      if (note != null) 'note': note,
      if (sourceAlbum != null) 'source_album': sourceAlbum,
      if (syncState != null) 'sync_state': syncState,
      if (mediaType != null) 'media_type': mediaType,
      if (durationMs != null) 'duration_ms': durationMs,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (shotAt != null) 'shot_at': shotAt,
      if (volumeId != null) 'volume_id': volumeId,
      if (relPath != null) 'rel_path': relPath,
      if (relayState != null) 'relay_state': relayState,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  PhotosCompanion copyWith(
      {Value<int>? id,
      Value<String>? mediaRefValue,
      Value<String>? mediaRefType,
      Value<String?>? title,
      Value<int>? usedStatus,
      Value<String?>? note,
      Value<String?>? sourceAlbum,
      Value<int>? syncState,
      Value<String>? mediaType,
      Value<int?>? durationMs,
      Value<int?>? width,
      Value<int?>? height,
      Value<DateTime?>? shotAt,
      Value<int?>? volumeId,
      Value<String?>? relPath,
      Value<int>? relayState,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return PhotosCompanion(
      id: id ?? this.id,
      mediaRefValue: mediaRefValue ?? this.mediaRefValue,
      mediaRefType: mediaRefType ?? this.mediaRefType,
      title: title ?? this.title,
      usedStatus: usedStatus ?? this.usedStatus,
      note: note ?? this.note,
      sourceAlbum: sourceAlbum ?? this.sourceAlbum,
      syncState: syncState ?? this.syncState,
      mediaType: mediaType ?? this.mediaType,
      durationMs: durationMs ?? this.durationMs,
      width: width ?? this.width,
      height: height ?? this.height,
      shotAt: shotAt ?? this.shotAt,
      volumeId: volumeId ?? this.volumeId,
      relPath: relPath ?? this.relPath,
      relayState: relayState ?? this.relayState,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (mediaRefValue.present) {
      map['media_ref_value'] = Variable<String>(mediaRefValue.value);
    }
    if (mediaRefType.present) {
      map['media_ref_type'] = Variable<String>(mediaRefType.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (usedStatus.present) {
      map['used_status'] = Variable<int>(usedStatus.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (sourceAlbum.present) {
      map['source_album'] = Variable<String>(sourceAlbum.value);
    }
    if (syncState.present) {
      map['sync_state'] = Variable<int>(syncState.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (width.present) {
      map['width'] = Variable<int>(width.value);
    }
    if (height.present) {
      map['height'] = Variable<int>(height.value);
    }
    if (shotAt.present) {
      map['shot_at'] = Variable<DateTime>(shotAt.value);
    }
    if (volumeId.present) {
      map['volume_id'] = Variable<int>(volumeId.value);
    }
    if (relPath.present) {
      map['rel_path'] = Variable<String>(relPath.value);
    }
    if (relayState.present) {
      map['relay_state'] = Variable<int>(relayState.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotosCompanion(')
          ..write('id: $id, ')
          ..write('mediaRefValue: $mediaRefValue, ')
          ..write('mediaRefType: $mediaRefType, ')
          ..write('title: $title, ')
          ..write('usedStatus: $usedStatus, ')
          ..write('note: $note, ')
          ..write('sourceAlbum: $sourceAlbum, ')
          ..write('syncState: $syncState, ')
          ..write('mediaType: $mediaType, ')
          ..write('durationMs: $durationMs, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('shotAt: $shotAt, ')
          ..write('volumeId: $volumeId, ')
          ..write('relPath: $relPath, ')
          ..write('relayState: $relayState, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $CategoriesTable extends Categories
    with TableInfo<$CategoriesTable, CategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _colorHexMeta =
      const VerificationMeta('colorHex');
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
      'color_hex', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _iconNameMeta =
      const VerificationMeta('iconName');
  @override
  late final GeneratedColumn<String> iconName = GeneratedColumn<String>(
      'icon_name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _createEntityFolderMeta =
      const VerificationMeta('createEntityFolder');
  @override
  late final GeneratedColumn<bool> createEntityFolder = GeneratedColumn<bool>(
      'create_entity_folder', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("create_entity_folder" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _parentIdMeta =
      const VerificationMeta('parentId');
  @override
  late final GeneratedColumn<int> parentId = GeneratedColumn<int>(
      'parent_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _sortOrderMeta =
      const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
      'sort_order', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        name,
        colorHex,
        iconName,
        createEntityFolder,
        parentId,
        sortOrder,
        createdAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(Insertable<CategoryRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color_hex')) {
      context.handle(_colorHexMeta,
          colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta));
    } else if (isInserting) {
      context.missing(_colorHexMeta);
    }
    if (data.containsKey('icon_name')) {
      context.handle(_iconNameMeta,
          iconName.isAcceptableOrUnknown(data['icon_name']!, _iconNameMeta));
    } else if (isInserting) {
      context.missing(_iconNameMeta);
    }
    if (data.containsKey('create_entity_folder')) {
      context.handle(
          _createEntityFolderMeta,
          createEntityFolder.isAcceptableOrUnknown(
              data['create_entity_folder']!, _createEntityFolderMeta));
    }
    if (data.containsKey('parent_id')) {
      context.handle(_parentIdMeta,
          parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta,
          sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CategoryRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      colorHex: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}color_hex'])!,
      iconName: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}icon_name'])!,
      createEntityFolder: attachedDatabase.typeMapping.read(
          DriftSqlType.bool, data['${effectivePrefix}create_entity_folder'])!,
      parentId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}parent_id']),
      sortOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $CategoriesTable createAlias(String alias) {
    return $CategoriesTable(attachedDatabase, alias);
  }
}

class CategoryRow extends DataClass implements Insertable<CategoryRow> {
  final int id;
  final String name;
  final String colorHex;
  final String iconName;
  final bool createEntityFolder;
  final int? parentId;
  final int sortOrder;
  final DateTime createdAt;
  const CategoryRow(
      {required this.id,
      required this.name,
      required this.colorHex,
      required this.iconName,
      required this.createEntityFolder,
      this.parentId,
      required this.sortOrder,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['color_hex'] = Variable<String>(colorHex);
    map['icon_name'] = Variable<String>(iconName);
    map['create_entity_folder'] = Variable<bool>(createEntityFolder);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<int>(parentId);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(
      id: Value(id),
      name: Value(name),
      colorHex: Value(colorHex),
      iconName: Value(iconName),
      createEntityFolder: Value(createEntityFolder),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
    );
  }

  factory CategoryRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CategoryRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      colorHex: serializer.fromJson<String>(json['colorHex']),
      iconName: serializer.fromJson<String>(json['iconName']),
      createEntityFolder: serializer.fromJson<bool>(json['createEntityFolder']),
      parentId: serializer.fromJson<int?>(json['parentId']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'colorHex': serializer.toJson<String>(colorHex),
      'iconName': serializer.toJson<String>(iconName),
      'createEntityFolder': serializer.toJson<bool>(createEntityFolder),
      'parentId': serializer.toJson<int?>(parentId),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  CategoryRow copyWith(
          {int? id,
          String? name,
          String? colorHex,
          String? iconName,
          bool? createEntityFolder,
          Value<int?> parentId = const Value.absent(),
          int? sortOrder,
          DateTime? createdAt}) =>
      CategoryRow(
        id: id ?? this.id,
        name: name ?? this.name,
        colorHex: colorHex ?? this.colorHex,
        iconName: iconName ?? this.iconName,
        createEntityFolder: createEntityFolder ?? this.createEntityFolder,
        parentId: parentId.present ? parentId.value : this.parentId,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt ?? this.createdAt,
      );
  CategoryRow copyWithCompanion(CategoriesCompanion data) {
    return CategoryRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      iconName: data.iconName.present ? data.iconName.value : this.iconName,
      createEntityFolder: data.createEntityFolder.present
          ? data.createEntityFolder.value
          : this.createEntityFolder,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CategoryRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('colorHex: $colorHex, ')
          ..write('iconName: $iconName, ')
          ..write('createEntityFolder: $createEntityFolder, ')
          ..write('parentId: $parentId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, colorHex, iconName,
      createEntityFolder, parentId, sortOrder, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CategoryRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.colorHex == this.colorHex &&
          other.iconName == this.iconName &&
          other.createEntityFolder == this.createEntityFolder &&
          other.parentId == this.parentId &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt);
}

class CategoriesCompanion extends UpdateCompanion<CategoryRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> colorHex;
  final Value<String> iconName;
  final Value<bool> createEntityFolder;
  final Value<int?> parentId;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  const CategoriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.iconName = const Value.absent(),
    this.createEntityFolder = const Value.absent(),
    this.parentId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  CategoriesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String colorHex,
    required String iconName,
    this.createEntityFolder = const Value.absent(),
    this.parentId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required DateTime createdAt,
  })  : name = Value(name),
        colorHex = Value(colorHex),
        iconName = Value(iconName),
        createdAt = Value(createdAt);
  static Insertable<CategoryRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? colorHex,
    Expression<String>? iconName,
    Expression<bool>? createEntityFolder,
    Expression<int>? parentId,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (colorHex != null) 'color_hex': colorHex,
      if (iconName != null) 'icon_name': iconName,
      if (createEntityFolder != null)
        'create_entity_folder': createEntityFolder,
      if (parentId != null) 'parent_id': parentId,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  CategoriesCompanion copyWith(
      {Value<int>? id,
      Value<String>? name,
      Value<String>? colorHex,
      Value<String>? iconName,
      Value<bool>? createEntityFolder,
      Value<int?>? parentId,
      Value<int>? sortOrder,
      Value<DateTime>? createdAt}) {
    return CategoriesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      colorHex: colorHex ?? this.colorHex,
      iconName: iconName ?? this.iconName,
      createEntityFolder: createEntityFolder ?? this.createEntityFolder,
      parentId: parentId ?? this.parentId,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (iconName.present) {
      map['icon_name'] = Variable<String>(iconName.value);
    }
    if (createEntityFolder.present) {
      map['create_entity_folder'] = Variable<bool>(createEntityFolder.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<int>(parentId.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('colorHex: $colorHex, ')
          ..write('iconName: $iconName, ')
          ..write('createEntityFolder: $createEntityFolder, ')
          ..write('parentId: $parentId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $PhotoCategoryTable extends PhotoCategory
    with TableInfo<$PhotoCategoryTable, PhotoCategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhotoCategoryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _photoIdMeta =
      const VerificationMeta('photoId');
  @override
  late final GeneratedColumn<int> photoId = GeneratedColumn<int>(
      'photo_id', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _categoryIdMeta =
      const VerificationMeta('categoryId');
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
      'category_id', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _assignedAtMeta =
      const VerificationMeta('assignedAt');
  @override
  late final GeneratedColumn<DateTime> assignedAt = GeneratedColumn<DateTime>(
      'assigned_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [photoId, categoryId, assignedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'photo_category';
  @override
  VerificationContext validateIntegrity(Insertable<PhotoCategoryRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('photo_id')) {
      context.handle(_photoIdMeta,
          photoId.isAcceptableOrUnknown(data['photo_id']!, _photoIdMeta));
    } else if (isInserting) {
      context.missing(_photoIdMeta);
    }
    if (data.containsKey('category_id')) {
      context.handle(
          _categoryIdMeta,
          categoryId.isAcceptableOrUnknown(
              data['category_id']!, _categoryIdMeta));
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    if (data.containsKey('assigned_at')) {
      context.handle(
          _assignedAtMeta,
          assignedAt.isAcceptableOrUnknown(
              data['assigned_at']!, _assignedAtMeta));
    } else if (isInserting) {
      context.missing(_assignedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {photoId, categoryId};
  @override
  PhotoCategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PhotoCategoryRow(
      photoId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}photo_id'])!,
      categoryId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}category_id'])!,
      assignedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}assigned_at'])!,
    );
  }

  @override
  $PhotoCategoryTable createAlias(String alias) {
    return $PhotoCategoryTable(attachedDatabase, alias);
  }
}

class PhotoCategoryRow extends DataClass
    implements Insertable<PhotoCategoryRow> {
  final int photoId;
  final int categoryId;
  final DateTime assignedAt;
  const PhotoCategoryRow(
      {required this.photoId,
      required this.categoryId,
      required this.assignedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['photo_id'] = Variable<int>(photoId);
    map['category_id'] = Variable<int>(categoryId);
    map['assigned_at'] = Variable<DateTime>(assignedAt);
    return map;
  }

  PhotoCategoryCompanion toCompanion(bool nullToAbsent) {
    return PhotoCategoryCompanion(
      photoId: Value(photoId),
      categoryId: Value(categoryId),
      assignedAt: Value(assignedAt),
    );
  }

  factory PhotoCategoryRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PhotoCategoryRow(
      photoId: serializer.fromJson<int>(json['photoId']),
      categoryId: serializer.fromJson<int>(json['categoryId']),
      assignedAt: serializer.fromJson<DateTime>(json['assignedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'photoId': serializer.toJson<int>(photoId),
      'categoryId': serializer.toJson<int>(categoryId),
      'assignedAt': serializer.toJson<DateTime>(assignedAt),
    };
  }

  PhotoCategoryRow copyWith(
          {int? photoId, int? categoryId, DateTime? assignedAt}) =>
      PhotoCategoryRow(
        photoId: photoId ?? this.photoId,
        categoryId: categoryId ?? this.categoryId,
        assignedAt: assignedAt ?? this.assignedAt,
      );
  PhotoCategoryRow copyWithCompanion(PhotoCategoryCompanion data) {
    return PhotoCategoryRow(
      photoId: data.photoId.present ? data.photoId.value : this.photoId,
      categoryId:
          data.categoryId.present ? data.categoryId.value : this.categoryId,
      assignedAt:
          data.assignedAt.present ? data.assignedAt.value : this.assignedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PhotoCategoryRow(')
          ..write('photoId: $photoId, ')
          ..write('categoryId: $categoryId, ')
          ..write('assignedAt: $assignedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(photoId, categoryId, assignedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PhotoCategoryRow &&
          other.photoId == this.photoId &&
          other.categoryId == this.categoryId &&
          other.assignedAt == this.assignedAt);
}

class PhotoCategoryCompanion extends UpdateCompanion<PhotoCategoryRow> {
  final Value<int> photoId;
  final Value<int> categoryId;
  final Value<DateTime> assignedAt;
  final Value<int> rowid;
  const PhotoCategoryCompanion({
    this.photoId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.assignedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhotoCategoryCompanion.insert({
    required int photoId,
    required int categoryId,
    required DateTime assignedAt,
    this.rowid = const Value.absent(),
  })  : photoId = Value(photoId),
        categoryId = Value(categoryId),
        assignedAt = Value(assignedAt);
  static Insertable<PhotoCategoryRow> custom({
    Expression<int>? photoId,
    Expression<int>? categoryId,
    Expression<DateTime>? assignedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (photoId != null) 'photo_id': photoId,
      if (categoryId != null) 'category_id': categoryId,
      if (assignedAt != null) 'assigned_at': assignedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhotoCategoryCompanion copyWith(
      {Value<int>? photoId,
      Value<int>? categoryId,
      Value<DateTime>? assignedAt,
      Value<int>? rowid}) {
    return PhotoCategoryCompanion(
      photoId: photoId ?? this.photoId,
      categoryId: categoryId ?? this.categoryId,
      assignedAt: assignedAt ?? this.assignedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (photoId.present) {
      map['photo_id'] = Variable<int>(photoId.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    if (assignedAt.present) {
      map['assigned_at'] = Variable<DateTime>(assignedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhotoCategoryCompanion(')
          ..write('photoId: $photoId, ')
          ..write('categoryId: $categoryId, ')
          ..write('assignedAt: $assignedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VolumesTable extends Volumes with TableInfo<$VolumesTable, VolumeRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VolumesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _volumeIdMeta =
      const VerificationMeta('volumeId');
  @override
  late final GeneratedColumn<String> volumeId = GeneratedColumn<String>(
      'volume_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _rootPathMeta =
      const VerificationMeta('rootPath');
  @override
  late final GeneratedColumn<String> rootPath = GeneratedColumn<String>(
      'root_path', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
      'note', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
      'status', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _lastSeenAtMeta =
      const VerificationMeta('lastSeenAt');
  @override
  late final GeneratedColumn<DateTime> lastSeenAt = GeneratedColumn<DateTime>(
      'last_seen_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [id, volumeId, name, rootPath, note, status, lastSeenAt, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'volumes';
  @override
  VerificationContext validateIntegrity(Insertable<VolumeRow> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('volume_id')) {
      context.handle(_volumeIdMeta,
          volumeId.isAcceptableOrUnknown(data['volume_id']!, _volumeIdMeta));
    } else if (isInserting) {
      context.missing(_volumeIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('root_path')) {
      context.handle(_rootPathMeta,
          rootPath.isAcceptableOrUnknown(data['root_path']!, _rootPathMeta));
    } else if (isInserting) {
      context.missing(_rootPathMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
          _noteMeta, note.isAcceptableOrUnknown(data['note']!, _noteMeta));
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta,
          status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    }
    if (data.containsKey('last_seen_at')) {
      context.handle(
          _lastSeenAtMeta,
          lastSeenAt.isAcceptableOrUnknown(
              data['last_seen_at']!, _lastSeenAtMeta));
    } else if (isInserting) {
      context.missing(_lastSeenAtMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  VolumeRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VolumeRow(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      volumeId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}volume_id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      rootPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}root_path'])!,
      note: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}note']),
      status: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}status'])!,
      lastSeenAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_seen_at'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $VolumesTable createAlias(String alias) {
    return $VolumesTable(attachedDatabase, alias);
  }
}

class VolumeRow extends DataClass implements Insertable<VolumeRow> {
  final int id;

  /// 卷的永久身份（UUID），与 `library.json` 里的 `volumeId` 一一对应。
  ///
  /// 注意：**不设为 UNIQUE**。用户可能把同一个卷目录复制一份，此时磁盘上
  /// 会出现两个相同 volumeId 的目录。业务上要能识别"疑似副本"并让用户选择
  /// （视为同一卷的另一位置 / 另存为新卷），因此允许重复存储并由逻辑层裁决。
  final String volumeId;

  /// 卷名（默认取文件夹名，可改）。
  final String name;

  /// 卷根目录的绝对路径。
  ///
  /// 这是**本机有效**的信息，不进 manifest（否则卷移动就失效）。
  final String rootPath;

  /// 卷备注（甲方、对接人等）。
  final String? note;

  /// 状态：0=正常、1=离线（盘未接入）、2=失联（路径不存在）、3=只读。
  ///
  /// 非 0 状态时**禁止任何写入**，UI 需明确提示，不能静默失败。
  final int status;

  /// 最后成功访问时间（用于排序与"很久没动过的卷"提示）。
  final DateTime lastSeenAt;
  final DateTime createdAt;
  const VolumeRow(
      {required this.id,
      required this.volumeId,
      required this.name,
      required this.rootPath,
      this.note,
      required this.status,
      required this.lastSeenAt,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['volume_id'] = Variable<String>(volumeId);
    map['name'] = Variable<String>(name);
    map['root_path'] = Variable<String>(rootPath);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['status'] = Variable<int>(status);
    map['last_seen_at'] = Variable<DateTime>(lastSeenAt);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  VolumesCompanion toCompanion(bool nullToAbsent) {
    return VolumesCompanion(
      id: Value(id),
      volumeId: Value(volumeId),
      name: Value(name),
      rootPath: Value(rootPath),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      status: Value(status),
      lastSeenAt: Value(lastSeenAt),
      createdAt: Value(createdAt),
    );
  }

  factory VolumeRow.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VolumeRow(
      id: serializer.fromJson<int>(json['id']),
      volumeId: serializer.fromJson<String>(json['volumeId']),
      name: serializer.fromJson<String>(json['name']),
      rootPath: serializer.fromJson<String>(json['rootPath']),
      note: serializer.fromJson<String?>(json['note']),
      status: serializer.fromJson<int>(json['status']),
      lastSeenAt: serializer.fromJson<DateTime>(json['lastSeenAt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'volumeId': serializer.toJson<String>(volumeId),
      'name': serializer.toJson<String>(name),
      'rootPath': serializer.toJson<String>(rootPath),
      'note': serializer.toJson<String?>(note),
      'status': serializer.toJson<int>(status),
      'lastSeenAt': serializer.toJson<DateTime>(lastSeenAt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  VolumeRow copyWith(
          {int? id,
          String? volumeId,
          String? name,
          String? rootPath,
          Value<String?> note = const Value.absent(),
          int? status,
          DateTime? lastSeenAt,
          DateTime? createdAt}) =>
      VolumeRow(
        id: id ?? this.id,
        volumeId: volumeId ?? this.volumeId,
        name: name ?? this.name,
        rootPath: rootPath ?? this.rootPath,
        note: note.present ? note.value : this.note,
        status: status ?? this.status,
        lastSeenAt: lastSeenAt ?? this.lastSeenAt,
        createdAt: createdAt ?? this.createdAt,
      );
  VolumeRow copyWithCompanion(VolumesCompanion data) {
    return VolumeRow(
      id: data.id.present ? data.id.value : this.id,
      volumeId: data.volumeId.present ? data.volumeId.value : this.volumeId,
      name: data.name.present ? data.name.value : this.name,
      rootPath: data.rootPath.present ? data.rootPath.value : this.rootPath,
      note: data.note.present ? data.note.value : this.note,
      status: data.status.present ? data.status.value : this.status,
      lastSeenAt:
          data.lastSeenAt.present ? data.lastSeenAt.value : this.lastSeenAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VolumeRow(')
          ..write('id: $id, ')
          ..write('volumeId: $volumeId, ')
          ..write('name: $name, ')
          ..write('rootPath: $rootPath, ')
          ..write('note: $note, ')
          ..write('status: $status, ')
          ..write('lastSeenAt: $lastSeenAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, volumeId, name, rootPath, note, status, lastSeenAt, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VolumeRow &&
          other.id == this.id &&
          other.volumeId == this.volumeId &&
          other.name == this.name &&
          other.rootPath == this.rootPath &&
          other.note == this.note &&
          other.status == this.status &&
          other.lastSeenAt == this.lastSeenAt &&
          other.createdAt == this.createdAt);
}

class VolumesCompanion extends UpdateCompanion<VolumeRow> {
  final Value<int> id;
  final Value<String> volumeId;
  final Value<String> name;
  final Value<String> rootPath;
  final Value<String?> note;
  final Value<int> status;
  final Value<DateTime> lastSeenAt;
  final Value<DateTime> createdAt;
  const VolumesCompanion({
    this.id = const Value.absent(),
    this.volumeId = const Value.absent(),
    this.name = const Value.absent(),
    this.rootPath = const Value.absent(),
    this.note = const Value.absent(),
    this.status = const Value.absent(),
    this.lastSeenAt = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  VolumesCompanion.insert({
    this.id = const Value.absent(),
    required String volumeId,
    required String name,
    required String rootPath,
    this.note = const Value.absent(),
    this.status = const Value.absent(),
    required DateTime lastSeenAt,
    required DateTime createdAt,
  })  : volumeId = Value(volumeId),
        name = Value(name),
        rootPath = Value(rootPath),
        lastSeenAt = Value(lastSeenAt),
        createdAt = Value(createdAt);
  static Insertable<VolumeRow> custom({
    Expression<int>? id,
    Expression<String>? volumeId,
    Expression<String>? name,
    Expression<String>? rootPath,
    Expression<String>? note,
    Expression<int>? status,
    Expression<DateTime>? lastSeenAt,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (volumeId != null) 'volume_id': volumeId,
      if (name != null) 'name': name,
      if (rootPath != null) 'root_path': rootPath,
      if (note != null) 'note': note,
      if (status != null) 'status': status,
      if (lastSeenAt != null) 'last_seen_at': lastSeenAt,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  VolumesCompanion copyWith(
      {Value<int>? id,
      Value<String>? volumeId,
      Value<String>? name,
      Value<String>? rootPath,
      Value<String?>? note,
      Value<int>? status,
      Value<DateTime>? lastSeenAt,
      Value<DateTime>? createdAt}) {
    return VolumesCompanion(
      id: id ?? this.id,
      volumeId: volumeId ?? this.volumeId,
      name: name ?? this.name,
      rootPath: rootPath ?? this.rootPath,
      note: note ?? this.note,
      status: status ?? this.status,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (volumeId.present) {
      map['volume_id'] = Variable<String>(volumeId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (rootPath.present) {
      map['root_path'] = Variable<String>(rootPath.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (lastSeenAt.present) {
      map['last_seen_at'] = Variable<DateTime>(lastSeenAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VolumesCompanion(')
          ..write('id: $id, ')
          ..write('volumeId: $volumeId, ')
          ..write('name: $name, ')
          ..write('rootPath: $rootPath, ')
          ..write('note: $note, ')
          ..write('status: $status, ')
          ..write('lastSeenAt: $lastSeenAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $PhotosTable photos = $PhotosTable(this);
  late final $CategoriesTable categories = $CategoriesTable(this);
  late final $PhotoCategoryTable photoCategory = $PhotoCategoryTable(this);
  late final $VolumesTable volumes = $VolumesTable(this);
  late final Index idxPhotosCreatedAt = Index('idx_photos_created_at',
      'CREATE INDEX idx_photos_created_at ON photos (created_at)');
  late final Index idxPhotosShotAt = Index('idx_photos_shot_at',
      'CREATE INDEX idx_photos_shot_at ON photos (shot_at)');
  late final Index idxPcCategory = Index('idx_pc_category',
      'CREATE INDEX idx_pc_category ON photo_category (category_id)');
  late final Index idxPcPhoto = Index(
      'idx_pc_photo', 'CREATE INDEX idx_pc_photo ON photo_category (photo_id)');
  late final Index idxVolumesExtId = Index('idx_volumes_ext_id',
      'CREATE INDEX idx_volumes_ext_id ON volumes (volume_id)');
  late final PhotoDao photoDao = PhotoDao(this as AppDatabase);
  late final CategoryDao categoryDao = CategoryDao(this as AppDatabase);
  late final PhotoCategoryDao photoCategoryDao =
      PhotoCategoryDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        photos,
        categories,
        photoCategory,
        volumes,
        idxPhotosCreatedAt,
        idxPhotosShotAt,
        idxPcCategory,
        idxPcPhoto,
        idxVolumesExtId
      ];
}

typedef $$PhotosTableCreateCompanionBuilder = PhotosCompanion Function({
  Value<int> id,
  required String mediaRefValue,
  required String mediaRefType,
  Value<String?> title,
  Value<int> usedStatus,
  Value<String?> note,
  Value<String?> sourceAlbum,
  Value<int> syncState,
  Value<String> mediaType,
  Value<int?> durationMs,
  Value<int?> width,
  Value<int?> height,
  Value<DateTime?> shotAt,
  Value<int?> volumeId,
  Value<String?> relPath,
  Value<int> relayState,
  required DateTime createdAt,
  required DateTime updatedAt,
});
typedef $$PhotosTableUpdateCompanionBuilder = PhotosCompanion Function({
  Value<int> id,
  Value<String> mediaRefValue,
  Value<String> mediaRefType,
  Value<String?> title,
  Value<int> usedStatus,
  Value<String?> note,
  Value<String?> sourceAlbum,
  Value<int> syncState,
  Value<String> mediaType,
  Value<int?> durationMs,
  Value<int?> width,
  Value<int?> height,
  Value<DateTime?> shotAt,
  Value<int?> volumeId,
  Value<String?> relPath,
  Value<int> relayState,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

class $$PhotosTableFilterComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get mediaRefValue => $composableBuilder(
      column: $table.mediaRefValue, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get mediaRefType => $composableBuilder(
      column: $table.mediaRefType, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get usedStatus => $composableBuilder(
      column: $table.usedStatus, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceAlbum => $composableBuilder(
      column: $table.sourceAlbum, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get syncState => $composableBuilder(
      column: $table.syncState, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get mediaType => $composableBuilder(
      column: $table.mediaType, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get durationMs => $composableBuilder(
      column: $table.durationMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get width => $composableBuilder(
      column: $table.width, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get height => $composableBuilder(
      column: $table.height, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get shotAt => $composableBuilder(
      column: $table.shotAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get volumeId => $composableBuilder(
      column: $table.volumeId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get relPath => $composableBuilder(
      column: $table.relPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get relayState => $composableBuilder(
      column: $table.relayState, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));
}

class $$PhotosTableOrderingComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get mediaRefValue => $composableBuilder(
      column: $table.mediaRefValue,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get mediaRefType => $composableBuilder(
      column: $table.mediaRefType,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get usedStatus => $composableBuilder(
      column: $table.usedStatus, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceAlbum => $composableBuilder(
      column: $table.sourceAlbum, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get syncState => $composableBuilder(
      column: $table.syncState, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get mediaType => $composableBuilder(
      column: $table.mediaType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get durationMs => $composableBuilder(
      column: $table.durationMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get width => $composableBuilder(
      column: $table.width, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get height => $composableBuilder(
      column: $table.height, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get shotAt => $composableBuilder(
      column: $table.shotAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get volumeId => $composableBuilder(
      column: $table.volumeId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get relPath => $composableBuilder(
      column: $table.relPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get relayState => $composableBuilder(
      column: $table.relayState, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$PhotosTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhotosTable> {
  $$PhotosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get mediaRefValue => $composableBuilder(
      column: $table.mediaRefValue, builder: (column) => column);

  GeneratedColumn<String> get mediaRefType => $composableBuilder(
      column: $table.mediaRefType, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<int> get usedStatus => $composableBuilder(
      column: $table.usedStatus, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get sourceAlbum => $composableBuilder(
      column: $table.sourceAlbum, builder: (column) => column);

  GeneratedColumn<int> get syncState =>
      $composableBuilder(column: $table.syncState, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<int> get durationMs => $composableBuilder(
      column: $table.durationMs, builder: (column) => column);

  GeneratedColumn<int> get width =>
      $composableBuilder(column: $table.width, builder: (column) => column);

  GeneratedColumn<int> get height =>
      $composableBuilder(column: $table.height, builder: (column) => column);

  GeneratedColumn<DateTime> get shotAt =>
      $composableBuilder(column: $table.shotAt, builder: (column) => column);

  GeneratedColumn<int> get volumeId =>
      $composableBuilder(column: $table.volumeId, builder: (column) => column);

  GeneratedColumn<String> get relPath =>
      $composableBuilder(column: $table.relPath, builder: (column) => column);

  GeneratedColumn<int> get relayState => $composableBuilder(
      column: $table.relayState, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$PhotosTableTableManager extends RootTableManager<
    _$AppDatabase,
    $PhotosTable,
    PhotoRow,
    $$PhotosTableFilterComposer,
    $$PhotosTableOrderingComposer,
    $$PhotosTableAnnotationComposer,
    $$PhotosTableCreateCompanionBuilder,
    $$PhotosTableUpdateCompanionBuilder,
    (PhotoRow, BaseReferences<_$AppDatabase, $PhotosTable, PhotoRow>),
    PhotoRow,
    PrefetchHooks Function()> {
  $$PhotosTableTableManager(_$AppDatabase db, $PhotosTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhotosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhotosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhotosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> mediaRefValue = const Value.absent(),
            Value<String> mediaRefType = const Value.absent(),
            Value<String?> title = const Value.absent(),
            Value<int> usedStatus = const Value.absent(),
            Value<String?> note = const Value.absent(),
            Value<String?> sourceAlbum = const Value.absent(),
            Value<int> syncState = const Value.absent(),
            Value<String> mediaType = const Value.absent(),
            Value<int?> durationMs = const Value.absent(),
            Value<int?> width = const Value.absent(),
            Value<int?> height = const Value.absent(),
            Value<DateTime?> shotAt = const Value.absent(),
            Value<int?> volumeId = const Value.absent(),
            Value<String?> relPath = const Value.absent(),
            Value<int> relayState = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              PhotosCompanion(
            id: id,
            mediaRefValue: mediaRefValue,
            mediaRefType: mediaRefType,
            title: title,
            usedStatus: usedStatus,
            note: note,
            sourceAlbum: sourceAlbum,
            syncState: syncState,
            mediaType: mediaType,
            durationMs: durationMs,
            width: width,
            height: height,
            shotAt: shotAt,
            volumeId: volumeId,
            relPath: relPath,
            relayState: relayState,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String mediaRefValue,
            required String mediaRefType,
            Value<String?> title = const Value.absent(),
            Value<int> usedStatus = const Value.absent(),
            Value<String?> note = const Value.absent(),
            Value<String?> sourceAlbum = const Value.absent(),
            Value<int> syncState = const Value.absent(),
            Value<String> mediaType = const Value.absent(),
            Value<int?> durationMs = const Value.absent(),
            Value<int?> width = const Value.absent(),
            Value<int?> height = const Value.absent(),
            Value<DateTime?> shotAt = const Value.absent(),
            Value<int?> volumeId = const Value.absent(),
            Value<String?> relPath = const Value.absent(),
            Value<int> relayState = const Value.absent(),
            required DateTime createdAt,
            required DateTime updatedAt,
          }) =>
              PhotosCompanion.insert(
            id: id,
            mediaRefValue: mediaRefValue,
            mediaRefType: mediaRefType,
            title: title,
            usedStatus: usedStatus,
            note: note,
            sourceAlbum: sourceAlbum,
            syncState: syncState,
            mediaType: mediaType,
            durationMs: durationMs,
            width: width,
            height: height,
            shotAt: shotAt,
            volumeId: volumeId,
            relPath: relPath,
            relayState: relayState,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$PhotosTable, PhotoRow>(table),
                    BaseReferences<_$AppDatabase, $PhotosTable, PhotoRow>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$PhotosTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $PhotosTable,
    PhotoRow,
    $$PhotosTableFilterComposer,
    $$PhotosTableOrderingComposer,
    $$PhotosTableAnnotationComposer,
    $$PhotosTableCreateCompanionBuilder,
    $$PhotosTableUpdateCompanionBuilder,
    (PhotoRow, BaseReferences<_$AppDatabase, $PhotosTable, PhotoRow>),
    PhotoRow,
    PrefetchHooks Function()>;
typedef $$CategoriesTableCreateCompanionBuilder = CategoriesCompanion Function({
  Value<int> id,
  required String name,
  required String colorHex,
  required String iconName,
  Value<bool> createEntityFolder,
  Value<int?> parentId,
  Value<int> sortOrder,
  required DateTime createdAt,
});
typedef $$CategoriesTableUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<String> colorHex,
  Value<String> iconName,
  Value<bool> createEntityFolder,
  Value<int?> parentId,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
});

class $$CategoriesTableFilterComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get colorHex => $composableBuilder(
      column: $table.colorHex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get iconName => $composableBuilder(
      column: $table.iconName, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get createEntityFolder => $composableBuilder(
      column: $table.createEntityFolder,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get parentId => $composableBuilder(
      column: $table.parentId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));
}

class $$CategoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get colorHex => $composableBuilder(
      column: $table.colorHex, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get iconName => $composableBuilder(
      column: $table.iconName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get createEntityFolder => $composableBuilder(
      column: $table.createEntityFolder,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get parentId => $composableBuilder(
      column: $table.parentId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));
}

class $$CategoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<String> get iconName =>
      $composableBuilder(column: $table.iconName, builder: (column) => column);

  GeneratedColumn<bool> get createEntityFolder => $composableBuilder(
      column: $table.createEntityFolder, builder: (column) => column);

  GeneratedColumn<int> get parentId =>
      $composableBuilder(column: $table.parentId, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$CategoriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $CategoriesTable,
    CategoryRow,
    $$CategoriesTableFilterComposer,
    $$CategoriesTableOrderingComposer,
    $$CategoriesTableAnnotationComposer,
    $$CategoriesTableCreateCompanionBuilder,
    $$CategoriesTableUpdateCompanionBuilder,
    (CategoryRow, BaseReferences<_$AppDatabase, $CategoriesTable, CategoryRow>),
    CategoryRow,
    PrefetchHooks Function()> {
  $$CategoriesTableTableManager(_$AppDatabase db, $CategoriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String> colorHex = const Value.absent(),
            Value<String> iconName = const Value.absent(),
            Value<bool> createEntityFolder = const Value.absent(),
            Value<int?> parentId = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
          }) =>
              CategoriesCompanion(
            id: id,
            name: name,
            colorHex: colorHex,
            iconName: iconName,
            createEntityFolder: createEntityFolder,
            parentId: parentId,
            sortOrder: sortOrder,
            createdAt: createdAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String name,
            required String colorHex,
            required String iconName,
            Value<bool> createEntityFolder = const Value.absent(),
            Value<int?> parentId = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            required DateTime createdAt,
          }) =>
              CategoriesCompanion.insert(
            id: id,
            name: name,
            colorHex: colorHex,
            iconName: iconName,
            createEntityFolder: createEntityFolder,
            parentId: parentId,
            sortOrder: sortOrder,
            createdAt: createdAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$CategoriesTable, CategoryRow>(table),
                    BaseReferences<_$AppDatabase, $CategoriesTable,
                        CategoryRow>(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$CategoriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $CategoriesTable,
    CategoryRow,
    $$CategoriesTableFilterComposer,
    $$CategoriesTableOrderingComposer,
    $$CategoriesTableAnnotationComposer,
    $$CategoriesTableCreateCompanionBuilder,
    $$CategoriesTableUpdateCompanionBuilder,
    (CategoryRow, BaseReferences<_$AppDatabase, $CategoriesTable, CategoryRow>),
    CategoryRow,
    PrefetchHooks Function()>;
typedef $$PhotoCategoryTableCreateCompanionBuilder = PhotoCategoryCompanion
    Function({
  required int photoId,
  required int categoryId,
  required DateTime assignedAt,
  Value<int> rowid,
});
typedef $$PhotoCategoryTableUpdateCompanionBuilder = PhotoCategoryCompanion
    Function({
  Value<int> photoId,
  Value<int> categoryId,
  Value<DateTime> assignedAt,
  Value<int> rowid,
});

class $$PhotoCategoryTableFilterComposer
    extends Composer<_$AppDatabase, $PhotoCategoryTable> {
  $$PhotoCategoryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get photoId => $composableBuilder(
      column: $table.photoId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get assignedAt => $composableBuilder(
      column: $table.assignedAt, builder: (column) => ColumnFilters(column));
}

class $$PhotoCategoryTableOrderingComposer
    extends Composer<_$AppDatabase, $PhotoCategoryTable> {
  $$PhotoCategoryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get photoId => $composableBuilder(
      column: $table.photoId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get assignedAt => $composableBuilder(
      column: $table.assignedAt, builder: (column) => ColumnOrderings(column));
}

class $$PhotoCategoryTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhotoCategoryTable> {
  $$PhotoCategoryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get photoId =>
      $composableBuilder(column: $table.photoId, builder: (column) => column);

  GeneratedColumn<int> get categoryId => $composableBuilder(
      column: $table.categoryId, builder: (column) => column);

  GeneratedColumn<DateTime> get assignedAt => $composableBuilder(
      column: $table.assignedAt, builder: (column) => column);
}

class $$PhotoCategoryTableTableManager extends RootTableManager<
    _$AppDatabase,
    $PhotoCategoryTable,
    PhotoCategoryRow,
    $$PhotoCategoryTableFilterComposer,
    $$PhotoCategoryTableOrderingComposer,
    $$PhotoCategoryTableAnnotationComposer,
    $$PhotoCategoryTableCreateCompanionBuilder,
    $$PhotoCategoryTableUpdateCompanionBuilder,
    (
      PhotoCategoryRow,
      BaseReferences<_$AppDatabase, $PhotoCategoryTable, PhotoCategoryRow>
    ),
    PhotoCategoryRow,
    PrefetchHooks Function()> {
  $$PhotoCategoryTableTableManager(_$AppDatabase db, $PhotoCategoryTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhotoCategoryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhotoCategoryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhotoCategoryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> photoId = const Value.absent(),
            Value<int> categoryId = const Value.absent(),
            Value<DateTime> assignedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              PhotoCategoryCompanion(
            photoId: photoId,
            categoryId: categoryId,
            assignedAt: assignedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required int photoId,
            required int categoryId,
            required DateTime assignedAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              PhotoCategoryCompanion.insert(
            photoId: photoId,
            categoryId: categoryId,
            assignedAt: assignedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$PhotoCategoryTable, PhotoCategoryRow>(table),
                    BaseReferences<_$AppDatabase, $PhotoCategoryTable,
                        PhotoCategoryRow>(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$PhotoCategoryTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $PhotoCategoryTable,
    PhotoCategoryRow,
    $$PhotoCategoryTableFilterComposer,
    $$PhotoCategoryTableOrderingComposer,
    $$PhotoCategoryTableAnnotationComposer,
    $$PhotoCategoryTableCreateCompanionBuilder,
    $$PhotoCategoryTableUpdateCompanionBuilder,
    (
      PhotoCategoryRow,
      BaseReferences<_$AppDatabase, $PhotoCategoryTable, PhotoCategoryRow>
    ),
    PhotoCategoryRow,
    PrefetchHooks Function()>;
typedef $$VolumesTableCreateCompanionBuilder = VolumesCompanion Function({
  Value<int> id,
  required String volumeId,
  required String name,
  required String rootPath,
  Value<String?> note,
  Value<int> status,
  required DateTime lastSeenAt,
  required DateTime createdAt,
});
typedef $$VolumesTableUpdateCompanionBuilder = VolumesCompanion Function({
  Value<int> id,
  Value<String> volumeId,
  Value<String> name,
  Value<String> rootPath,
  Value<String?> note,
  Value<int> status,
  Value<DateTime> lastSeenAt,
  Value<DateTime> createdAt,
});

class $$VolumesTableFilterComposer
    extends Composer<_$AppDatabase, $VolumesTable> {
  $$VolumesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get volumeId => $composableBuilder(
      column: $table.volumeId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get rootPath => $composableBuilder(
      column: $table.rootPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get status => $composableBuilder(
      column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastSeenAt => $composableBuilder(
      column: $table.lastSeenAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));
}

class $$VolumesTableOrderingComposer
    extends Composer<_$AppDatabase, $VolumesTable> {
  $$VolumesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get volumeId => $composableBuilder(
      column: $table.volumeId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get rootPath => $composableBuilder(
      column: $table.rootPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get status => $composableBuilder(
      column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastSeenAt => $composableBuilder(
      column: $table.lastSeenAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));
}

class $$VolumesTableAnnotationComposer
    extends Composer<_$AppDatabase, $VolumesTable> {
  $$VolumesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get volumeId =>
      $composableBuilder(column: $table.volumeId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get rootPath =>
      $composableBuilder(column: $table.rootPath, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get lastSeenAt => $composableBuilder(
      column: $table.lastSeenAt, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$VolumesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $VolumesTable,
    VolumeRow,
    $$VolumesTableFilterComposer,
    $$VolumesTableOrderingComposer,
    $$VolumesTableAnnotationComposer,
    $$VolumesTableCreateCompanionBuilder,
    $$VolumesTableUpdateCompanionBuilder,
    (VolumeRow, BaseReferences<_$AppDatabase, $VolumesTable, VolumeRow>),
    VolumeRow,
    PrefetchHooks Function()> {
  $$VolumesTableTableManager(_$AppDatabase db, $VolumesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VolumesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VolumesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VolumesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> volumeId = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String> rootPath = const Value.absent(),
            Value<String?> note = const Value.absent(),
            Value<int> status = const Value.absent(),
            Value<DateTime> lastSeenAt = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
          }) =>
              VolumesCompanion(
            id: id,
            volumeId: volumeId,
            name: name,
            rootPath: rootPath,
            note: note,
            status: status,
            lastSeenAt: lastSeenAt,
            createdAt: createdAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String volumeId,
            required String name,
            required String rootPath,
            Value<String?> note = const Value.absent(),
            Value<int> status = const Value.absent(),
            required DateTime lastSeenAt,
            required DateTime createdAt,
          }) =>
              VolumesCompanion.insert(
            id: id,
            volumeId: volumeId,
            name: name,
            rootPath: rootPath,
            note: note,
            status: status,
            lastSeenAt: lastSeenAt,
            createdAt: createdAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$VolumesTable, VolumeRow>(table),
                    BaseReferences<_$AppDatabase, $VolumesTable, VolumeRow>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$VolumesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $VolumesTable,
    VolumeRow,
    $$VolumesTableFilterComposer,
    $$VolumesTableOrderingComposer,
    $$VolumesTableAnnotationComposer,
    $$VolumesTableCreateCompanionBuilder,
    $$VolumesTableUpdateCompanionBuilder,
    (VolumeRow, BaseReferences<_$AppDatabase, $VolumesTable, VolumeRow>),
    VolumeRow,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$PhotosTableTableManager get photos =>
      $$PhotosTableTableManager(_db, _db.photos);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db, _db.categories);
  $$PhotoCategoryTableTableManager get photoCategory =>
      $$PhotoCategoryTableTableManager(_db, _db.photoCategory);
  $$VolumesTableTableManager get volumes =>
      $$VolumesTableTableManager(_db, _db.volumes);
}
