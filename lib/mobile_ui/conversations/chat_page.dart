// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_chat.dart';
import 'chat_controls.dart';
import 'chat_extras.dart';

Future<void> openChatSession(
  BuildContext context,
  DemoChatStore store,
  int id,
) async {
  await pushPreviewPage(
    context,
    title: store.session(id)?.title ?? '会话',
    builder: (_) => ChatPage(store: store, id: id),
  );
  if (store.session(id)?.parentId != null) store.stop(id);
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.store, required this.id});

  final DemoChatStore store;
  final int id;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _scroll = ScrollController();
  late final _draft = TextEditingController(text: _store.session(_id)?.draft);

  DemoChatStore get _store => widget.store;
  int get _id => widget.id;

  @override
  void initState() {
    super.initState();
    _store.addListener(_syncDraft);
  }

  void _syncDraft() {
    final draft = _store.session(_id)?.draft;
    if (draft == null || draft == _draft.text) return;
    _draft.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  @override
  void dispose() {
    _store.removeListener(_syncDraft);
    _scroll.dispose();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _options(DemoChatSession session) async {
    final action = await chatOptions(context, session.title, {
      'rename': '重命名',
      'configuration': '选择聊天配置',
      'replyMode': '设置下次回复样例',
      if (session.parentId == null) 'project': '移动到项目',
      if (session.parentId == null && _store.branches(_id).isNotEmpty)
        'branches': '消息分支',
      'export': '导出会话',
      'delete': session.parentId == null ? '删除会话' : '删除分支',
    });
    if (!mounted || action == null) return;
    switch (action) {
      case 'rename':
        final name = await chatText(context, '重命名', initial: session.title);
        if (name != null && mounted) _store.renameSession(_id, name);
      case 'configuration':
        final value = await chatOptions(
          context,
          '当前配置 · ${_store.effectiveConfiguration(session)}',
          {
            for (final configuration in _store.configurationOptions)
              configuration: configuration,
          },
        );
        if (value != null && mounted) _store.selectConfiguration(_id, value);
      case 'replyMode':
        final mode = await chatOptions(context, '下次回复样例', {
          for (final mode in DemoReplyMode.values) mode: mode.label,
        });
        if (mode != null && mounted) _store.selectReplyMode(_id, mode);
      case 'project':
        final project = await chatOptions(context, '移动到项目', {
          0: '移出项目',
          for (final project in _store.projects) project.id: project.title,
        });
        if (project != null && mounted) {
          _store.moveSession(_id, project == 0 ? null : project);
        }
      case 'branches':
        await _openBranches();
      case 'export':
        await openChatDocument(context, '导出预览', _store.export([_id]));
      case 'delete':
        if (await confirmChatDelete(
              context,
              session.parentId == null ? '删除会话？' : '删除分支？',
              '将移除这条演示会话中的消息。',
            ) &&
            mounted) {
          _store.deleteSessions([_id]);
          Navigator.of(context).pop();
        }
    }
  }

  Future<void> _messageOptions(
    DemoChatSession session,
    DemoChatMessage message,
  ) async {
    final action = await chatOptions(context, '消息操作', {
      if (!session.hasActiveReply && message.text.isNotEmpty) 'edit': '编辑消息',
      if (!session.hasActiveReply && !message.fromUser) 'retry': '重新生成此回复',
      if (message.attachment != null) 'removeAttachment': '移除已发送附件',
      if (session.parentId == null) 'branch': '从此消息创建分支',
    });
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        final value = await chatText(context, '编辑消息', initial: message.text);
        if (value != null && mounted) {
          _store.editMessage(_id, message.id, value);
        }
      case 'retry':
        _store.retry(_id, messageId: message.id);
      case 'removeAttachment':
        _store.removeSentAttachment(_id, message.id);
      case 'branch':
        final branch = _store.createBranch(_id, message.id);
        if (branch != null) await openChatSession(context, _store, branch.id);
    }
  }

  Future<void> _openBranches() => pushPreviewPage(
    context,
    title: '消息分支',
    builder: (context) => ListenableBuilder(
      listenable: _store,
      builder: (context, _) => PreviewPage(
        title: '消息分支',
        sections: [
          PreviewSection(
            rows: [
              if (_store.branches(_id).isEmpty) const PreviewRow(label: '暂无分支'),
              for (final branch in _store.branches(_id))
                PreviewRow(
                  label: branch.title,
                  detail: _store.session(_id)?.message(branch.anchorId!)?.text,
                  onTap: () => openChatSession(context, _store, branch.id),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _selectModel() async {
    final model = await chatOptions(context, '选择模型', {
      for (final model in _store.modelOptions) model: model,
    });
    if (model != null && mounted) _store.selectModel(_id, model);
  }

  Future<void> _selectAttachment() async {
    final file = await chatOptions(context, '添加样例附件', {
      for (final file in DemoChatFile.values) file: file.name,
    });
    if (file != null && mounted) _store.attach(_id, file);
  }

  void _send() {
    _store.send(_id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final session = _store.session(_id);
      if (session == null) {
        return const PreviewPage(
          title: '会话',
          sections: [
            PreviewSection(rows: [PreviewRow(label: '会话已移除')]),
          ],
        );
      }
      final chrome = PreviewChrome.of(context);
      final surface = CupertinoColors.systemBackground.resolveFrom(context);
      final messages = session.messages;
      final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
      final compactComposer =
          keyboardInset > 0 &&
          MediaQuery.sizeOf(context).height - keyboardInset < 240;
      return CupertinoPageScaffold(
        backgroundColor: CupertinoColors.systemGroupedBackground,
        navigationBar: CupertinoNavigationBar(
          backgroundColor: surface,
          middle: Text(
            session.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: ChatIconButton(
            label: '会话操作',
            icon: CupertinoIcons.ellipsis_circle,
            onPressed: () => _options(session),
          ),
        ),
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              if (!compactComposer)
                ColoredBox(
                  color: surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              minimumSize: Size.square(PreviewStyle.targetSize),
                              onPressed: _selectModel,
                              child: Text(
                                _store.effectiveModel(session),
                                maxLines: 2,
                              ),
                            ),
                          ),
                        ),
                        if (_store.branches(_id).isNotEmpty)
                          ChatIconButton(
                            label: '消息分支',
                            icon: CupertinoIcons.arrow_branch,
                            onPressed: _openBranches,
                          ),
                        ChatIconButton(
                          label: '聊天工作台',
                          icon: CupertinoIcons.square_grid_2x2,
                          onPressed: () =>
                              openChatWorkbench(context, _store, _id),
                        ),
                        ChatIconButton(
                          label: '实时对话',
                          icon: CupertinoIcons.waveform,
                          onPressed: () => openDemoVoice(context, _store, _id),
                        ),
                      ],
                    ),
                  ),
                ),
              if (!compactComposer && session.nextReply != DemoReplyMode.normal)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('下次回复 · ${session.nextReply.label}'),
                ),
              Expanded(
                child: messages.isEmpty
                    ? const Center(child: Text('发送一条消息开始会话'))
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.all(16),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final message = messages[messages.length - 1 - index];
                          return _MessageBubble(
                            key: ValueKey(message.id),
                            message: message,
                            replyStatus: message.id == session.replyMessageId
                                ? session.replyStatus
                                : null,
                            onOptions:
                                session.parentId != null &&
                                    session.hasActiveReply &&
                                    message.attachment == null
                                ? null
                                : () => _messageOptions(session, message),
                            onTool: () =>
                                openChatTool(context, _store, _id, message.id),
                            onPlugin: () => openChatPlugin(
                              context,
                              _store,
                              _id,
                              message.id,
                            ),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!compactComposer) _replyBanner(session.replyStatus),
                      if (!compactComposer && session.attachment != null)
                        _attachment(session),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          ChatIconButton(
                            label: '添加附件',
                            icon: CupertinoIcons.paperclip,
                            onPressed: _selectAttachment,
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: compactComposer
                                      ? PreviewStyle.targetSize + 4
                                      : double.infinity,
                                ),
                                child: Semantics(
                                  label: '消息草稿',
                                  child: CupertinoTextField(
                                    key: const ValueKey('chat-draft'),
                                    controller: _draft,
                                    placeholder: '输入消息',
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: compactComposer ? 4 : 7,
                                    ),
                                    minLines: 1,
                                    maxLines: 4,
                                    onChanged: (value) =>
                                        _store.updateDraft(_id, value),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (session.replyStatus == DemoReplyStatus.streaming)
                            ChatIconButton(
                              key: const ValueKey('chat-stop'),
                              label: '停止生成',
                              icon: CupertinoIcons.stop_circle_fill,
                              onPressed: () => _store.stop(_id),
                            )
                          else
                            ChatIconButton(
                              key: const ValueKey('chat-send'),
                              label: '发送',
                              icon: CupertinoIcons.arrow_up_circle_fill,
                              onPressed: session.canSend ? _send : null,
                            ),
                        ],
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

  Widget _replyBanner(DemoReplyStatus? status) {
    final (label, action, callback) = switch (status) {
      DemoReplyStatus.stopped => ('已停止', '重新生成', () => _store.retry(_id)),
      DemoReplyStatus.failed => ('回复失败', '重试', () => _store.retry(_id)),
      DemoReplyStatus.interrupted => (
        '连接中断',
        '重连续接',
        () => _store.reconnect(_id),
      ),
      _ => (null, '', null),
    };
    if (label == null) return const SizedBox.shrink();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Semantics(liveRegion: true, child: Text(label)),
        CupertinoButton(onPressed: callback, child: Text(action)),
        if (status == DemoReplyStatus.interrupted)
          CupertinoButton(
            onPressed: () => _store.stop(_id),
            child: const Text('停止生成'),
          ),
      ],
    );
  }

  Widget _attachment(DemoChatSession session) {
    final file = session.attachment!;
    final detail = switch (session.uploadStatus!) {
      DemoUploadStatus.uploading => '上传 ${session.uploadProgress}%',
      DemoUploadStatus.ready => '已就绪',
      DemoUploadStatus.canceled => '已取消上传',
    };
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('${file.name} · $detail'),
        if (session.uploadStatus == DemoUploadStatus.uploading)
          CupertinoButton(
            onPressed: () => _store.cancelUpload(_id),
            child: const Text('取消上传'),
          ),
        if (session.uploadStatus == DemoUploadStatus.canceled)
          CupertinoButton(
            onPressed: () => _store.attach(_id, file),
            child: const Text('重试上传'),
          ),
        ChatIconButton(
          label: '移除附件',
          icon: CupertinoIcons.xmark_circle,
          onPressed: () => _store.removeAttachment(_id),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.replyStatus,
    required this.onOptions,
    required this.onTool,
    required this.onPlugin,
  });

  final DemoChatMessage message;
  final DemoReplyStatus? replyStatus;
  final VoidCallback? onOptions;
  final VoidCallback onTool;
  final VoidCallback onPlugin;

  @override
  Widget build(BuildContext context) {
    final accent = CupertinoTheme.of(context).primaryColor;
    return Align(
      alignment: message.fromUser
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(580, MediaQuery.sizeOf(context).width * .86),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DecoratedBox(
            decoration: message.fromUser
                ? BoxDecoration(
                    color: accent.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(PreviewStyle.rowRadius),
                  )
                : PreviewStyle.cardDecoration(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          message.fromUser ? '我' : 'AstrBot',
                          style: TextStyle(
                            color: PreviewStyle.secondaryText(context),
                            fontSize: 14,
                          ),
                        ),
                      ),
                      ChatIconButton(
                        label: '消息操作',
                        icon: CupertinoIcons.ellipsis,
                        onPressed: onOptions,
                      ),
                    ],
                  ),
                  if (message.text.isNotEmpty)
                    Text(message.text)
                  else if (message.attachment == null)
                    Text(switch ((message.fromUser, replyStatus)) {
                      (true, _) => '附件已移除',
                      (_, DemoReplyStatus.streaming) => '等待回复…',
                      (_, DemoReplyStatus.interrupted) => '等待重连续接',
                      _ => '暂无回复',
                    }),
                  if (message.attachment != null)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => openChatDocument(
                        context,
                        message.attachment!.name,
                        message.attachment!.content,
                      ),
                      child: Text(message.attachment!.name),
                    ),
                  if (message.hasTool)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: onTool,
                      child: const Text('工具结果'),
                    ),
                  if (message.hasPlugin)
                    CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: onPlugin,
                      child: const Text('检查清单 · 插件卡片'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
