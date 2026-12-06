// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/dashboard_protocol.dart';

String? chatString(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

Map<String, dynamic> chatObject(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

Iterable<Map<String, dynamic>> chatRows(Object? value) {
  if (value is! List) {
    throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
  }
  return value.map(chatObject);
}

class ChatSessionSummary {
  const ChatSessionSummary({
    required this.id,
    required this.title,
    this.platform,
    this.isThread = false,
  });

  final String id;
  final String title;
  final String? platform;
  final bool isThread;

  factory ChatSessionSummary.fromJson(Map<String, dynamic> row) {
    final thread = chatString(row['thread_id']);
    final id = thread ?? chatString(row['session_id']);
    if (id == null) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    return ChatSessionSummary(
      id: id,
      title:
          chatString(
            thread == null ? row['display_name'] : row['selected_text'],
          ) ??
          (thread == null ? '新会话' : '分支会话'),
      platform: chatString(row['platform_id']),
      isThread: thread != null,
    );
  }
}

class ChatAttachment {
  const ChatAttachment({
    required this.type,
    this.id,
    this.filename,
    this.storedFilename,
    this.fileToken,
  });

  final String type;
  final String? id;
  final String? filename;
  final String? storedFilename;
  final String? fileToken;
  bool get canDownload =>
      id != null || storedFilename != null || fileToken != null;

  String get title =>
      filename ??
      switch (type) {
        'image' => '图片',
        'record' => '语音',
        'video' => '视频',
        _ => '附件',
      };

  factory ChatAttachment.fromJson(Map<String, dynamic> row) => ChatAttachment(
    type: chatString(row['type']) ?? 'file',
    id: chatString(row['attachment_id']) ?? chatString(row['id']),
    filename: chatString(row['filename']) ?? chatString(row['name']),
    storedFilename: chatString(row['stored_filename']),
    fileToken: _tokenFromUrl(chatString(row['url'])),
  );

  static String? _tokenFromUrl(String? value) {
    final uri = value == null ? null : Uri.tryParse(value);
    if (uri == null ||
        uri.hasAuthority ||
        uri.hasScheme ||
        !uri.path.startsWith('/'))
      return null;
    return switch (uri.pathSegments) {
      ['api', 'v1', 'files', 'tokens', final token] ||
      [
        'api',
        'file',
        final token,
      ] when RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(token) => token,
      _ => null,
    };
  }
}

class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.fromUser,
    this.id,
    this.turnId,
    this.at,
    this.attachments = const [],
    this.canEdit = false,
    this.canRetry = false,
    this.canFork = false,
    this.hasPluginView = false,
  });

  final String text;
  final bool fromUser;
  final String? id;
  final String? turnId;
  final DateTime? at;
  final List<ChatAttachment> attachments;
  final bool canEdit;
  final bool canRetry;
  final bool canFork;
  final bool hasPluginView;

  factory ChatMessage.fromHistory(Map<String, dynamic> row) {
    final raw = row['content'];
    final content = raw is Map<String, dynamic>
        ? raw
        : {'type': row['sender_id'] == 'bot' ? 'bot' : 'user', 'message': raw};
    final parts = content['message'];
    final text = <String>[];
    final attachments = <ChatAttachment>[];
    var hasPluginView = false;
    if (parts is String) {
      text.add(parts);
    } else if (parts is List) {
      for (final value in parts.whereType<Map<String, dynamic>>()) {
        switch (value['type']) {
          case 'text' || 'plain':
            if (value['text'] case final String part) text.add(part);
          case 'image' || 'record' || 'video' || 'file':
            attachments.add(ChatAttachment.fromJson(value));
          case 'view' || 'actionrow':
            hasPluginView = true;
          case 'error':
            text.add(chatString(value['message']) ?? '回复失败');
        }
      }
    }
    final rawId = row['id'];
    return ChatMessage(
      id: rawId is int ? '$rawId' : chatString(rawId),
      turnId: chatString(row['turn_id']),
      text: text.join('\n'),
      fromUser: content['type'] == 'user',
      at: DateTime.tryParse(chatString(row['created_at']) ?? ''),
      attachments: List.unmodifiable(attachments),
      canEdit: row['can_edit'] == true,
      canRetry: row['can_retry'] == true,
      canFork: row['can_fork'] == true,
      hasPluginView: hasPluginView,
    );
  }
}

class ChatRunSnapshot {
  const ChatRunSnapshot({required this.id, this.turnId, this.reply});

  final String id;
  final String? turnId;
  final ChatMessage? reply;

  factory ChatRunSnapshot.fromJson(Map<String, dynamic> data) {
    final id = chatString(data['run_id']);
    if (id == null) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    final content = data['content'];
    return ChatRunSnapshot(
      id: id,
      turnId: chatString(data['turn_id']),
      reply: content is Map<String, dynamic>
          ? ChatMessage.fromHistory({'content': content})
          : null,
    );
  }
}

typedef PendingChatMessage = ({
  int localId,
  ChatMessage message,
  String? savedId,
  String? turnId,
  String? runId,
  bool rejected,
});

class ChatHistoryPage {
  const ChatHistoryPage({
    required this.session,
    required this.messages,
    required this.hasMore,
    required this.runs,
    required this.threads,
    this.projectId,
  });

  final ChatSessionSummary session;
  final List<ChatMessage> messages;
  final bool hasMore;
  final List<ChatRunSnapshot> runs;
  final List<ChatSessionSummary> threads;
  final String? projectId;

  factory ChatHistoryPage.fromJson(Map<String, dynamic> data) =>
      ChatHistoryPage(
        session: ChatSessionSummary.fromJson(
          chatObject(data['session'] ?? data['thread']),
        ),
        messages: chatRows(data['history'])
            .map(ChatMessage.fromHistory)
            .toList(),
        hasMore: data['has_more'] == true,
        runs: chatRows(data['active_runs'] ?? const [])
            .map(ChatRunSnapshot.fromJson)
            .toList(),
        threads: chatRows(data['threads'] ?? const [])
            .map(ChatSessionSummary.fromJson)
            .toList(),
        projectId: switch (data['project']) {
          {'project_id': final String id} => id,
          _ => null,
        },
      );
}
