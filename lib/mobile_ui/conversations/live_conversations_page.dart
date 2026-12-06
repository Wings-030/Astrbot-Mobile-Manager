// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/conversations/chat_models.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'chat_controls.dart';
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
  Future<List<ChatSessionSummary>>? _items;
  String _search = '';
  bool _busy = false;
  final _selected = <String>{};
  bool _selecting = false;
  Object? _channel;

  DashboardSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onConnection);
    _channel = _session.verifiedChannel;
  }

  @override
  void dispose() {
    _session.removeListener(_onConnection);
    super.dispose();
  }

  void _onConnection() {
    final channel = _session.verifiedChannel;
    if (channel == _channel) return;
    _channel = channel;
    if (channel != null) _reload();
  }

  Future<List<ChatSessionSummary>> _fetch() async {
    if (_session.verifiedChannel == null && widget.projectId == null) {
      return await _session.chat.cachedSessions() ?? const [];
    }
    try {
      return await _session.chat.sessions(projectId: widget.projectId);
    } on AstrBotApiException catch (error) {
      if (error.problem == AstrBotApiProblem.unavailable &&
          widget.projectId == null) {
        final cached = await _session.chat.cachedSessions();
        if (cached != null) return cached;
      }
      rethrow;
    }
  }

  void _reload() => setState(() => _items = _fetch());

  Future<void> _create() => _operate(() async {
    final result = await _session.chat.createSession(
      projectId: widget.projectId,
    );
    if (result.placementProblem case final problem? when mounted) {
      await dashboardMessage(context, '会话已创建。添加到项目时遇到问题。 ${problem.message}');
    }
    if (mounted && _session.authenticated) await _open(result.entry);
  });

  Future<void> _deleteSelected() => _operate(() async {
    if (_selected.isEmpty) return;
    final confirmed = await confirmChatDelete(
      context,
      '删除选中会话？',
      '将删除 ${_selected.length} 项会话及其消息。',
    );
    if (!confirmed || !mounted) return;
    final failed = await _session.chat.deleteSessions(_selected.toList());
    if (mounted && failed > 0)
      await dashboardMessage(context, '$failed 项会话未删除，请查看刷新后的列表。');
    if (mounted)
      setState(() {
        _selected.clear();
        _selecting = false;
        _items = _fetch();
      });
  });

  Future<void> _operate(Future<void> Function() action) async {
    if (_busy || _session.verifiedChannel == null) return;
    setState(() => _busy = true);
    try {
      await action();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_session.verifiedChannel != null) _reload();
      }
    }
  }

  Future<void> _open(ChatSessionSummary entry) async {
    await pushPreviewPage(
      context,
      title: entry.title,
      builder: (_) => LiveChatPage(
        session: _session,
        entry: entry,
        onOpenWebUi: widget.onOpenWebUi,
      ),
    );
    if (mounted && _session.verifiedChannel != null) _reload();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session,
    builder: (context, _) {
      if (!_session.authenticated)
        return const DashboardSignInPrompt(title: '会话');
      final online = _session.verifiedChannel != null;
      final title = widget.projectTitle ?? '会话';
      return PreviewPage(
        title: title,
        trailing: ChatIconButton(
          label: '新建会话',
          icon: CupertinoIcons.square_pencil,
          onPressed: _busy || !online ? null : _create,
        ),
        sections: [
          CupertinoSearchTextField(
            placeholder: '搜索会话',
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
          ),
          if (!online)
            const PreviewSection(rows: [PreviewRow(label: '面板连接中断')]),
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
          if (_items != null || online || widget.projectId == null)
            DashboardData(
              future: _items ??= _fetch(),
              onRetry: _reload,
              keepDataOnError: true,
              builder: (context, entries) {
                final matches = entries
                    .where(
                      (entry) => entry.title.toLowerCase().contains(_search),
                    )
                    .toList();
                return PreviewSection(
                  title: '最近会话',
                  rows: [
                    if (entries.isNotEmpty && online)
                      PreviewRow(
                        label: _selecting ? '结束选择' : '批量选择',
                        onTap: _busy
                            ? null
                            : () => setState(() {
                                _selecting = !_selecting;
                                _selected.clear();
                              }),
                      ),
                    if (matches.isEmpty)
                      PreviewRow(label: entries.isEmpty ? '暂无会话' : '没有匹配的会话'),
                    for (final entry in matches)
                      PreviewRow(
                        label: entry.title,
                        detail: entry.platform,
                        selected: _selecting
                            ? _selected.contains(entry.id)
                            : null,
                        onTap: _selecting
                            ? () => setState(() {
                                if (!_selected.add(entry.id))
                                  _selected.remove(entry.id);
                              })
                            : () => _open(entry),
                      ),
                    if (_selecting && _selected.isNotEmpty)
                      PreviewRow(
                        label: '删除选中会话',
                        value: '${_selected.length}',
                        onTap: _busy || !online ? null : _deleteSelected,
                      ),
                    if (online) PreviewRow(label: '刷新列表', onTap: _reload),
                  ],
                );
              },
            ),
        ],
      );
    },
  );
}
