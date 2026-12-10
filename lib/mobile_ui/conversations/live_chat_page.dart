// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/conversations/chat_models.dart';
import '../../data/conversations/live_chat_controller.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'chat_controls.dart';
import 'chat_media.dart';
import 'chat_timeline.dart';
import 'live_chat_records.dart';

class LiveChatPage extends StatefulWidget {
  const LiveChatPage({
    super.key,
    required this.session,
    required this.entry,
    this.onOpenWebUi,
    this.onChanged,
  });

  final DashboardSession session;
  final ChatSessionSummary entry;
  final VoidCallback? onOpenWebUi;
  final VoidCallback? onChanged;

  @override
  State<LiveChatPage> createState() => _LiveChatPageState();
}

class _LiveChatPageState extends State<LiveChatPage> {
  final _draft = TextEditingController();
  final _scroll = ScrollController();
  final _files = <ChatAttachment>[];
  late final _chat = LiveChatController(widget.session.chat, widget.entry);
  String? _provider;
  String? _config;
  CancelToken? _transfer;
  double? _progress;
  bool _mutating = false;

  DashboardSession get _session => widget.session;
  String get _id => widget.entry.id;

  @override
  void initState() {
    super.initState();
    _draft.text = _session.readChatDraft(_id);
    _draft.addListener(_rememberDraft);
    _session.addListener(_syncSession);
    _syncSession();
    unawaited(_chat.restore());
  }

  void _syncSession() {
    final channel = _session.verifiedChannel;
    if (channel == null) _transfer?.cancel();
    if (!_session.authenticated) _files.clear();
    _chat.bind(channel, authorized: _session.authenticated);
  }

  void _rememberDraft() => _session.writeChatDraft(_id, _draft.text);

  @override
  void dispose() {
    _session.removeListener(_syncSession);
    _transfer?.cancel();
    _chat.dispose();
    _draft.removeListener(_rememberDraft);
    _draft.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() {
    if (!_chat.send(
      _draft.text.trim(),
      List.of(_files),
      provider: _provider,
      config: _config,
    ))
      return;
    widget.onChanged?.call();
    _draft.clear();
    setState(_files.clear);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _pickFile({required bool transcribe}) async {
    if (_transfer != null || !_chat.online) return;
    final channel = _session.verifiedChannel;
    final cancellation = CancelToken();
    setState(() {
      _transfer = cancellation;
      _progress = null;
    });
    try {
      String? provider;
      if (transcribe) {
        final choices = await _session.chat.choices('speech_to_text');
        if (!mounted || cancellation.isCancelled) return;
        provider = await chatOptions(context, '选择语音识别来源', {
          '': '默认语音识别来源',
          ...choices,
        });
        if (provider == null) return;
      }
      const audioTypes = XTypeGroup(
        label: '音频',
        mimeTypes: ['audio/*'],
        uniformTypeIdentifiers: ['public.audio'],
        extensions: ['wav', 'm4a', 'mp3', 'ogg', 'opus'],
      );
      final file = await openFile(
        acceptedTypeGroups: transcribe ? const [audioTypes] : const [],
      );
      if (!mounted ||
          file == null ||
          cancellation.isCancelled ||
          channel != _session.verifiedChannel)
        return;
      if (transcribe) {
        final text = await _session.chatFiles.transcribe(
          file,
          provider: provider == '' ? null : provider,
          cancellation: cancellation,
        );
        if (mounted &&
            !cancellation.isCancelled &&
            channel == _session.verifiedChannel &&
            text.isNotEmpty) {
          _draft.text = _draft.text.isEmpty ? text : '${_draft.text}\n$text';
          _draft.selection = TextSelection.collapsed(
            offset: _draft.text.length,
          );
        }
      } else {
        final attachment = await _session.chatFiles.upload(file, cancellation, (
          progress,
        ) {
          if (mounted && !cancellation.isCancelled)
            setState(() => _progress = progress);
        });
        if (mounted &&
            !cancellation.isCancelled &&
            channel == _session.verifiedChannel) {
          setState(() => _files.add(attachment));
        }
      }
    } on AstrBotApiException catch (error) {
      if (mounted &&
          (!cancellation.isCancelled ||
              error.problem == AstrBotApiProblem.resultUnknown))
        await dashboardMessage(context, error.problem.message);
    } on PlatformException {
      if (mounted) await dashboardMessage(context, '无法读取所选文件。');
    } finally {
      if (mounted) setState(() => _transfer = null);
    }
  }

  Future<void> _removeAttachment(ChatAttachment attachment) async {
    final id = attachment.id;
    if (id == null || _mutating) return;
    await _change(() async {
      await _session.chatFiles.discard(id);
      if (mounted) setState(() => _files.remove(attachment));
    });
  }

  Future<void> _pickProvider() async {
    await _change(() async {
      final choices = await _session.chat.choices('chat_completion');
      if (!mounted) return;
      final chosen = await chatOptions(context, '选择模型', {
        '': '会话默认模型',
        ...choices,
      });
      if (mounted && chosen != null)
        setState(() => _provider = chosen.isEmpty ? null : chosen);
    });
  }

  Future<void> _options() async {
    await _change(() async {
      final action = await chatOptions(context, '会话操作', {
        'refresh': '刷新会话历史',
        if (!widget.entry.isThread) ...{
          'rename': '重命名',
          'config': '选择配置档案',
          'project': '移动到项目',
        },
        if (_chat.threads.isNotEmpty) 'threads': '打开分支会话',
        if (_chat.project != null) 'workspace': '打开工作区文件',
        'delete': widget.entry.isThread ? '删除分支会话' : '删除会话',
      });
      if (!mounted) return;
      switch (action) {
        case 'refresh':
          await _chat.refresh();
        case 'rename':
          final name = await chatText(context, '重命名会话', initial: _chat.title);
          if (name == null || !mounted) return;
          await _session.chat.renameSession(_id, name);
          widget.onChanged?.call();
          await _chat.refresh();
        case 'config':
          final options = await _session.chat.chatConfigs();
          if (!mounted) return;
          final id = await chatOptions(context, '选择配置档案', {
            '': '按会话规则选择',
            ...options,
          });
          if (id != null && mounted)
            setState(() => _config = id.isEmpty ? null : id);
        case 'project':
          final projects = await _session.chatRecords.projects();
          if (!mounted) return;
          final id = await chatOptions(context, '移动到项目', {
            if (_chat.project != null) '': '移出当前项目',
            for (final project in projects) project.id: project.title,
          });
          if (id == null || !mounted) return;
          await _session.chatRecords.moveSession(_id, id.isEmpty ? null : id);
          widget.onChanged?.call();
          await _chat.refresh();
        case 'threads':
          final id = await chatOptions(context, '分支会话', {
            for (final entry in _chat.threads) entry.id: entry.title,
          });
          if (id != null && mounted)
            await _openThread(
              _chat.threads.firstWhere((entry) => entry.id == id),
            );
        case 'workspace':
          if (_chat.project case final project?) {
            await openLiveWorkspace(context, _session, project, sessionId: _id);
          }
        case 'delete':
          final confirmed = await confirmChatDelete(
            context,
            '删除会话？',
            '将删除「${_chat.title}」及其消息。',
          );
          if (!confirmed || !mounted) return;
          await _session.chat.deleteSession(widget.entry);
          widget.onChanged?.call();
          _session.writeChatDraft(_id, '');
          if (mounted) Navigator.of(context).pop();
      }
    });
  }

  Future<void> _messageOptions(ChatMessage message) async {
    await _change(() async {
      final id = message.id;
      final choice = await chatOptions(context, '消息操作', {
        if (message.text.isNotEmpty) 'copy': '复制正文',
        if (id != null &&
            !widget.entry.isThread &&
            _chat.online &&
            !_chat.streaming &&
            !_chat.loading) ...{
          if (message.canEdit && message.attachments.isEmpty) 'edit': '编辑消息',
          if (message.canRetry) 'retry': '重新生成',
          if (message.canFork && message.text.isNotEmpty) 'fork': '引用文字创建分支',
        },
      });
      if (!mounted) return;
      switch (choice) {
        case 'copy':
          await Clipboard.setData(ClipboardData(text: message.text));
        case 'edit':
          final text = await chatText(context, '编辑消息', initial: message.text);
          if (text == null || !mounted) return;
          if (!await confirmChatDelete(
                context,
                '保存并重新生成？',
                '服务器会截断该消息之后的对话。',
                confirmLabel: '保存并生成',
              ) ||
              !mounted)
            return;
          final edited = await _session.chat.editMessage(_id, id!, text);
          if (mounted)
            _chat.continueEdited(edited, provider: _provider, config: _config);
        case 'retry':
          if (await confirmChatDelete(
                context,
                '重新生成回复？',
                '服务器会从这轮对话重新生成。',
                confirmLabel: '重新生成',
              ) &&
              mounted) {
            _chat.regenerate(id!, provider: _provider);
          }
        case 'fork':
          final quote = await chatText(
            context,
            '选择引用文字',
            initial: message.text,
          );
          if (quote == null || !mounted) return;
          final entry = await _session.chat.createThread(_id, id!, quote);
          if (mounted) await _openThread(entry);
      }
    });
  }

  Future<void> _openThread(ChatSessionSummary entry) async {
    await pushPreviewPage(
      context,
      title: entry.title,
      builder: (_) => LiveChatPage(
        session: _session,
        entry: entry,
        onOpenWebUi: widget.onOpenWebUi,
      ),
    );
    if (mounted) await _chat.refresh();
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_mutating) return;
    setState(() => _mutating = true);
    try {
      await action();
    } on AstrBotApiException catch (error) {
      if (error.problem == AstrBotApiProblem.resultUnknown) {
        widget.onChanged?.call();
      }
      if (mounted) await dashboardMessage(context, error.problem.message);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _restorePending() async {
    if (!await confirmChatDelete(
          context,
          '放回输入框？',
          '这条消息可能已经在服务器上。重新发送前，请先核对会话历史。',
          confirmLabel: '放回输入框',
        ) ||
        !mounted)
      return;
    final pending = _chat.takeUnconfirmed();
    if (pending == null) return;
    final draft = _draft.text;
    _draft.text = [
      pending.text,
      draft,
    ].where((text) => text.isNotEmpty).join('\n');
    setState(() => _files.insertAll(0, pending.attachments));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _chat,
    builder: (context, _) {
      final chrome = PreviewChrome.of(context);
      final surface = CupertinoColors.systemBackground.resolveFrom(context);
      final keyboard = MediaQuery.viewInsetsOf(context).bottom;
      final compact =
          keyboard > 0 && MediaQuery.sizeOf(context).height - keyboard < 240;
      final messages = _chat.messages;
      final online = _chat.online;
      final busy = _mutating || _transfer != null || _chat.loading;
      final issue =
          _chat.problem ??
          (_chat.cached
              ? '正在显示本机会话缓存'
              : !online
              ? '面板连接中断'
              : null);
      return CupertinoPageScaffold(
        backgroundColor: CupertinoColors.systemGroupedBackground,
        navigationBar: CupertinoNavigationBar(
          middle: Text(
            _chat.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: ChatIconButton(
            label: '会话操作',
            icon: CupertinoIcons.ellipsis_circle,
            onPressed: busy || _chat.streaming || !online ? null : _options,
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
                      onPressed: !online || busy || _chat.streaming
                          ? null
                          : _pickProvider,
                      child: Text(_provider ?? '会话默认模型'),
                    ),
                  ),
                ),
              if (!compact && issue != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Semantics(liveRegion: true, child: Text(issue)),
                ),
              if (_chat.unconfirmed && !compact)
                Wrap(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _chat.pendingSaved
                            ? '服务器已保存消息，等待同步历史'
                            : _chat.pendingRejected
                            ? '服务器拒绝了发送请求'
                            : '发送结果待确认',
                      ),
                    ),
                    CupertinoButton(
                      onPressed: online && !_chat.loading
                          ? _chat.refresh
                          : null,
                      child: const Text('核对服务器'),
                    ),
                    CupertinoButton(
                      onPressed: _chat.loading ? null : _restorePending,
                      child: const Text('放回输入框'),
                    ),
                  ],
                ),
              Expanded(
                child: ChatTimeline(
                  controller: _scroll,
                  messageCount: messages.length,
                  empty: _chat.loading
                      ? const CupertinoActivityIndicator()
                      : issue != null && online
                      ? CupertinoButton(
                          onPressed: _chat.refresh,
                          child: const Text('重试读取会话'),
                        )
                      : const Text('暂无消息'),
                  older: !_chat.hasMore
                      ? null
                      : CupertinoButton(
                          onPressed: busy || _chat.streaming
                              ? null
                              : () => online
                                    ? _chat.refresh(older: true)
                                    : _chat.restore(older: true),
                          child: const Text('加载更早消息'),
                        ),
                  messageBuilder: (context, index) {
                    final message = messages[index];
                    return LiveMessageBubble(
                      message: message,
                      onOptions:
                          message.id == null ||
                              (message.text.isEmpty && !message.canRetry)
                          ? null
                          : () => _messageOptions(message),
                      onAttachment: online
                          ? (attachment) => openChatMedia(
                              context,
                              _session.chatFiles,
                              attachment,
                            )
                          : null,
                      onPlugin: online ? widget.onOpenWebUi : null,
                    );
                  },
                ),
              ),
              if (!compact && _files.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final file in _files)
                        CupertinoButton(
                          onPressed: busy || !online
                              ? null
                              : () => _removeAttachment(file),
                          child: Text('${file.title}  ×'),
                        ),
                    ],
                  ),
                ),
              if (!compact && _transfer != null)
                PreviewRow(
                  label: _progress == null
                      ? '正在处理文件'
                      : '上传 ${(_progress! * 100).floor()}%',
                  value: '取消',
                  onTap: () => _transfer?.cancel(),
                ),
              ColoredBox(
                color: surface,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(8, 4, 8, chrome.bottomInset + 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (!compact)
                        ChatIconButton(
                          label: '添加附件',
                          icon: CupertinoIcons.paperclip,
                          onPressed: busy || !online || _chat.streaming
                              ? null
                              : () => _pickFile(transcribe: false),
                        ),
                      if (!compact)
                        ChatIconButton(
                          label: '音频转文字',
                          icon: CupertinoIcons.mic,
                          onPressed: busy || !online || _chat.streaming
                              ? null
                              : () => _pickFile(transcribe: true),
                        ),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _draft,
                          placeholder: '输入消息',
                          minLines: 1,
                          maxLines: compact ? 1 : 4,
                          padding: const EdgeInsets.all(9),
                        ),
                      ),
                      ValueListenableBuilder(
                        valueListenable: _draft,
                        builder: (context, draft, _) => _chat.streaming
                            ? ChatIconButton(
                                label: widget.entry.isThread
                                    ? '停止实时接收'
                                    : '停止生成',
                                icon: CupertinoIcons.stop_circle_fill,
                                onPressed: !online || _chat.stopping
                                    ? null
                                    : widget.entry.isThread
                                    ? _chat.detachThreadStream
                                    : _chat.stop,
                              )
                            : ChatIconButton(
                                label: '发送',
                                icon: CupertinoIcons.arrow_up_circle_fill,
                                onPressed:
                                    busy ||
                                        !online ||
                                        _chat.unconfirmed ||
                                        (draft.text.trim().isEmpty &&
                                            _files.isEmpty)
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

class LiveMessageBubble extends StatelessWidget {
  const LiveMessageBubble({
    super.key,
    required this.message,
    this.onOptions,
    this.onAttachment,
    this.onPlugin,
  });

  final ChatMessage message;
  final VoidCallback? onOptions;
  final ValueChanged<ChatAttachment>? onAttachment;
  final VoidCallback? onPlugin;

  @override
  Widget build(BuildContext context) => ChatBubbleFrame(
    fromUser: message.fromUser,
    onOptions: onOptions,
    showOptions: onOptions != null,
    children: [
      if (message.text.isNotEmpty) Text(message.text),
      for (final attachment in message.attachments)
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: onAttachment != null && attachment.canDownload
              ? () => onAttachment!(attachment)
              : null,
          child: Text(attachment.title),
        ),
      if (message.hasPluginView)
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: onPlugin,
          child: const Text('插件交互卡片（WebUI）'),
        ),
    ],
  );
}
