// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/conversations/chat_models.dart';
import '../../data/conversations/chat_records_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'chat_controls.dart';

Future<void> openLiveConversationGroups(
  BuildContext context,
  DashboardSession session,
) => pushPreviewPage(
  context,
  title: '会话分组',
  builder: (_) => _GroupsPage(session.chatRecords),
);

class _GroupsPage extends StatefulWidget {
  const _GroupsPage(this.repo);
  final ChatRecordsRepository repo;

  @override
  State<_GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<_GroupsPage> {
  late Future<List<SessionGroup>> _groups = widget.repo.groups();
  bool _busy = false;
  void _reload() => setState(() => _groups = widget.repo.groups());

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _reload();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manage(SessionGroup group) => _change(() async {
    final action = await chatOptions(context, group.name, {
      'members': '查看成员',
      'add': '添加成员',
      'rename': '重命名',
      'delete': '删除分组',
    });
    if (!mounted) return;
    switch (action) {
      case 'members':
        await pushPreviewPage(
          context,
          title: group.name,
          builder: (_) => _MembersPage(widget.repo, group),
        );
      case 'add':
        final origin = await pickLiveOrigin(
          context,
          widget.repo,
          exclude: group.members.toSet(),
        );
        if (origin != null && mounted)
          await widget.repo.saveGroup(id: group.id, add: [origin]);
      case 'rename':
        final name = await chatText(context, '分组名称', initial: group.name);
        if (name != null && mounted)
          await widget.repo.saveGroup(id: group.id, name: name);
      case 'delete':
        if (await confirmChatDelete(
              context,
              '删除分组？',
              '将删除「${group.name}」分组。',
            ) &&
            mounted) {
          await widget.repo.deleteGroup(group.id);
        }
    }
  });

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '会话分组',
    trailing: ChatIconButton(
      label: '新建分组',
      icon: CupertinoIcons.add,
      onPressed: _busy
          ? null
          : () => _change(() async {
              final name = await chatText(context, '新建分组');
              if (name != null && mounted)
                await widget.repo.saveGroup(name: name);
            }),
    ),
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(
            label: '会话配置规则',
            onTap: () => pushPreviewPage(
              context,
              title: '会话配置规则',
              builder: (_) => _RulesPage(widget.repo),
            ),
          ),
        ],
      ),
      DashboardData(
        future: _groups,
        onRetry: _reload,
        builder: (context, groups) => PreviewSection(
          rows: [
            if (groups.isEmpty) const PreviewRow(label: '暂无分组'),
            for (final group in groups)
              PreviewRow(
                label: group.name,
                value: '${group.members.length} 项',
                onTap: _busy ? null : () => _manage(group),
              ),
          ],
        ),
      ),
    ],
  );
}

class _MembersPage extends StatefulWidget {
  const _MembersPage(this.repo, this.group);
  final ChatRecordsRepository repo;
  final SessionGroup group;

  @override
  State<_MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<_MembersPage> {
  late final _members = widget.group.members.toList();
  bool _busy = false;

  Future<void> _remove(String origin) async {
    if (_busy) return;
    final confirmed = await confirmChatDelete(context, '移出分组？', origin);
    if (!confirmed || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.repo.saveGroup(id: widget.group.id, remove: [origin]);
      if (mounted) setState(() => _members.remove(origin));
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.group.name,
    sections: [
      PreviewSection(
        rows: [
          if (_members.isEmpty) const PreviewRow(label: '暂无成员'),
          for (final member in _members)
            PreviewRow(
              label: member,
              value: '移出',
              onTap: _busy ? null : () => _remove(member),
            ),
        ],
      ),
    ],
  );
}

Future<String?> pickLiveOrigin(
  BuildContext context,
  ChatRecordsRepository repo, {
  Set<String> exclude = const {},
  String? platform,
}) => Navigator.of(context).push<String>(
  CupertinoPageRoute(
    title: '选择会话',
    builder: (_) => _OriginPage(repo, exclude, platform),
  ),
);

class _OriginPage extends StatefulWidget {
  const _OriginPage(this.repo, this.exclude, this.platform);
  final ChatRecordsRepository repo;
  final Set<String> exclude;
  final String? platform;

  @override
  State<_OriginPage> createState() => _OriginPageState();
}

class _OriginPageState extends State<_OriginPage> {
  late Future<Map<String, String>> _items = _fetch('');
  String _query = '';

  Future<Map<String, String>> _fetch(String query) async {
    if (query.isEmpty) {
      return {
        for (final origin in await widget.repo.activeOrigins()) origin: origin,
      };
    }
    final senders = await widget.repo.findSenders(query);
    final all = await widget.repo.activeOrigins();
    return {
      for (final origin in all)
        if (origin.toLowerCase().contains(query.toLowerCase())) origin: origin,
      for (final item in senders)
        if (chatString(item['umo']) case final origin?)
          origin:
              chatString(item['sender_name']) ??
              chatString(item['sender_id']) ??
              origin,
    };
  }

  void _reload() => setState(() => _items = _fetch(_query));

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '选择会话',
    sections: [
      CupertinoSearchTextField(
        placeholder: '按会话或发送者搜索',
        onSubmitted: (text) {
          _query = text.trim();
          _reload();
        },
      ),
      DashboardData(
        future: _items,
        onRetry: _reload,
        builder: (context, origins) {
          final platform = widget.platform;
          final entries = origins.entries
              .where(
                (entry) =>
                    !widget.exclude.contains(entry.key) &&
                    (platform == null || entry.key.startsWith('$platform:')),
              )
              .toList();
          return PreviewSection(
            rows: [
              if (entries.isEmpty) const PreviewRow(label: '没有匹配的会话'),
              for (final entry in entries)
                PreviewRow(
                  label: entry.value,
                  detail: entry.value != entry.key ? entry.key : null,
                  onTap: () => Navigator.of(context).pop(entry.key),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _RulesPage extends StatefulWidget {
  const _RulesPage(this.repo);
  final ChatRecordsRepository repo;

  @override
  State<_RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<_RulesPage> {
  int _page = 1;
  String _query = '';
  late Future<({List<Map<String, dynamic>> records, bool more})> _rules =
      _fetch();

  Future<({List<Map<String, dynamic>> records, bool more})> _fetch() =>
      widget.repo.rules(_page, _query);
  void _reload() => setState(() => _rules = _fetch());

  Future<void> _open(String origin) async {
    await pushPreviewPage(
      context,
      title: '会话覆盖配置',
      builder: (_) => _OverridesPage(widget.repo, origin),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '会话配置规则',
    trailing: ChatIconButton(
      label: '选择会话',
      icon: CupertinoIcons.add,
      onPressed: () async {
        final origin = await pickLiveOrigin(context, widget.repo);
        if (origin != null && mounted) await _open(origin);
      },
    ),
    sections: [
      CupertinoSearchTextField(
        placeholder: '搜索会话规则',
        onSubmitted: (text) {
          _query = text.trim();
          _page = 1;
          _reload();
        },
      ),
      DashboardData(
        future: _rules,
        onRetry: _reload,
        builder: (context, results) => PreviewSection(
          rows: [
            if (results.records.isEmpty) const PreviewRow(label: '暂无会话规则'),
            for (final row in results.records)
              if (chatString(row['umo']) case final origin?)
                PreviewRow(
                  label: chatString(row['display_name']) ?? origin,
                  onTap: () => _open(origin),
                ),
            if (_page > 1)
              PreviewRow(
                label: '上一页',
                onTap: () {
                  _page--;
                  _reload();
                },
              ),
            if (results.more)
              PreviewRow(
                label: '下一页',
                onTap: () {
                  _page++;
                  _reload();
                },
              ),
          ],
        ),
      ),
    ],
  );
}

class _OverridesPage extends StatefulWidget {
  const _OverridesPage(this.repo, this.origin);
  final ChatRecordsRepository repo;
  final String origin;

  @override
  State<_OverridesPage> createState() => _OverridesPageState();
}

class _OverridesPageState extends State<_OverridesPage> {
  static const _json = JsonEncoder.withIndent('  ');
  late Future<Map<String, dynamic>> _data = widget.repo.overrides(
    widget.origin,
  );
  bool _busy = false;
  void _reload() =>
      setState(() => _data = widget.repo.overrides(widget.origin));

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) _reload();
    } on FormatException {
      if (mounted) await dashboardMessage(context, '请输入有效的 JSON 对象。');
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '会话覆盖配置',
    sections: [
      DashboardData(
        future: _data,
        onRetry: _reload,
        builder: (context, data) => PreviewSection(
          rows: [
            PreviewRow(label: '会话', detail: widget.origin),
            PreviewRow(
              label: '查看继承值',
              onTap: () => openChatDocument(
                context,
                '继承值',
                _json.convert(data['inherited']),
              ),
            ),
            PreviewRow(
              label: '更新覆盖字段',
              onTap: _busy
                  ? null
                  : () => _change(() async {
                      final input = await chatText(
                        context,
                        '输入需更新的 JSON 对象',
                        initial: _json.convert(data['overrides'] ?? {}),
                      );
                      if (input == null || !mounted) return;
                      final parsed = jsonDecode(input);
                      if (parsed is! Map<String, dynamic>)
                        throw const FormatException();
                      await widget.repo.saveOverrides(widget.origin, parsed);
                    }),
            ),
            PreviewRow(
              label: '修改显示别名',
              onTap: _busy
                  ? null
                  : () => _change(() async {
                      final alias = await chatText(
                        context,
                        '会话别名',
                        initial: chatString(data['display_name']) ?? '',
                      );
                      if (alias != null && mounted)
                        await widget.repo.saveOverrides(
                          widget.origin,
                          {},
                          alias: alias,
                        );
                    }),
            ),
            PreviewRow(
              label: '清除全部覆盖值',
              onTap: _busy
                  ? null
                  : () => _change(() async {
                      if (await confirmChatDelete(
                            context,
                            '清除覆盖值？',
                            '此会话将恢复使用继承的设置。',
                          ) &&
                          mounted) {
                        await widget.repo.clearOverrides(widget.origin);
                      }
                    }),
            ),
          ],
        ),
      ),
    ],
  );
}
