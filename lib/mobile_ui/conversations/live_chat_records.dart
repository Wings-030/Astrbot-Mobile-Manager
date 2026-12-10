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
import 'conversation_list_page.dart';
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
  final _read = ConversationListRead<(int, ConversationResults)>();
  int _page = 1;
  String _query = '';
  String? _platform;
  int? _lease;
  bool _authenticated = false;
  bool _filtering = false;

  ChatRecordsRepository get _repo => widget.session.chatRecords;

  @override
  void initState() {
    super.initState();
    _lease = widget.session.refreshLease;
    _authenticated = widget.session.authenticated;
    widget.session.addListener(_onConnection);
    if (_lease != null) _read.refresh(_fetch, _onRead);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onConnection);
    _read.invalidate();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _onRead() {
    if (_read.data case (final page, _)) _page = page;
    _changed();
  }

  void _onConnection() {
    final lease = widget.session.refreshLease;
    final authenticated = widget.session.authenticated;
    if (lease == _lease && authenticated == _authenticated) return;
    _lease = lease;
    _authenticated = authenticated;
    _read.invalidate(clear: !authenticated);
    if (lease != null) _read.refresh(_fetch, _onRead);
    _changed();
  }

  Future<(int, ConversationResults)> _fetch() async {
    final page = _page;
    final query = _query;
    final platform = _platform;
    final lease = _lease;
    final load = _repo.conversations;
    final result = await load(page: page, query: query, platform: platform);
    final last = result.totalPages;
    if (page <= last || !mounted || lease != _lease) return (page, result);
    return (last, await load(page: last, query: query, platform: platform));
  }

  Future<void> _reload({bool clear = false, bool afterWrite = false}) async {
    if (!mounted) return;
    if (clear || afterWrite) _read.invalidate(clear: clear);
    if (_lease == null) {
      _changed();
      return;
    }
    final read = _read.refresh(_fetch, _onRead);
    _changed();
    await read;
  }

  void _search(String value) {
    final query = value.trim();
    if (query == _query) return;
    _query = query;
    _page = 1;
    _reload(clear: true);
  }

  void _goToPage(int page) {
    _page = page;
    _reload(clear: true);
  }

  Future<void> _filter() async {
    final lease = _lease;
    if (_filtering || lease == null) return;
    setState(() => _filtering = true);
    try {
      final choices = await _repo.conversationPlatforms();
      if (!mounted || lease != _lease) return;
      final platform = await chatOptions(context, '平台筛选', {
        '': '全部',
        ...choices,
      });
      if (!mounted ||
          lease != _lease ||
          platform == null ||
          platform == (_platform ?? ''))
        return;
      _platform = platform.isEmpty ? null : platform;
      _goToPage(1);
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _filtering = false);
    }
  }

  Future<void> _open(ConversationRecord record) async {
    var changed = false;
    await pushPreviewPage(
      context,
      title: record.title,
      builder: (_) => _HistoryDetail(_repo, record, () => changed = true),
    );
    if (changed) await _reload(afterWrite: true);
  }

  Future<int> _delete(List<ConversationRecord> records, int? lease) async {
    if (lease == null || lease != widget.session.refreshLease) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final int failed;
    if (records.length == 1) {
      await _repo.removeHistory(records.single);
      failed = 0;
    } else {
      failed = await _repo.deleteConversations(records);
    }
    if (lease == _lease) await _reload(afterWrite: true);
    return failed;
  }

  @override
  Widget build(BuildContext context) {
    if (!_authenticated) return const DashboardSignInPrompt(title: '历史会话');
    final lease = _lease;
    final online = lease != null;
    final (page, result) = _read.data ?? (_page, null);
    return ConversationListPage<ConversationRecord>(
      title: '历史会话',
      listTitle: result == null ? null : '第 $page / ${result.totalPages} 页',
      emptyLabel: '暂无记录',
      searchPlaceholder: '搜索标题或消息',
      searchOnSubmit: true,
      showCreate: false,
      onSearch: _search,
      onOpen: online ? _open : null,
      onRefresh: online ? _reload : null,
      onDelete: (records) => _delete(records, lease),
      onExport: (records) => _export(context, _repo, records),
      selectionScope: (lease, _query, _platform),
      selectionPage: page,
      canManage: online && !_read.loading && _read.error == null,
      busy: _filtering,
      items: result == null
          ? null
          : [
              for (final item in result.items)
                (
                  id: (item.origin, item.id),
                  value: item,
                  title: item.title,
                  detail: [item.origin, ?item.platform].join(' · '),
                ),
            ],
      sections: [
        if (!online) const PreviewSection(rows: [PreviewRow(label: '面板连接中断')]),
        PreviewSection(
          rows: [
            PreviewRow(
              label: '平台筛选',
              value: _platform ?? '全部',
              onTap: online && !_filtering ? _filter : null,
            ),
          ],
        ),
        if (_read.error case final error?)
          DashboardFailure(error, onRetry: online ? _reload : null)
        else if (result == null && _read.loading)
          const Center(child: CupertinoActivityIndicator()),
      ],
      afterList: result != null && result.totalPages > 1
          ? PreviewSection(
              key: const ValueKey('history-pagination'),
              rows: [
                if (page > 1)
                  PreviewRow(
                    label: '上一页',
                    onTap: online && !_read.loading
                        ? () => _goToPage(page - 1)
                        : null,
                  ),
                if (page < result.totalPages)
                  PreviewRow(
                    label: '下一页',
                    onTap: online && !_read.loading
                        ? () => _goToPage(page + 1)
                        : null,
                  ),
              ],
            )
          : null,
    );
  }
}

class _HistoryDetail extends StatefulWidget {
  const _HistoryDetail(this.repo, this.record, this.onChanged);
  final ChatRecordsRepository repo;
  final ConversationRecord record;
  final VoidCallback onChanged;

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
    widget.onChanged();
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
                    widget.onChanged();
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
                    widget.onChanged();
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
