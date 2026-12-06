// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import '../../core/api/astrbot_sdk.dart';
import 'chat_models.dart';
import 'chat_private_cache.dart';

class LiveChatRepository {
  LiveChatRepository(this._sdk, this._cache);

  static const _historySize = 60;
  static const _write = ApiCallOptions(
    retryOnReconnect: false,
    trackWriteOutcome: true,
  );
  final AstrBotSdk Function() _sdk;
  final ChatPrivateCache _cache;
  final _pending = <String, PendingChatMessage>{};
  int _nextLocalId = 0;
  static const _sessionList = 'chat-session-list';

  PendingChatMessage? pending(ChatSessionSummary entry) =>
      _pending[_historyKey(entry)];

  void rememberPending(ChatSessionSummary entry, PendingChatMessage? message) {
    final key = _historyKey(entry);
    if (message == null) {
      _pending.remove(key);
    } else {
      _pending[key] = message;
    }
  }

  void clearPending() => _pending.clear();

  int nextLocalMessageId() => ++_nextLocalId;

  Future<List<ChatSessionSummary>> sessions({String? projectId}) async {
    final store = _cache.writer(_sessionList, 0);
    final sdk = _sdk();
    final data = projectId == null
        ? await sdk.listChatSessions(platformId: 'webchat')
        : await sdk.listChatProjectSessions(projectId: projectId);
    final rows = data is Map ? data['sessions'] ?? data['items'] : data;
    final result = chatRows(rows).map(ChatSessionSummary.fromJson).toList();
    if (projectId == null)
      unawaited(store(result.take(100).map(_sessionJson).toList()));
    return result;
  }

  Future<List<ChatSessionSummary>?> cachedSessions() async {
    final raw = await _cache.read(_sessionList, 0);
    return raw == null
        ? null
        : chatRows(raw).map(ChatSessionSummary.fromJson).toList();
  }

  Future<({ChatSessionSummary entry, AstrBotApiProblem? placementProblem})>
  createSession({String? projectId}) async {
    final sdk = _sdk();
    final forget = _cache.invalidator(_sessionList);
    final newSession = ChatSessionSummary.fromJson(
      chatObject(
        await sdk.createChatSession(platformId: 'webchat', options: _write),
      ),
    );
    await forget();
    if (projectId != null) {
      try {
        await sdk.addChatProjectSession(
          projectId: projectId,
          sessionId: newSession.id,
          options: _write,
        );
      } on AstrBotApiException catch (error) {
        final problem = error.problem == AstrBotApiProblem.unavailable
            ? AstrBotApiProblem.resultUnknown
            : error.problem;
        return (entry: newSession, placementProblem: problem);
      }
    }
    return (entry: newSession, placementProblem: null);
  }

  Future<void> renameSession(String id, String title) async {
    final forget = _cache.invalidator(_sessionList);
    final forgetHistory = _cache.invalidator('session:$id');
    await _sdk().updateChatSession(
      sessionId: id,
      body: ChatSessionPatchRequest(displayName: title),
      options: _write,
    );
    await forget();
    await forgetHistory();
  }

  Future<void> deleteSession(ChatSessionSummary entry) async {
    final sdk = _sdk();
    final forgetHistory = _cache.invalidator(_historyKey(entry));
    final forgetList = _cache.invalidator(_sessionList);
    if (entry.isThread) {
      await sdk.deleteChatThread(threadId: entry.id, options: _write);
    } else {
      await sdk.deleteChatSession(sessionId: entry.id, options: _write);
      await forgetList();
    }
    await forgetHistory();
    rememberPending(entry, null);
  }

  Future<int> deleteSessions(List<String> ids) async {
    final forgetList = _cache.invalidator(_sessionList);
    final forget = {
      for (final id in ids) id: _cache.invalidator('session:$id'),
    };
    final result = chatObject(
      await _sdk().batchDeleteChatSessions(
        body: ChatSessionBatchDeleteRequest(sessionIds: ids),
        options: _write,
      ),
    );
    final failed = {
      for (final row in chatRows(result['failed_items'])) row['session_id'],
    };
    await forgetList();
    for (final id in ids) {
      if (failed.contains(id)) continue;
      await forget[id]!();
      _pending.remove('session:$id');
    }
    return failed.length;
  }

  Future<ChatHistoryPage> history(
    ChatSessionSummary entry, {
    int page = 1,
    bool cache = true,
  }) async {
    final query = _historyKey(entry);
    final store = _cache.writer(query, page, replaceTail: page == 1);
    final forget = _cache.invalidator(query);
    final sdk = _sdk();
    final Object? value;
    try {
      value = entry.isThread
          ? await sdk.getChatThread(threadId: entry.id)
          : await sdk.getChatSession(
              sessionId: entry.id,
              page: page,
              pageSize: _historySize,
            );
    } on AstrBotApiException catch (error) {
      if (error.problem == AstrBotApiProblem.notFound ||
          error.problem == AstrBotApiProblem.denied) {
        await forget();
      }
      rethrow;
    }
    final result = ChatHistoryPage.fromJson(chatObject(value));
    if (cache && result.runs.isEmpty && page <= 4) {
      await store({
        (entry.isThread ? 'thread' : 'session'): _sessionJson(result.session),
        'history': result.messages.map(_messageJson).toList(),
        'has_more': result.hasMore,
        'threads': result.threads.map(_sessionJson).toList(),
        if (result.projectId case final id?) 'project': {'project_id': id},
      });
    }
    return result;
  }

  Future<ChatHistoryPage?> cachedHistory(
    ChatSessionSummary entry,
    int page,
  ) async {
    final raw = await _cache.read(_historyKey(entry), page);
    return raw == null ? null : ChatHistoryPage.fromJson(chatObject(raw));
  }

  static String _historyKey(ChatSessionSummary entry) =>
      '${entry.isThread ? 'thread' : 'session'}:${entry.id}';

  static Map<String, Object?> _sessionJson(ChatSessionSummary entry) => {
    if (entry.isThread) ...{
      'thread_id': entry.id,
      'selected_text': entry.title,
    } else ...{
      'session_id': entry.id,
      'display_name': entry.title,
    },
    'platform_id': entry.platform,
  };

  static Map<String, Object?> _messageJson(ChatMessage message) => {
    'id': message.id,
    'created_at': message.at?.toIso8601String(),
    'turn_id': message.turnId,
    'content': {
      'type': message.fromUser ? 'user' : 'bot',
      'message': [
        if (message.text.isNotEmpty) {'type': 'plain', 'text': message.text},
        if (message.hasPluginView) {'type': 'view'},
        for (final file in message.attachments)
          {
            'type': file.type,
            'attachment_id': file.id,
            'filename': file.filename,
            'stored_filename': file.storedFilename,
          },
      ],
    },
  };

  Future<ChatSessionSummary> createThread(
    String sessionId,
    String messageId,
    String quote,
  ) async => ChatSessionSummary.fromJson(
    chatObject(
      await _sdk().createChatThread(
        body: ChatThreadCreateRequest(
          sessionId: sessionId,
          parentMessageId: messageId,
          selectedText: quote,
        ),
        options: _write,
      ),
    ),
  );

  Future<ChatMessage> editMessage(
    String sessionId,
    String messageId,
    String text,
  ) async {
    final forget = _cache.invalidator('session:$sessionId');
    final response = chatObject(
      await _sdk().updateChatMessage(
        sessionId: sessionId,
        messageId: messageId,
        body: ChatMessagePatchRequest(
          content: {
            'type': 'user',
            'message': [_textPart(text).toJson()],
          },
        ),
        options: _write,
      ),
    );
    await forget();
    return ChatMessage.fromHistory(chatObject(response['message']));
  }

  Stream<Map<String, dynamic>> send(
    ChatSessionSummary entry,
    String text,
    List<ChatAttachment> attachments, {
    String? provider,
    String? config,
    String? editedTurnId,
    required CancelToken cancellation,
  }) {
    final parts = [
      if (text.isNotEmpty) _textPart(text),
      for (final item in attachments)
        MessagePart(
          typeValue: item.type,
          attachmentId: item.id,
          filename: item.filename,
          storedFilename: item.storedFilename,
        ),
    ];
    final sdk = _sdk();
    final options = ApiCallOptions(
      cancellation: cancellation,
      retryOnReconnect: false,
      trackWriteOutcome: true,
    );
    final events = entry.isThread
        ? sdk.sendChatThreadMessage(
            threadId: entry.id,
            body: ChatThreadMessageRequest(
              message: parts,
              enableStreaming: true,
              selectedProvider: provider,
            ),
            options: options,
          )
        : sdk.sendChatMessage(
            body: ChatRequest(
              sessionId: entry.id,
              message: parts,
              enableStreaming: true,
              selectedProvider: provider,
              configId: config,
              skipUserHistory: editedTurnId == null ? null : true,
              turnId: editedTurnId,
            ),
            options: options,
          );
    return events.map((event) => chatObject(event.decodeJson()));
  }

  Stream<Map<String, dynamic>> regenerate(
    String sessionId,
    String messageId, {
    String? provider,
    required CancelToken cancellation,
  }) async* {
    final forget = _cache.invalidator('session:$sessionId');
    var accepted = false;
    final response = _sdk().regenerateChatMessage(
      sessionId: sessionId,
      messageId: messageId,
      body: ChatMessageRegenerateRequest(
        enableStreaming: true,
        selectedProvider: provider,
      ),
      options: ApiCallOptions(
        cancellation: cancellation,
        retryOnReconnect: false,
        trackWriteOutcome: true,
      ),
    );
    await for (final event in response) {
      final data = chatObject(event.decodeJson());
      if (!accepted && data['type'] == 'session_id') {
        accepted = true;
        await forget();
      }
      yield data;
    }
  }

  Stream<Map<String, dynamic>> resume(String runId, CancelToken cancellation) =>
      _sdk()
          .resumeChatRun(
            runId: runId,
            options: ApiCallOptions(
              cancellation: cancellation,
              retryOnReconnect: false,
            ),
          )
          .map((event) => chatObject(event.decodeJson()));

  Future<bool> stop(String sessionId) async {
    final result = chatObject(
      await _sdk().stopChatSession(sessionId: sessionId, options: _write),
    );
    final count = result['stopped_count'];
    return count is int && count > 0;
  }

  Future<Map<String, String>> choices(String capability) async {
    final data = chatObject(
      await _sdk().listProviders(capability: capability, enabled: true),
    );
    return {
      for (final row in chatRows(data['providers']))
        if (chatString(row['id']) case final id?)
          id: chatString(row['model']) ?? id,
    };
  }

  Future<Map<String, String>> chatConfigs() async {
    final data = chatObject(await _sdk().listChatConfigs());
    return {
      for (final row in chatRows(data['info_list']))
        if (chatString(row['id']) case final id?)
          id: chatString(row['name']) ?? id,
    };
  }

  static MessagePart _textPart(String text) =>
      MessagePart(typeValue: 'plain', text: text);
}
