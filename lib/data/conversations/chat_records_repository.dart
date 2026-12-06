// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import '../../core/api/astrbot_sdk.dart';
import 'chat_models.dart';

typedef ChatProject = ({
  String id,
  String title,
  String? description,
  String? emoji,
  String? workspaceType,
  String? workspacePath,
});
typedef WorkspaceFile = ({
  String name,
  String path,
  bool directory,
  bool readable,
});
typedef SessionGroup = ({String id, String name, List<String> members});
typedef ConversationRecord = ({
  String id,
  String origin,
  String title,
  String? platform,
});
typedef ConversationResults = ({
  List<ConversationRecord> items,
  int totalPages,
});

class ChatRecordsRepository {
  ChatRecordsRepository(this._sdk);

  final AstrBotSdk Function() _sdk;
  static const _write = ApiCallOptions(
    retryOnReconnect: false,
    trackWriteOutcome: true,
  );

  Future<List<ChatProject>> projects() async =>
      chatRows(await _sdk().listChatProjects()).map(_project).toList();

  Future<ChatProject> project(String id) async =>
      _project(chatObject(await _sdk().getChatProject(projectId: id)));

  Future<void> saveProject({
    String? id,
    required String title,
    String? description,
    String? emoji,
    String? workspaceType,
    String? workspacePath,
  }) async {
    final body = ChatProjectRequest(
      title: title,
      description: description,
      emoji: emoji,
      workspaceType: workspaceType,
      workspacePath: workspacePath,
    );
    final sdk = _sdk();
    if (id == null) {
      await sdk.createChatProject(body: body, options: _write);
    } else {
      await sdk.updateChatProject(projectId: id, body: body, options: _write);
    }
  }

  Future<void> deleteProject(String id) async {
    await _sdk().deleteChatProject(projectId: id, options: _write);
  }

  Future<void> moveSession(String sessionId, String? projectId) async {
    final sdk = _sdk();
    if (projectId == null) {
      await sdk.removeChatProjectSession(sessionId: sessionId, options: _write);
    } else {
      await sdk.addChatProjectSession(
        sessionId: sessionId,
        projectId: projectId,
        options: _write,
      );
    }
  }

  Future<List<WorkspaceFile>> workspace(
    String projectId,
    String path, {
    String? sessionId,
  }) async {
    final data = chatObject(
      await _sdk().listChatProjectWorkspaceFiles(
        projectId: projectId,
        path: path,
        sessionId: sessionId,
      ),
    );
    return [
      for (final row in chatRows(data['entries']))
        (
          name: _required(row['name']),
          path: _required(row['path']),
          directory: row['type'] == 'directory',
          readable: row['readable'] == true,
        ),
    ];
  }

  Future<String> readWorkspace(
    String projectId,
    String path, {
    String? sessionId,
  }) async {
    final data = chatObject(
      await _sdk().getChatProjectWorkspaceFile(
        projectId: projectId,
        path: path,
        sessionId: sessionId,
      ),
    );
    final content = data['content'];
    if (content is String) return content;
    throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
  }

  Future<ConversationResults> conversations({
    required int page,
    String query = '',
    String? platform,
  }) async {
    final data = chatObject(
      await _sdk().listConversations(
        page: page,
        pageSize: 25,
        search: query,
        platformId: platform,
        includeHistory: false,
      ),
    );
    final pagination = chatObject(data['pagination']);
    final total = pagination['total_pages'];
    if (total is! int || total < 1) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    return (
      totalPages: total,
      items: [
        for (final row in chatRows(data['conversations']))
          (
            id: _required(row['cid']),
            origin: _required(row['user_id']),
            title: chatString(row['title']) ?? '未命名会话',
            platform: chatString(row['platform_id']),
          ),
      ],
    );
  }

  Future<Map<String, String>> conversationPlatforms() async {
    final data = chatObject(await _sdk().getConversationFilterOptions());
    return {
      for (final row in chatRows(data['bots'] ?? const []))
        if (chatString(row['id']) case final id?)
          id: chatString(row['type']) == null ? id : '$id · ${row['type']}',
    };
  }

  Future<List<Map<String, dynamic>>> conversationMessages(
    ConversationRecord record,
  ) async {
    final data = chatObject(
      await _sdk().getConversation(
        conversationId: record.id,
        userId: record.origin,
      ),
    );
    final raw = data['history'];
    try {
      return chatRows(raw is String ? jsonDecode(raw) : raw ?? const [])
          .toList();
    } on FormatException {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
  }

  Future<void> replaceConversation(
    ConversationRecord record,
    List<Map<String, dynamic>> messages,
  ) async {
    await _sdk().replaceConversationMessages(
      conversationId: record.id,
      userId: record.origin,
      body: ConversationMessagesReplaceRequest(messages: messages),
      options: _write,
    );
  }

  Future<void> renameConversation(
    ConversationRecord record,
    String title,
  ) async {
    await _sdk().updateConversation(
      conversationId: record.id,
      userId: record.origin,
      body: ConversationPatchRequest(title: title),
      options: _write,
    );
  }

  Future<void> removeHistory(ConversationRecord record) async {
    await _sdk().deleteConversation(
      conversationId: record.id,
      userId: record.origin,
      options: _write,
    );
  }

  Future<int> deleteConversations(List<ConversationRecord> records) async {
    final result = chatObject(
      await _sdk().batchDeleteConversations(
        body: ConversationBatchDeleteRequest(
          conversations: records.map(_ref).toList(),
        ),
        options: _write,
      ),
    );
    final failed = result['failed_count'];
    if (failed is! int)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    return failed;
  }

  Stream<List<int>> exportHistory(
    List<ConversationRecord> records,
    String format,
    ApiCallOptions options,
  ) => _sdk().exportConversations(
    body: ConversationExportRequest(
      conversations: records.map(_ref).toList(),
      format: format,
    ),
    options: options,
  );

  Future<List<SessionGroup>> groups() async => [
    for (final row in chatRows(
      chatObject(await _sdk().listSessionGroups())['groups'],
    ))
      (
        id: _required(row['id']),
        name: _required(row['name']),
        members: _strings(row['umos']),
      ),
  ];

  Future<List<String>> activeOrigins() async =>
      _strings(chatObject(await _sdk().listActiveUmos())['umos']);

  Future<void> saveGroup({
    String? id,
    String? name,
    List<String>? add,
    List<String>? remove,
  }) async {
    final sdk = _sdk();
    if (id == null) {
      await sdk.createSessionGroup(
        body: SessionGroupRequest(name: name, umos: add),
        options: _write,
      );
    } else {
      await sdk.updateSessionGroup(
        groupId: id,
        body: SessionGroupRequest(name: name, addUmos: add, removeUmos: remove),
        options: _write,
      );
    }
  }

  Future<void> deleteGroup(String id) async {
    await _sdk().deleteSessionGroup(groupId: id, options: _write);
  }

  Future<({List<Map<String, dynamic>> records, bool more})> rules(
    int page,
    String query,
  ) async {
    const pageSize = 25;
    final data = chatObject(
      await _sdk().listSessionRules(
        page: page,
        pageSize: pageSize,
        search: query,
      ),
    );
    return (
      records: chatRows(data['rules']).toList(),
      more: data['total'] is int && (data['total'] as int) > page * pageSize,
    );
  }

  Future<List<Map<String, dynamic>>> findSenders(String query) async =>
      chatRows(
        chatObject(
          await _sdk().listSessionSenders(search: query, limit: 30),
        )['senders'],
      ).toList();

  Future<Map<String, dynamic>> overrides(String origin) async =>
      chatObject(await _sdk().getSessionOverrides(umo: origin));

  Future<void> saveOverrides(
    String origin,
    Map<String, dynamic> changes, {
    String? alias,
  }) async {
    await _sdk().upsertSessionRule(
      body: SessionRuleRequest(
        umo: origin,
        ruleKey: 'config_overrides',
        userAlias: alias,
        ruleValue: changes,
      ),
      options: _write,
    );
  }

  Future<void> clearOverrides(String origin) async {
    await _sdk().deleteSessionRules(
      body: UmoListRequest(umo: origin, ruleKey: 'config_overrides'),
      options: _write,
    );
  }

  static ConversationRef _ref(ConversationRecord row) =>
      ConversationRef(userId: row.origin, cid: row.id);

  static ChatProject _project(Map<String, dynamic> data) => (
    id: _required(data['project_id']),
    title: chatString(data['title']) ?? '未命名项目',
    description: chatString(data['description']),
    emoji: chatString(data['emoji']),
    workspaceType: chatString(data['workspace_type']),
    workspacePath: chatString(data['workspace_path']),
  );

  static String _required(Object? value) =>
      chatString(value) ??
      (throw const AstrBotApiException(AstrBotApiProblem.invalidResponse));

  static List<String> _strings(Object? value) {
    if (value is! List)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    return value.map(_required).toList();
  }
}
