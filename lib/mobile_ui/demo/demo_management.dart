// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'demo_data.dart';
import 'demo_management_schema.dart';
import 'demo_schedule.dart';

export 'demo_management_schema.dart';

class ManagedItem {
  ManagedItem(
    this.id,
    this.kind,
    Map<String, Object?> values,
    this.enabled,
    this.failed,
    this.result,
    this.version,
    this.origin,
  ) : values = Map.unmodifiable(values);

  final int id;
  final ManagedKind kind;
  final Map<String, Object?> values;
  final bool enabled;
  final bool failed;
  final String? result;
  final int version;
  final String? origin;
  String get name => values['name']! as String;
  T? field<T>(String key) => values[key] as T?;

  ManagedItem _with({
    Map<String, Object?>? values,
    bool? enabled,
    bool? failed,
    String? result,
    int? version,
    String? origin,
  }) => ManagedItem(
    id,
    kind,
    values ?? this.values,
    enabled ?? this.enabled,
    failed ?? this.failed,
    result ?? this.result,
    version ?? this.version,
    origin ?? this.origin,
  );
}

typedef MarketPlugin = ({
  String name,
  String category,
  String detail,
  String source,
});
const demoMarket = <MarketPlugin>[
  (name: '待办清单', category: '生产力', detail: '在聊天中将资料加入检查清单。', source: '内置市场'),
  (name: '周报助手', category: '生产力', detail: '整理会议记录和本周行动项。', source: '内置市场'),
  (name: '天气查询', category: '资讯', detail: '展示城市天气和出行提示。', source: '内置市场'),
  (name: '资讯简报', category: '资讯', detail: '把资讯整理成可转发的简报。', source: '内置市场'),
];

enum KnowledgeSample {
  meeting('会议纪要.txt', ['周报将在周五发布，包含项目进展和待办。', '会议确定了演示结构，资料由团队共同复核。']),
  guide('项目手册.txt', ['项目资料按周归档，逢周五更新周报。', '新成员先查看配置清单，再参加演示。']),
  link('公告网页', ['团队公告：周五下午举行周报演示。', '演示材料与项目手册存放在同一个目录。']);

  const KnowledgeSample(this.name, this.chunks);
  final String name;
  final List<String> chunks;
}

class ManagedDocument {
  ManagedDocument(this.id, this.base, this.name, Iterable<String> chunks)
    : chunks = Map.unmodifiable({
        for (final (index, text) in chunks.indexed) index + 1: text,
      });
  ManagedDocument._(this.id, this.base, this.name, this.chunks);

  final int id;
  final int base;
  final String name;
  final Map<int, String> chunks;
}

class KnowledgeImport {
  KnowledgeImport(this.id, this.base, this.samples, this.url);
  final int id;
  final int base;
  final List<KnowledgeSample> samples;
  final String? url;
  int _progress = 0;
  bool _canceled = false;
  int get progress => _progress;
  bool get canceled => _canceled;
  bool get active => !canceled && progress < 100;
}

typedef ManagedHit = ({
  ManagedDocument document,
  int chunk,
  String text,
  double score,
});
typedef DemoSpan = ({String name, String detail, int ms});
typedef DemoTrace = ({int id, String name, bool failed, List<DemoSpan> spans});
typedef ManagedLog = ({
  int id,
  DateTime at,
  String level,
  String source,
  String message,
  int? trace,
});

class DemoManagementStore extends ChangeNotifier {
  final _items = <int, ManagedItem>{};
  final _documents = <int, ManagedDocument>{};
  final _imports = <int, KnowledgeImport>{};
  final _importTimers = <int, Timer>{};
  final _logs = <ManagedLog>[];
  final _traces = <int, DemoTrace>{};
  final _pluginFiles = <int, Set<String>>{};
  final _viewChecklists = <int, Set<String>>{};
  final _registeredPlatforms = <int>{};
  final _platformCallbacks = <int, int>{};
  final _neoReleases = <int>{1};
  int _nextId = 1;
  int? _activeTemplate;
  int? _marketSource;
  int? _neoActive = 1;
  bool _neoCandidate = true;
  bool _neoEvaluated = false;
  bool _traceEnabled = true;
  bool _connected = true;
  late DateTime _now;

  static const importInterval = Duration(milliseconds: 700);

  bool get connected => _connected;
  bool get traceEnabled => _traceEnabled;
  int? get activeTemplate => _activeTemplate;
  int? get marketSource => _marketSource;
  bool get neoCandidate => _neoCandidate;
  bool get neoEvaluated => _neoEvaluated;
  int? get neoActive => _neoActive;
  Iterable<int> get neoReleases => _neoReleases.toList().reversed;
  Iterable<ManagedLog> get logs => _logs.reversed;
  int _logGeneration = 0;
  int get logGeneration => _logGeneration;
  Iterable<DemoTrace> get traces => _traces.values.toList().reversed;
  DemoTrace? trace(int id) => _traces[id];
  bool isPlatformRegistered(int id) => _registeredPlatforms.contains(id);
  int platformCallbacks(int id) => _platformCallbacks[id] ?? 0;
  ManagedItem? item(int id) => _items[id];
  ManagedDocument? document(int id) => _documents[id];
  Iterable<ManagedItem> items(ManagedKind kind) =>
      _items.values.where((item) => item.kind == kind);
  Iterable<ManagedDocument> documents(int base) =>
      _documents.values.where((document) => document.base == base);
  Iterable<KnowledgeImport> imports(int base) =>
      _imports.values.where((task) => task.base == base).toList().reversed;
  Set<String> pluginFiles(int id) =>
      Set.unmodifiable(_pluginFiles[id] ?? const <String>{});
  Set<String> viewChecklist(int id) =>
      Set.unmodifiable(_viewChecklists[id] ?? const <String>{});

  List<DemoService> services(ManagedKind kind) => [
    for (final item in items(kind))
      (
        name: item.name,
        status: switch ((item.enabled, item.failed)) {
          (false, _) => DemoServiceStatus.offline,
          (true, true) => DemoServiceStatus.failed,
          _ => DemoServiceStatus.available,
        },
      ),
  ];

  List<DemoPlugin> get plugins => [
    for (final plugin in items(ManagedKind.plugin))
      if (!plugin.failed) (name: plugin.name, enabled: plugin.enabled),
  ];

  bool get chatRetrievalEnabled => items(ManagedKind.tool).any(
    (item) =>
        item.name == '资料检索' &&
        item.enabled &&
        item.field<String>('permission') == permissionOptions.first,
  );

  Iterable<String> get chatModels sync* {
    for (final provider in items(ManagedKind.provider)) {
      if (!provider.enabled || provider.failed) continue;
      if (provider.values['type'] != '对话' && provider.values['type'] != '视觉') {
        continue;
      }
      yield provider.name;
      if (provider.name == '对话模型') yield '快速模型';
    }
  }

  String? chatProfileFor(String session, String sender) {
    final route = items(ManagedKind.route)
        .where((entry) => entry.values['session'] == session)
        .firstOrNull;
    if (route != null) return item(route.field<int>('profile')!)?.name;
    for (final rule in items(ManagedKind.rule)) {
      if (rule.values['sender'] != sender) continue;
      final group = rule.field<int>('group');
      if (group != null &&
          !(item(group)?.field<List>('sessions')?.contains(session) ?? false)) {
        continue;
      }
      return item(rule.field<int>('profile')!)?.name;
    }
    return null;
  }

  void reset(DemoSnapshot seed) {
    _cancelImports();
    _items.clear();
    _documents.clear();
    _imports.clear();
    _logs.clear();
    _logGeneration++;
    _traces.clear();
    _pluginFiles.clear();
    _viewChecklists.clear();
    _registeredPlatforms.clear();
    _platformCallbacks.clear();
    _neoReleases
      ..clear()
      ..add(1);
    _neoCandidate = true;
    _neoEvaluated = false;
    _neoActive = 1;
    _traceEnabled = true;
    _activeTemplate = null;
    _marketSource = null;
    _connected = seed.connected;
    _now = seed.now;
    if (seed.scenario == DemoScenario.empty) return;

    for (final service in seed.platforms) {
      _add(
        ManagedKind.platform,
        service.name,
        values: {'type': service.name},
        enabled: service.status != DemoServiceStatus.offline,
        failed: service.status == DemoServiceStatus.failed,
      );
    }
    final source = _add(ManagedKind.source, '样例模型服务');
    for (final (index, service) in seed.providers.indexed) {
      _add(
        ManagedKind.provider,
        service.name,
        values: {
          'type': providerTypes[index],
          'model': demoModels[index],
          'source': source.id,
        },
        enabled: service.status != DemoServiceStatus.offline,
        failed: service.status == DemoServiceStatus.failed,
      );
    }
    for (final plugin in seed.plugins) {
      _add(
        ManagedKind.plugin,
        plugin.name,
        enabled: plugin.enabled,
        origin: '内置市场',
      );
    }
    _add(
      ManagedKind.plugin,
      '旧版摘录',
      enabled: false,
      failed: true,
      result: '样例依赖加载失败',
      origin: '本地样例',
    );
    _marketSource = _add(ManagedKind.marketSource, '内置市场').id;
    _add(ManagedKind.marketSource, '精选资讯源', values: {'catalog': '资讯'});
    final profile = _add(ManagedKind.profile, '默认配置');
    _add(ManagedKind.profile, '简洁回复', values: {'system': '直接给出可执行的行动项。'});
    _add(ManagedKind.route, '资料群路由', values: {'profile': profile.id});
    final group = _add(ManagedKind.group, '内部资料');
    _add(
      ManagedKind.rule,
      '资料群覆盖',
      values: {'profile': profile.id, 'group': group.id},
    );
    final folder = _add(ManagedKind.folder, '日常助理');
    _add(ManagedKind.folder, '写作');
    _add(ManagedKind.persona, '资讯助理', values: {'folder': folder.id});
    _add(ManagedKind.persona, '编辑', values: {'folder': folder.id});
    _add(ManagedKind.agent, '周报代理');
    _add(ManagedKind.job, '周报提醒', values: {'schedule': '1 12 * * *'});
    final knowledge = _add(ManagedKind.knowledge, '项目资料库');
    _addDocument(knowledge.id, KnowledgeSample.guide);
    _add(ManagedKind.command, '帮助', values: {'trigger': '/help'});
    _add(ManagedKind.command, '插件帮助', values: {'trigger': '/help'});
    _add(ManagedKind.tool, '资料检索', values: {'description': '在会话中搜索内置资料。'});
    _add(ManagedKind.tool, '检查清单');
    _add(ManagedKind.mcp, '本地资料 MCP');
    _add(ManagedKind.skill, '周报整理', values: {'file': '# 周报整理\n汇总本周进展、风险和行动项。'});
    _activeTemplate = _add(ManagedKind.template, '默认模板').id;
    _add(
      ManagedKind.template,
      '简报模板',
      values: {'body': '<section>{{text}}</section>'},
    );
    _record('系统', '服务启动完成', at: _now.subtract(const Duration(minutes: 14)));
    _record(
      '消息平台',
      'Telegram 收到样例消息',
      at: _now.subtract(const Duration(minutes: 9)),
    );
    _record(
      '调度',
      '一项计划任务延后执行',
      level: 'WARN',
      at: _now.subtract(const Duration(minutes: 5)),
    );
    for (var index = 0; index < 64; index++) {
      _record(
        '运行',
        switch (index % 4) {
          0 => '已更新插件工具目录',
          1 => '调度器等待后续任务',
          2 => '已同步模型状态',
          _ => '会话队列为空',
        },
        level: index % 4 == 1 ? 'DEBUG' : 'INFO',
        at: _now.subtract(Duration(seconds: 250 - 2 * index)),
      );
    }
    _record(
      '模型',
      '模型响应延迟，等待回退',
      level: 'WARN',
      at: _now.subtract(const Duration(seconds: 121)),
    );
    _record(
      '模型',
      '模型请求超时，准备切换回退模型\n'
          'Traceback (most recent call last):\n'
          '  File "demo/provider.py", line 42, in complete\n'
          '    response = await client.generate(request)\n'
          'TimeoutError: sample upstream timed out after 1200 ms',
      level: 'ERROR',
      call: true,
      at: _now.subtract(const Duration(minutes: 2)),
    );
    _record(
      '模型',
      '已切换至样例回退模型\n'
          'provider=sample-backup request_id=demo-0042 path=/v1/chat/completions retry=1 status=ready',
      level: 'SUCCESS',
      at: _now.subtract(const Duration(seconds: 119)),
    );
  }

  void setClock(DateTime now, bool connected) {
    _now = now;
    _connected = connected;
  }

  DateTime? nextJob(ManagedItem entry) => entry.enabled
      ? DemoSchedule.parse(entry.field<String>('schedule')!)?.next(_now)
      : null;

  void advanceJobs(DateTime after, DateTime through) {
    if (!_connected || !through.isAfter(after)) return;
    final due = <({DateTime at, ManagedItem job})>[];
    for (final entry in items(
      ManagedKind.job,
    ).where((entry) => entry.enabled)) {
      final schedule = DemoSchedule.parse(entry.field<String>('schedule')!);
      var at = schedule?.next(after);
      while (at != null && !at.isAfter(through)) {
        due.add((at: at, job: entry));
        at = schedule!.next(at);
      }
    }
    due.sort((a, b) => a.at.compareTo(b.at));
    for (final run in due) {
      final result = '样例定时任务已执行 · ${run.job.field<String>('recipient')}';
      _items[run.job.id] = run.job._with(result: result);
      _record(
        ManagedKind.job.title,
        '${run.job.name} · $result',
        at: run.at,
        call: true,
      );
    }
  }

  void refresh() => notifyListeners();

  void clearLogHistory() {
    _logs.clear();
    _logGeneration++;
    notifyListeners();
  }

  void recordTimeline(
    String message,
    DateTime at, {
    bool disconnected = false,
    bool call = false,
  }) {
    _record(
      '运行',
      message,
      at: at,
      level: disconnected ? 'WARN' : 'INFO',
      call: call,
    );
  }

  ManagedItem _add(
    ManagedKind kind,
    String name, {
    Map<String, Object?> values = const {},
    bool enabled = true,
    bool failed = false,
    String? result,
    String? origin,
  }) {
    final entry = ManagedItem(
      _nextId++,
      kind,
      {...managedDefaults(managedFields(kind)), ...values, 'name': name},
      enabled,
      failed,
      result,
      1,
      origin,
    );
    _items[entry.id] = entry;
    return entry;
  }

  String? formConflict(ManagedKind kind, int? id, Map<String, Object?> values) {
    final name = (values['name'] as String?)?.trim().toLowerCase();
    final siblings = items(kind).where((entry) => entry.id != id);
    if (siblings.any((entry) => entry.name.toLowerCase() == name)) {
      return '名称已存在';
    }
    if (kind == ManagedKind.route &&
        siblings.any((entry) => entry.values['session'] == values['session'])) {
      return '该会话已有映射，可编辑现有记录';
    }
    for (final field in managedFields(kind)) {
      if (field.reference case final reference?) {
        final target = values[field.key] as int?;
        if (target != null && item(target)?.kind != reference) {
          return '${field.label}已移除，请重新选择';
        }
      }
    }
    return null;
  }

  ManagedItem? save(ManagedKind kind, int? id, Map<String, Object?> values) {
    if (!connected ||
        (id != null && item(id)?.kind != kind) ||
        firstManagedError(managedFields(kind), values) != null ||
        formConflict(kind, id, values) != null) {
      return null;
    }
    final current = id == null ? null : item(id);
    final saved = current == null
        ? _add(kind, values['name']! as String, values: values)
        : current._with(values: values);
    _items[saved.id] = saved;
    if (kind == ManagedKind.template) _activeTemplate ??= saved.id;
    _record(kind.title, '${current == null ? '新建' : '已更新'} ${saved.name}');
    notifyListeners();
    return saved;
  }

  void remove(int id) {
    if (!connected) return;
    final removed = _items.remove(id);
    if (removed == null) return;
    _pluginFiles.remove(id);
    _viewChecklists.remove(id);
    _registeredPlatforms.remove(id);
    _platformCallbacks.remove(id);
    _documents.removeWhere((_, doc) => doc.base == id);
    final tasks = imports(id).toList();
    for (final task in tasks) {
      _importTimers.remove(task.id)?.cancel();
      _imports.remove(task.id);
    }
    for (final entry in _items.values.toList()) {
      final fields = managedFields(entry.kind).where(
        (field) =>
            field.reference == removed.kind && entry.values[field.key] == id,
      );
      if (fields.isEmpty) continue;
      if (fields.any((field) => field.mandatory)) {
        _items.remove(entry.id);
      } else {
        _items[entry.id] = entry._with(
          values: {
            ...entry.values,
            for (final field in fields) field.key: null,
          },
        );
      }
    }
    if (_activeTemplate == id) {
      _activeTemplate = items(ManagedKind.template).firstOrNull?.id;
    }
    if (_marketSource == id) {
      _marketSource = items(ManagedKind.marketSource).firstOrNull?.id;
    }
    _record(removed.kind.title, '已删除 ${removed.name}');
    notifyListeners();
  }

  void setEnabled(int id, bool enabled) {
    final entry = item(id);
    if (!connected ||
        entry == null ||
        entry.enabled == enabled ||
        entry.kind == ManagedKind.plugin && entry.failed) {
      return;
    }
    final status = enabled ? '已启用' : '已停用';
    _items[id] = entry._with(enabled: enabled, result: status);
    _record(entry.kind.title, '$status ${entry.name}');
    notifyListeners();
  }

  void setPluginEnabled(String name, bool enabled) {
    final entry = items(ManagedKind.plugin)
        .where((entry) => entry.name == name)
        .firstOrNull;
    if (entry != null) setEnabled(entry.id, enabled);
  }

  void runCheck(int id, {required bool succeed}) {
    final entry = item(id);
    if (!connected || entry == null) return;
    final result = succeed ? '连接测试成功' : '连接测试失败：样例请求超时';
    _items[id] = entry._with(result: result, failed: !succeed);
    _record(
      entry.kind.title,
      '${entry.name} · $result',
      level: succeed ? 'INFO' : 'ERROR',
      call: true,
    );
    notifyListeners();
  }

  void report(int id, String result, {bool failed = false, bool call = false}) {
    final entry = item(id);
    if (!connected || entry == null) return;
    _items[id] = entry._with(result: result);
    _record(
      entry.kind.title,
      '${entry.name} · $result',
      level: failed ? 'WARN' : 'INFO',
      call: call,
    );
    notifyListeners();
  }

  void movePersona(int id, int direction) {
    final entry = item(id);
    if (!connected || entry?.kind != ManagedKind.persona) return;
    final order = _items.values.toList();
    final siblings = items(ManagedKind.persona)
        .where((other) => other.values['folder'] == entry!.values['folder'])
        .toList();
    final current = siblings.indexOf(entry!);
    final target = current + direction;
    if (target < 0 || target >= siblings.length) return;
    final from = order.indexOf(entry);
    final to = order.indexOf(siblings[target]);
    order[from] = siblings[target];
    order[to] = entry;
    _items
      ..clear()
      ..addEntries(order.map((entry) => MapEntry(entry.id, entry)));
    notifyListeners();
  }

  void registerPlatform(int id) {
    if (!connected || item(id)?.kind != ManagedKind.platform) return;
    _registeredPlatforms.add(id);
    report(id, '样例授权验证通过');
  }

  void receivePlatformCallback(int id) {
    final platform = item(id);
    if (!connected || platform?.kind != ManagedKind.platform) return;
    if (!isPlatformRegistered(id) || !platform!.enabled || platform.failed) {
      report(id, '回调未处理：请先验证授权并检查平台状态', failed: true);
      return;
    }
    _platformCallbacks.update(id, (count) => count + 1, ifAbsent: () => 1);
    report(id, '已收到样例 Webhook 消息', call: true);
  }

  bool installPlugin(String name, String origin) {
    if (!connected || name.trim().isEmpty) return false;
    final existing = items(ManagedKind.plugin).any((item) => item.name == name);
    if (existing) return false;
    _add(
      ManagedKind.plugin,
      name,
      enabled: false,
      origin: origin,
      result: '样例安装完成',
    );
    _record('插件', '已安装 $name');
    notifyListeners();
    return true;
  }

  void reloadPlugin(int id, {bool update = false}) {
    final entry = item(id);
    if (!connected || entry?.kind != ManagedKind.plugin) return;
    final plugin = entry!;
    final status = update ? '样例版本已更新' : '插件已重载';
    _items[id] = plugin._with(
      failed: false,
      version: plugin.version + (update ? 1 : 0),
      result: status,
    );
    _record('插件', '${plugin.name} · $status');
    notifyListeners();
  }

  void setPluginOrigin(int id, String origin) {
    final entry = item(id);
    if (!connected || entry?.kind != ManagedKind.plugin) return;
    _items[id] = entry!._with(origin: origin);
    notifyListeners();
  }

  void togglePluginFile(int id, String name, {required bool remove}) {
    if (!connected || item(id)?.kind != ManagedKind.plugin) return;
    final files = _pluginFiles.putIfAbsent(id, () => {});
    remove ? files.remove(name) : files.add(name);
    report(id, remove ? '配置文件已移除' : '配置文件已添加');
  }

  void setMarketSource(int id) {
    if (item(id)?.kind != ManagedKind.marketSource || _marketSource == id) {
      return;
    }
    _marketSource = id;
    notifyListeners();
  }

  void reorderMarketSource(int id) {
    if (!connected || item(id)?.kind != ManagedKind.marketSource) return;
    final source = _items.remove(id)!;
    final remaining = Map<int, ManagedItem>.of(_items);
    _items
      ..clear()
      ..[id] = source
      ..addAll(remaining);
    notifyListeners();
  }

  void addChecklistEntry(int id, String text) {
    if (item(id)?.kind != ManagedKind.plugin) return;
    if (_viewChecklists.putIfAbsent(id, () => {}).add(text)) notifyListeners();
  }

  void syncMcp() {
    if (!connected) return;
    if (!items(ManagedKind.mcp).any((item) => item.name == 'ModelScope 样例服务')) {
      _add(ManagedKind.mcp, 'ModelScope 样例服务', values: {'transport': 'SSE'});
    }
    _record('MCP', '已同步 ModelScope 样例目录');
    notifyListeners();
  }

  int importSkills() {
    if (!connected) return 0;
    final names = items(ManagedKind.skill).map((item) => item.name).toSet();
    final additions = [
      '会议整理',
      '待办提取',
    ].where((name) => !names.contains(name)).toList();
    for (final name in additions) {
      _add(ManagedKind.skill, name, values: {'file': '# $name\n从样例文本中提取行动项。'});
    }
    if (additions.isNotEmpty) {
      _record('Skills', '导入 ${additions.length} 个样例包');
      notifyListeners();
    }
    return additions.length;
  }

  void neoAction(String action, {int? version}) {
    if (!connected) return;
    switch (action) {
      case 'evaluate':
        if (!_neoCandidate) return;
        _neoEvaluated = true;
      case 'promote':
        if (!_neoCandidate || !_neoEvaluated) return;
        _neoActive = 2;
        _neoReleases.add(2);
        _neoCandidate = false;
        _neoEvaluated = false;
      case 'sync':
        if (_neoReleases.contains(2)) return;
        _neoCandidate = true;
        _neoEvaluated = false;
      case 'rollback':
        if (!_neoReleases.contains(version)) return;
        _neoActive = version;
      case 'deleteRelease':
        if (version == _neoActive) return;
        _neoReleases.remove(version);
      case 'deleteCandidate':
        _neoCandidate = false;
        _neoEvaluated = false;
    }
    notifyListeners();
  }

  void selectTemplate(int? id) {
    if (!connected) return;
    if (id == null) {
      final existing = items(ManagedKind.template)
          .where((item) => item.name == '默认模板')
          .firstOrNull;
      final defaults = managedDefaults(managedFields(ManagedKind.template));
      final entry = existing == null
          ? _add(ManagedKind.template, '默认模板')
          : existing._with(values: {...defaults, 'name': '默认模板'});
      _items[entry.id] = entry;
      _activeTemplate = entry.id;
    } else if (item(id)?.kind == ManagedKind.template) {
      _activeTemplate = id;
    }
    notifyListeners();
  }

  void startImport(int base, List<KnowledgeSample> samples, {String? url}) {
    final kind = item(base)?.kind;
    if (!connected ||
        (kind != ManagedKind.knowledge &&
            kind != ManagedKind.alkaidCollection) ||
        samples.isEmpty) {
      return;
    }
    if (url != null && !isDemoUrl(url)) return;
    final task = KnowledgeImport(
      _nextId++,
      base,
      List.unmodifiable(samples),
      url,
    );
    _imports[task.id] = task;
    _runImport(task);
  }

  void _runImport(KnowledgeImport task) {
    task._canceled = false;
    task._progress = 0;
    _importTimers[task.id] = Timer.periodic(importInterval, (timer) {
      task._progress += 25;
      if (task.progress == 100) {
        _importTimers.remove(task.id)?.cancel();
        for (final sample in task.samples) {
          _addDocument(task.base, sample, url: task.url);
        }
        final destination = item(task.base)!;
        _record(destination.kind.title, '${destination.name} · 已完成样例导入');
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void cancelImport(int id) {
    final task = _imports[id];
    if (task == null || !task.active) return;
    _importTimers.remove(id)?.cancel();
    task._canceled = true;
    notifyListeners();
  }

  void retryImport(int id) {
    final task = _imports[id];
    if (connected && task != null && task.canceled) _runImport(task);
  }

  void _addDocument(int base, KnowledgeSample sample, {String? url}) {
    final name = url ?? sample.name;
    final entries = documents(base).toList();
    if (entries.any((entry) => entry.name == name)) return;
    final document = ManagedDocument(_nextId++, base, name, sample.chunks);
    _documents[document.id] = document;
  }

  void removeDocument(int id) {
    if (!connected || _documents.remove(id) == null) return;
    notifyListeners();
  }

  void removeChunk(int id, int chunk) {
    final document = _documents[id];
    if (!connected || document == null || !document.chunks.containsKey(chunk)) {
      return;
    }
    _documents[id] = ManagedDocument._(
      id,
      document.base,
      document.name,
      Map.unmodifiable({...document.chunks}..remove(chunk)),
    );
    notifyListeners();
  }

  List<ManagedHit> search(int base, String query) {
    final terms = query
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList();
    if (terms.isEmpty) return [];
    final hits = <ManagedHit>[];
    for (final document in documents(base)) {
      for (final chunk in document.chunks.entries) {
        final text = chunk.value.toLowerCase();
        final matches = terms.where(text.contains).length;
        if (matches > 0) {
          hits.add((
            document: document,
            chunk: chunk.key,
            text: chunk.value,
            score: matches / terms.length,
          ));
        }
      }
    }
    return hits..sort((a, b) => b.score.compareTo(a.score));
  }

  void setTraceEnabled(bool enabled) {
    if (!connected || _traceEnabled == enabled) return;
    _traceEnabled = enabled;
    notifyListeners();
  }

  void _record(
    String source,
    String message, {
    String level = 'INFO',
    DateTime? at,
    bool call = false,
  }) {
    final isError = level == 'ERROR';
    int? trace;
    if (call && traceEnabled) {
      trace = _nextId++;
      _traces[trace] = (
        id: trace,
        name: message,
        failed: isError,
        spans: [
          (name: '接收请求', detail: source, ms: 24),
          (
            name: '模型调用',
            detail: isError ? '样例模型超时' : '样例模型完成',
            ms: isError ? 1200 : 310,
          ),
          (
            name: '插件处理',
            detail: isError ? '超时后跳过插件处理' : '样例处理完成',
            ms: isError ? 0 : 42,
          ),
        ],
      );
    }
    _logs.add((
      id: _nextId++,
      at: at ?? _now,
      level: level,
      source: source,
      message: message,
      trace: trace,
    ));
  }

  void _cancelImports() {
    for (final timer in _importTimers.values) {
      timer.cancel();
    }
    _importTimers.clear();
  }

  @override
  void dispose() {
    _cancelImports();
    super.dispose();
  }
}
