// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/management/live_core_management_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import 'config_metadata.dart';
import 'managed_form.dart';

typedef AdminOperation = Future<void> Function();
typedef AdminRunner = Future<void> Function(AdminOperation);
// Call changed after a write that affects the parent list.
typedef AdminItemOpener<T> = Future<void> Function(
  BuildContext context,
  T item,
  VoidCallback changed,
);
typedef AdminRows = List<Widget> Function(
  BuildContext,
  AdminRunner,
  VoidCallback,
);

Future<void> waitForAdminRead(Future<Object?> read) async {
  try {
    await read;
  } catch (_) {
    // DashboardData shows the error and retry action for this read.
  }
}

class _AdminConfigConflict implements Exception {
  const _AdminConfigConflict();
  static const message = '服务器配置已更新。请重新打开页面并载入最新配置。';
}

Object? _sortedJson(Object? value) => switch (value) {
  Map<String, dynamic>() => {
    for (final key in (value.keys.toList()..sort()))
      key: _sortedJson(value[key]),
  },
  List() => value.map(_sortedJson).toList(),
  _ => value,
};

void requireSameConfig(Object? expected, Object? latest) {
  if (jsonEncode(_sortedJson(expected)) != jsonEncode(_sortedJson(latest))) {
    throw const _AdminConfigConflict();
  }
}

class LiveAdminCatalog<T> extends StatefulWidget {
  const LiveAdminCatalog({
    super.key,
    required this.title,
    required this.load,
    required this.name,
    this.open,
    this.detail,
    this.controls,
    this.onChanged,
  });

  final String title;
  final Future<List<T>> Function() load;
  final String Function(T) name;
  final String? Function(T)? detail;
  final AdminItemOpener<T>? open;
  final AdminRows? controls;
  final VoidCallback? onChanged;

  @override
  State<LiveAdminCatalog<T>> createState() => _LiveAdminCatalogState<T>();
}

class _LiveAdminCatalogState<T> extends State<LiveAdminCatalog<T>> {
  Future<List<T>>? _items;
  int? _loadedLease;
  bool _online = true;
  bool _busy = false;
  bool _needsReload = false;
  String _query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final connection = DashboardConnectionScope.maybeOf(context);
    _online = connection == null || connection.lease != null;
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;
    final lease = connection?.lease;
    if (_online && (_items == null || (visible && lease != _loadedLease))) {
      _loadedLease = lease;
      final read = _items = Future.sync(widget.load);
      waitForAdminRead(read);
    }
  }

  Future<void> _refresh() async {
    if (!mounted || !_online) return;
    final read = Future.sync(widget.load);
    setState(() {
      _items = read;
    });
    await waitForAdminRead(read);
  }

  void _changed() {
    if (!mounted) return;
    if (_busy) {
      _needsReload = true;
      return;
    }
    _refresh();
    widget.onChanged?.call();
  }

  Future<void> _run(AdminOperation action) async {
    if (_busy || !_online) return;
    setState(() => _busy = true);
    try {
      await action();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
      if (error.problem == AstrBotApiProblem.resultUnknown) _changed();
    } on FormatException {
      if (mounted) await dashboardMessage(context, '输入格式无效。');
    } on _AdminConfigConflict {
      if (mounted)
        await dashboardMessage(context, _AdminConfigConflict.message);
    } finally {
      if (mounted) {
        final reload = _needsReload;
        _needsReload = false;
        setState(() => _busy = false);
        if (reload) _changed();
      }
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    onRefresh: _refresh,
    trailing: _busy ? const CupertinoActivityIndicator() : null,
    sections: [
      if (!_online)
        PreviewSection(
          rows: [PreviewRow(label: _items == null ? '等待面板连接' : '显示上次读取的数据')],
        ),
      if (_online && widget.controls != null)
        PreviewSection(rows: widget.controls!(context, _run, _changed)),
      CupertinoSearchTextField(
        key: const ValueKey('resource-search'),
        placeholder: '搜索${widget.title}',
        onChanged: (text) => setState(() => _query = text.trim().toLowerCase()),
      ),
      if (_items case final items?)
        DashboardData(
          key: const ValueKey('resources'),
          future: items,
          onRetry: _online ? _refresh : null,
          keepDataOnError: true,
          builder: (_, entries) {
            final visible = entries
                .where(
                  (item) =>
                      '${widget.name(item)} ${widget.detail?.call(item) ?? ''}'
                          .toLowerCase()
                          .contains(_query),
                )
                .toList();
            return PreviewSection(
              rows: [
                if (visible.isEmpty)
                  PreviewRow(label: entries.isEmpty ? '暂无记录' : '没有匹配的记录'),
                for (final item in visible)
                  PreviewRow(
                    label: widget.name(item),
                    detail: widget.detail?.call(item),
                    onTap: !_busy && _online && widget.open != null
                        ? () =>
                              _run(() => widget.open!(context, item, _changed))
                        : null,
                  ),
              ],
            );
          },
        ),
    ],
  );
}

Future<void> openAdminActions(
  BuildContext context,
  String title,
  AdminRows rows, {
  VoidCallback? onResultUnknown,
}) => pushPreviewPage(
  context,
  title: title,
  builder: (_) =>
      _AdminActions(title: title, rows: rows, onResultUnknown: onResultUnknown),
);

class _AdminActions extends StatefulWidget {
  const _AdminActions({
    required this.title,
    required this.rows,
    this.onResultUnknown,
  });
  final String title;
  final AdminRows rows;
  final VoidCallback? onResultUnknown;

  @override
  State<_AdminActions> createState() => _AdminActionsState();
}

class _AdminActionsState extends State<_AdminActions> {
  bool _busy = false;
  String? _uncertainOutcome;

  Future<void> _run(AdminOperation action) async {
    if (_busy) return;
    final connection = context
        .getInheritedWidgetOfExactType<DashboardConnectionScope>();
    if (connection != null && connection.lease == null) {
      await dashboardMessage(context, AstrBotApiProblem.unavailable.message);
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
    } on AstrBotApiException catch (error) {
      if (error.problem == AstrBotApiProblem.resultUnknown) {
        widget.onResultUnknown?.call();
        if (mounted) setState(() => _uncertainOutcome = error.problem.message);
      }
      if (mounted) await dashboardMessage(context, error.problem.message);
    } on FormatException {
      if (mounted) await dashboardMessage(context, '输入格式无效。');
    } on _AdminConfigConflict {
      if (mounted)
        await dashboardMessage(context, _AdminConfigConflict.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    sections: [
      if (_busy) const Center(child: CupertinoActivityIndicator()),
      if (_uncertainOutcome case final message?) ManagedFeedback(message),
      PreviewSection(
        rows: widget.rows(context, _run, () {
          if (mounted) setState(() {});
        }),
      ),
    ],
  );
}

Future<T?> adminInput<T>(
  BuildContext context,
  String title, {
  String initial = '',
  bool secret = false,
  bool multiline = false,
  T Function(String)? parse,
}) => showCupertinoDialog<T>(
  context: context,
  builder: (_) => _AdminInput<T>(
    title: title,
    initial: initial,
    secret: secret,
    multiline: multiline,
    parse: parse,
  ),
);

class _AdminInput<T> extends StatefulWidget {
  const _AdminInput({
    required this.title,
    required this.initial,
    required this.secret,
    required this.multiline,
    this.parse,
  });
  final String title;
  final String initial;
  final bool secret;
  final bool multiline;
  final T Function(String)? parse;

  @override
  State<_AdminInput<T>> createState() => _AdminInputState<T>();
}

class _AdminInputState<T> extends State<_AdminInput<T>> {
  late final _input = TextEditingController(text: widget.initial);
  bool _error = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _save() {
    try {
      final parser = widget.parse;
      final value = parser == null ? _input.text as T : parser(_input.text);
      Navigator.of(context).pop(value);
    } on FormatException {
      setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoAlertDialog(
    title: Text(widget.title),
    content: Column(
      children: [
        const SizedBox(height: 8),
        CupertinoTextField(
          controller: _input,
          autofocus: true,
          obscureText: widget.secret,
          autocorrect: !widget.secret,
          enableSuggestions: !widget.secret,
          enableIMEPersonalizedLearning: !widget.secret,
          minLines: widget.multiline ? 3 : 1,
          maxLines: widget.multiline ? 10 : 1,
          onChanged: (_) {
            if (_error) setState(() => _error = false);
          },
          onSubmitted: widget.multiline ? null : (_) => _save(),
        ),
        if (_error) const Text('请输入有效的值。'),
      ],
    ),
    actions: [
      CupertinoDialogAction(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      CupertinoDialogAction(onPressed: _save, child: const Text('确定')),
    ],
  );
}

typedef AdminSave = Future<void> Function(ConfigMap);
typedef AdminFilePicker = Future<List<String>?> Function(
  BuildContext,
  String,
  Object?,
);

Future<bool> editLiveConfiguration(
  BuildContext context,
  String title,
  ConfigEditorData config,
  AdminSave save, {
  AdminFilePicker? files,
  ConfigMap pluginTranslations = const {},
  VoidCallback? onResultUnknown,
  bool core = false,
}) async {
  final catalogs = await ConfigText.load(DefaultAssetBundle.of(context));
  if (!context.mounted) return false;
  final locale = View.of(context).platformDispatcher.locale.languageCode == 'en'
      ? 'en-US'
      : 'zh-CN';
  return await Navigator.of(context).push<bool>(
        CupertinoPageRoute(
          fullscreenDialog: true,
          builder: (_) => _LiveConfigEditor(
            title: title,
            config: config,
            save: save,
            files: files,
            onResultUnknown: onResultUnknown,
            core: core,
            strings: ConfigText(catalogs, pluginTranslations, locale),
          ),
        ),
      ) ??
      false;
}

class _LiveConfigEditor extends StatefulWidget {
  const _LiveConfigEditor({
    required this.title,
    required this.config,
    required this.save,
    required this.core,
    required this.strings,
    this.files,
    this.onResultUnknown,
  });
  final String title;
  final ConfigEditorData config;
  final AdminSave save;
  final AdminFilePicker? files;
  final VoidCallback? onResultUnknown;
  final bool core;
  final ConfigText strings;

  @override
  State<_LiveConfigEditor> createState() => _LiveConfigEditorState();
}

class _LiveConfigEditorState extends State<_LiveConfigEditor> {
  late final ConfigMap _draft = _copy(widget.config.values);
  bool _saving = false;
  String? _problem;
  String _query = '';
  final _expanded = <String>{};

  static ConfigMap _copy(ConfigMap data) =>
      managementObject(jsonDecode(jsonEncode(data)));

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      await widget.save(_copy(_draft));
      if (mounted) Navigator.of(context).pop(true);
    } on AstrBotApiException catch (error) {
      if (error.problem == AstrBotApiProblem.resultUnknown) {
        widget.onResultUnknown?.call();
      }
      if (mounted) setState(() => _problem = error.problem.message);
    } on _AdminConfigConflict {
      if (mounted) setState(() => _problem = _AdminConfigConflict.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _locked(String dotted, ConfigMap meta) =>
      meta['readonly'] == true ||
      meta['read_only'] == true ||
      widget.core &&
          (const {
                'dashboard.totp',
                'dashboard.username',
                'dashboard.password',
                'dashboard.jwt_secret',
                'platform',
                'provider',
                'provider_sources',
              }.contains(dotted) ||
              dotted.startsWith('dashboard.totp.') ||
              meta['_special'] == 'dashboard_totp_manager');

  static bool _secret(String dotted, ConfigMap meta) =>
      meta['type'] == 'secret_dict' ||
      meta['secret'] == true ||
      meta['obscure'] == true ||
      meta['input_type'] == 'password' ||
      _sensitive(dotted);

  Widget _field(ConfigField field) {
    final (:path, :metadata, :value, :parents, advanced: _) = field;
    final meta = metadata;
    final dotted = path.join('.');
    final strings = widget.strings;
    final label =
        strings.text(path, 'description', meta['description']) ??
        strings.text(path, 'name', meta['name']) ??
        path.last;
    final hint = strings.text(path, 'hint', meta['hint']);
    final detail = [...parents, if (hint != null) hint];
    final type = managementText(meta['type']);
    final secretMap = type == 'secret_dict';
    final secret = _secret(dotted, meta);
    final options = meta['options'];

    void change(Object? next) => setState(() {
      if (meta['_special'] == 'agent_runtime' && value != next) {
        final defaults = managementOptional(meta['runtime_defaults']);
        if (defaults[next] case final ConfigMap config) {
          setConfigValue(_draft, [
            ...path.take(path.length - 1),
            'config',
          ], _copy(config));
        }
      }
      setConfigValue(_draft, path, next);
      _problem = null;
    });
    if (_locked(dotted, meta) ||
        !secretMap && (secret && value is Map || _containsSecret(value))) {
      return PreviewRow(label: label, detail: hint ?? dotted, value: '由服务端配置');
    } else if (!secret &&
        (type == 'bool' || type == 'boolean' || value is bool)) {
      return ManagedSwitch(
        label: label,
        detail: detail.isEmpty ? null : detail.join(' · '),
        value: value == true,
        onChanged: _saving ? null : change,
      );
    } else {
      final optionIndex = options is List
          ? options.indexWhere((item) => _optionValue(item) == value)
          : -1;
      return PreviewRow(
        label: label,
        detail: detail.isEmpty
            ? (dotted == label ? null : dotted)
            : detail.join(' · '),
        value: secret
            ? (value == null || value == '' ? '未设置' : '已设置')
            : optionIndex < 0
            ? _summary(value)
            : _optionLabel(field, optionIndex, (options as List)[optionIndex]),
        onTap: _saving
            ? null
            : () async {
                if (type == 'file' && widget.files != null) {
                  try {
                    final next = await widget.files!(context, dotted, value);
                    if (next != null && mounted) change(next);
                  } on AstrBotApiException catch (error) {
                    if (mounted)
                      setState(() => _problem = error.problem.message);
                  }
                  return;
                }
                if (!secret &&
                    options is List &&
                    options.isNotEmpty &&
                    type != 'file') {
                  await _pickOptions(
                    field,
                    label,
                    options,
                    change,
                    multiple: value is List || type == 'list',
                  );
                  return;
                }
                final jsonField =
                    value is List ||
                    const {'list', 'file', 'template_list'}.contains(type);
                final dict = type == 'dict';
                final multiline = jsonField || dict || type == 'text';
                final current = secret
                    ? ''
                    : jsonField || dict
                    ? const JsonEncoder.withIndent('  ')
                          .convert(value ?? (dict ? const {} : const []))
                    : value?.toString() ?? '';
                final next = await adminInput<Object>(
                  context,
                  label,
                  initial: current,
                  secret: secret,
                  multiline: multiline && !secret,
                  parse: (text) {
                    if (secretMap) {
                      if (text.trim().isEmpty) return <String, dynamic>{};
                      final decoded = jsonDecode(text);
                      if (decoded is! ConfigMap ||
                          decoded.values.any((value) => value is! String)) {
                        throw const FormatException();
                      }
                      return decoded;
                    }
                    if (secret && text.isEmpty) {
                      if (jsonField) return <Object>[];
                      return '';
                    }
                    if (jsonField) {
                      if (secret)
                        return text
                            .split(',')
                            .map((value) => value.trim())
                            .where((value) => value.isNotEmpty)
                            .toList();
                      final decoded = jsonDecode(text);
                      if (decoded is! List) throw const FormatException();
                      return decoded;
                    }
                    if (dict) {
                      final decoded = jsonDecode(text);
                      if (decoded is! ConfigMap) throw const FormatException();
                      return decoded;
                    }
                    if (type == 'int' || type == null && value is int)
                      return int.parse(text);
                    if (type == 'float' || type == 'number' || value is num) {
                      final parsed = num.parse(text);
                      if (!parsed.isFinite) throw const FormatException();
                      return parsed;
                    }
                    return text;
                  },
                );
                if (next == null || !mounted) return;
                final clearing =
                    next == '' ||
                    next is List && next.isEmpty ||
                    next is Map && next.isEmpty;
                if (secret &&
                    clearing &&
                    value != null &&
                    value != '' &&
                    !await confirmChatDelete(
                      context,
                      '清除现有值？',
                      label,
                      confirmLabel: '清除',
                    ))
                  return;
                if (mounted) change(next);
              },
      );
    }
  }

  static Object? _optionValue(Object? item) =>
      item is Map ? item['value'] : item;

  String _optionLabel(ConfigField field, int index, Object? item) =>
      widget.strings.option(
        field,
        'labels',
        index,
        fallback: item is Map
            ? '${item['title'] ?? item['label'] ?? item['value']}'
            : '$item',
      );

  Future<void> _pickOptions(
    ConfigField field,
    String title,
    List options,
    ValueChanged<Object?> change, {
    required bool multiple,
  }) async {
    final picked = await Navigator.of(context).push<List<Object?>>(
      CupertinoPageRoute(
        builder: (_) => _ConfigOptionsPage(
          title: title,
          selected: multiple
              ? (field.value is List ? List.of(field.value as List) : [])
              : [field.value],
          multiple: multiple,
          options: [
            for (final (index, item) in options.indexed)
              (
                label: _optionLabel(field, index, item),
                hint: widget.strings.option(field, 'subtitles', index),
                value: _optionValue(item),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) change(multiple ? picked : picked.single);
  }

  static bool _sensitive(String path) => RegExp(
    r'(^|[._-])(api[_-]?keys?|access[_-]?keys?|key|token|secret|password|passwd|private[_-]?key|authorization|credentials?|cookie|recovery[_-]?code)([._-]|$)',
    caseSensitive: false,
  ).hasMatch(path);

  static bool _containsSecret(Object? value) => switch (value) {
    Map() => value.entries.any(
      (item) => _sensitive('${item.key}') || _containsSecret(item.value),
    ),
    List() => value.any(_containsSecret),
    _ => false,
  };

  static String? _summary(Object? value) => switch (value) {
    null => null,
    List() => '${value.length} 项',
    String() =>
      value.length <= 30
          ? value
          : '${String.fromCharCodes(value.runes.take(27))}…',
    _ => '$value',
  };

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];
    for (final section in configSections(
      _draft,
      widget.config.schema,
      widget.strings,
      canExpand: (path, meta, _) {
        final dotted = path.join('.');
        return !_locked(dotted, meta) &&
            !_secret(dotted, meta) &&
            meta['type'] != 'dict';
      },
    )) {
      final fields = section.fields.where(
        (field) => widget.strings.matches(field, _query),
      );
      final hasAdvanced = fields.any((field) => field.advanced);
      final expanded = _expanded.contains(section.id) || _query.isNotEmpty;
      if (fields.isEmpty) continue;
      sections.add(
        PreviewSection(
          key: ValueKey(section.id),
          title: section.title,
          rows: [
            if (section.hint case final hint?) ManagedFeedback(hint),
            for (final field in fields)
              if (!field.advanced || expanded) _field(field),
            if (hasAdvanced && _query.isEmpty)
              PreviewRow(
                label: expanded ? '收起高级字段' : '显示高级字段',
                onTap: () => setState(() {
                  if (!_expanded.remove(section.id)) _expanded.add(section.id);
                }),
              ),
          ],
        ),
      );
    }
    return PopScope(
      canPop: !_saving,
      child: PreviewPage(
        title: widget.title,
        leading: CupertinoButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          padding: EdgeInsets.zero,
          child: const Text('关闭'),
        ),
        trailing: CupertinoButton(
          onPressed: _saving ? null : _save,
          padding: EdgeInsets.zero,
          child: const Text('保存'),
        ),
        sections: [
          CupertinoSearchTextField(
            placeholder: '搜索配置字段',
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          if (_saving) const Center(child: CupertinoActivityIndicator()),
          if (_problem case final problem?) ManagedFeedback(problem),
          if (sections.isEmpty)
            const PreviewSection(rows: [PreviewRow(label: '没有可编辑的字段')]),
          ...sections,
        ],
      ),
    );
  }
}

class _ConfigOptionsPage extends StatefulWidget {
  const _ConfigOptionsPage({
    required this.title,
    required this.options,
    required this.selected,
    required this.multiple,
  });

  final String title;
  final List<({String label, String hint, Object? value})> options;
  final List<Object?> selected;
  final bool multiple;

  @override
  State<_ConfigOptionsPage> createState() => _ConfigOptionsPageState();
}

class _ConfigOptionsPageState extends State<_ConfigOptionsPage> {
  late final _selected = List<Object?>.of(widget.selected);

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    trailing: widget.multiple
        ? CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: () => Navigator.of(context).pop(_selected),
            child: const Text('完成'),
          )
        : null,
    sections: [
      PreviewSection(
        rows: [
          for (final option in widget.options)
            PreviewRow(
              label: option.label,
              detail: option.hint.isEmpty ? null : option.hint,
              selected: _selected.contains(option.value),
              onTap: () {
                if (!widget.multiple) {
                  Navigator.of(context).pop([option.value]);
                } else {
                  setState(() {
                    if (!_selected.remove(option.value))
                      _selected.add(option.value);
                  });
                }
              },
            ),
        ],
      ),
    ],
  );
}
