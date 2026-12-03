// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

enum DemoReplyStatus { streaming, stopped, failed, interrupted, complete }

enum DemoReplyMode {
  normal('正常'),
  fail('中途失败'),
  disconnect('中途断开');

  const DemoReplyMode(this.label);
  final String label;
}

enum DemoUploadStatus { uploading, ready, canceled }

enum DemoPluginStatus { idle, running, saved }

enum DemoChatFile {
  meeting('会议纪要.txt', '本周会议\n确定周报结构，整理项目资料，周五复核待办。'),
  checklist('检查清单.txt', '演示检查清单\n- 查看会话\n- 核对资料\n- 确认最后一条回复');

  const DemoChatFile(this.name, this.content);
  final String name;
  final String content;
}

class DemoChatProject {
  DemoChatProject._(this.id, this._title);

  final int id;
  String _title;
  String get title => _title;
}

class DemoChatMessage {
  const DemoChatMessage._({
    required this.id,
    required this.text,
    this.model,
    this.attachment,
    this.hasTool = false,
    this.hasPlugin = false,
    this.pluginStatus = DemoPluginStatus.idle,
  });

  final int id;
  final String text;
  final String? model;
  final DemoChatFile? attachment;
  final bool hasTool;
  final bool hasPlugin;
  final DemoPluginStatus pluginStatus;

  bool get fromUser => model == null;

  DemoChatMessage _update({
    String? text,
    bool? hasTool,
    bool? hasPlugin,
    DemoPluginStatus? pluginStatus,
  }) => DemoChatMessage._(
    id: id,
    text: text ?? this.text,
    model: model,
    attachment: attachment,
    hasTool: hasTool ?? this.hasTool,
    hasPlugin: hasPlugin ?? this.hasPlugin,
    pluginStatus: pluginStatus ?? this.pluginStatus,
  );
}

class DemoChatSession {
  DemoChatSession._(
    this.id,
    this._title, {
    this._projectId,
    this.parentId,
    this.anchorId,
    this.platform = '移动预览',
    this.sender = '我',
  });

  final int id;
  final int? parentId;
  final int? anchorId;
  final String platform;
  final String sender;
  String _title;
  int? _projectId;
  String _draft = '';
  String _model = DemoChatStore.models.first;
  String _configuration = DemoChatStore.configurations.first;
  bool _configurationSelected = false;
  DemoReplyMode _nextReply = DemoReplyMode.normal;
  int _nextBranch = 1;
  DemoChatFile _workbenchFile = DemoChatFile.meeting;
  DemoChatFile? _attachment;
  DemoUploadStatus? _uploadStatus;
  int _uploadProgress = 0;
  _DemoReply? _reply;
  final _messages = <DemoChatMessage>[];

  String get title => _title;
  int? get projectId => _projectId;
  String get draft => _draft;
  String get model => _model;
  String get configuration => _configuration;
  DemoReplyMode get nextReply => _nextReply;
  DemoChatFile get workbenchFile => _workbenchFile;
  DemoChatFile? get attachment => _attachment;
  DemoUploadStatus? get uploadStatus => _uploadStatus;
  int get uploadProgress => _uploadProgress;
  DemoReplyStatus? get replyStatus => _reply?.status;
  int? get replyMessageId => _reply?.messageId;
  UnmodifiableListView<DemoChatMessage> get messages =>
      UnmodifiableListView(_messages);
  bool get hasActiveReply =>
      replyStatus == DemoReplyStatus.streaming ||
      replyStatus == DemoReplyStatus.interrupted;

  bool get canSend =>
      !hasActiveReply &&
      (_attachment == null || _uploadStatus == DemoUploadStatus.ready) &&
      (_draft.trim().isNotEmpty || _attachment != null);

  DemoChatMessage? message(int messageId) =>
      _messages.where((message) => message.id == messageId).firstOrNull;
}

class _DemoReply {
  _DemoReply(this.messageId, this.configuration, this.mode);

  final int messageId;
  final String configuration;
  final DemoReplyMode mode;
  int cursor = 0;
  bool pausedOnce = false;
  DemoReplyStatus status = DemoReplyStatus.streaming;
}

class DemoChatStore extends ChangeNotifier {
  bool Function()? retrievalEnabled;
  Iterable<String> Function()? configuredModels;
  Iterable<String> Function()? configuredProfiles;
  String? Function(String, String)? mappedProfile;
  static const models = ['对话模型', '快速模型', '视觉模型'];
  static const configurations = ['默认配置', '简洁回复'];

  Iterable<String> get modelOptions {
    final options = configuredModels?.call().toSet();
    return options == null || options.isEmpty ? models : options;
  }

  Iterable<String> get configurationOptions {
    final options = configuredProfiles?.call().toSet();
    return options == null || options.isEmpty ? configurations : options;
  }

  String effectiveModel(DemoChatSession session) {
    final options = modelOptions;
    return options.contains(session.model) ? session.model : options.first;
  }

  String effectiveConfiguration(DemoChatSession session) {
    final source = session.parentId == null
        ? session
        : this.session(session.parentId!) ?? session;
    final selected = session._configurationSelected
        ? session.configuration
        : mappedProfile?.call(source.title, source.sender) ??
              session.configuration;
    final options = configurationOptions;
    return options.contains(selected) ? selected : options.first;
  }

  void refreshOptions() => notifyListeners();
  static const replyInterval = Duration(milliseconds: 650);
  static const uploadInterval = Duration(milliseconds: 430);
  static const pluginDelay = Duration(milliseconds: 400);

  final _sessions = <int, DemoChatSession>{};
  final _projects = <int, DemoChatProject>{};
  final _generation = <int, Timer>{};
  final _uploads = <int, Timer>{};
  final _pluginActions = <(int, int), Timer>{};
  int _nextId = 1;

  Iterable<DemoChatProject> get projects => _projects.values;
  Iterable<DemoChatSession> get sessions => _sessions.values
      .where((session) => session.parentId == null)
      .toList()
      .reversed;
  Iterable<DemoChatSession> get history =>
      sessions.where((session) => session.messages.isNotEmpty);
  Iterable<DemoChatSession> branches(int id) =>
      _sessions.values.where((session) => session.parentId == id);
  DemoChatSession? session(int id) => _sessions[id];
  DemoChatProject? project(int id) => _projects[id];

  void reset(List<String> titles) {
    _cancelTimers();
    _sessions.clear();
    _projects.clear();
    if (titles.isEmpty) {
      notifyListeners();
      return;
    }
    final project = DemoChatProject._(_nextId++, '周报与资料');
    _projects[project.id] = project;
    for (var i = titles.length - 1; i >= 0; i--) {
      final title = titles[i];
      final session = DemoChatSession._(
        _nextId++,
        title,
        projectId: i == 0 ? project.id : null,
        platform: i == 0 ? 'Telegram' : '微信',
        sender: i == 0 ? '小林' : '阿星',
      );
      session._messages.addAll([
        DemoChatMessage._(id: _nextId++, text: '帮我整理一下$title。'),
        DemoChatMessage._(
          id: _nextId++,
          text: '已经把要点整理出来。可以继续补充资料，或从这条回复创建分支。',
          model: models.first,
        ),
      ]);
      _sessions[session.id] = session;
    }
    notifyListeners();
  }

  DemoChatSession createSession({String? title, int? projectId}) {
    final name = title?.trim();
    final session = DemoChatSession._(
      _nextId++,
      name == null || name.isEmpty ? '新会话' : name,
      projectId: _projects.containsKey(projectId) ? projectId : null,
    );
    _sessions[session.id] = session;
    notifyListeners();
    return session;
  }

  void renameSession(int id, String title) {
    final session = _sessions[id];
    if (session == null || title.trim().isEmpty) return;
    session._title = title.trim();
    _touch(session);
    notifyListeners();
  }

  void _touch(DemoChatSession session) {
    _sessions.remove(session.id);
    _sessions[session.id] = session;
  }

  DemoChatProject createProject(String title) {
    final name = title.trim();
    final project = DemoChatProject._(_nextId++, name.isEmpty ? '新项目' : name);
    _projects[project.id] = project;
    notifyListeners();
    return project;
  }

  void renameProject(int id, String title) {
    final project = _projects[id];
    if (project == null || title.trim().isEmpty) return;
    project._title = title.trim();
    notifyListeners();
  }

  void moveSession(int id, int? projectId) {
    final session = _sessions[id];
    if (session == null ||
        session.parentId != null ||
        (projectId != null && !_projects.containsKey(projectId))) {
      return;
    }
    session._projectId = projectId;
    notifyListeners();
  }

  void deleteProject(int id) {
    if (_projects.remove(id) == null) return;
    for (final session in _sessions.values) {
      if (session._projectId == id) session._projectId = null;
    }
    notifyListeners();
  }

  DemoChatSession? createBranch(int parentId, int messageId) {
    final parent = _sessions[parentId];
    if (parent == null || parent.parentId != null) return null;
    final index = parent._messages.indexWhere(
      (message) => message.id == messageId,
    );
    if (index < 0) return null;
    final branch =
        DemoChatSession._(
            _nextId++,
            '分支 ${parent._nextBranch++}',
            parentId: parentId,
            anchorId: messageId,
          )
          .._model = parent.model
          .._configuration = parent.configuration
          .._configurationSelected = parent._configurationSelected;
    branch._messages.addAll(
      parent._messages
          .take(index + 1)
          .map(
            (message) => message._update(pluginStatus: DemoPluginStatus.idle),
          ),
    );
    _sessions[branch.id] = branch;
    notifyListeners();
    return branch;
  }

  void deleteSessions(Iterable<int> ids) {
    final removed = ids.toSet();
    removed.addAll(
      _sessions.values
          .where((session) => removed.contains(session.parentId))
          .map((session) => session.id)
          .toList(),
    );
    for (final id in removed) {
      _generation.remove(id)?.cancel();
      _uploads.remove(id)?.cancel();
      _pluginActions.removeWhere((key, timer) {
        if (key.$1 != id) return false;
        timer.cancel();
        return true;
      });
      _sessions.remove(id);
    }
    notifyListeners();
  }

  void updateDraft(int id, String value) {
    final session = _sessions[id];
    if (session == null || session._draft == value) return;
    session._draft = value;
    notifyListeners();
  }

  void selectModel(int id, String value) {
    final session = _sessions[id];
    if (session == null || !modelOptions.contains(value)) return;
    session._model = value;
    notifyListeners();
  }

  void selectConfiguration(int id, String value) {
    final session = _sessions[id];
    if (session == null || !configurationOptions.contains(value)) return;
    session._configuration = value;
    session._configurationSelected = true;
    notifyListeners();
  }

  void selectReplyMode(int id, DemoReplyMode mode) {
    final session = _sessions[id];
    if (session == null) return;
    session._nextReply = mode;
    notifyListeners();
  }

  void selectWorkbenchFile(int id, DemoChatFile file) {
    final session = _sessions[id];
    if (session == null || session._workbenchFile == file) return;
    session._workbenchFile = file;
    notifyListeners();
  }

  void editMessage(int id, int messageId, String text) {
    final session = _sessions[id];
    final message = session?.message(messageId);
    if (session == null ||
        session.hasActiveReply ||
        message == null ||
        text.trim().isEmpty) {
      return;
    }
    _replaceMessage(session, message._update(text: text.trim()));
    notifyListeners();
  }

  void send(int id) {
    final session = _sessions[id];
    if (session == null || !session.canSend) return;
    final text = session.draft.trim();
    final attachment = session.attachment;
    session._draft = '';
    session._attachment = null;
    session._uploadStatus = null;
    session._uploadProgress = 0;
    _send(session, text, attachment);
  }

  void sendWorkbench(int id, String text) {
    final session = _sessions[id];
    if (session == null || session.hasActiveReply || text.trim().isEmpty) {
      return;
    }
    _send(session, text.trim(), null);
  }

  void _send(DemoChatSession session, String text, DemoChatFile? attachment) {
    session._messages.add(
      DemoChatMessage._(id: _nextId++, text: text, attachment: attachment),
    );
    final id = _nextId++;
    session._messages.add(
      DemoChatMessage._(id: id, text: '', model: effectiveModel(session)),
    );
    final mode = session.nextReply;
    session._nextReply = DemoReplyMode.normal;
    _startReply(session, id, mode);
  }

  void stop(int id) {
    final session = _sessions[id];
    if (session == null || !session.hasActiveReply) return;
    _generation.remove(id)?.cancel();
    session._reply!.status = DemoReplyStatus.stopped;
    notifyListeners();
  }

  void retry(int id, {int? messageId}) {
    final session = _sessions[id];
    final target = messageId ?? session?._reply?.messageId;
    if (session == null ||
        target == null ||
        session.hasActiveReply ||
        session.message(target)?.fromUser != false) {
      return;
    }
    _pluginActions.remove((id, target))?.cancel();
    _replaceMessage(
      session,
      DemoChatMessage._(id: target, text: '', model: effectiveModel(session)),
    );
    _startReply(session, target, DemoReplyMode.normal);
  }

  void reconnect(int id) {
    final session = _sessions[id];
    if (session?.replyStatus != DemoReplyStatus.interrupted) return;
    session!._reply!.status = DemoReplyStatus.streaming;
    _scheduleChunk(session);
    notifyListeners();
  }

  void _startReply(DemoChatSession session, int messageId, DemoReplyMode mode) {
    session._reply = _DemoReply(
      messageId,
      effectiveConfiguration(session),
      mode,
    );
    _touch(session);
    _scheduleChunk(session);
    notifyListeners();
  }

  void _scheduleChunk(DemoChatSession session) {
    final reply = session._reply!;
    _generation[session.id] = Timer(replyInterval, () {
      _generation.remove(session.id);
      final message = session.message(reply.messageId)!;
      if (reply.cursor == 1 &&
          reply.mode != DemoReplyMode.normal &&
          !reply.pausedOnce) {
        reply.pausedOnce = true;
        reply.status = reply.mode == DemoReplyMode.fail
            ? DemoReplyStatus.failed
            : DemoReplyStatus.interrupted;
        notifyListeners();
        return;
      }
      switch (reply.cursor++) {
        case 0:
          _replaceMessage(session, message._update(text: '我先整理这次请求。'));
        case 1:
          if (retrievalEnabled?.call() ?? true) {
            _replaceMessage(
              session,
              message._update(
                text: '${message.text}\n\n已用本地资料核对样例内容。',
                hasTool: true,
              ),
            );
          }
        case 2:
          final close = reply.configuration == configurations.last
              ? '\n\n要点已整理。'
              : message.hasTool
              ? '\n\n已汇总样例要点。你可以查看工具结果，也可以把结果添加到检查清单。'
              : '\n\n已汇总样例要点。你可以将结果添加到检查清单。';
          _replaceMessage(
            session,
            message._update(text: '${message.text}$close', hasPlugin: true),
          );
          reply.status = DemoReplyStatus.complete;
      }
      if (reply.status == DemoReplyStatus.streaming) _scheduleChunk(session);
      notifyListeners();
    });
  }

  void _replaceMessage(DemoChatSession session, DemoChatMessage message) {
    final index = session._messages.indexWhere(
      (current) => current.id == message.id,
    );
    session._messages[index] = message;
  }

  void attach(int id, DemoChatFile file) {
    final session = _sessions[id];
    if (session == null) return;
    _uploads.remove(id)?.cancel();
    session._attachment = file;
    session._uploadStatus = DemoUploadStatus.uploading;
    session._uploadProgress = 0;
    _uploads[id] = Timer.periodic(uploadInterval, (timer) {
      session._uploadProgress += 25;
      if (session._uploadProgress == 100) {
        session._uploadStatus = DemoUploadStatus.ready;
        _uploads.remove(id)?.cancel();
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void cancelUpload(int id) {
    final session = _sessions[id];
    if (session?.uploadStatus != DemoUploadStatus.uploading) return;
    _uploads.remove(id)?.cancel();
    session!._uploadStatus = DemoUploadStatus.canceled;
    notifyListeners();
  }

  void removeAttachment(int id) {
    final session = _sessions[id];
    if (session == null) return;
    _uploads.remove(id)?.cancel();
    session._attachment = null;
    session._uploadStatus = null;
    session._uploadProgress = 0;
    notifyListeners();
  }

  void removeSentAttachment(int id, int messageId) {
    final session = _sessions[id];
    final message = session?.message(messageId);
    if (session == null ||
        message == null ||
        !message.fromUser ||
        message.attachment == null) {
      return;
    }
    _replaceMessage(
      session,
      DemoChatMessage._(id: message.id, text: message.text),
    );
    notifyListeners();
  }

  void runPluginAction(int id, int messageId) {
    final session = _sessions[id];
    final message = session?.message(messageId);
    if (session == null ||
        message == null ||
        !message.hasPlugin ||
        message.pluginStatus != DemoPluginStatus.idle) {
      return;
    }
    _replaceMessage(
      session,
      message._update(pluginStatus: DemoPluginStatus.running),
    );
    final key = (id, messageId);
    _pluginActions[key] = Timer(pluginDelay, () {
      _pluginActions.remove(key);
      final current = session.message(messageId)!;
      _replaceMessage(
        session,
        current._update(pluginStatus: DemoPluginStatus.saved),
      );
      notifyListeners();
    });
    notifyListeners();
  }

  String export(Iterable<int> ids) => ids
      .map((id) => _sessions[id])
      .nonNulls
      .map(
        (session) => [
          '# ${session.title}',
          for (final message in session.messages)
            '${message.fromUser ? '我' : 'AstrBot'}  ${message.text}${message.attachment == null ? '' : '\n附件  ${message.attachment!.name}'}',
        ].join('\n\n'),
      )
      .join('\n\n---\n\n');

  void _cancelTimers() {
    for (final timer in [
      ..._generation.values,
      ..._uploads.values,
      ..._pluginActions.values,
    ]) {
      timer.cancel();
    }
    _generation.clear();
    _uploads.clear();
    _pluginActions.clear();
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }
}
