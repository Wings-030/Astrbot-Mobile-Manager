// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/conversations/chat_models.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'conversation_list_page.dart';
import 'live_chat_page.dart';
import 'live_chat_records.dart';
import 'live_conversation_groups.dart';
import 'live_communication_page.dart';

class LiveConversationsPage extends StatefulWidget {
  const LiveConversationsPage({
    super.key,
    required this.session,
    this.projectId,
    this.projectTitle,
    this.onOpenWebUi,
  });

  final DashboardSession session;
  final String? projectId;
  final String? projectTitle;
  final VoidCallback? onOpenWebUi;

  @override
  State<LiveConversationsPage> createState() => _LiveConversationsPageState();
}

class _LiveConversationsPageState extends State<LiveConversationsPage> {
  final _read = ConversationListRead<List<ChatSessionSummary>>();
  String _search = '';
  bool _busy = false;
  int? _lease;
  bool _authenticated = false;

  DashboardSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _lease = _session.refreshLease;
    _authenticated = _session.authenticated;
    _session.addListener(_onConnection);
    if (_authenticated && (_lease != null || widget.projectId == null)) {
      _read.refresh(_fetch, _changed);
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onConnection);
    _read.invalidate();
    super.dispose();
  }

  void _onConnection() {
    final lease = _session.refreshLease;
    final authenticated = _session.authenticated;
    if (lease == _lease && authenticated == _authenticated) return;
    _lease = lease;
    _authenticated = authenticated;
    _read.invalidate(clear: !authenticated);
    if (authenticated &&
        (lease != null || (widget.projectId == null && _read.data == null))) {
      _read.refresh(_fetch, _changed);
    }
    _changed();
  }

  Future<List<ChatSessionSummary>> _fetch() async {
    if (_session.verifiedChannel == null && widget.projectId == null) {
      return await _session.chat.cachedSessions() ?? const [];
    }
    return _session.chat.sessions(projectId: widget.projectId);
  }

  void _changed() => setState(() {});

  Future<void> _reload({bool afterWrite = false}) async {
    if (!mounted || _session.verifiedChannel == null) return;
    if (afterWrite) _read.invalidate();
    final read = _read.refresh(_fetch, _changed);
    _changed();
    await read;
  }

  Future<void> _create() => _operate(() async {
    final result = await _session.chat.createSession(
      projectId: widget.projectId,
    );
    if (result.placementProblem case final problem? when mounted) {
      await dashboardMessage(context, '会话已创建。添加到项目时遇到问题。 ${problem.message}');
    }
    if (mounted && _session.authenticated) {
      await _open(result.entry, created: true);
    }
  });

  Future<int> _delete(List<ChatSessionSummary> entries, int? lease) async {
    if (lease == null || lease != _session.refreshLease) {
      throw const AstrBotApiException(AstrBotApiProblem.unavailable);
    }
    final int failed;
    if (entries.length == 1) {
      await _session.chat.deleteSession(entries.single);
      if (lease == _session.refreshLease) {
        _session.writeChatDraft(entries.single.id, '');
      }
      failed = 0;
    } else {
      failed = await _session.chat.deleteSessions([
        for (final entry in entries) entry.id,
      ]);
    }
    if (lease == _session.refreshLease) await _reload(afterWrite: true);
    return failed;
  }

  Future<void> _operate(Future<void> Function() action) async {
    if (_busy || _session.verifiedChannel == null) return;
    setState(() => _busy = true);
    try {
      await action();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
      if (error.problem == AstrBotApiProblem.resultUnknown) {
        await _reload(afterWrite: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(ChatSessionSummary entry, {bool created = false}) async {
    var changed = created;
    await pushPreviewPage(
      context,
      title: entry.title,
      builder: (_) => LiveChatPage(
        session: _session,
        entry: entry,
        onOpenWebUi: widget.onOpenWebUi,
        onChanged: () => changed = true,
      ),
    );
    if (changed) await _reload(afterWrite: true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_session.authenticated)
      return const DashboardSignInPrompt(title: '会话');
    final online = _session.verifiedChannel != null;
    final lease = _session.refreshLease;
    final title = widget.projectTitle ?? '会话';
    final entries = _read.data;
    return ConversationListPage<ChatSessionSummary>(
      title: title,
      listTitle: '最近会话',
      emptyLabel: entries?.isNotEmpty == true ? '没有匹配的会话' : '暂无会话',
      items: entries == null
          ? null
          : [
              for (final entry in entries)
                if (entry.title.toLowerCase().contains(_search))
                  (
                    id: entry.id,
                    value: entry,
                    title: entry.title,
                    detail: entry.platform,
                  ),
            ],
      selectionScope: (_search, lease),
      canManage: online && !_read.loading && _read.error == null,
      busy: _busy,
      onOpen: _open,
      onDelete: (entries) => _delete(entries, lease),
      onRefresh: online ? _reload : null,
      onCreate: _busy || !online ? null : _create,
      onSearch: (value) => setState(() => _search = value.trim().toLowerCase()),
      sections: [
        if (!online) const PreviewSection(rows: [PreviewRow(label: '面板连接中断')]),
        if (widget.projectId == null)
          PreviewSection(
            rows: [
              PreviewRow(
                label: '项目',
                onTap: online
                    ? () => openLiveProjects(
                        context,
                        _session,
                        onOpenWebUi: widget.onOpenWebUi,
                      )
                    : null,
              ),
              PreviewRow(
                label: '历史会话',
                onTap: online
                    ? () => openLiveHistoryList(context, _session)
                    : null,
              ),
              PreviewRow(
                label: '会话分组',
                onTap: online
                    ? () => openLiveConversationGroups(context, _session)
                    : null,
              ),
              PreviewRow(
                label: '平台消息与实时通信',
                onTap: online
                    ? () => openLiveCommunication(context, _session)
                    : null,
              ),
              if (widget.onOpenWebUi != null)
                PreviewRow(
                  label: '插件工作台（WebUI）',
                  onTap: online ? widget.onOpenWebUi : null,
                ),
            ],
          ),
        if (widget.projectId case final project?)
          PreviewSection(
            rows: [
              PreviewRow(
                label: '工作区文件',
                onTap: online
                    ? () => openLiveWorkspace(context, _session, project)
                    : null,
              ),
            ],
          ),
        if (_read.error case final error?)
          DashboardFailure(error, onRetry: online ? _reload : null)
        else if (entries == null && _read.loading)
          const Center(child: CupertinoActivityIndicator()),
      ],
    );
  }
}
