// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'chat_controls.dart';
import 'live_chat_page.dart';
import 'live_chat_records.dart';

LiveChatSession? _sessionRecord(Map<String, dynamic> record) {
  final id = dashboardLabel(record['session_id']);
  if (id == null) return null;
  return (
    id: id,
    title: dashboardLabel(record['display_name']) ?? '新会话',
    platform: dashboardLabel(record['platform_id']),
  );
}

class LiveConversationsPage extends StatefulWidget {
  const LiveConversationsPage({
    super.key,
    required this.session,
    this.projectId,
    this.projectTitle,
  });

  final DashboardSession session;
  final String? projectId;
  final String? projectTitle;

  @override
  State<LiveConversationsPage> createState() => _LiveConversationsPageState();
}

class _LiveConversationsPageState extends State<LiveConversationsPage> {
  Future<List<LiveChatSession>>? _items;
  String _query = '';
  bool _creating = false;

  DashboardSession get _session => widget.session;

  Future<List<LiveChatSession>> _fetch() async {
    final project = widget.projectId;
    final response = await _session.api.request(
      project == null
          ? '/chat/sessions'
          : '/chat/projects/${dashboardSegment(project)}/sessions',
      query: project == null ? {'platform_id': 'webchat'} : null,
    );
    return [
      for (final row in dashboardRecords(
        response is Map ? response['items'] ?? response['sessions'] : response,
      ))
        ?_sessionRecord(row),
    ];
  }

  void _reload() => setState(() => _items = _fetch());

  Future<void> _create() async {
    if (_creating || !_session.online) return;
    setState(() => _creating = true);
    try {
      final record = _sessionRecord(
        dashboardObject(
          await _session.api.request(
            '/chat/sessions/new',
            retryOnReconnect: false,
          ),
        ),
      );
      if (record == null) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      if (widget.projectId case final project?) {
        await _session.api.request(
          '/chat/projects/${dashboardSegment(project)}/sessions/${dashboardSegment(record.id)}',
          method: DashboardMethod.post,
        );
      }
      if (mounted) await _open(record);
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _open(LiveChatSession entry) async {
    await pushPreviewPage(
      context,
      title: entry.title,
      builder: (_) => LiveChatPage(session: _session, entry: entry),
    );
    if (mounted && _session.authenticated) _reload();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    if (!_session.authenticated) {
      return const DashboardSignInPrompt(title: '会话');
    }
    final title = widget.projectTitle ?? '会话';
    return PreviewPage(
      title: title,
      trailing: ChatIconButton(
        label: '新建会话',
        icon: CupertinoIcons.square_pencil,
        onPressed: _creating || !_session.online ? null : _create,
      ),
      sections: [
        CupertinoSearchTextField(
          placeholder: '搜索会话',
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        if (widget.projectId == null)
          PreviewSection(
            rows: [
              PreviewRow(
                label: '项目',
                onTap: () => pushPreviewPage(
                  context,
                  title: '项目',
                  builder: (_) => _LiveProjectsPage(_session),
                ),
              ),
              PreviewRow(
                label: '历史会话',
                onTap: () => pushPreviewPage(
                  context,
                  title: '历史会话',
                  builder: (_) => _LiveHistoryPage(_session),
                ),
              ),
            ],
          ),
        if (widget.projectId case final project?)
          PreviewSection(
            rows: [
              PreviewRow(
                label: '工作区文件',
                onTap: () => openLiveWorkspace(context, _session, project),
              ),
            ],
          ),
        DashboardData(
          future: _items ??= _fetch(),
          onRetry: _reload,
          builder: (context, entries) {
            final matches = entries
                .where((entry) => entry.title.toLowerCase().contains(_query))
                .toList();
            return PreviewSection(
              title: '最近会话',
              rows: [
                if (matches.isEmpty)
                  PreviewRow(label: entries.isEmpty ? '暂无会话' : '没有匹配的会话'),
                for (final entry in matches)
                  PreviewRow(
                    label: entry.title,
                    detail: entry.platform,
                    onTap: () => _open(entry),
                  ),
                PreviewRow(label: '刷新列表', onTap: _reload),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _LiveProjectsPage extends StatefulWidget {
  const _LiveProjectsPage(this.session);

  final DashboardSession session;

  @override
  State<_LiveProjectsPage> createState() => _LiveProjectsPageState();
}

class _LiveProjectsPageState extends State<_LiveProjectsPage> {
  late Future<List<Map<String, dynamic>>> _projects = _fetch();
  bool _busy = false;

  Future<List<Map<String, dynamic>>> _fetch() async =>
      dashboardRecords(await widget.session.api.request('/chat/projects'));

  void _reload() => setState(() => _projects = _fetch());

  Future<void> _edit({String? id, String? title}) async {
    if (_busy) return;
    final input = await chatText(
      context,
      id == null ? '新建项目' : '重命名项目',
      initial: title ?? '',
    );
    if (input == null || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.session.api.request(
        id == null
            ? '/chat/projects'
            : '/chat/projects/${dashboardSegment(id)}',
        method: id == null ? DashboardMethod.post : DashboardMethod.patch,
        body: {'title': input},
      );
      if (mounted) _reload();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String id, String title) async {
    final action = await chatOptions(context, title, {
      'open': '打开项目',
      'rename': '重命名',
    });
    if (!mounted) return;
    switch (action) {
      case 'open':
        await pushPreviewPage(
          context,
          title: title,
          builder: (_) => LiveConversationsPage(
            session: widget.session,
            projectId: id,
            projectTitle: title,
          ),
        );
      case 'rename':
        await _edit(id: id, title: title);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '项目',
    trailing: ChatIconButton(
      label: '新建项目',
      icon: CupertinoIcons.add,
      onPressed: _busy ? null : _edit,
    ),
    sections: [
      DashboardData(
        future: _projects,
        onRetry: _reload,
        builder: (context, projects) => PreviewSection(
          rows: [
            if (projects.isEmpty) const PreviewRow(label: '暂无项目'),
            for (final project in projects)
              if (dashboardLabel(project['project_id']) case final id?)
                PreviewRow(
                  label: dashboardLabel(project['title']) ?? '未命名项目',
                  onTap: () =>
                      _open(id, dashboardLabel(project['title']) ?? '未命名项目'),
                ),
          ],
        ),
      ),
    ],
  );
}

class _LiveHistoryPage extends StatefulWidget {
  const _LiveHistoryPage(this.session);

  final DashboardSession session;

  @override
  State<_LiveHistoryPage> createState() => _LiveHistoryPageState();
}

class _LiveHistoryPageState extends State<_LiveHistoryPage> {
  late Future<List<Map<String, dynamic>>> _history = _fetch();
  String _query = '';
  int _page = 1;

  Future<List<Map<String, dynamic>>> _fetch() async {
    final response = dashboardObject(
      await widget.session.api.request(
        '/conversations',
        query: {
          'page': '$_page',
          'page_size': '25',
          'search': _query,
          'include_history': 'false',
        },
      ),
    );
    return dashboardRecords(
      response['items'] ?? response['conversations'] ?? response['data'],
    );
  }

  void _reload() => setState(() => _history = _fetch());

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '历史会话',
    sections: [
      CupertinoSearchTextField(
        placeholder: '搜索标题或消息',
        onSubmitted: (value) {
          _query = value.trim();
          _page = 1;
          _reload();
        },
      ),
      DashboardData(
        future: _history,
        onRetry: _reload,
        builder: (context, entries) => PreviewSection(
          rows: [
            if (entries.isEmpty) const PreviewRow(label: '暂无记录'),
            for (final entry in entries)
              PreviewRow(
                label:
                    dashboardLabel(entry['title']) ??
                    dashboardLabel(entry['display_name']) ??
                    '未命名会话',
                detail:
                    dashboardLabel(entry['nickname']) ??
                    dashboardLabel(entry['user_id']),
                value:
                    dashboardLabel(entry['platform_id']) ??
                    dashboardLabel(entry['platform']),
                onTap: () => openLiveHistory(context, widget.session, entry),
              ),
            if (_page > 1)
              PreviewRow(
                label: '上一页',
                onTap: () {
                  _page--;
                  _reload();
                },
              ),
            if (entries.length == 25)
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
