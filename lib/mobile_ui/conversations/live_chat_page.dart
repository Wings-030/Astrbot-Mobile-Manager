// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'chat_controls.dart';

typedef LiveChatSession = ({String id, String title, String? platform});
typedef LiveMessage = ({String text, bool fromUser, DateTime? at, int order});

class LiveChatPage extends StatefulWidget {
  const LiveChatPage({super.key, required this.session, required this.entry});

  final DashboardSession session;
  final LiveChatSession entry;

  @override
  State<LiveChatPage> createState() => _LiveChatPageState();
}

class _LiveChatPageState extends State<LiveChatPage> {
  final _draft = TextEditingController();
  final _scroll = ScrollController();
  late String _title = widget.entry.title;
  List<LiveMessage> _history = [];
  StreamSubscription<Map<String, dynamic>>? _stream;
  CancelToken? _streamCancellation;
  String? _pendingPrompt;
  String _reply = '';
  String? _problem;
  String? _selectedProvider;
  final _replyBuffer = StringBuffer();
  bool _loading = false;
  bool _streaming = false;
  bool _stopping = false;
  bool _mutating = false;
  bool _hasMore = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _draft.text = widget.session.readChatDraft(widget.entry.id);
    _draft.addListener(_rememberDraft);
    unawaited(_load());
  }

  void _rememberDraft() =>
      widget.session.writeChatDraft(widget.entry.id, _draft.text);

  @override
  void dispose() {
    _streamCancellation?.cancel();
    unawaited(_stream?.cancel());
    _draft.removeListener(_rememberDraft);
    _draft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool older = false}) async {
    if (_loading || !mounted) return;
    final page = older ? _page + 1 : 1;
    setState(() => _loading = true);
    try {
      final response = dashboardObject(
        await widget.session.api.sdk.getChatSession(
          sessionId: widget.entry.id,
          page: page,
          pageSize: 60,
        ),
      );
      final existing = older ? _history : <LiveMessage>[];
      final rows = dashboardRecords(response['history']);
      final messages = [
        ...existing,
        for (final (index, row) in rows.indexed)
          if (row['content'] is Map) _message(row, existing.length + index),
      ];
      messages.sort((a, b) {
        final time = (a.at?.millisecondsSinceEpoch ?? 0).compareTo(
          b.at?.millisecondsSinceEpoch ?? 0,
        );
        return time == 0 ? a.order.compareTo(b.order) : time;
      });
      if (!mounted) return;
      setState(() {
        _page = page;
        _history = messages;
        _hasMore = response['has_more'] == true;
        if (!older && !_streaming) {
          _pendingPrompt = null;
          _reply = '';
        }
        if (response['session'] case {'display_name': final String title}
            when title.isNotEmpty) {
          _title = title;
        }
      });
    } on AstrBotApiException catch (error) {
      if (mounted) setState(() => _problem ??= dashboardError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _send() {
    final message = _draft.text.trim();
    if (message.isEmpty || _streaming || _loading || !widget.session.online) {
      return;
    }
    AstrBotApi api;
    try {
      api = widget.session.api;
    } on AstrBotApiException catch (error) {
      setState(() => _problem = dashboardError(error));
      return;
    }
    setState(() {
      _streaming = true;
      _pendingPrompt = message;
      _reply = '';
      _problem = null;
      _replyBuffer.clear();
      _draft.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    final cancellation = _streamCancellation = CancelToken();
    _stream = api
        .chatStream(
          ChatRequest(
            sessionId: widget.entry.id,
            message: [MessagePart(typeValue: 'plain', text: message)],
            enableStreaming: true,
            selectedProvider: _selectedProvider,
          ),
          cancellation: cancellation,
        )
        .listen(
          _appendEvent,
          onError: (Object error, StackTrace _) =>
              _finish(dashboardError(error)),
          onDone: _finish,
          cancelOnError: true,
        );
  }

  void _appendEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    if (event['type'] == 'error') {
      setState(() => _problem = '服务器未完成回复。');
      return;
    }
    if (event['type'] == 'plain' &&
        (event['chain_type'] == null || event['chain_type'] == 'plain') &&
        event['data'] is String) {
      _replyBuffer.write(event['data']);
      setState(() => _reply = _replyBuffer.toString());
    }
  }

  void _finish([String? problem]) {
    _stream = null;
    _streamCancellation?.cancel();
    _streamCancellation = null;
    if (!mounted) return;
    setState(() {
      _streaming = false;
      if (problem != null) _problem = problem;
    });
    unawaited(_load());
  }

  Future<void> _stop() async {
    if (_stopping || !_streaming) return;
    setState(() => _stopping = true);
    final subscription = _stream;
    try {
      await widget.session.api.sdk.stopChatSession(sessionId: widget.entry.id);
      if (!mounted || _stream != subscription) return;
      final settled = subscription?.cancel();
      _streamCancellation?.cancel();
      await settled;
      _finish();
    } on AstrBotApiException catch (error) {
      if (mounted) setState(() => _problem = dashboardError(error));
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  Future<void> _pickProvider() async {
    try {
      final data = dashboardObject(
        await widget.session.api.sdk.listProviders(
          capability: 'chat_completion',
          enabled: true,
        ),
      );
      final choices = {
        '': '会话默认模型',
        for (final row in dashboardRecords(data['providers']))
          if (row['id'] case final String id when id.isNotEmpty)
            id: dashboardLabel(row['model']) ?? id,
      };
      if (!mounted) return;
      final picked = await chatOptions(context, '选择模型', choices);
      if (picked != null && mounted) {
        setState(() => _selectedProvider = picked.isEmpty ? null : picked);
      }
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
    }
  }

  Future<void> _options() async {
    if (_mutating || _streaming) return;
    final action = await chatOptions(context, '会话操作', {
      'rename': '重命名',
      'delete': '删除会话',
    });
    if (!mounted || action == null) return;
    setState(() => _mutating = true);
    try {
      switch (action) {
        case 'rename':
          final name = await chatText(context, '重命名会话', initial: _title);
          if (!mounted || name == null) return;
          await widget.session.api.sdk.updateChatSession(
            sessionId: widget.entry.id,
            body: ChatSessionPatchRequest(displayName: name),
          );
          if (mounted) setState(() => _title = name);
        case 'delete':
          if (!await confirmChatDelete(context, '删除会话？', '将删除「$_title」及其消息。') ||
              !mounted) {
            return;
          }
          await widget.session.api.sdk.deleteChatSession(
            sessionId: widget.entry.id,
          );
          widget.session.writeChatDraft(widget.entry.id, '');
          if (mounted) Navigator.of(context).pop();
      }
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, dashboardError(error));
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final chrome = PreviewChrome.of(context);
      final surface = CupertinoColors.systemBackground.resolveFrom(context);
      final keyboard = MediaQuery.viewInsetsOf(context).bottom;
      final compact =
          keyboard > 0 && MediaQuery.sizeOf(context).height - keyboard < 240;
      final messages = [
        ..._history,
        if (_pendingPrompt case final text?)
          (text: text, fromUser: true, at: null, order: -1),
        if (_reply.isNotEmpty)
          (text: _reply, fromUser: false, at: null, order: -1),
      ];
      return CupertinoPageScaffold(
        backgroundColor: CupertinoColors.systemGroupedBackground,
        navigationBar: CupertinoNavigationBar(
          middle: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: ChatIconButton(
            label: '会话操作',
            icon: CupertinoIcons.ellipsis_circle,
            onPressed: _streaming || _mutating || !widget.session.online
                ? null
                : _options,
          ),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              if (!compact)
                ColoredBox(
                  color: surface,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CupertinoButton(
                      onPressed: _streaming || !widget.session.online
                          ? null
                          : _pickProvider,
                      child: Text(_selectedProvider ?? '会话默认模型'),
                    ),
                  ),
                ),
              if ((_problem ?? (!widget.session.online ? 'SSH 连接中断' : null))
                  case final String message when !compact)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(liveRegion: true, child: Text(message)),
                ),
              Expanded(
                child: messages.isEmpty && !_hasMore
                    ? Center(
                        child: _loading
                            ? const CupertinoActivityIndicator()
                            : _problem == null
                            ? const Text('发送一条消息开始会话')
                            : CupertinoButton(
                                onPressed: _load,
                                child: const Text('重试读取会话'),
                              ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.all(16),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: messages.length + (_hasMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == messages.length) {
                            return CupertinoButton(
                              onPressed: _loading || _streaming
                                  ? null
                                  : () => _load(older: true),
                              child: const Text('加载更早消息'),
                            );
                          }
                          return _LiveBubble(
                            messages[messages.length - index - 1],
                          );
                        },
                      ),
              ),
              ColoredBox(
                color: surface,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    4,
                    12,
                    chrome.bottomInset + 8,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: compact
                                  ? PreviewStyle.targetSize + 4
                                  : double.infinity,
                            ),
                            child: CupertinoTextField(
                              controller: _draft,
                              placeholder: '输入消息',
                              padding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: compact ? 4 : 8,
                              ),
                              minLines: 1,
                              maxLines: 4,
                            ),
                          ),
                        ),
                      ),
                      ValueListenableBuilder(
                        valueListenable: _draft,
                        builder: (context, draft, _) => _streaming
                            ? ChatIconButton(
                                label: '停止生成',
                                icon: CupertinoIcons.stop_circle_fill,
                                onPressed: _stopping || !widget.session.online
                                    ? null
                                    : _stop,
                              )
                            : ChatIconButton(
                                label: '发送',
                                icon: CupertinoIcons.arrow_up_circle_fill,
                                onPressed:
                                    draft.text.trim().isEmpty ||
                                        _loading ||
                                        !widget.session.online
                                    ? null
                                    : _send,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

LiveMessage _message(Map<String, dynamic> row, int index) {
  final content = dashboardObject(row['content']);
  final parts = content['message'];
  final chunks = [
    if (parts is String) parts,
    if (parts is List)
      for (final part in parts)
        if (part is Map)
          switch (part['type']) {
            'plain' || 'text' => dashboardLabel(part['text']) ?? '',
            'image' => '图片',
            'record' => '语音',
            'video' => '视频',
            'file' => dashboardLabel(part['name']) ?? '文件',
            'view' || 'actionrow' => '插件卡片',
            'error' => '回复失败',
            _ => '',
          },
  ];
  final at = dashboardLabel(row['created_at']);
  return (
    text: chunks.where((part) => part.isNotEmpty).join('\n'),
    fromUser: content['type'] == 'user',
    at: at == null ? null : DateTime.tryParse(at),
    order: row['id'] is int ? row['id'] as int : index,
  );
}

class _LiveBubble extends StatelessWidget {
  const _LiveBubble(this.message);

  final LiveMessage message;

  @override
  Widget build(BuildContext context) {
    if (message.text.isEmpty) return const SizedBox.shrink();
    final color = message.fromUser
        ? CupertinoTheme.of(context).primaryColor.withValues(alpha: 0.14)
        : CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: message.fromUser
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: math.min(600, MediaQuery.sizeOf(context).width * .80),
          ),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message.fromUser ? '我' : 'AstrBot',
                style: TextStyle(
                  fontSize: 13,
                  color: PreviewStyle.secondaryText(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(message.text),
            ],
          ),
        ),
      ),
    );
  }
}
