// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dashboard_database.dart';

// ignore_for_file: type=lint
class $ResourceSnapshotsTable extends ResourceSnapshots
    with TableInfo<$ResourceSnapshotsTable, ResourceSnapshot> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ResourceSnapshotsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resourceMeta = const VerificationMeta(
    'resource',
  );
  @override
  late final GeneratedColumn<String> resource = GeneratedColumn<String>(
    'resource',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _queryScopeMeta = const VerificationMeta(
    'queryScope',
  );
  @override
  late final GeneratedColumn<String> queryScope = GeneratedColumn<String>(
    'query_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncedAtMsMeta = const VerificationMeta(
    'syncedAtMs',
  );
  @override
  late final GeneratedColumn<int> syncedAtMs = GeneratedColumn<int>(
    'synced_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    instanceId,
    accountId,
    resource,
    queryScope,
    payload,
    syncedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'resource_snapshots';
  @override
  VerificationContext validateIntegrity(
    Insertable<ResourceSnapshot> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('resource')) {
      context.handle(
        _resourceMeta,
        resource.isAcceptableOrUnknown(data['resource']!, _resourceMeta),
      );
    } else if (isInserting) {
      context.missing(_resourceMeta);
    }
    if (data.containsKey('query_scope')) {
      context.handle(
        _queryScopeMeta,
        queryScope.isAcceptableOrUnknown(data['query_scope']!, _queryScopeMeta),
      );
    } else if (isInserting) {
      context.missing(_queryScopeMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('synced_at_ms')) {
      context.handle(
        _syncedAtMsMeta,
        syncedAtMs.isAcceptableOrUnknown(
          data['synced_at_ms']!,
          _syncedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_syncedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {
    instanceId,
    accountId,
    resource,
    queryScope,
  };
  @override
  ResourceSnapshot map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ResourceSnapshot(
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      resource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resource'],
      )!,
      queryScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}query_scope'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      syncedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}synced_at_ms'],
      )!,
    );
  }

  @override
  $ResourceSnapshotsTable createAlias(String alias) {
    return $ResourceSnapshotsTable(attachedDatabase, alias);
  }
}

class ResourceSnapshot extends DataClass
    implements Insertable<ResourceSnapshot> {
  final String instanceId;
  final String accountId;
  final String resource;
  final String queryScope;
  final String payload;
  final int syncedAtMs;
  const ResourceSnapshot({
    required this.instanceId,
    required this.accountId,
    required this.resource,
    required this.queryScope,
    required this.payload,
    required this.syncedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instance_id'] = Variable<String>(instanceId);
    map['account_id'] = Variable<String>(accountId);
    map['resource'] = Variable<String>(resource);
    map['query_scope'] = Variable<String>(queryScope);
    map['payload'] = Variable<String>(payload);
    map['synced_at_ms'] = Variable<int>(syncedAtMs);
    return map;
  }

  ResourceSnapshotsCompanion toCompanion(bool nullToAbsent) {
    return ResourceSnapshotsCompanion(
      instanceId: Value(instanceId),
      accountId: Value(accountId),
      resource: Value(resource),
      queryScope: Value(queryScope),
      payload: Value(payload),
      syncedAtMs: Value(syncedAtMs),
    );
  }

  factory ResourceSnapshot.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ResourceSnapshot(
      instanceId: serializer.fromJson<String>(json['instanceId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      resource: serializer.fromJson<String>(json['resource']),
      queryScope: serializer.fromJson<String>(json['queryScope']),
      payload: serializer.fromJson<String>(json['payload']),
      syncedAtMs: serializer.fromJson<int>(json['syncedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instanceId': serializer.toJson<String>(instanceId),
      'accountId': serializer.toJson<String>(accountId),
      'resource': serializer.toJson<String>(resource),
      'queryScope': serializer.toJson<String>(queryScope),
      'payload': serializer.toJson<String>(payload),
      'syncedAtMs': serializer.toJson<int>(syncedAtMs),
    };
  }

  ResourceSnapshot copyWith({
    String? instanceId,
    String? accountId,
    String? resource,
    String? queryScope,
    String? payload,
    int? syncedAtMs,
  }) => ResourceSnapshot(
    instanceId: instanceId ?? this.instanceId,
    accountId: accountId ?? this.accountId,
    resource: resource ?? this.resource,
    queryScope: queryScope ?? this.queryScope,
    payload: payload ?? this.payload,
    syncedAtMs: syncedAtMs ?? this.syncedAtMs,
  );
  ResourceSnapshot copyWithCompanion(ResourceSnapshotsCompanion data) {
    return ResourceSnapshot(
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      resource: data.resource.present ? data.resource.value : this.resource,
      queryScope: data.queryScope.present
          ? data.queryScope.value
          : this.queryScope,
      payload: data.payload.present ? data.payload.value : this.payload,
      syncedAtMs: data.syncedAtMs.present
          ? data.syncedAtMs.value
          : this.syncedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ResourceSnapshot(')
          ..write('instanceId: $instanceId, ')
          ..write('accountId: $accountId, ')
          ..write('resource: $resource, ')
          ..write('queryScope: $queryScope, ')
          ..write('payload: $payload, ')
          ..write('syncedAtMs: $syncedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    instanceId,
    accountId,
    resource,
    queryScope,
    payload,
    syncedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ResourceSnapshot &&
          other.instanceId == this.instanceId &&
          other.accountId == this.accountId &&
          other.resource == this.resource &&
          other.queryScope == this.queryScope &&
          other.payload == this.payload &&
          other.syncedAtMs == this.syncedAtMs);
}

class ResourceSnapshotsCompanion extends UpdateCompanion<ResourceSnapshot> {
  final Value<String> instanceId;
  final Value<String> accountId;
  final Value<String> resource;
  final Value<String> queryScope;
  final Value<String> payload;
  final Value<int> syncedAtMs;
  final Value<int> rowid;
  const ResourceSnapshotsCompanion({
    this.instanceId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.resource = const Value.absent(),
    this.queryScope = const Value.absent(),
    this.payload = const Value.absent(),
    this.syncedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ResourceSnapshotsCompanion.insert({
    required String instanceId,
    required String accountId,
    required String resource,
    required String queryScope,
    required String payload,
    required int syncedAtMs,
    this.rowid = const Value.absent(),
  }) : instanceId = Value(instanceId),
       accountId = Value(accountId),
       resource = Value(resource),
       queryScope = Value(queryScope),
       payload = Value(payload),
       syncedAtMs = Value(syncedAtMs);
  static Insertable<ResourceSnapshot> custom({
    Expression<String>? instanceId,
    Expression<String>? accountId,
    Expression<String>? resource,
    Expression<String>? queryScope,
    Expression<String>? payload,
    Expression<int>? syncedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instanceId != null) 'instance_id': instanceId,
      if (accountId != null) 'account_id': accountId,
      if (resource != null) 'resource': resource,
      if (queryScope != null) 'query_scope': queryScope,
      if (payload != null) 'payload': payload,
      if (syncedAtMs != null) 'synced_at_ms': syncedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ResourceSnapshotsCompanion copyWith({
    Value<String>? instanceId,
    Value<String>? accountId,
    Value<String>? resource,
    Value<String>? queryScope,
    Value<String>? payload,
    Value<int>? syncedAtMs,
    Value<int>? rowid,
  }) {
    return ResourceSnapshotsCompanion(
      instanceId: instanceId ?? this.instanceId,
      accountId: accountId ?? this.accountId,
      resource: resource ?? this.resource,
      queryScope: queryScope ?? this.queryScope,
      payload: payload ?? this.payload,
      syncedAtMs: syncedAtMs ?? this.syncedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (resource.present) {
      map['resource'] = Variable<String>(resource.value);
    }
    if (queryScope.present) {
      map['query_scope'] = Variable<String>(queryScope.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (syncedAtMs.present) {
      map['synced_at_ms'] = Variable<int>(syncedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ResourceSnapshotsCompanion(')
          ..write('instanceId: $instanceId, ')
          ..write('accountId: $accountId, ')
          ..write('resource: $resource, ')
          ..write('queryScope: $queryScope, ')
          ..write('payload: $payload, ')
          ..write('syncedAtMs: $syncedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChatCachePagesTable extends ChatCachePages
    with TableInfo<$ChatCachePagesTable, ChatCachePage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChatCachePagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subjectMeta = const VerificationMeta(
    'subject',
  );
  @override
  late final GeneratedColumn<String> subject = GeneratedColumn<String>(
    'subject',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pageMeta = const VerificationMeta('page');
  @override
  late final GeneratedColumn<int> page = GeneratedColumn<int>(
    'page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<Uint8List> payload = GeneratedColumn<Uint8List>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncedAtMsMeta = const VerificationMeta(
    'syncedAtMs',
  );
  @override
  late final GeneratedColumn<int> syncedAtMs = GeneratedColumn<int>(
    'synced_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    instanceId,
    accountId,
    subject,
    page,
    payload,
    syncedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chat_cache_pages';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChatCachePage> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('subject')) {
      context.handle(
        _subjectMeta,
        subject.isAcceptableOrUnknown(data['subject']!, _subjectMeta),
      );
    } else if (isInserting) {
      context.missing(_subjectMeta);
    }
    if (data.containsKey('page')) {
      context.handle(
        _pageMeta,
        page.isAcceptableOrUnknown(data['page']!, _pageMeta),
      );
    } else if (isInserting) {
      context.missing(_pageMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('synced_at_ms')) {
      context.handle(
        _syncedAtMsMeta,
        syncedAtMs.isAcceptableOrUnknown(
          data['synced_at_ms']!,
          _syncedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_syncedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {
    instanceId,
    accountId,
    subject,
    page,
  };
  @override
  ChatCachePage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChatCachePage(
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      subject: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subject'],
      )!,
      page: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}payload'],
      )!,
      syncedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}synced_at_ms'],
      )!,
    );
  }

  @override
  $ChatCachePagesTable createAlias(String alias) {
    return $ChatCachePagesTable(attachedDatabase, alias);
  }
}

class ChatCachePage extends DataClass implements Insertable<ChatCachePage> {
  final String instanceId;
  final String accountId;
  final String subject;
  final int page;
  final Uint8List payload;
  final int syncedAtMs;
  const ChatCachePage({
    required this.instanceId,
    required this.accountId,
    required this.subject,
    required this.page,
    required this.payload,
    required this.syncedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instance_id'] = Variable<String>(instanceId);
    map['account_id'] = Variable<String>(accountId);
    map['subject'] = Variable<String>(subject);
    map['page'] = Variable<int>(page);
    map['payload'] = Variable<Uint8List>(payload);
    map['synced_at_ms'] = Variable<int>(syncedAtMs);
    return map;
  }

  ChatCachePagesCompanion toCompanion(bool nullToAbsent) {
    return ChatCachePagesCompanion(
      instanceId: Value(instanceId),
      accountId: Value(accountId),
      subject: Value(subject),
      page: Value(page),
      payload: Value(payload),
      syncedAtMs: Value(syncedAtMs),
    );
  }

  factory ChatCachePage.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChatCachePage(
      instanceId: serializer.fromJson<String>(json['instanceId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      subject: serializer.fromJson<String>(json['subject']),
      page: serializer.fromJson<int>(json['page']),
      payload: serializer.fromJson<Uint8List>(json['payload']),
      syncedAtMs: serializer.fromJson<int>(json['syncedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instanceId': serializer.toJson<String>(instanceId),
      'accountId': serializer.toJson<String>(accountId),
      'subject': serializer.toJson<String>(subject),
      'page': serializer.toJson<int>(page),
      'payload': serializer.toJson<Uint8List>(payload),
      'syncedAtMs': serializer.toJson<int>(syncedAtMs),
    };
  }

  ChatCachePage copyWith({
    String? instanceId,
    String? accountId,
    String? subject,
    int? page,
    Uint8List? payload,
    int? syncedAtMs,
  }) => ChatCachePage(
    instanceId: instanceId ?? this.instanceId,
    accountId: accountId ?? this.accountId,
    subject: subject ?? this.subject,
    page: page ?? this.page,
    payload: payload ?? this.payload,
    syncedAtMs: syncedAtMs ?? this.syncedAtMs,
  );
  ChatCachePage copyWithCompanion(ChatCachePagesCompanion data) {
    return ChatCachePage(
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      subject: data.subject.present ? data.subject.value : this.subject,
      page: data.page.present ? data.page.value : this.page,
      payload: data.payload.present ? data.payload.value : this.payload,
      syncedAtMs: data.syncedAtMs.present
          ? data.syncedAtMs.value
          : this.syncedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChatCachePage(')
          ..write('instanceId: $instanceId, ')
          ..write('accountId: $accountId, ')
          ..write('subject: $subject, ')
          ..write('page: $page, ')
          ..write('payload: $payload, ')
          ..write('syncedAtMs: $syncedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    instanceId,
    accountId,
    subject,
    page,
    $driftBlobEquality.hash(payload),
    syncedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChatCachePage &&
          other.instanceId == this.instanceId &&
          other.accountId == this.accountId &&
          other.subject == this.subject &&
          other.page == this.page &&
          $driftBlobEquality.equals(other.payload, this.payload) &&
          other.syncedAtMs == this.syncedAtMs);
}

class ChatCachePagesCompanion extends UpdateCompanion<ChatCachePage> {
  final Value<String> instanceId;
  final Value<String> accountId;
  final Value<String> subject;
  final Value<int> page;
  final Value<Uint8List> payload;
  final Value<int> syncedAtMs;
  final Value<int> rowid;
  const ChatCachePagesCompanion({
    this.instanceId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.subject = const Value.absent(),
    this.page = const Value.absent(),
    this.payload = const Value.absent(),
    this.syncedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChatCachePagesCompanion.insert({
    required String instanceId,
    required String accountId,
    required String subject,
    required int page,
    required Uint8List payload,
    required int syncedAtMs,
    this.rowid = const Value.absent(),
  }) : instanceId = Value(instanceId),
       accountId = Value(accountId),
       subject = Value(subject),
       page = Value(page),
       payload = Value(payload),
       syncedAtMs = Value(syncedAtMs);
  static Insertable<ChatCachePage> custom({
    Expression<String>? instanceId,
    Expression<String>? accountId,
    Expression<String>? subject,
    Expression<int>? page,
    Expression<Uint8List>? payload,
    Expression<int>? syncedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instanceId != null) 'instance_id': instanceId,
      if (accountId != null) 'account_id': accountId,
      if (subject != null) 'subject': subject,
      if (page != null) 'page': page,
      if (payload != null) 'payload': payload,
      if (syncedAtMs != null) 'synced_at_ms': syncedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChatCachePagesCompanion copyWith({
    Value<String>? instanceId,
    Value<String>? accountId,
    Value<String>? subject,
    Value<int>? page,
    Value<Uint8List>? payload,
    Value<int>? syncedAtMs,
    Value<int>? rowid,
  }) {
    return ChatCachePagesCompanion(
      instanceId: instanceId ?? this.instanceId,
      accountId: accountId ?? this.accountId,
      subject: subject ?? this.subject,
      page: page ?? this.page,
      payload: payload ?? this.payload,
      syncedAtMs: syncedAtMs ?? this.syncedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (subject.present) {
      map['subject'] = Variable<String>(subject.value);
    }
    if (page.present) {
      map['page'] = Variable<int>(page.value);
    }
    if (payload.present) {
      map['payload'] = Variable<Uint8List>(payload.value);
    }
    if (syncedAtMs.present) {
      map['synced_at_ms'] = Variable<int>(syncedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChatCachePagesCompanion(')
          ..write('instanceId: $instanceId, ')
          ..write('accountId: $accountId, ')
          ..write('subject: $subject, ')
          ..write('page: $page, ')
          ..write('payload: $payload, ')
          ..write('syncedAtMs: $syncedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$DashboardDatabase extends GeneratedDatabase {
  _$DashboardDatabase(QueryExecutor e) : super(e);
  $DashboardDatabaseManager get managers => $DashboardDatabaseManager(this);
  late final $ResourceSnapshotsTable resourceSnapshots =
      $ResourceSnapshotsTable(this);
  late final $ChatCachePagesTable chatCachePages = $ChatCachePagesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    resourceSnapshots,
    chatCachePages,
  ];
}

typedef $$ResourceSnapshotsTableCreateCompanionBuilder =
    ResourceSnapshotsCompanion Function({
      required String instanceId,
      required String accountId,
      required String resource,
      required String queryScope,
      required String payload,
      required int syncedAtMs,
      Value<int> rowid,
    });
typedef $$ResourceSnapshotsTableUpdateCompanionBuilder =
    ResourceSnapshotsCompanion Function({
      Value<String> instanceId,
      Value<String> accountId,
      Value<String> resource,
      Value<String> queryScope,
      Value<String> payload,
      Value<int> syncedAtMs,
      Value<int> rowid,
    });

class $$ResourceSnapshotsTableFilterComposer
    extends Composer<_$DashboardDatabase, $ResourceSnapshotsTable> {
  $$ResourceSnapshotsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resource => $composableBuilder(
    column: $table.resource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get queryScope => $composableBuilder(
    column: $table.queryScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncedAtMs => $composableBuilder(
    column: $table.syncedAtMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ResourceSnapshotsTableOrderingComposer
    extends Composer<_$DashboardDatabase, $ResourceSnapshotsTable> {
  $$ResourceSnapshotsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resource => $composableBuilder(
    column: $table.resource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get queryScope => $composableBuilder(
    column: $table.queryScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncedAtMs => $composableBuilder(
    column: $table.syncedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ResourceSnapshotsTableAnnotationComposer
    extends Composer<_$DashboardDatabase, $ResourceSnapshotsTable> {
  $$ResourceSnapshotsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get resource =>
      $composableBuilder(column: $table.resource, builder: (column) => column);

  GeneratedColumn<String> get queryScope => $composableBuilder(
    column: $table.queryScope,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<int> get syncedAtMs => $composableBuilder(
    column: $table.syncedAtMs,
    builder: (column) => column,
  );
}

class $$ResourceSnapshotsTableTableManager
    extends
        RootTableManager<
          _$DashboardDatabase,
          $ResourceSnapshotsTable,
          ResourceSnapshot,
          $$ResourceSnapshotsTableFilterComposer,
          $$ResourceSnapshotsTableOrderingComposer,
          $$ResourceSnapshotsTableAnnotationComposer,
          $$ResourceSnapshotsTableCreateCompanionBuilder,
          $$ResourceSnapshotsTableUpdateCompanionBuilder,
          (
            ResourceSnapshot,
            BaseReferences<
              _$DashboardDatabase,
              $ResourceSnapshotsTable,
              ResourceSnapshot
            >,
          ),
          ResourceSnapshot,
          PrefetchHooks Function()
        > {
  $$ResourceSnapshotsTableTableManager(
    _$DashboardDatabase db,
    $ResourceSnapshotsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ResourceSnapshotsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ResourceSnapshotsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ResourceSnapshotsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> instanceId = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> resource = const Value.absent(),
                Value<String> queryScope = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<int> syncedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ResourceSnapshotsCompanion(
                instanceId: instanceId,
                accountId: accountId,
                resource: resource,
                queryScope: queryScope,
                payload: payload,
                syncedAtMs: syncedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String instanceId,
                required String accountId,
                required String resource,
                required String queryScope,
                required String payload,
                required int syncedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => ResourceSnapshotsCompanion.insert(
                instanceId: instanceId,
                accountId: accountId,
                resource: resource,
                queryScope: queryScope,
                payload: payload,
                syncedAtMs: syncedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ResourceSnapshotsTable, ResourceSnapshot>(table),
                  BaseReferences<
                    _$DashboardDatabase,
                    $ResourceSnapshotsTable,
                    ResourceSnapshot
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ResourceSnapshotsTableProcessedTableManager =
    ProcessedTableManager<
      _$DashboardDatabase,
      $ResourceSnapshotsTable,
      ResourceSnapshot,
      $$ResourceSnapshotsTableFilterComposer,
      $$ResourceSnapshotsTableOrderingComposer,
      $$ResourceSnapshotsTableAnnotationComposer,
      $$ResourceSnapshotsTableCreateCompanionBuilder,
      $$ResourceSnapshotsTableUpdateCompanionBuilder,
      (
        ResourceSnapshot,
        BaseReferences<
          _$DashboardDatabase,
          $ResourceSnapshotsTable,
          ResourceSnapshot
        >,
      ),
      ResourceSnapshot,
      PrefetchHooks Function()
    >;
typedef $$ChatCachePagesTableCreateCompanionBuilder =
    ChatCachePagesCompanion Function({
      required String instanceId,
      required String accountId,
      required String subject,
      required int page,
      required Uint8List payload,
      required int syncedAtMs,
      Value<int> rowid,
    });
typedef $$ChatCachePagesTableUpdateCompanionBuilder =
    ChatCachePagesCompanion Function({
      Value<String> instanceId,
      Value<String> accountId,
      Value<String> subject,
      Value<int> page,
      Value<Uint8List> payload,
      Value<int> syncedAtMs,
      Value<int> rowid,
    });

class $$ChatCachePagesTableFilterComposer
    extends Composer<_$DashboardDatabase, $ChatCachePagesTable> {
  $$ChatCachePagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncedAtMs => $composableBuilder(
    column: $table.syncedAtMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChatCachePagesTableOrderingComposer
    extends Composer<_$DashboardDatabase, $ChatCachePagesTable> {
  $$ChatCachePagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncedAtMs => $composableBuilder(
    column: $table.syncedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChatCachePagesTableAnnotationComposer
    extends Composer<_$DashboardDatabase, $ChatCachePagesTable> {
  $$ChatCachePagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get subject =>
      $composableBuilder(column: $table.subject, builder: (column) => column);

  GeneratedColumn<int> get page =>
      $composableBuilder(column: $table.page, builder: (column) => column);

  GeneratedColumn<Uint8List> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<int> get syncedAtMs => $composableBuilder(
    column: $table.syncedAtMs,
    builder: (column) => column,
  );
}

class $$ChatCachePagesTableTableManager
    extends
        RootTableManager<
          _$DashboardDatabase,
          $ChatCachePagesTable,
          ChatCachePage,
          $$ChatCachePagesTableFilterComposer,
          $$ChatCachePagesTableOrderingComposer,
          $$ChatCachePagesTableAnnotationComposer,
          $$ChatCachePagesTableCreateCompanionBuilder,
          $$ChatCachePagesTableUpdateCompanionBuilder,
          (
            ChatCachePage,
            BaseReferences<
              _$DashboardDatabase,
              $ChatCachePagesTable,
              ChatCachePage
            >,
          ),
          ChatCachePage,
          PrefetchHooks Function()
        > {
  $$ChatCachePagesTableTableManager(
    _$DashboardDatabase db,
    $ChatCachePagesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChatCachePagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChatCachePagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChatCachePagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> instanceId = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> subject = const Value.absent(),
                Value<int> page = const Value.absent(),
                Value<Uint8List> payload = const Value.absent(),
                Value<int> syncedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChatCachePagesCompanion(
                instanceId: instanceId,
                accountId: accountId,
                subject: subject,
                page: page,
                payload: payload,
                syncedAtMs: syncedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String instanceId,
                required String accountId,
                required String subject,
                required int page,
                required Uint8List payload,
                required int syncedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => ChatCachePagesCompanion.insert(
                instanceId: instanceId,
                accountId: accountId,
                subject: subject,
                page: page,
                payload: payload,
                syncedAtMs: syncedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChatCachePagesTable, ChatCachePage>(table),
                  BaseReferences<
                    _$DashboardDatabase,
                    $ChatCachePagesTable,
                    ChatCachePage
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChatCachePagesTableProcessedTableManager =
    ProcessedTableManager<
      _$DashboardDatabase,
      $ChatCachePagesTable,
      ChatCachePage,
      $$ChatCachePagesTableFilterComposer,
      $$ChatCachePagesTableOrderingComposer,
      $$ChatCachePagesTableAnnotationComposer,
      $$ChatCachePagesTableCreateCompanionBuilder,
      $$ChatCachePagesTableUpdateCompanionBuilder,
      (
        ChatCachePage,
        BaseReferences<
          _$DashboardDatabase,
          $ChatCachePagesTable,
          ChatCachePage
        >,
      ),
      ChatCachePage,
      PrefetchHooks Function()
    >;

class $DashboardDatabaseManager {
  final _$DashboardDatabase _db;
  $DashboardDatabaseManager(this._db);
  $$ResourceSnapshotsTableTableManager get resourceSnapshots =>
      $$ResourceSnapshotsTableTableManager(_db, _db.resourceSnapshots);
  $$ChatCachePagesTableTableManager get chatCachePages =>
      $$ChatCachePagesTableTableManager(_db, _db.chatCachePages);
}
