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
import 'chat_download.dart';
import 'live_conversations_page.dart';

Future<void> openLiveProjects(
  BuildContext context,
  DashboardSession session, {
  VoidCallback? onOpenWebUi,
}) => pushPreviewPage(
  context,
  title: '项目',
  builder: (_) => _ProjectsPage(session, onOpenWebUi),
);

class _ProjectsPage extends StatefulWidget {
  const _ProjectsPage(this.session, this.onOpenWebUi);
  final DashboardSession session;
  final VoidCallback? onOpenWebUi;

  @override
  State<_ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<_ProjectsPage> {
  late Future<List<ChatProject>> _items = _repo.projects();
  bool _busy = false;

  ChatRecordsRepository get _repo => widget.session.chatRecords;

  void _reload() => setState(() => _items = _repo.projects());

  Future<void> _edit(ChatProject? summary) async {
    final item = summary == null ? null : await _repo.project(summary.id);
    if (!mounted) return;
    final title = await chatText(
      context,
      item == null ? '新建项目' : '项目名称',
      initial: item?.title ?? '',
    );
    if (title == null || !mounted) return;
    final workspace = await chatOptions(context, '工作区位置', {
      'session': '每个会话独立',
      'project': '项目共用目录',
      'custom': '指定服务器目录',
    });
    if (workspace == null || !mounted) return;
    final path = workspace == 'custom'
        ? await chatText(context, '服务器目录路径', initial: item?.workspacePath ?? '')
        : null;
    if ((workspace == 'custom' && path == null) || !mounted) return;
    await _repo.saveProject(
      id: item?.id,
      title: title,
      workspaceType: workspace,
      workspacePath: path,
    );
    if (mounted) _reload();
  }

  Future<void> _projectOptions(ChatProject item) async {
    final action = await chatOptions(context, item.title, {
      'open': '打开项目',
      'edit': '编辑名称与工作区',
      'description': '修改项目描述',
      'delete': '删除项目',
    });
    if (!mounted) return;
    switch (action) {
      case 'open':
        await pushPreviewPage(
          context,
          title: item.title,
          builder: (_) => LiveConversationsPage(
            session: widget.session,
            projectId: item.id,
            projectTitle: item.title,
            onOpenWebUi: widget.onOpenWebUi,
          ),
        );
      case 'edit':
        await _edit(item);
      case 'description':
        final value = await chatText(
          context,
          '项目描述',
          initial: item.description ?? '',
        );
        if (!mounted || value == null) return;
        await _repo.saveProject(
          id: item.id,
          title: item.title,
          description: value,
        );
        if (mounted) _reload();
      case 'delete':
        if (!await confirmChatDelete(
              context,
              '删除项目？',
              '将删除「${item.title}」项目。',
            ) ||
            !mounted)
          return;
        await _repo.deleteProject(item.id);
        if (mounted) _reload();
    }
  }

  Future<void> _action(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '项目',
    trailing: ChatIconButton(
      label: '新建项目',
      icon: CupertinoIcons.add,
      onPressed: _busy ? null : () => _action(() => _edit(null)),
    ),
    sections: [
      DashboardData(
        future: _items,
        onRetry: _reload,
        builder: (context, projects) => PreviewSection(
          rows: [
            if (projects.isEmpty) const PreviewRow(label: '暂无项目'),
            for (final project in projects)
              PreviewRow(
                label: project.title,
                detail: project.description,
                onTap: _busy
                    ? null
                    : () => _action(() => _projectOptions(project)),
              ),
          ],
        ),
      ),
    ],
  );
}

Future<void> openLiveWorkspace(
  BuildContext context,
  DashboardSession session,
  String projectId, {
  String? sessionId,
}) => pushPreviewPage(
  context,
  title: '工作区文件',
  builder: (_) => _WorkspacePage(session, projectId, sessionId: sessionId),
);

class _WorkspacePage extends StatefulWidget {
  const _WorkspacePage(
    this.session,
    this.projectId, {
    this.sessionId,
    this.path = '',
  });
  final DashboardSession session;
  final String projectId;
  final String? sessionId;
  final String path;

  @override
  State<_WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<_WorkspacePage> {
  late Future<List<WorkspaceFile>> _files = _fetch();

  Future<List<WorkspaceFile>> _fetch() => widget.session.chatRecords.workspace(
    widget.projectId,
    widget.path,
    sessionId: widget.sessionId,
  );

  Future<void> _open(WorkspaceFile item) async {
    if (item.directory) {
      await pushPreviewPage(
        context,
        title: item.name,
        builder: (_) => _WorkspacePage(
          widget.session,
          widget.projectId,
          path: item.path,
          sessionId: widget.sessionId,
        ),
      );
      return;
    }
    final action = await chatOptions(context, item.name, {
      if (item.readable) 'read': '查看文本',
      'download': '下载文件',
    });
    if (!mounted) return;
    switch (action) {
      case 'read':
        await pushPreviewPage(
          context,
          title: item.name,
          builder: (_) => _TextPage(
            title: item.name,
            fetch: () => widget.session.chatRecords.readWorkspace(
              widget.projectId,
              item.path,
              sessionId: widget.sessionId,
            ),
          ),
        );
      case 'download':
        await saveChatDownload(
          context,
          item.name,
          (options) => widget.session.chatFiles.downloadWorkspace(
            widget.projectId,
            item.path,
            options,
            sessionId: widget.sessionId,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.path.isEmpty ? '工作区文件' : widget.path.split('/').last,
    sections: [
      DashboardData(
        future: _files,
        onRetry: () => setState(() => _files = _fetch()),
        builder: (context, rows) => PreviewSection(
          rows: [
            if (rows.isEmpty) const PreviewRow(label: '暂无文件'),
            for (final row in rows)
              PreviewRow(
                label: row.name,
                leading: Icon(
                  row.directory ? CupertinoIcons.folder : CupertinoIcons.doc,
                ),
                onTap: () => _open(row),
              ),
          ],
        ),
      ),
    ],
  );
}

class _TextPage extends StatefulWidget {
  const _TextPage({required this.title, required this.fetch});
  final String title;
  final Future<String> Function() fetch;

  @override
  State<_TextPage> createState() => _TextPageState();
}

class _TextPageState extends State<_TextPage> {
  late Future<String> _content = widget.fetch();

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    sections: [
      DashboardData(
        future: _content,
        onRetry: () => setState(() => _content = widget.fetch()),
        builder: (context, text) => Text(text.isEmpty ? '暂无可显示的文本' : text),
      ),
    ],
  );
}

Future<void> openLiveHistoryList(
  BuildContext context,
  DashboardSession session,
) => pushPreviewPage(
  context,
  title: '历史会话',
  builder: (_) => _HistoryList(session),
);

class _HistoryList extends StatefulWidget {
  const _HistoryList(this.session);
  final DashboardSession session;

  @override
  State<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends State<_HistoryList> {
  late Future<ConversationResults> _results = _fetch();
  int _page = 1;
  String _query = '';
  String? _platform;
  bool _selecting = false;
  bool _busy = false;
  final _selected = <(String, String), ConversationRecord>{};

  ChatRecordsRepository get _repo => widget.session.chatRecords;
  Future<ConversationResults> _fetch() =>
      _repo.conversations(page: _page, query: _query, platform: _platform);
  void _reload() => setState(() => _results = _fetch());

  Future<void> _action(Future<void> Function() callback) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await callback();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
      PreviewSection(
        rows: [
          PreviewRow(
            label: '平台筛选',
            value: _platform ?? '全部',
            onTap: _busy
                ? null
                : () => _action(() async {
                    final choices = await _repo.conversationPlatforms();
                    if (!context.mounted) return;
                    final platform = await chatOptions(context, '平台筛选', {
                      '': '全部',
                      ...choices,
                    });
                    if (platform == null || !mounted) return;
                    _platform = platform.isEmpty ? null : platform;
                    _page = 1;
                    _reload();
                  }),
          ),
          PreviewRow(
            label: _selecting ? '结束选择' : '批量选择',
            onTap: () => setState(() {
              _selecting = !_selecting;
              _selected.clear();
            }),
          ),
          if (_selected.isNotEmpty) ...[
            PreviewRow(
              label: '导出选中',
              value: '${_selected.length}',
              onTap: _busy
                  ? null
                  : () => _action(
                      () => _export(context, _repo, _selected.values.toList()),
                    ),
            ),
            PreviewRow(
              label: '删除选中',
              value: '${_selected.length}',
              onTap: _busy
                  ? null
                  : () => _action(() async {
                      if (!await confirmChatDelete(
                            context,
                            '删除历史会话？',
                            '将删除选中的 ${_selected.length} 项记录。',
                          ) ||
                          !mounted)
                        return;
                      final failed = await _repo.deleteConversations(
                        _selected.values.toList(),
                      );
                      if (context.mounted && failed > 0)
                        await dashboardMessage(
                          context,
                          '$failed 项记录未删除，请查看刷新后的列表。',
                        );
                      if (mounted) {
                        _selected.clear();
                        _page = 1;
                        _reload();
                      }
                    }),
            ),
          ],
        ],
      ),
      DashboardData(
        future: _results,
        onRetry: _reload,
        builder: (context, result) => PreviewSection(
          title: '第 $_page / ${result.totalPages} 页',
          rows: [
            if (result.items.isEmpty) const PreviewRow(label: '暂无记录'),
            for (final item in result.items)
              PreviewRow(
                label: item.title,
                detail: item.origin,
                value: item.platform,
                selected: _selecting
                    ? _selected.containsKey((item.origin, item.id))
                    : null,
                onTap: _selecting
                    ? () => setState(() {
                        final key = (item.origin, item.id);
                        if (_selected.remove(key) == null)
                          _selected[key] = item;
                      })
                    : () async {
                        await pushPreviewPage(
                          context,
                          title: item.title,
                          builder: (_) => _HistoryDetail(_repo, item),
                        );
                        if (mounted) _reload();
                      },
              ),
            if (_page > 1)
              PreviewRow(
                label: '上一页',
                onTap: () {
                  _page--;
                  _reload();
                },
              ),
            if (_page < result.totalPages)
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

class _HistoryDetail extends StatefulWidget {
  const _HistoryDetail(this.repo, this.record);
  final ChatRecordsRepository repo;
  final ConversationRecord record;

  @override
  State<_HistoryDetail> createState() => _HistoryDetailState();
}

class _HistoryDetailState extends State<_HistoryDetail> {
  late Future<List<Map<String, dynamic>>> _items = widget.repo
      .conversationMessages(widget.record);
  late String _title = widget.record.title;
  bool _busy = false;
  void _reload() =>
      setState(() => _items = widget.repo.conversationMessages(widget.record));

  Future<void> _action(Future<void> Function() callback) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await callback();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(
    List<Map<String, dynamic>> source,
    int index,
    String initial,
  ) async {
    final value = await chatText(context, '编辑记录', initial: initial);
    if (value == null || !mounted || value == initial) return;
    if (jsonEncode(await widget.repo.conversationMessages(widget.record)) !=
        jsonEncode(source)) {
      if (mounted) {
        _reload();
        await dashboardMessage(context, '服务器记录已变化，请从刷新后的记录重新编辑。');
      }
      return;
    }
    await widget.repo.replaceConversation(widget.record, [
      for (final (i, row) in source.indexed)
        i == index ? {...row, 'content': value} : row,
    ]);
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: _title,
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(
            label: '重命名',
            onTap: _busy
                ? null
                : () => _action(() async {
                    final name = await chatText(
                      context,
                      '重命名历史会话',
                      initial: _title,
                    );
                    if (name == null || !mounted) return;
                    await widget.repo.renameConversation(widget.record, name);
                    if (mounted) setState(() => _title = name);
                  }),
          ),
          PreviewRow(
            label: '导出',
            onTap: _busy
                ? null
                : () => _action(
                    () => _export(context, widget.repo, [widget.record]),
                  ),
          ),
          PreviewRow(
            label: '删除',
            onTap: _busy
                ? null
                : () => _action(() async {
                    if (!await confirmChatDelete(
                          context,
                          '删除历史会话？',
                          '将删除「$_title」及其记录。',
                        ) ||
                        !mounted)
                      return;
                    await widget.repo.removeHistory(widget.record);
                    if (context.mounted) Navigator.of(context).pop();
                  }),
          ),
        ],
      ),
      DashboardData(
        future: _items,
        onRetry: _reload,
        builder: (context, rows) => PreviewSection(
          rows: [
            if (rows.isEmpty) const PreviewRow(label: '暂无消息'),
            for (final (index, row) in rows.indexed)
              PreviewRow(
                label: _summary(row['content']),
                detail: switch (row['role']) {
                  'user' => '用户',
                  'assistant' => 'AstrBot',
                  'tool' => '工具',
                  _ => '系统',
                },
                onTap: _busy
                    ? null
                    : () => _action(() async {
                        final action = await chatOptions(context, '历史消息', {
                          'read': '查看全文',
                          if (row['content'] is String &&
                              (row['role'] == 'user' ||
                                  row['role'] == 'assistant'))
                            'edit': '编辑文本',
                        });
                        if (!context.mounted) return;
                        if (action == 'read')
                          await openChatDocument(
                            context,
                            '历史消息',
                            _summary(row['content']),
                          );
                        if (action == 'edit')
                          await _edit(rows, index, row['content'] as String);
                      }),
              ),
          ],
        ),
      ),
    ],
  );

  static String _summary(Object? content) {
    if (content is String) return content;
    if (content is List) {
      return [
        for (final part in content)
          if (part is Map)
            chatString(part['text']) ??
                (part['type'] == 'image_url' ? '图片' : '多媒体片段'),
      ].join('\n');
    }
    return '暂无文本';
  }
}

Future<void> _export(
  BuildContext context,
  ChatRecordsRepository repository,
  List<ConversationRecord> records,
) async {
  await saveChatDownload(
    context,
    'astrbot-conversations.jsonl',
    (options) => repository.exportHistory(records, 'jsonl', options),
  );
}
