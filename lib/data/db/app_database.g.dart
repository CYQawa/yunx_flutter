// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $AccountsTable extends Accounts
    with TableInfo<$AccountsTable, AccountRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _platformMeta = const VerificationMeta(
    'platform',
  );
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
    'platform',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nicknameMeta = const VerificationMeta(
    'nickname',
  );
  @override
  late final GeneratedColumn<String> nickname = GeneratedColumn<String>(
    'nickname',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _remarkMeta = const VerificationMeta('remark');
  @override
  late final GeneratedColumn<String> remark = GeneratedColumn<String>(
    'remark',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _isPrimaryMeta = const VerificationMeta(
    'isPrimary',
  );
  @override
  late final GeneratedColumn<bool> isPrimary = GeneratedColumn<bool>(
    'is_primary',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_primary" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _credentialKindMeta = const VerificationMeta(
    'credentialKind',
  );
  @override
  late final GeneratedColumn<String> credentialKind = GeneratedColumn<String>(
    'credential_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _credentialMeta = const VerificationMeta(
    'credential',
  );
  @override
  late final GeneratedColumn<String> credential = GeneratedColumn<String>(
    'credential',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('active'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    platform,
    nickname,
    remark,
    isPrimary,
    credentialKind,
    credential,
    status,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('platform')) {
      context.handle(
        _platformMeta,
        platform.isAcceptableOrUnknown(data['platform']!, _platformMeta),
      );
    } else if (isInserting) {
      context.missing(_platformMeta);
    }
    if (data.containsKey('nickname')) {
      context.handle(
        _nicknameMeta,
        nickname.isAcceptableOrUnknown(data['nickname']!, _nicknameMeta),
      );
    }
    if (data.containsKey('remark')) {
      context.handle(
        _remarkMeta,
        remark.isAcceptableOrUnknown(data['remark']!, _remarkMeta),
      );
    }
    if (data.containsKey('is_primary')) {
      context.handle(
        _isPrimaryMeta,
        isPrimary.isAcceptableOrUnknown(data['is_primary']!, _isPrimaryMeta),
      );
    }
    if (data.containsKey('credential_kind')) {
      context.handle(
        _credentialKindMeta,
        credentialKind.isAcceptableOrUnknown(
          data['credential_kind']!,
          _credentialKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_credentialKindMeta);
    }
    if (data.containsKey('credential')) {
      context.handle(
        _credentialMeta,
        credential.isAcceptableOrUnknown(data['credential']!, _credentialMeta),
      );
    } else if (isInserting) {
      context.missing(_credentialMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AccountRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      platform: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform'],
      )!,
      nickname: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nickname'],
      )!,
      remark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}remark'],
      )!,
      isPrimary: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_primary'],
      )!,
      credentialKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}credential_kind'],
      )!,
      credential: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}credential'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AccountsTable createAlias(String alias) {
    return $AccountsTable(attachedDatabase, alias);
  }
}

class AccountRow extends DataClass implements Insertable<AccountRow> {
  final String id;
  final String platform;
  final String nickname;
  final String remark;
  final bool isPrimary;

  /// cookie | token
  final String credentialKind;

  /// 凭证 JSON
  final String credential;

  /// active | invalid（凭证失效需重新登录）
  final String status;
  final int updatedAt;
  const AccountRow({
    required this.id,
    required this.platform,
    required this.nickname,
    required this.remark,
    required this.isPrimary,
    required this.credentialKind,
    required this.credential,
    required this.status,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['platform'] = Variable<String>(platform);
    map['nickname'] = Variable<String>(nickname);
    map['remark'] = Variable<String>(remark);
    map['is_primary'] = Variable<bool>(isPrimary);
    map['credential_kind'] = Variable<String>(credentialKind);
    map['credential'] = Variable<String>(credential);
    map['status'] = Variable<String>(status);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  AccountsCompanion toCompanion(bool nullToAbsent) {
    return AccountsCompanion(
      id: Value(id),
      platform: Value(platform),
      nickname: Value(nickname),
      remark: Value(remark),
      isPrimary: Value(isPrimary),
      credentialKind: Value(credentialKind),
      credential: Value(credential),
      status: Value(status),
      updatedAt: Value(updatedAt),
    );
  }

  factory AccountRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountRow(
      id: serializer.fromJson<String>(json['id']),
      platform: serializer.fromJson<String>(json['platform']),
      nickname: serializer.fromJson<String>(json['nickname']),
      remark: serializer.fromJson<String>(json['remark']),
      isPrimary: serializer.fromJson<bool>(json['isPrimary']),
      credentialKind: serializer.fromJson<String>(json['credentialKind']),
      credential: serializer.fromJson<String>(json['credential']),
      status: serializer.fromJson<String>(json['status']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'platform': serializer.toJson<String>(platform),
      'nickname': serializer.toJson<String>(nickname),
      'remark': serializer.toJson<String>(remark),
      'isPrimary': serializer.toJson<bool>(isPrimary),
      'credentialKind': serializer.toJson<String>(credentialKind),
      'credential': serializer.toJson<String>(credential),
      'status': serializer.toJson<String>(status),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  AccountRow copyWith({
    String? id,
    String? platform,
    String? nickname,
    String? remark,
    bool? isPrimary,
    String? credentialKind,
    String? credential,
    String? status,
    int? updatedAt,
  }) => AccountRow(
    id: id ?? this.id,
    platform: platform ?? this.platform,
    nickname: nickname ?? this.nickname,
    remark: remark ?? this.remark,
    isPrimary: isPrimary ?? this.isPrimary,
    credentialKind: credentialKind ?? this.credentialKind,
    credential: credential ?? this.credential,
    status: status ?? this.status,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AccountRow copyWithCompanion(AccountsCompanion data) {
    return AccountRow(
      id: data.id.present ? data.id.value : this.id,
      platform: data.platform.present ? data.platform.value : this.platform,
      nickname: data.nickname.present ? data.nickname.value : this.nickname,
      remark: data.remark.present ? data.remark.value : this.remark,
      isPrimary: data.isPrimary.present ? data.isPrimary.value : this.isPrimary,
      credentialKind: data.credentialKind.present
          ? data.credentialKind.value
          : this.credentialKind,
      credential: data.credential.present
          ? data.credential.value
          : this.credential,
      status: data.status.present ? data.status.value : this.status,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountRow(')
          ..write('id: $id, ')
          ..write('platform: $platform, ')
          ..write('nickname: $nickname, ')
          ..write('remark: $remark, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('credentialKind: $credentialKind, ')
          ..write('credential: $credential, ')
          ..write('status: $status, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    platform,
    nickname,
    remark,
    isPrimary,
    credentialKind,
    credential,
    status,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountRow &&
          other.id == this.id &&
          other.platform == this.platform &&
          other.nickname == this.nickname &&
          other.remark == this.remark &&
          other.isPrimary == this.isPrimary &&
          other.credentialKind == this.credentialKind &&
          other.credential == this.credential &&
          other.status == this.status &&
          other.updatedAt == this.updatedAt);
}

class AccountsCompanion extends UpdateCompanion<AccountRow> {
  final Value<String> id;
  final Value<String> platform;
  final Value<String> nickname;
  final Value<String> remark;
  final Value<bool> isPrimary;
  final Value<String> credentialKind;
  final Value<String> credential;
  final Value<String> status;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const AccountsCompanion({
    this.id = const Value.absent(),
    this.platform = const Value.absent(),
    this.nickname = const Value.absent(),
    this.remark = const Value.absent(),
    this.isPrimary = const Value.absent(),
    this.credentialKind = const Value.absent(),
    this.credential = const Value.absent(),
    this.status = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountsCompanion.insert({
    required String id,
    required String platform,
    this.nickname = const Value.absent(),
    this.remark = const Value.absent(),
    this.isPrimary = const Value.absent(),
    required String credentialKind,
    required String credential,
    this.status = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       platform = Value(platform),
       credentialKind = Value(credentialKind),
       credential = Value(credential),
       updatedAt = Value(updatedAt);
  static Insertable<AccountRow> custom({
    Expression<String>? id,
    Expression<String>? platform,
    Expression<String>? nickname,
    Expression<String>? remark,
    Expression<bool>? isPrimary,
    Expression<String>? credentialKind,
    Expression<String>? credential,
    Expression<String>? status,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (platform != null) 'platform': platform,
      if (nickname != null) 'nickname': nickname,
      if (remark != null) 'remark': remark,
      if (isPrimary != null) 'is_primary': isPrimary,
      if (credentialKind != null) 'credential_kind': credentialKind,
      if (credential != null) 'credential': credential,
      if (status != null) 'status': status,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountsCompanion copyWith({
    Value<String>? id,
    Value<String>? platform,
    Value<String>? nickname,
    Value<String>? remark,
    Value<bool>? isPrimary,
    Value<String>? credentialKind,
    Value<String>? credential,
    Value<String>? status,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return AccountsCompanion(
      id: id ?? this.id,
      platform: platform ?? this.platform,
      nickname: nickname ?? this.nickname,
      remark: remark ?? this.remark,
      isPrimary: isPrimary ?? this.isPrimary,
      credentialKind: credentialKind ?? this.credentialKind,
      credential: credential ?? this.credential,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (nickname.present) {
      map['nickname'] = Variable<String>(nickname.value);
    }
    if (remark.present) {
      map['remark'] = Variable<String>(remark.value);
    }
    if (isPrimary.present) {
      map['is_primary'] = Variable<bool>(isPrimary.value);
    }
    if (credentialKind.present) {
      map['credential_kind'] = Variable<String>(credentialKind.value);
    }
    if (credential.present) {
      map['credential'] = Variable<String>(credential.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountsCompanion(')
          ..write('id: $id, ')
          ..write('platform: $platform, ')
          ..write('nickname: $nickname, ')
          ..write('remark: $remark, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('credentialKind: $credentialKind, ')
          ..write('credential: $credential, ')
          ..write('status: $status, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings with TableInfo<$SettingsTable, Setting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<Setting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  Setting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Setting(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class Setting extends DataClass implements Insertable<Setting> {
  final String key;
  final String value;
  const Setting({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory Setting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Setting(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  Setting copyWith({String? key, String? value}) =>
      Setting(key: key ?? this.key, value: value ?? this.value);
  Setting copyWithCompanion(SettingsCompanion data) {
    return Setting(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Setting(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Setting && other.key == this.key && other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<Setting> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<Setting> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MetaEntriesTable extends MetaEntries
    with TableInfo<$MetaEntriesTable, MetaEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetaEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meta_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<MetaEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  MetaEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetaEntry(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $MetaEntriesTable createAlias(String alias) {
    return $MetaEntriesTable(attachedDatabase, alias);
  }
}

class MetaEntry extends DataClass implements Insertable<MetaEntry> {
  final String key;
  final String value;
  const MetaEntry({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  MetaEntriesCompanion toCompanion(bool nullToAbsent) {
    return MetaEntriesCompanion(key: Value(key), value: Value(value));
  }

  factory MetaEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetaEntry(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  MetaEntry copyWith({String? key, String? value}) =>
      MetaEntry(key: key ?? this.key, value: value ?? this.value);
  MetaEntry copyWithCompanion(MetaEntriesCompanion data) {
    return MetaEntry(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetaEntry(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetaEntry &&
          other.key == this.key &&
          other.value == this.value);
}

class MetaEntriesCompanion extends UpdateCompanion<MetaEntry> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const MetaEntriesCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MetaEntriesCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<MetaEntry> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MetaEntriesCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return MetaEntriesCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetaEntriesCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BookmarksTable extends Bookmarks
    with TableInfo<$BookmarksTable, BookmarkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _linkMeta = const VerificationMeta('link');
  @override
  late final GeneratedColumn<String> link = GeneratedColumn<String>(
    'link',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _platformMeta = const VerificationMeta(
    'platform',
  );
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
    'platform',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _pwdMeta = const VerificationMeta('pwd');
  @override
  late final GeneratedColumn<String> pwd = GeneratedColumn<String>(
    'pwd',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('未分类'),
  );
  static const VerificationMeta _homePinnedMeta = const VerificationMeta(
    'homePinned',
  );
  @override
  late final GeneratedColumn<bool> homePinned = GeneratedColumn<bool>(
    'home_pinned',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("home_pinned" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _homeLabelMeta = const VerificationMeta(
    'homeLabel',
  );
  @override
  late final GeneratedColumn<String> homeLabel = GeneratedColumn<String>(
    'home_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createTimeMeta = const VerificationMeta(
    'createTime',
  );
  @override
  late final GeneratedColumn<int> createTime = GeneratedColumn<int>(
    'create_time',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    link,
    title,
    platform,
    pwd,
    category,
    homePinned,
    homeLabel,
    createTime,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmarks';
  @override
  VerificationContext validateIntegrity(
    Insertable<BookmarkRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('link')) {
      context.handle(
        _linkMeta,
        link.isAcceptableOrUnknown(data['link']!, _linkMeta),
      );
    } else if (isInserting) {
      context.missing(_linkMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    }
    if (data.containsKey('platform')) {
      context.handle(
        _platformMeta,
        platform.isAcceptableOrUnknown(data['platform']!, _platformMeta),
      );
    }
    if (data.containsKey('pwd')) {
      context.handle(
        _pwdMeta,
        pwd.isAcceptableOrUnknown(data['pwd']!, _pwdMeta),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('home_pinned')) {
      context.handle(
        _homePinnedMeta,
        homePinned.isAcceptableOrUnknown(data['home_pinned']!, _homePinnedMeta),
      );
    }
    if (data.containsKey('home_label')) {
      context.handle(
        _homeLabelMeta,
        homeLabel.isAcceptableOrUnknown(data['home_label']!, _homeLabelMeta),
      );
    }
    if (data.containsKey('create_time')) {
      context.handle(
        _createTimeMeta,
        createTime.isAcceptableOrUnknown(data['create_time']!, _createTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_createTimeMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookmarkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarkRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      link: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}link'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      platform: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform'],
      )!,
      pwd: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pwd'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      homePinned: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}home_pinned'],
      )!,
      homeLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}home_label'],
      )!,
      createTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}create_time'],
      )!,
    );
  }

  @override
  $BookmarksTable createAlias(String alias) {
    return $BookmarksTable(attachedDatabase, alias);
  }
}

class BookmarkRow extends DataClass implements Insertable<BookmarkRow> {
  final int id;
  final String link;
  final String title;
  final String platform;
  final String pwd;
  final String category;
  final bool homePinned;
  final String homeLabel;
  final int createTime;
  const BookmarkRow({
    required this.id,
    required this.link,
    required this.title,
    required this.platform,
    required this.pwd,
    required this.category,
    required this.homePinned,
    required this.homeLabel,
    required this.createTime,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['link'] = Variable<String>(link);
    map['title'] = Variable<String>(title);
    map['platform'] = Variable<String>(platform);
    map['pwd'] = Variable<String>(pwd);
    map['category'] = Variable<String>(category);
    map['home_pinned'] = Variable<bool>(homePinned);
    map['home_label'] = Variable<String>(homeLabel);
    map['create_time'] = Variable<int>(createTime);
    return map;
  }

  BookmarksCompanion toCompanion(bool nullToAbsent) {
    return BookmarksCompanion(
      id: Value(id),
      link: Value(link),
      title: Value(title),
      platform: Value(platform),
      pwd: Value(pwd),
      category: Value(category),
      homePinned: Value(homePinned),
      homeLabel: Value(homeLabel),
      createTime: Value(createTime),
    );
  }

  factory BookmarkRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarkRow(
      id: serializer.fromJson<int>(json['id']),
      link: serializer.fromJson<String>(json['link']),
      title: serializer.fromJson<String>(json['title']),
      platform: serializer.fromJson<String>(json['platform']),
      pwd: serializer.fromJson<String>(json['pwd']),
      category: serializer.fromJson<String>(json['category']),
      homePinned: serializer.fromJson<bool>(json['homePinned']),
      homeLabel: serializer.fromJson<String>(json['homeLabel']),
      createTime: serializer.fromJson<int>(json['createTime']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'link': serializer.toJson<String>(link),
      'title': serializer.toJson<String>(title),
      'platform': serializer.toJson<String>(platform),
      'pwd': serializer.toJson<String>(pwd),
      'category': serializer.toJson<String>(category),
      'homePinned': serializer.toJson<bool>(homePinned),
      'homeLabel': serializer.toJson<String>(homeLabel),
      'createTime': serializer.toJson<int>(createTime),
    };
  }

  BookmarkRow copyWith({
    int? id,
    String? link,
    String? title,
    String? platform,
    String? pwd,
    String? category,
    bool? homePinned,
    String? homeLabel,
    int? createTime,
  }) => BookmarkRow(
    id: id ?? this.id,
    link: link ?? this.link,
    title: title ?? this.title,
    platform: platform ?? this.platform,
    pwd: pwd ?? this.pwd,
    category: category ?? this.category,
    homePinned: homePinned ?? this.homePinned,
    homeLabel: homeLabel ?? this.homeLabel,
    createTime: createTime ?? this.createTime,
  );
  BookmarkRow copyWithCompanion(BookmarksCompanion data) {
    return BookmarkRow(
      id: data.id.present ? data.id.value : this.id,
      link: data.link.present ? data.link.value : this.link,
      title: data.title.present ? data.title.value : this.title,
      platform: data.platform.present ? data.platform.value : this.platform,
      pwd: data.pwd.present ? data.pwd.value : this.pwd,
      category: data.category.present ? data.category.value : this.category,
      homePinned: data.homePinned.present
          ? data.homePinned.value
          : this.homePinned,
      homeLabel: data.homeLabel.present ? data.homeLabel.value : this.homeLabel,
      createTime: data.createTime.present
          ? data.createTime.value
          : this.createTime,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkRow(')
          ..write('id: $id, ')
          ..write('link: $link, ')
          ..write('title: $title, ')
          ..write('platform: $platform, ')
          ..write('pwd: $pwd, ')
          ..write('category: $category, ')
          ..write('homePinned: $homePinned, ')
          ..write('homeLabel: $homeLabel, ')
          ..write('createTime: $createTime')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    link,
    title,
    platform,
    pwd,
    category,
    homePinned,
    homeLabel,
    createTime,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarkRow &&
          other.id == this.id &&
          other.link == this.link &&
          other.title == this.title &&
          other.platform == this.platform &&
          other.pwd == this.pwd &&
          other.category == this.category &&
          other.homePinned == this.homePinned &&
          other.homeLabel == this.homeLabel &&
          other.createTime == this.createTime);
}

class BookmarksCompanion extends UpdateCompanion<BookmarkRow> {
  final Value<int> id;
  final Value<String> link;
  final Value<String> title;
  final Value<String> platform;
  final Value<String> pwd;
  final Value<String> category;
  final Value<bool> homePinned;
  final Value<String> homeLabel;
  final Value<int> createTime;
  const BookmarksCompanion({
    this.id = const Value.absent(),
    this.link = const Value.absent(),
    this.title = const Value.absent(),
    this.platform = const Value.absent(),
    this.pwd = const Value.absent(),
    this.category = const Value.absent(),
    this.homePinned = const Value.absent(),
    this.homeLabel = const Value.absent(),
    this.createTime = const Value.absent(),
  });
  BookmarksCompanion.insert({
    this.id = const Value.absent(),
    required String link,
    this.title = const Value.absent(),
    this.platform = const Value.absent(),
    this.pwd = const Value.absent(),
    this.category = const Value.absent(),
    this.homePinned = const Value.absent(),
    this.homeLabel = const Value.absent(),
    required int createTime,
  }) : link = Value(link),
       createTime = Value(createTime);
  static Insertable<BookmarkRow> custom({
    Expression<int>? id,
    Expression<String>? link,
    Expression<String>? title,
    Expression<String>? platform,
    Expression<String>? pwd,
    Expression<String>? category,
    Expression<bool>? homePinned,
    Expression<String>? homeLabel,
    Expression<int>? createTime,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (link != null) 'link': link,
      if (title != null) 'title': title,
      if (platform != null) 'platform': platform,
      if (pwd != null) 'pwd': pwd,
      if (category != null) 'category': category,
      if (homePinned != null) 'home_pinned': homePinned,
      if (homeLabel != null) 'home_label': homeLabel,
      if (createTime != null) 'create_time': createTime,
    });
  }

  BookmarksCompanion copyWith({
    Value<int>? id,
    Value<String>? link,
    Value<String>? title,
    Value<String>? platform,
    Value<String>? pwd,
    Value<String>? category,
    Value<bool>? homePinned,
    Value<String>? homeLabel,
    Value<int>? createTime,
  }) {
    return BookmarksCompanion(
      id: id ?? this.id,
      link: link ?? this.link,
      title: title ?? this.title,
      platform: platform ?? this.platform,
      pwd: pwd ?? this.pwd,
      category: category ?? this.category,
      homePinned: homePinned ?? this.homePinned,
      homeLabel: homeLabel ?? this.homeLabel,
      createTime: createTime ?? this.createTime,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (link.present) {
      map['link'] = Variable<String>(link.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (pwd.present) {
      map['pwd'] = Variable<String>(pwd.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (homePinned.present) {
      map['home_pinned'] = Variable<bool>(homePinned.value);
    }
    if (homeLabel.present) {
      map['home_label'] = Variable<String>(homeLabel.value);
    }
    if (createTime.present) {
      map['create_time'] = Variable<int>(createTime.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksCompanion(')
          ..write('id: $id, ')
          ..write('link: $link, ')
          ..write('title: $title, ')
          ..write('platform: $platform, ')
          ..write('pwd: $pwd, ')
          ..write('category: $category, ')
          ..write('homePinned: $homePinned, ')
          ..write('homeLabel: $homeLabel, ')
          ..write('createTime: $createTime')
          ..write(')'))
        .toString();
  }
}

class $DownloadTasksTable extends DownloadTasks
    with TableInfo<$DownloadTasksTable, DownloadTaskRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DownloadTasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _finalUrlMeta = const VerificationMeta(
    'finalUrl',
  );
  @override
  late final GeneratedColumn<String> finalUrl = GeneratedColumn<String>(
    'final_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  @override
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _workDirMeta = const VerificationMeta(
    'workDir',
  );
  @override
  late final GeneratedColumn<String> workDir = GeneratedColumn<String>(
    'work_dir',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _saveUriMeta = const VerificationMeta(
    'saveUri',
  );
  @override
  late final GeneratedColumn<String> saveUri = GeneratedColumn<String>(
    'save_uri',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _totalSizeMeta = const VerificationMeta(
    'totalSize',
  );
  @override
  late final GeneratedColumn<int> totalSize = GeneratedColumn<int>(
    'total_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _downloadedSizeMeta = const VerificationMeta(
    'downloadedSize',
  );
  @override
  late final GeneratedColumn<int> downloadedSize = GeneratedColumn<int>(
    'downloaded_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<int> status = GeneratedColumn<int>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _errorMeta = const VerificationMeta('error');
  @override
  late final GeneratedColumn<String> error = GeneratedColumn<String>(
    'error',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _headersJsonMeta = const VerificationMeta(
    'headersJson',
  );
  @override
  late final GeneratedColumn<String> headersJson = GeneratedColumn<String>(
    'headers_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _platformMeta = const VerificationMeta(
    'platform',
  );
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
    'platform',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cleanupDirFidMeta = const VerificationMeta(
    'cleanupDirFid',
  );
  @override
  late final GeneratedColumn<String> cleanupDirFid = GeneratedColumn<String>(
    'cleanup_dir_fid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chunkCountMeta = const VerificationMeta(
    'chunkCount',
  );
  @override
  late final GeneratedColumn<int> chunkCount = GeneratedColumn<int>(
    'chunk_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createTimeMeta = const VerificationMeta(
    'createTime',
  );
  @override
  late final GeneratedColumn<int> createTime = GeneratedColumn<int>(
    'create_time',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<int> completedAt = GeneratedColumn<int>(
    'completed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _avgSpeedMeta = const VerificationMeta(
    'avgSpeed',
  );
  @override
  late final GeneratedColumn<int> avgSpeed = GeneratedColumn<int>(
    'avg_speed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _etagMeta = const VerificationMeta('etag');
  @override
  late final GeneratedColumn<String> etag = GeneratedColumn<String>(
    'etag',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _lastModifiedMeta = const VerificationMeta(
    'lastModified',
  );
  @override
  late final GeneratedColumn<String> lastModified = GeneratedColumn<String>(
    'last_modified',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _engineMeta = const VerificationMeta('engine');
  @override
  late final GeneratedColumn<String> engine = GeneratedColumn<String>(
    'engine',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('builtin'),
  );
  static const VerificationMeta _engineTaskIdMeta = const VerificationMeta(
    'engineTaskId',
  );
  @override
  late final GeneratedColumn<String> engineTaskId = GeneratedColumn<String>(
    'engine_task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    url,
    finalUrl,
    fileName,
    mimeType,
    workDir,
    saveUri,
    totalSize,
    downloadedSize,
    status,
    error,
    headersJson,
    platform,
    accountId,
    cleanupDirFid,
    chunkCount,
    createTime,
    completedAt,
    avgSpeed,
    etag,
    lastModified,
    engine,
    engineTaskId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'download_tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<DownloadTaskRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('final_url')) {
      context.handle(
        _finalUrlMeta,
        finalUrl.isAcceptableOrUnknown(data['final_url']!, _finalUrlMeta),
      );
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    }
    if (data.containsKey('work_dir')) {
      context.handle(
        _workDirMeta,
        workDir.isAcceptableOrUnknown(data['work_dir']!, _workDirMeta),
      );
    }
    if (data.containsKey('save_uri')) {
      context.handle(
        _saveUriMeta,
        saveUri.isAcceptableOrUnknown(data['save_uri']!, _saveUriMeta),
      );
    }
    if (data.containsKey('total_size')) {
      context.handle(
        _totalSizeMeta,
        totalSize.isAcceptableOrUnknown(data['total_size']!, _totalSizeMeta),
      );
    }
    if (data.containsKey('downloaded_size')) {
      context.handle(
        _downloadedSizeMeta,
        downloadedSize.isAcceptableOrUnknown(
          data['downloaded_size']!,
          _downloadedSizeMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('error')) {
      context.handle(
        _errorMeta,
        error.isAcceptableOrUnknown(data['error']!, _errorMeta),
      );
    }
    if (data.containsKey('headers_json')) {
      context.handle(
        _headersJsonMeta,
        headersJson.isAcceptableOrUnknown(
          data['headers_json']!,
          _headersJsonMeta,
        ),
      );
    }
    if (data.containsKey('platform')) {
      context.handle(
        _platformMeta,
        platform.isAcceptableOrUnknown(data['platform']!, _platformMeta),
      );
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    }
    if (data.containsKey('cleanup_dir_fid')) {
      context.handle(
        _cleanupDirFidMeta,
        cleanupDirFid.isAcceptableOrUnknown(
          data['cleanup_dir_fid']!,
          _cleanupDirFidMeta,
        ),
      );
    }
    if (data.containsKey('chunk_count')) {
      context.handle(
        _chunkCountMeta,
        chunkCount.isAcceptableOrUnknown(data['chunk_count']!, _chunkCountMeta),
      );
    }
    if (data.containsKey('create_time')) {
      context.handle(
        _createTimeMeta,
        createTime.isAcceptableOrUnknown(data['create_time']!, _createTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_createTimeMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('avg_speed')) {
      context.handle(
        _avgSpeedMeta,
        avgSpeed.isAcceptableOrUnknown(data['avg_speed']!, _avgSpeedMeta),
      );
    }
    if (data.containsKey('etag')) {
      context.handle(
        _etagMeta,
        etag.isAcceptableOrUnknown(data['etag']!, _etagMeta),
      );
    }
    if (data.containsKey('last_modified')) {
      context.handle(
        _lastModifiedMeta,
        lastModified.isAcceptableOrUnknown(
          data['last_modified']!,
          _lastModifiedMeta,
        ),
      );
    }
    if (data.containsKey('engine')) {
      context.handle(
        _engineMeta,
        engine.isAcceptableOrUnknown(data['engine']!, _engineMeta),
      );
    }
    if (data.containsKey('engine_task_id')) {
      context.handle(
        _engineTaskIdMeta,
        engineTaskId.isAcceptableOrUnknown(
          data['engine_task_id']!,
          _engineTaskIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DownloadTaskRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DownloadTaskRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      )!,
      finalUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}final_url'],
      )!,
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      )!,
      workDir: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}work_dir'],
      )!,
      saveUri: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}save_uri'],
      )!,
      totalSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_size'],
      )!,
      downloadedSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}downloaded_size'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}status'],
      )!,
      error: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error'],
      )!,
      headersJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}headers_json'],
      )!,
      platform: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      ),
      cleanupDirFid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cleanup_dir_fid'],
      ),
      chunkCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chunk_count'],
      )!,
      createTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}create_time'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_at'],
      )!,
      avgSpeed: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}avg_speed'],
      )!,
      etag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}etag'],
      )!,
      lastModified: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_modified'],
      )!,
      engine: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}engine'],
      )!,
      engineTaskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}engine_task_id'],
      )!,
    );
  }

  @override
  $DownloadTasksTable createAlias(String alias) {
    return $DownloadTasksTable(attachedDatabase, alias);
  }
}

class DownloadTaskRow extends DataClass implements Insertable<DownloadTaskRow> {
  final int id;
  final String url;
  final String finalUrl;
  final String fileName;
  final String mimeType;
  final String workDir;
  final String saveUri;
  final int totalSize;
  final int downloadedSize;
  final int status;
  final String error;
  final String headersJson;
  final String platform;
  final String? accountId;
  final String? cleanupDirFid;
  final int chunkCount;
  final int createTime;
  final int completedAt;
  final int avgSpeed;
  final String etag;
  final String lastModified;
  final String engine;
  final String engineTaskId;
  const DownloadTaskRow({
    required this.id,
    required this.url,
    required this.finalUrl,
    required this.fileName,
    required this.mimeType,
    required this.workDir,
    required this.saveUri,
    required this.totalSize,
    required this.downloadedSize,
    required this.status,
    required this.error,
    required this.headersJson,
    required this.platform,
    this.accountId,
    this.cleanupDirFid,
    required this.chunkCount,
    required this.createTime,
    required this.completedAt,
    required this.avgSpeed,
    required this.etag,
    required this.lastModified,
    required this.engine,
    required this.engineTaskId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['url'] = Variable<String>(url);
    map['final_url'] = Variable<String>(finalUrl);
    map['file_name'] = Variable<String>(fileName);
    map['mime_type'] = Variable<String>(mimeType);
    map['work_dir'] = Variable<String>(workDir);
    map['save_uri'] = Variable<String>(saveUri);
    map['total_size'] = Variable<int>(totalSize);
    map['downloaded_size'] = Variable<int>(downloadedSize);
    map['status'] = Variable<int>(status);
    map['error'] = Variable<String>(error);
    map['headers_json'] = Variable<String>(headersJson);
    map['platform'] = Variable<String>(platform);
    if (!nullToAbsent || accountId != null) {
      map['account_id'] = Variable<String>(accountId);
    }
    if (!nullToAbsent || cleanupDirFid != null) {
      map['cleanup_dir_fid'] = Variable<String>(cleanupDirFid);
    }
    map['chunk_count'] = Variable<int>(chunkCount);
    map['create_time'] = Variable<int>(createTime);
    map['completed_at'] = Variable<int>(completedAt);
    map['avg_speed'] = Variable<int>(avgSpeed);
    map['etag'] = Variable<String>(etag);
    map['last_modified'] = Variable<String>(lastModified);
    map['engine'] = Variable<String>(engine);
    map['engine_task_id'] = Variable<String>(engineTaskId);
    return map;
  }

  DownloadTasksCompanion toCompanion(bool nullToAbsent) {
    return DownloadTasksCompanion(
      id: Value(id),
      url: Value(url),
      finalUrl: Value(finalUrl),
      fileName: Value(fileName),
      mimeType: Value(mimeType),
      workDir: Value(workDir),
      saveUri: Value(saveUri),
      totalSize: Value(totalSize),
      downloadedSize: Value(downloadedSize),
      status: Value(status),
      error: Value(error),
      headersJson: Value(headersJson),
      platform: Value(platform),
      accountId: accountId == null && nullToAbsent
          ? const Value.absent()
          : Value(accountId),
      cleanupDirFid: cleanupDirFid == null && nullToAbsent
          ? const Value.absent()
          : Value(cleanupDirFid),
      chunkCount: Value(chunkCount),
      createTime: Value(createTime),
      completedAt: Value(completedAt),
      avgSpeed: Value(avgSpeed),
      etag: Value(etag),
      lastModified: Value(lastModified),
      engine: Value(engine),
      engineTaskId: Value(engineTaskId),
    );
  }

  factory DownloadTaskRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DownloadTaskRow(
      id: serializer.fromJson<int>(json['id']),
      url: serializer.fromJson<String>(json['url']),
      finalUrl: serializer.fromJson<String>(json['finalUrl']),
      fileName: serializer.fromJson<String>(json['fileName']),
      mimeType: serializer.fromJson<String>(json['mimeType']),
      workDir: serializer.fromJson<String>(json['workDir']),
      saveUri: serializer.fromJson<String>(json['saveUri']),
      totalSize: serializer.fromJson<int>(json['totalSize']),
      downloadedSize: serializer.fromJson<int>(json['downloadedSize']),
      status: serializer.fromJson<int>(json['status']),
      error: serializer.fromJson<String>(json['error']),
      headersJson: serializer.fromJson<String>(json['headersJson']),
      platform: serializer.fromJson<String>(json['platform']),
      accountId: serializer.fromJson<String?>(json['accountId']),
      cleanupDirFid: serializer.fromJson<String?>(json['cleanupDirFid']),
      chunkCount: serializer.fromJson<int>(json['chunkCount']),
      createTime: serializer.fromJson<int>(json['createTime']),
      completedAt: serializer.fromJson<int>(json['completedAt']),
      avgSpeed: serializer.fromJson<int>(json['avgSpeed']),
      etag: serializer.fromJson<String>(json['etag']),
      lastModified: serializer.fromJson<String>(json['lastModified']),
      engine: serializer.fromJson<String>(json['engine']),
      engineTaskId: serializer.fromJson<String>(json['engineTaskId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'url': serializer.toJson<String>(url),
      'finalUrl': serializer.toJson<String>(finalUrl),
      'fileName': serializer.toJson<String>(fileName),
      'mimeType': serializer.toJson<String>(mimeType),
      'workDir': serializer.toJson<String>(workDir),
      'saveUri': serializer.toJson<String>(saveUri),
      'totalSize': serializer.toJson<int>(totalSize),
      'downloadedSize': serializer.toJson<int>(downloadedSize),
      'status': serializer.toJson<int>(status),
      'error': serializer.toJson<String>(error),
      'headersJson': serializer.toJson<String>(headersJson),
      'platform': serializer.toJson<String>(platform),
      'accountId': serializer.toJson<String?>(accountId),
      'cleanupDirFid': serializer.toJson<String?>(cleanupDirFid),
      'chunkCount': serializer.toJson<int>(chunkCount),
      'createTime': serializer.toJson<int>(createTime),
      'completedAt': serializer.toJson<int>(completedAt),
      'avgSpeed': serializer.toJson<int>(avgSpeed),
      'etag': serializer.toJson<String>(etag),
      'lastModified': serializer.toJson<String>(lastModified),
      'engine': serializer.toJson<String>(engine),
      'engineTaskId': serializer.toJson<String>(engineTaskId),
    };
  }

  DownloadTaskRow copyWith({
    int? id,
    String? url,
    String? finalUrl,
    String? fileName,
    String? mimeType,
    String? workDir,
    String? saveUri,
    int? totalSize,
    int? downloadedSize,
    int? status,
    String? error,
    String? headersJson,
    String? platform,
    Value<String?> accountId = const Value.absent(),
    Value<String?> cleanupDirFid = const Value.absent(),
    int? chunkCount,
    int? createTime,
    int? completedAt,
    int? avgSpeed,
    String? etag,
    String? lastModified,
    String? engine,
    String? engineTaskId,
  }) => DownloadTaskRow(
    id: id ?? this.id,
    url: url ?? this.url,
    finalUrl: finalUrl ?? this.finalUrl,
    fileName: fileName ?? this.fileName,
    mimeType: mimeType ?? this.mimeType,
    workDir: workDir ?? this.workDir,
    saveUri: saveUri ?? this.saveUri,
    totalSize: totalSize ?? this.totalSize,
    downloadedSize: downloadedSize ?? this.downloadedSize,
    status: status ?? this.status,
    error: error ?? this.error,
    headersJson: headersJson ?? this.headersJson,
    platform: platform ?? this.platform,
    accountId: accountId.present ? accountId.value : this.accountId,
    cleanupDirFid: cleanupDirFid.present
        ? cleanupDirFid.value
        : this.cleanupDirFid,
    chunkCount: chunkCount ?? this.chunkCount,
    createTime: createTime ?? this.createTime,
    completedAt: completedAt ?? this.completedAt,
    avgSpeed: avgSpeed ?? this.avgSpeed,
    etag: etag ?? this.etag,
    lastModified: lastModified ?? this.lastModified,
    engine: engine ?? this.engine,
    engineTaskId: engineTaskId ?? this.engineTaskId,
  );
  DownloadTaskRow copyWithCompanion(DownloadTasksCompanion data) {
    return DownloadTaskRow(
      id: data.id.present ? data.id.value : this.id,
      url: data.url.present ? data.url.value : this.url,
      finalUrl: data.finalUrl.present ? data.finalUrl.value : this.finalUrl,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      workDir: data.workDir.present ? data.workDir.value : this.workDir,
      saveUri: data.saveUri.present ? data.saveUri.value : this.saveUri,
      totalSize: data.totalSize.present ? data.totalSize.value : this.totalSize,
      downloadedSize: data.downloadedSize.present
          ? data.downloadedSize.value
          : this.downloadedSize,
      status: data.status.present ? data.status.value : this.status,
      error: data.error.present ? data.error.value : this.error,
      headersJson: data.headersJson.present
          ? data.headersJson.value
          : this.headersJson,
      platform: data.platform.present ? data.platform.value : this.platform,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      cleanupDirFid: data.cleanupDirFid.present
          ? data.cleanupDirFid.value
          : this.cleanupDirFid,
      chunkCount: data.chunkCount.present
          ? data.chunkCount.value
          : this.chunkCount,
      createTime: data.createTime.present
          ? data.createTime.value
          : this.createTime,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      avgSpeed: data.avgSpeed.present ? data.avgSpeed.value : this.avgSpeed,
      etag: data.etag.present ? data.etag.value : this.etag,
      lastModified: data.lastModified.present
          ? data.lastModified.value
          : this.lastModified,
      engine: data.engine.present ? data.engine.value : this.engine,
      engineTaskId: data.engineTaskId.present
          ? data.engineTaskId.value
          : this.engineTaskId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DownloadTaskRow(')
          ..write('id: $id, ')
          ..write('url: $url, ')
          ..write('finalUrl: $finalUrl, ')
          ..write('fileName: $fileName, ')
          ..write('mimeType: $mimeType, ')
          ..write('workDir: $workDir, ')
          ..write('saveUri: $saveUri, ')
          ..write('totalSize: $totalSize, ')
          ..write('downloadedSize: $downloadedSize, ')
          ..write('status: $status, ')
          ..write('error: $error, ')
          ..write('headersJson: $headersJson, ')
          ..write('platform: $platform, ')
          ..write('accountId: $accountId, ')
          ..write('cleanupDirFid: $cleanupDirFid, ')
          ..write('chunkCount: $chunkCount, ')
          ..write('createTime: $createTime, ')
          ..write('completedAt: $completedAt, ')
          ..write('avgSpeed: $avgSpeed, ')
          ..write('etag: $etag, ')
          ..write('lastModified: $lastModified, ')
          ..write('engine: $engine, ')
          ..write('engineTaskId: $engineTaskId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    url,
    finalUrl,
    fileName,
    mimeType,
    workDir,
    saveUri,
    totalSize,
    downloadedSize,
    status,
    error,
    headersJson,
    platform,
    accountId,
    cleanupDirFid,
    chunkCount,
    createTime,
    completedAt,
    avgSpeed,
    etag,
    lastModified,
    engine,
    engineTaskId,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DownloadTaskRow &&
          other.id == this.id &&
          other.url == this.url &&
          other.finalUrl == this.finalUrl &&
          other.fileName == this.fileName &&
          other.mimeType == this.mimeType &&
          other.workDir == this.workDir &&
          other.saveUri == this.saveUri &&
          other.totalSize == this.totalSize &&
          other.downloadedSize == this.downloadedSize &&
          other.status == this.status &&
          other.error == this.error &&
          other.headersJson == this.headersJson &&
          other.platform == this.platform &&
          other.accountId == this.accountId &&
          other.cleanupDirFid == this.cleanupDirFid &&
          other.chunkCount == this.chunkCount &&
          other.createTime == this.createTime &&
          other.completedAt == this.completedAt &&
          other.avgSpeed == this.avgSpeed &&
          other.etag == this.etag &&
          other.lastModified == this.lastModified &&
          other.engine == this.engine &&
          other.engineTaskId == this.engineTaskId);
}

class DownloadTasksCompanion extends UpdateCompanion<DownloadTaskRow> {
  final Value<int> id;
  final Value<String> url;
  final Value<String> finalUrl;
  final Value<String> fileName;
  final Value<String> mimeType;
  final Value<String> workDir;
  final Value<String> saveUri;
  final Value<int> totalSize;
  final Value<int> downloadedSize;
  final Value<int> status;
  final Value<String> error;
  final Value<String> headersJson;
  final Value<String> platform;
  final Value<String?> accountId;
  final Value<String?> cleanupDirFid;
  final Value<int> chunkCount;
  final Value<int> createTime;
  final Value<int> completedAt;
  final Value<int> avgSpeed;
  final Value<String> etag;
  final Value<String> lastModified;
  final Value<String> engine;
  final Value<String> engineTaskId;
  const DownloadTasksCompanion({
    this.id = const Value.absent(),
    this.url = const Value.absent(),
    this.finalUrl = const Value.absent(),
    this.fileName = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.workDir = const Value.absent(),
    this.saveUri = const Value.absent(),
    this.totalSize = const Value.absent(),
    this.downloadedSize = const Value.absent(),
    this.status = const Value.absent(),
    this.error = const Value.absent(),
    this.headersJson = const Value.absent(),
    this.platform = const Value.absent(),
    this.accountId = const Value.absent(),
    this.cleanupDirFid = const Value.absent(),
    this.chunkCount = const Value.absent(),
    this.createTime = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.avgSpeed = const Value.absent(),
    this.etag = const Value.absent(),
    this.lastModified = const Value.absent(),
    this.engine = const Value.absent(),
    this.engineTaskId = const Value.absent(),
  });
  DownloadTasksCompanion.insert({
    this.id = const Value.absent(),
    required String url,
    this.finalUrl = const Value.absent(),
    required String fileName,
    this.mimeType = const Value.absent(),
    this.workDir = const Value.absent(),
    this.saveUri = const Value.absent(),
    this.totalSize = const Value.absent(),
    this.downloadedSize = const Value.absent(),
    this.status = const Value.absent(),
    this.error = const Value.absent(),
    this.headersJson = const Value.absent(),
    this.platform = const Value.absent(),
    this.accountId = const Value.absent(),
    this.cleanupDirFid = const Value.absent(),
    this.chunkCount = const Value.absent(),
    required int createTime,
    this.completedAt = const Value.absent(),
    this.avgSpeed = const Value.absent(),
    this.etag = const Value.absent(),
    this.lastModified = const Value.absent(),
    this.engine = const Value.absent(),
    this.engineTaskId = const Value.absent(),
  }) : url = Value(url),
       fileName = Value(fileName),
       createTime = Value(createTime);
  static Insertable<DownloadTaskRow> custom({
    Expression<int>? id,
    Expression<String>? url,
    Expression<String>? finalUrl,
    Expression<String>? fileName,
    Expression<String>? mimeType,
    Expression<String>? workDir,
    Expression<String>? saveUri,
    Expression<int>? totalSize,
    Expression<int>? downloadedSize,
    Expression<int>? status,
    Expression<String>? error,
    Expression<String>? headersJson,
    Expression<String>? platform,
    Expression<String>? accountId,
    Expression<String>? cleanupDirFid,
    Expression<int>? chunkCount,
    Expression<int>? createTime,
    Expression<int>? completedAt,
    Expression<int>? avgSpeed,
    Expression<String>? etag,
    Expression<String>? lastModified,
    Expression<String>? engine,
    Expression<String>? engineTaskId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (url != null) 'url': url,
      if (finalUrl != null) 'final_url': finalUrl,
      if (fileName != null) 'file_name': fileName,
      if (mimeType != null) 'mime_type': mimeType,
      if (workDir != null) 'work_dir': workDir,
      if (saveUri != null) 'save_uri': saveUri,
      if (totalSize != null) 'total_size': totalSize,
      if (downloadedSize != null) 'downloaded_size': downloadedSize,
      if (status != null) 'status': status,
      if (error != null) 'error': error,
      if (headersJson != null) 'headers_json': headersJson,
      if (platform != null) 'platform': platform,
      if (accountId != null) 'account_id': accountId,
      if (cleanupDirFid != null) 'cleanup_dir_fid': cleanupDirFid,
      if (chunkCount != null) 'chunk_count': chunkCount,
      if (createTime != null) 'create_time': createTime,
      if (completedAt != null) 'completed_at': completedAt,
      if (avgSpeed != null) 'avg_speed': avgSpeed,
      if (etag != null) 'etag': etag,
      if (lastModified != null) 'last_modified': lastModified,
      if (engine != null) 'engine': engine,
      if (engineTaskId != null) 'engine_task_id': engineTaskId,
    });
  }

  DownloadTasksCompanion copyWith({
    Value<int>? id,
    Value<String>? url,
    Value<String>? finalUrl,
    Value<String>? fileName,
    Value<String>? mimeType,
    Value<String>? workDir,
    Value<String>? saveUri,
    Value<int>? totalSize,
    Value<int>? downloadedSize,
    Value<int>? status,
    Value<String>? error,
    Value<String>? headersJson,
    Value<String>? platform,
    Value<String?>? accountId,
    Value<String?>? cleanupDirFid,
    Value<int>? chunkCount,
    Value<int>? createTime,
    Value<int>? completedAt,
    Value<int>? avgSpeed,
    Value<String>? etag,
    Value<String>? lastModified,
    Value<String>? engine,
    Value<String>? engineTaskId,
  }) {
    return DownloadTasksCompanion(
      id: id ?? this.id,
      url: url ?? this.url,
      finalUrl: finalUrl ?? this.finalUrl,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      workDir: workDir ?? this.workDir,
      saveUri: saveUri ?? this.saveUri,
      totalSize: totalSize ?? this.totalSize,
      downloadedSize: downloadedSize ?? this.downloadedSize,
      status: status ?? this.status,
      error: error ?? this.error,
      headersJson: headersJson ?? this.headersJson,
      platform: platform ?? this.platform,
      accountId: accountId ?? this.accountId,
      cleanupDirFid: cleanupDirFid ?? this.cleanupDirFid,
      chunkCount: chunkCount ?? this.chunkCount,
      createTime: createTime ?? this.createTime,
      completedAt: completedAt ?? this.completedAt,
      avgSpeed: avgSpeed ?? this.avgSpeed,
      etag: etag ?? this.etag,
      lastModified: lastModified ?? this.lastModified,
      engine: engine ?? this.engine,
      engineTaskId: engineTaskId ?? this.engineTaskId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (finalUrl.present) {
      map['final_url'] = Variable<String>(finalUrl.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (workDir.present) {
      map['work_dir'] = Variable<String>(workDir.value);
    }
    if (saveUri.present) {
      map['save_uri'] = Variable<String>(saveUri.value);
    }
    if (totalSize.present) {
      map['total_size'] = Variable<int>(totalSize.value);
    }
    if (downloadedSize.present) {
      map['downloaded_size'] = Variable<int>(downloadedSize.value);
    }
    if (status.present) {
      map['status'] = Variable<int>(status.value);
    }
    if (error.present) {
      map['error'] = Variable<String>(error.value);
    }
    if (headersJson.present) {
      map['headers_json'] = Variable<String>(headersJson.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (cleanupDirFid.present) {
      map['cleanup_dir_fid'] = Variable<String>(cleanupDirFid.value);
    }
    if (chunkCount.present) {
      map['chunk_count'] = Variable<int>(chunkCount.value);
    }
    if (createTime.present) {
      map['create_time'] = Variable<int>(createTime.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(completedAt.value);
    }
    if (avgSpeed.present) {
      map['avg_speed'] = Variable<int>(avgSpeed.value);
    }
    if (etag.present) {
      map['etag'] = Variable<String>(etag.value);
    }
    if (lastModified.present) {
      map['last_modified'] = Variable<String>(lastModified.value);
    }
    if (engine.present) {
      map['engine'] = Variable<String>(engine.value);
    }
    if (engineTaskId.present) {
      map['engine_task_id'] = Variable<String>(engineTaskId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DownloadTasksCompanion(')
          ..write('id: $id, ')
          ..write('url: $url, ')
          ..write('finalUrl: $finalUrl, ')
          ..write('fileName: $fileName, ')
          ..write('mimeType: $mimeType, ')
          ..write('workDir: $workDir, ')
          ..write('saveUri: $saveUri, ')
          ..write('totalSize: $totalSize, ')
          ..write('downloadedSize: $downloadedSize, ')
          ..write('status: $status, ')
          ..write('error: $error, ')
          ..write('headersJson: $headersJson, ')
          ..write('platform: $platform, ')
          ..write('accountId: $accountId, ')
          ..write('cleanupDirFid: $cleanupDirFid, ')
          ..write('chunkCount: $chunkCount, ')
          ..write('createTime: $createTime, ')
          ..write('completedAt: $completedAt, ')
          ..write('avgSpeed: $avgSpeed, ')
          ..write('etag: $etag, ')
          ..write('lastModified: $lastModified, ')
          ..write('engine: $engine, ')
          ..write('engineTaskId: $engineTaskId')
          ..write(')'))
        .toString();
  }
}

class $ParseHistoryEntriesTable extends ParseHistoryEntries
    with TableInfo<$ParseHistoryEntriesTable, ParseHistoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParseHistoryEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _identityMeta = const VerificationMeta(
    'identity',
  );
  @override
  late final GeneratedColumn<String> identity = GeneratedColumn<String>(
    'identity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _platformIdMeta = const VerificationMeta(
    'platformId',
  );
  @override
  late final GeneratedColumn<String> platformId = GeneratedColumn<String>(
    'platform_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _platformNameMeta = const VerificationMeta(
    'platformName',
  );
  @override
  late final GeneratedColumn<String> platformName = GeneratedColumn<String>(
    'platform_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _linkMeta = const VerificationMeta('link');
  @override
  late final GeneratedColumn<String> link = GeneratedColumn<String>(
    'link',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pwdMeta = const VerificationMeta('pwd');
  @override
  late final GeneratedColumn<String> pwd = GeneratedColumn<String>(
    'pwd',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _coverMeta = const VerificationMeta('cover');
  @override
  late final GeneratedColumn<String> cover = GeneratedColumn<String>(
    'cover',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _detailMeta = const VerificationMeta('detail');
  @override
  late final GeneratedColumn<String> detail = GeneratedColumn<String>(
    'detail',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createTimeMeta = const VerificationMeta(
    'createTime',
  );
  @override
  late final GeneratedColumn<int> createTime = GeneratedColumn<int>(
    'create_time',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    identity,
    kind,
    platformId,
    platformName,
    title,
    link,
    pwd,
    author,
    cover,
    detail,
    createTime,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'parse_history_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<ParseHistoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('identity')) {
      context.handle(
        _identityMeta,
        identity.isAcceptableOrUnknown(data['identity']!, _identityMeta),
      );
    } else if (isInserting) {
      context.missing(_identityMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('platform_id')) {
      context.handle(
        _platformIdMeta,
        platformId.isAcceptableOrUnknown(data['platform_id']!, _platformIdMeta),
      );
    }
    if (data.containsKey('platform_name')) {
      context.handle(
        _platformNameMeta,
        platformName.isAcceptableOrUnknown(
          data['platform_name']!,
          _platformNameMeta,
        ),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    }
    if (data.containsKey('link')) {
      context.handle(
        _linkMeta,
        link.isAcceptableOrUnknown(data['link']!, _linkMeta),
      );
    } else if (isInserting) {
      context.missing(_linkMeta);
    }
    if (data.containsKey('pwd')) {
      context.handle(
        _pwdMeta,
        pwd.isAcceptableOrUnknown(data['pwd']!, _pwdMeta),
      );
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('cover')) {
      context.handle(
        _coverMeta,
        cover.isAcceptableOrUnknown(data['cover']!, _coverMeta),
      );
    }
    if (data.containsKey('detail')) {
      context.handle(
        _detailMeta,
        detail.isAcceptableOrUnknown(data['detail']!, _detailMeta),
      );
    }
    if (data.containsKey('create_time')) {
      context.handle(
        _createTimeMeta,
        createTime.isAcceptableOrUnknown(data['create_time']!, _createTimeMeta),
      );
    } else if (isInserting) {
      context.missing(_createTimeMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ParseHistoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ParseHistoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      identity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}identity'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      platformId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform_id'],
      )!,
      platformName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}platform_name'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      link: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}link'],
      )!,
      pwd: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pwd'],
      )!,
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      )!,
      cover: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover'],
      )!,
      detail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detail'],
      )!,
      createTime: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}create_time'],
      )!,
    );
  }

  @override
  $ParseHistoryEntriesTable createAlias(String alias) {
    return $ParseHistoryEntriesTable(attachedDatabase, alias);
  }
}

class ParseHistoryRow extends DataClass implements Insertable<ParseHistoryRow> {
  final int id;
  final String identity;

  /// video | share
  final String kind;
  final String platformId;
  final String platformName;
  final String title;
  final String link;
  final String pwd;
  final String author;
  final String cover;
  final String detail;
  final int createTime;
  const ParseHistoryRow({
    required this.id,
    required this.identity,
    required this.kind,
    required this.platformId,
    required this.platformName,
    required this.title,
    required this.link,
    required this.pwd,
    required this.author,
    required this.cover,
    required this.detail,
    required this.createTime,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['identity'] = Variable<String>(identity);
    map['kind'] = Variable<String>(kind);
    map['platform_id'] = Variable<String>(platformId);
    map['platform_name'] = Variable<String>(platformName);
    map['title'] = Variable<String>(title);
    map['link'] = Variable<String>(link);
    map['pwd'] = Variable<String>(pwd);
    map['author'] = Variable<String>(author);
    map['cover'] = Variable<String>(cover);
    map['detail'] = Variable<String>(detail);
    map['create_time'] = Variable<int>(createTime);
    return map;
  }

  ParseHistoryEntriesCompanion toCompanion(bool nullToAbsent) {
    return ParseHistoryEntriesCompanion(
      id: Value(id),
      identity: Value(identity),
      kind: Value(kind),
      platformId: Value(platformId),
      platformName: Value(platformName),
      title: Value(title),
      link: Value(link),
      pwd: Value(pwd),
      author: Value(author),
      cover: Value(cover),
      detail: Value(detail),
      createTime: Value(createTime),
    );
  }

  factory ParseHistoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ParseHistoryRow(
      id: serializer.fromJson<int>(json['id']),
      identity: serializer.fromJson<String>(json['identity']),
      kind: serializer.fromJson<String>(json['kind']),
      platformId: serializer.fromJson<String>(json['platformId']),
      platformName: serializer.fromJson<String>(json['platformName']),
      title: serializer.fromJson<String>(json['title']),
      link: serializer.fromJson<String>(json['link']),
      pwd: serializer.fromJson<String>(json['pwd']),
      author: serializer.fromJson<String>(json['author']),
      cover: serializer.fromJson<String>(json['cover']),
      detail: serializer.fromJson<String>(json['detail']),
      createTime: serializer.fromJson<int>(json['createTime']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'identity': serializer.toJson<String>(identity),
      'kind': serializer.toJson<String>(kind),
      'platformId': serializer.toJson<String>(platformId),
      'platformName': serializer.toJson<String>(platformName),
      'title': serializer.toJson<String>(title),
      'link': serializer.toJson<String>(link),
      'pwd': serializer.toJson<String>(pwd),
      'author': serializer.toJson<String>(author),
      'cover': serializer.toJson<String>(cover),
      'detail': serializer.toJson<String>(detail),
      'createTime': serializer.toJson<int>(createTime),
    };
  }

  ParseHistoryRow copyWith({
    int? id,
    String? identity,
    String? kind,
    String? platformId,
    String? platformName,
    String? title,
    String? link,
    String? pwd,
    String? author,
    String? cover,
    String? detail,
    int? createTime,
  }) => ParseHistoryRow(
    id: id ?? this.id,
    identity: identity ?? this.identity,
    kind: kind ?? this.kind,
    platformId: platformId ?? this.platformId,
    platformName: platformName ?? this.platformName,
    title: title ?? this.title,
    link: link ?? this.link,
    pwd: pwd ?? this.pwd,
    author: author ?? this.author,
    cover: cover ?? this.cover,
    detail: detail ?? this.detail,
    createTime: createTime ?? this.createTime,
  );
  ParseHistoryRow copyWithCompanion(ParseHistoryEntriesCompanion data) {
    return ParseHistoryRow(
      id: data.id.present ? data.id.value : this.id,
      identity: data.identity.present ? data.identity.value : this.identity,
      kind: data.kind.present ? data.kind.value : this.kind,
      platformId: data.platformId.present
          ? data.platformId.value
          : this.platformId,
      platformName: data.platformName.present
          ? data.platformName.value
          : this.platformName,
      title: data.title.present ? data.title.value : this.title,
      link: data.link.present ? data.link.value : this.link,
      pwd: data.pwd.present ? data.pwd.value : this.pwd,
      author: data.author.present ? data.author.value : this.author,
      cover: data.cover.present ? data.cover.value : this.cover,
      detail: data.detail.present ? data.detail.value : this.detail,
      createTime: data.createTime.present
          ? data.createTime.value
          : this.createTime,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ParseHistoryRow(')
          ..write('id: $id, ')
          ..write('identity: $identity, ')
          ..write('kind: $kind, ')
          ..write('platformId: $platformId, ')
          ..write('platformName: $platformName, ')
          ..write('title: $title, ')
          ..write('link: $link, ')
          ..write('pwd: $pwd, ')
          ..write('author: $author, ')
          ..write('cover: $cover, ')
          ..write('detail: $detail, ')
          ..write('createTime: $createTime')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    identity,
    kind,
    platformId,
    platformName,
    title,
    link,
    pwd,
    author,
    cover,
    detail,
    createTime,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParseHistoryRow &&
          other.id == this.id &&
          other.identity == this.identity &&
          other.kind == this.kind &&
          other.platformId == this.platformId &&
          other.platformName == this.platformName &&
          other.title == this.title &&
          other.link == this.link &&
          other.pwd == this.pwd &&
          other.author == this.author &&
          other.cover == this.cover &&
          other.detail == this.detail &&
          other.createTime == this.createTime);
}

class ParseHistoryEntriesCompanion extends UpdateCompanion<ParseHistoryRow> {
  final Value<int> id;
  final Value<String> identity;
  final Value<String> kind;
  final Value<String> platformId;
  final Value<String> platformName;
  final Value<String> title;
  final Value<String> link;
  final Value<String> pwd;
  final Value<String> author;
  final Value<String> cover;
  final Value<String> detail;
  final Value<int> createTime;
  const ParseHistoryEntriesCompanion({
    this.id = const Value.absent(),
    this.identity = const Value.absent(),
    this.kind = const Value.absent(),
    this.platformId = const Value.absent(),
    this.platformName = const Value.absent(),
    this.title = const Value.absent(),
    this.link = const Value.absent(),
    this.pwd = const Value.absent(),
    this.author = const Value.absent(),
    this.cover = const Value.absent(),
    this.detail = const Value.absent(),
    this.createTime = const Value.absent(),
  });
  ParseHistoryEntriesCompanion.insert({
    this.id = const Value.absent(),
    required String identity,
    required String kind,
    this.platformId = const Value.absent(),
    this.platformName = const Value.absent(),
    this.title = const Value.absent(),
    required String link,
    this.pwd = const Value.absent(),
    this.author = const Value.absent(),
    this.cover = const Value.absent(),
    this.detail = const Value.absent(),
    required int createTime,
  }) : identity = Value(identity),
       kind = Value(kind),
       link = Value(link),
       createTime = Value(createTime);
  static Insertable<ParseHistoryRow> custom({
    Expression<int>? id,
    Expression<String>? identity,
    Expression<String>? kind,
    Expression<String>? platformId,
    Expression<String>? platformName,
    Expression<String>? title,
    Expression<String>? link,
    Expression<String>? pwd,
    Expression<String>? author,
    Expression<String>? cover,
    Expression<String>? detail,
    Expression<int>? createTime,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (identity != null) 'identity': identity,
      if (kind != null) 'kind': kind,
      if (platformId != null) 'platform_id': platformId,
      if (platformName != null) 'platform_name': platformName,
      if (title != null) 'title': title,
      if (link != null) 'link': link,
      if (pwd != null) 'pwd': pwd,
      if (author != null) 'author': author,
      if (cover != null) 'cover': cover,
      if (detail != null) 'detail': detail,
      if (createTime != null) 'create_time': createTime,
    });
  }

  ParseHistoryEntriesCompanion copyWith({
    Value<int>? id,
    Value<String>? identity,
    Value<String>? kind,
    Value<String>? platformId,
    Value<String>? platformName,
    Value<String>? title,
    Value<String>? link,
    Value<String>? pwd,
    Value<String>? author,
    Value<String>? cover,
    Value<String>? detail,
    Value<int>? createTime,
  }) {
    return ParseHistoryEntriesCompanion(
      id: id ?? this.id,
      identity: identity ?? this.identity,
      kind: kind ?? this.kind,
      platformId: platformId ?? this.platformId,
      platformName: platformName ?? this.platformName,
      title: title ?? this.title,
      link: link ?? this.link,
      pwd: pwd ?? this.pwd,
      author: author ?? this.author,
      cover: cover ?? this.cover,
      detail: detail ?? this.detail,
      createTime: createTime ?? this.createTime,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (identity.present) {
      map['identity'] = Variable<String>(identity.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (platformId.present) {
      map['platform_id'] = Variable<String>(platformId.value);
    }
    if (platformName.present) {
      map['platform_name'] = Variable<String>(platformName.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (link.present) {
      map['link'] = Variable<String>(link.value);
    }
    if (pwd.present) {
      map['pwd'] = Variable<String>(pwd.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (cover.present) {
      map['cover'] = Variable<String>(cover.value);
    }
    if (detail.present) {
      map['detail'] = Variable<String>(detail.value);
    }
    if (createTime.present) {
      map['create_time'] = Variable<int>(createTime.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParseHistoryEntriesCompanion(')
          ..write('id: $id, ')
          ..write('identity: $identity, ')
          ..write('kind: $kind, ')
          ..write('platformId: $platformId, ')
          ..write('platformName: $platformName, ')
          ..write('title: $title, ')
          ..write('link: $link, ')
          ..write('pwd: $pwd, ')
          ..write('author: $author, ')
          ..write('cover: $cover, ')
          ..write('detail: $detail, ')
          ..write('createTime: $createTime')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $AccountsTable accounts = $AccountsTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final $MetaEntriesTable metaEntries = $MetaEntriesTable(this);
  late final $BookmarksTable bookmarks = $BookmarksTable(this);
  late final $DownloadTasksTable downloadTasks = $DownloadTasksTable(this);
  late final $ParseHistoryEntriesTable parseHistoryEntries =
      $ParseHistoryEntriesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    accounts,
    settings,
    metaEntries,
    bookmarks,
    downloadTasks,
    parseHistoryEntries,
  ];
}

typedef $$AccountsTableCreateCompanionBuilder = AccountsCompanion Function({
  required String id,
  required String platform,
  Value<String> nickname,
  Value<String> remark,
  Value<bool> isPrimary,
  required String credentialKind,
  required String credential,
  Value<String> status,
  required int updatedAt,
  Value<int> rowid,
});
typedef $$AccountsTableUpdateCompanionBuilder = AccountsCompanion Function({
  Value<String> id,
  Value<String> platform,
  Value<String> nickname,
  Value<String> remark,
  Value<bool> isPrimary,
  Value<String> credentialKind,
  Value<String> credential,
  Value<String> status,
  Value<int> updatedAt,
  Value<int> rowid,
});

class $$AccountsTableFilterComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get remark => $composableBuilder(
    column: $table.remark,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get credentialKind => $composableBuilder(
    column: $table.credentialKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get credential => $composableBuilder(
    column: $table.credential,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AccountsTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get remark => $composableBuilder(
    column: $table.remark,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get credentialKind => $composableBuilder(
    column: $table.credentialKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get credential => $composableBuilder(
    column: $table.credential,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AccountsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get platform =>
      $composableBuilder(column: $table.platform, builder: (column) => column);

  GeneratedColumn<String> get nickname =>
      $composableBuilder(column: $table.nickname, builder: (column) => column);

  GeneratedColumn<String> get remark =>
      $composableBuilder(column: $table.remark, builder: (column) => column);

  GeneratedColumn<bool> get isPrimary =>
      $composableBuilder(column: $table.isPrimary, builder: (column) => column);

  GeneratedColumn<String> get credentialKind => $composableBuilder(
    column: $table.credentialKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get credential => $composableBuilder(
    column: $table.credential,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AccountsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountsTable,
          AccountRow,
          $$AccountsTableFilterComposer,
          $$AccountsTableOrderingComposer,
          $$AccountsTableAnnotationComposer,
          $$AccountsTableCreateCompanionBuilder,
          $$AccountsTableUpdateCompanionBuilder,
          (
            AccountRow,
            BaseReferences<_$AppDatabase, $AccountsTable, AccountRow>,
          ),
          AccountRow,
          PrefetchHooks Function()
        > {
  $$AccountsTableTableManager(_$AppDatabase db, $AccountsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<String> nickname = const Value.absent(),
                Value<String> remark = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                Value<String> credentialKind = const Value.absent(),
                Value<String> credential = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountsCompanion(
                id: id,
                platform: platform,
                nickname: nickname,
                remark: remark,
                isPrimary: isPrimary,
                credentialKind: credentialKind,
                credential: credential,
                status: status,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String platform,
                Value<String> nickname = const Value.absent(),
                Value<String> remark = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                required String credentialKind,
                required String credential,
                Value<String> status = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AccountsCompanion.insert(
                id: id,
                platform: platform,
                nickname: nickname,
                remark: remark,
                isPrimary: isPrimary,
                credentialKind: credentialKind,
                credential: credential,
                status: status,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountsTable, AccountRow>(table),
                  BaseReferences<_$AppDatabase, $AccountsTable, AccountRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountsTable,
      AccountRow,
      $$AccountsTableFilterComposer,
      $$AccountsTableOrderingComposer,
      $$AccountsTableAnnotationComposer,
      $$AccountsTableCreateCompanionBuilder,
      $$AccountsTableUpdateCompanionBuilder,
      (AccountRow, BaseReferences<_$AppDatabase, $AccountsTable, AccountRow>),
      AccountRow,
      PrefetchHooks Function()
    >;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SettingsTable,
          Setting,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (Setting, BaseReferences<_$AppDatabase, $SettingsTable, Setting>),
          Setting,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$AppDatabase db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingsTable, Setting>(table),
                  BaseReferences<_$AppDatabase, $SettingsTable, Setting>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SettingsTable,
      Setting,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (Setting, BaseReferences<_$AppDatabase, $SettingsTable, Setting>),
      Setting,
      PrefetchHooks Function()
    >;
typedef $$MetaEntriesTableCreateCompanionBuilder =
    MetaEntriesCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$MetaEntriesTableUpdateCompanionBuilder =
    MetaEntriesCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$MetaEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $MetaEntriesTable> {
  $$MetaEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MetaEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $MetaEntriesTable> {
  $$MetaEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MetaEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MetaEntriesTable> {
  $$MetaEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$MetaEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MetaEntriesTable,
          MetaEntry,
          $$MetaEntriesTableFilterComposer,
          $$MetaEntriesTableOrderingComposer,
          $$MetaEntriesTableAnnotationComposer,
          $$MetaEntriesTableCreateCompanionBuilder,
          $$MetaEntriesTableUpdateCompanionBuilder,
          (
            MetaEntry,
            BaseReferences<_$AppDatabase, $MetaEntriesTable, MetaEntry>,
          ),
          MetaEntry,
          PrefetchHooks Function()
        > {
  $$MetaEntriesTableTableManager(_$AppDatabase db, $MetaEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MetaEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MetaEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetaEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => MetaEntriesCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => MetaEntriesCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MetaEntriesTable, MetaEntry>(table),
                  BaseReferences<_$AppDatabase, $MetaEntriesTable, MetaEntry>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MetaEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MetaEntriesTable,
      MetaEntry,
      $$MetaEntriesTableFilterComposer,
      $$MetaEntriesTableOrderingComposer,
      $$MetaEntriesTableAnnotationComposer,
      $$MetaEntriesTableCreateCompanionBuilder,
      $$MetaEntriesTableUpdateCompanionBuilder,
      (MetaEntry, BaseReferences<_$AppDatabase, $MetaEntriesTable, MetaEntry>),
      MetaEntry,
      PrefetchHooks Function()
    >;
typedef $$BookmarksTableCreateCompanionBuilder = BookmarksCompanion Function({
  Value<int> id,
  required String link,
  Value<String> title,
  Value<String> platform,
  Value<String> pwd,
  Value<String> category,
  Value<bool> homePinned,
  Value<String> homeLabel,
  required int createTime,
});
typedef $$BookmarksTableUpdateCompanionBuilder = BookmarksCompanion Function({
  Value<int> id,
  Value<String> link,
  Value<String> title,
  Value<String> platform,
  Value<String> pwd,
  Value<String> category,
  Value<bool> homePinned,
  Value<String> homeLabel,
  Value<int> createTime,
});

class $$BookmarksTableFilterComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get link => $composableBuilder(
    column: $table.link,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pwd => $composableBuilder(
    column: $table.pwd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get homePinned => $composableBuilder(
    column: $table.homePinned,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get homeLabel => $composableBuilder(
    column: $table.homeLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => ColumnFilters(column),
  );
}

class $$BookmarksTableOrderingComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get link => $composableBuilder(
    column: $table.link,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pwd => $composableBuilder(
    column: $table.pwd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get homePinned => $composableBuilder(
    column: $table.homePinned,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get homeLabel => $composableBuilder(
    column: $table.homeLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BookmarksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get link =>
      $composableBuilder(column: $table.link, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get platform =>
      $composableBuilder(column: $table.platform, builder: (column) => column);

  GeneratedColumn<String> get pwd =>
      $composableBuilder(column: $table.pwd, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<bool> get homePinned => $composableBuilder(
    column: $table.homePinned,
    builder: (column) => column,
  );

  GeneratedColumn<String> get homeLabel =>
      $composableBuilder(column: $table.homeLabel, builder: (column) => column);

  GeneratedColumn<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => column,
  );
}

class $$BookmarksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookmarksTable,
          BookmarkRow,
          $$BookmarksTableFilterComposer,
          $$BookmarksTableOrderingComposer,
          $$BookmarksTableAnnotationComposer,
          $$BookmarksTableCreateCompanionBuilder,
          $$BookmarksTableUpdateCompanionBuilder,
          (
            BookmarkRow,
            BaseReferences<_$AppDatabase, $BookmarksTable, BookmarkRow>,
          ),
          BookmarkRow,
          PrefetchHooks Function()
        > {
  $$BookmarksTableTableManager(_$AppDatabase db, $BookmarksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> link = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<String> pwd = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<bool> homePinned = const Value.absent(),
                Value<String> homeLabel = const Value.absent(),
                Value<int> createTime = const Value.absent(),
              }) => BookmarksCompanion(
                id: id,
                link: link,
                title: title,
                platform: platform,
                pwd: pwd,
                category: category,
                homePinned: homePinned,
                homeLabel: homeLabel,
                createTime: createTime,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String link,
                Value<String> title = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<String> pwd = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<bool> homePinned = const Value.absent(),
                Value<String> homeLabel = const Value.absent(),
                required int createTime,
              }) => BookmarksCompanion.insert(
                id: id,
                link: link,
                title: title,
                platform: platform,
                pwd: pwd,
                category: category,
                homePinned: homePinned,
                homeLabel: homeLabel,
                createTime: createTime,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BookmarksTable, BookmarkRow>(table),
                  BaseReferences<_$AppDatabase, $BookmarksTable, BookmarkRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BookmarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookmarksTable,
      BookmarkRow,
      $$BookmarksTableFilterComposer,
      $$BookmarksTableOrderingComposer,
      $$BookmarksTableAnnotationComposer,
      $$BookmarksTableCreateCompanionBuilder,
      $$BookmarksTableUpdateCompanionBuilder,
      (
        BookmarkRow,
        BaseReferences<_$AppDatabase, $BookmarksTable, BookmarkRow>,
      ),
      BookmarkRow,
      PrefetchHooks Function()
    >;
typedef $$DownloadTasksTableCreateCompanionBuilder =
    DownloadTasksCompanion Function({
      Value<int> id,
      required String url,
      Value<String> finalUrl,
      required String fileName,
      Value<String> mimeType,
      Value<String> workDir,
      Value<String> saveUri,
      Value<int> totalSize,
      Value<int> downloadedSize,
      Value<int> status,
      Value<String> error,
      Value<String> headersJson,
      Value<String> platform,
      Value<String?> accountId,
      Value<String?> cleanupDirFid,
      Value<int> chunkCount,
      required int createTime,
      Value<int> completedAt,
      Value<int> avgSpeed,
      Value<String> etag,
      Value<String> lastModified,
      Value<String> engine,
      Value<String> engineTaskId,
    });
typedef $$DownloadTasksTableUpdateCompanionBuilder =
    DownloadTasksCompanion Function({
      Value<int> id,
      Value<String> url,
      Value<String> finalUrl,
      Value<String> fileName,
      Value<String> mimeType,
      Value<String> workDir,
      Value<String> saveUri,
      Value<int> totalSize,
      Value<int> downloadedSize,
      Value<int> status,
      Value<String> error,
      Value<String> headersJson,
      Value<String> platform,
      Value<String?> accountId,
      Value<String?> cleanupDirFid,
      Value<int> chunkCount,
      Value<int> createTime,
      Value<int> completedAt,
      Value<int> avgSpeed,
      Value<String> etag,
      Value<String> lastModified,
      Value<String> engine,
      Value<String> engineTaskId,
    });

class $$DownloadTasksTableFilterComposer
    extends Composer<_$AppDatabase, $DownloadTasksTable> {
  $$DownloadTasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get finalUrl => $composableBuilder(
    column: $table.finalUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workDir => $composableBuilder(
    column: $table.workDir,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get saveUri => $composableBuilder(
    column: $table.saveUri,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalSize => $composableBuilder(
    column: $table.totalSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get downloadedSize => $composableBuilder(
    column: $table.downloadedSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get headersJson => $composableBuilder(
    column: $table.headersJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cleanupDirFid => $composableBuilder(
    column: $table.cleanupDirFid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get chunkCount => $composableBuilder(
    column: $table.chunkCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get avgSpeed => $composableBuilder(
    column: $table.avgSpeed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get etag => $composableBuilder(
    column: $table.etag,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastModified => $composableBuilder(
    column: $table.lastModified,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get engine => $composableBuilder(
    column: $table.engine,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get engineTaskId => $composableBuilder(
    column: $table.engineTaskId,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DownloadTasksTableOrderingComposer
    extends Composer<_$AppDatabase, $DownloadTasksTable> {
  $$DownloadTasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get finalUrl => $composableBuilder(
    column: $table.finalUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workDir => $composableBuilder(
    column: $table.workDir,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get saveUri => $composableBuilder(
    column: $table.saveUri,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalSize => $composableBuilder(
    column: $table.totalSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get downloadedSize => $composableBuilder(
    column: $table.downloadedSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get headersJson => $composableBuilder(
    column: $table.headersJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platform => $composableBuilder(
    column: $table.platform,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cleanupDirFid => $composableBuilder(
    column: $table.cleanupDirFid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get chunkCount => $composableBuilder(
    column: $table.chunkCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get avgSpeed => $composableBuilder(
    column: $table.avgSpeed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get etag => $composableBuilder(
    column: $table.etag,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastModified => $composableBuilder(
    column: $table.lastModified,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get engine => $composableBuilder(
    column: $table.engine,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get engineTaskId => $composableBuilder(
    column: $table.engineTaskId,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DownloadTasksTableAnnotationComposer
    extends Composer<_$AppDatabase, $DownloadTasksTable> {
  $$DownloadTasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get finalUrl =>
      $composableBuilder(column: $table.finalUrl, builder: (column) => column);

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<String> get workDir =>
      $composableBuilder(column: $table.workDir, builder: (column) => column);

  GeneratedColumn<String> get saveUri =>
      $composableBuilder(column: $table.saveUri, builder: (column) => column);

  GeneratedColumn<int> get totalSize =>
      $composableBuilder(column: $table.totalSize, builder: (column) => column);

  GeneratedColumn<int> get downloadedSize => $composableBuilder(
    column: $table.downloadedSize,
    builder: (column) => column,
  );

  GeneratedColumn<int> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get error =>
      $composableBuilder(column: $table.error, builder: (column) => column);

  GeneratedColumn<String> get headersJson => $composableBuilder(
    column: $table.headersJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get platform =>
      $composableBuilder(column: $table.platform, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get cleanupDirFid => $composableBuilder(
    column: $table.cleanupDirFid,
    builder: (column) => column,
  );

  GeneratedColumn<int> get chunkCount => $composableBuilder(
    column: $table.chunkCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => column,
  );

  GeneratedColumn<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get avgSpeed =>
      $composableBuilder(column: $table.avgSpeed, builder: (column) => column);

  GeneratedColumn<String> get etag =>
      $composableBuilder(column: $table.etag, builder: (column) => column);

  GeneratedColumn<String> get lastModified => $composableBuilder(
    column: $table.lastModified,
    builder: (column) => column,
  );

  GeneratedColumn<String> get engine =>
      $composableBuilder(column: $table.engine, builder: (column) => column);

  GeneratedColumn<String> get engineTaskId => $composableBuilder(
    column: $table.engineTaskId,
    builder: (column) => column,
  );
}

class $$DownloadTasksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DownloadTasksTable,
          DownloadTaskRow,
          $$DownloadTasksTableFilterComposer,
          $$DownloadTasksTableOrderingComposer,
          $$DownloadTasksTableAnnotationComposer,
          $$DownloadTasksTableCreateCompanionBuilder,
          $$DownloadTasksTableUpdateCompanionBuilder,
          (
            DownloadTaskRow,
            BaseReferences<_$AppDatabase, $DownloadTasksTable, DownloadTaskRow>,
          ),
          DownloadTaskRow,
          PrefetchHooks Function()
        > {
  $$DownloadTasksTableTableManager(_$AppDatabase db, $DownloadTasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DownloadTasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DownloadTasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DownloadTasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> finalUrl = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<String> mimeType = const Value.absent(),
                Value<String> workDir = const Value.absent(),
                Value<String> saveUri = const Value.absent(),
                Value<int> totalSize = const Value.absent(),
                Value<int> downloadedSize = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<String> error = const Value.absent(),
                Value<String> headersJson = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String?> cleanupDirFid = const Value.absent(),
                Value<int> chunkCount = const Value.absent(),
                Value<int> createTime = const Value.absent(),
                Value<int> completedAt = const Value.absent(),
                Value<int> avgSpeed = const Value.absent(),
                Value<String> etag = const Value.absent(),
                Value<String> lastModified = const Value.absent(),
                Value<String> engine = const Value.absent(),
                Value<String> engineTaskId = const Value.absent(),
              }) => DownloadTasksCompanion(
                id: id,
                url: url,
                finalUrl: finalUrl,
                fileName: fileName,
                mimeType: mimeType,
                workDir: workDir,
                saveUri: saveUri,
                totalSize: totalSize,
                downloadedSize: downloadedSize,
                status: status,
                error: error,
                headersJson: headersJson,
                platform: platform,
                accountId: accountId,
                cleanupDirFid: cleanupDirFid,
                chunkCount: chunkCount,
                createTime: createTime,
                completedAt: completedAt,
                avgSpeed: avgSpeed,
                etag: etag,
                lastModified: lastModified,
                engine: engine,
                engineTaskId: engineTaskId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String url,
                Value<String> finalUrl = const Value.absent(),
                required String fileName,
                Value<String> mimeType = const Value.absent(),
                Value<String> workDir = const Value.absent(),
                Value<String> saveUri = const Value.absent(),
                Value<int> totalSize = const Value.absent(),
                Value<int> downloadedSize = const Value.absent(),
                Value<int> status = const Value.absent(),
                Value<String> error = const Value.absent(),
                Value<String> headersJson = const Value.absent(),
                Value<String> platform = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String?> cleanupDirFid = const Value.absent(),
                Value<int> chunkCount = const Value.absent(),
                required int createTime,
                Value<int> completedAt = const Value.absent(),
                Value<int> avgSpeed = const Value.absent(),
                Value<String> etag = const Value.absent(),
                Value<String> lastModified = const Value.absent(),
                Value<String> engine = const Value.absent(),
                Value<String> engineTaskId = const Value.absent(),
              }) => DownloadTasksCompanion.insert(
                id: id,
                url: url,
                finalUrl: finalUrl,
                fileName: fileName,
                mimeType: mimeType,
                workDir: workDir,
                saveUri: saveUri,
                totalSize: totalSize,
                downloadedSize: downloadedSize,
                status: status,
                error: error,
                headersJson: headersJson,
                platform: platform,
                accountId: accountId,
                cleanupDirFid: cleanupDirFid,
                chunkCount: chunkCount,
                createTime: createTime,
                completedAt: completedAt,
                avgSpeed: avgSpeed,
                etag: etag,
                lastModified: lastModified,
                engine: engine,
                engineTaskId: engineTaskId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DownloadTasksTable, DownloadTaskRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $DownloadTasksTable,
                    DownloadTaskRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DownloadTasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DownloadTasksTable,
      DownloadTaskRow,
      $$DownloadTasksTableFilterComposer,
      $$DownloadTasksTableOrderingComposer,
      $$DownloadTasksTableAnnotationComposer,
      $$DownloadTasksTableCreateCompanionBuilder,
      $$DownloadTasksTableUpdateCompanionBuilder,
      (
        DownloadTaskRow,
        BaseReferences<_$AppDatabase, $DownloadTasksTable, DownloadTaskRow>,
      ),
      DownloadTaskRow,
      PrefetchHooks Function()
    >;
typedef $$ParseHistoryEntriesTableCreateCompanionBuilder =
    ParseHistoryEntriesCompanion Function({
      Value<int> id,
      required String identity,
      required String kind,
      Value<String> platformId,
      Value<String> platformName,
      Value<String> title,
      required String link,
      Value<String> pwd,
      Value<String> author,
      Value<String> cover,
      Value<String> detail,
      required int createTime,
    });
typedef $$ParseHistoryEntriesTableUpdateCompanionBuilder =
    ParseHistoryEntriesCompanion Function({
      Value<int> id,
      Value<String> identity,
      Value<String> kind,
      Value<String> platformId,
      Value<String> platformName,
      Value<String> title,
      Value<String> link,
      Value<String> pwd,
      Value<String> author,
      Value<String> cover,
      Value<String> detail,
      Value<int> createTime,
    });

class $$ParseHistoryEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $ParseHistoryEntriesTable> {
  $$ParseHistoryEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get identity => $composableBuilder(
    column: $table.identity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platformId => $composableBuilder(
    column: $table.platformId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get link => $composableBuilder(
    column: $table.link,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pwd => $composableBuilder(
    column: $table.pwd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detail => $composableBuilder(
    column: $table.detail,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ParseHistoryEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $ParseHistoryEntriesTable> {
  $$ParseHistoryEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get identity => $composableBuilder(
    column: $table.identity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platformId => $composableBuilder(
    column: $table.platformId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get link => $composableBuilder(
    column: $table.link,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pwd => $composableBuilder(
    column: $table.pwd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get cover => $composableBuilder(
    column: $table.cover,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detail => $composableBuilder(
    column: $table.detail,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ParseHistoryEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ParseHistoryEntriesTable> {
  $$ParseHistoryEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get identity =>
      $composableBuilder(column: $table.identity, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get platformId => $composableBuilder(
    column: $table.platformId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get platformName => $composableBuilder(
    column: $table.platformName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get link =>
      $composableBuilder(column: $table.link, builder: (column) => column);

  GeneratedColumn<String> get pwd =>
      $composableBuilder(column: $table.pwd, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get cover =>
      $composableBuilder(column: $table.cover, builder: (column) => column);

  GeneratedColumn<String> get detail =>
      $composableBuilder(column: $table.detail, builder: (column) => column);

  GeneratedColumn<int> get createTime => $composableBuilder(
    column: $table.createTime,
    builder: (column) => column,
  );
}

class $$ParseHistoryEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ParseHistoryEntriesTable,
          ParseHistoryRow,
          $$ParseHistoryEntriesTableFilterComposer,
          $$ParseHistoryEntriesTableOrderingComposer,
          $$ParseHistoryEntriesTableAnnotationComposer,
          $$ParseHistoryEntriesTableCreateCompanionBuilder,
          $$ParseHistoryEntriesTableUpdateCompanionBuilder,
          (
            ParseHistoryRow,
            BaseReferences<
              _$AppDatabase,
              $ParseHistoryEntriesTable,
              ParseHistoryRow
            >,
          ),
          ParseHistoryRow,
          PrefetchHooks Function()
        > {
  $$ParseHistoryEntriesTableTableManager(
    _$AppDatabase db,
    $ParseHistoryEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParseHistoryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParseHistoryEntriesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ParseHistoryEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> identity = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> platformId = const Value.absent(),
                Value<String> platformName = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> link = const Value.absent(),
                Value<String> pwd = const Value.absent(),
                Value<String> author = const Value.absent(),
                Value<String> cover = const Value.absent(),
                Value<String> detail = const Value.absent(),
                Value<int> createTime = const Value.absent(),
              }) => ParseHistoryEntriesCompanion(
                id: id,
                identity: identity,
                kind: kind,
                platformId: platformId,
                platformName: platformName,
                title: title,
                link: link,
                pwd: pwd,
                author: author,
                cover: cover,
                detail: detail,
                createTime: createTime,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String identity,
                required String kind,
                Value<String> platformId = const Value.absent(),
                Value<String> platformName = const Value.absent(),
                Value<String> title = const Value.absent(),
                required String link,
                Value<String> pwd = const Value.absent(),
                Value<String> author = const Value.absent(),
                Value<String> cover = const Value.absent(),
                Value<String> detail = const Value.absent(),
                required int createTime,
              }) => ParseHistoryEntriesCompanion.insert(
                id: id,
                identity: identity,
                kind: kind,
                platformId: platformId,
                platformName: platformName,
                title: title,
                link: link,
                pwd: pwd,
                author: author,
                cover: cover,
                detail: detail,
                createTime: createTime,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ParseHistoryEntriesTable, ParseHistoryRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ParseHistoryEntriesTable,
                    ParseHistoryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ParseHistoryEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ParseHistoryEntriesTable,
      ParseHistoryRow,
      $$ParseHistoryEntriesTableFilterComposer,
      $$ParseHistoryEntriesTableOrderingComposer,
      $$ParseHistoryEntriesTableAnnotationComposer,
      $$ParseHistoryEntriesTableCreateCompanionBuilder,
      $$ParseHistoryEntriesTableUpdateCompanionBuilder,
      (
        ParseHistoryRow,
        BaseReferences<
          _$AppDatabase,
          $ParseHistoryEntriesTable,
          ParseHistoryRow
        >,
      ),
      ParseHistoryRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$AccountsTableTableManager get accounts =>
      $$AccountsTableTableManager(_db, _db.accounts);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
  $$MetaEntriesTableTableManager get metaEntries =>
      $$MetaEntriesTableTableManager(_db, _db.metaEntries);
  $$BookmarksTableTableManager get bookmarks =>
      $$BookmarksTableTableManager(_db, _db.bookmarks);
  $$DownloadTasksTableTableManager get downloadTasks =>
      $$DownloadTasksTableTableManager(_db, _db.downloadTasks);
  $$ParseHistoryEntriesTableTableManager get parseHistoryEntries =>
      $$ParseHistoryEntriesTableTableManager(_db, _db.parseHistoryEntries);
}
