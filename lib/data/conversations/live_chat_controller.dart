// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_sdk.dart';
import 'chat_models.dart';
import 'live_chat_repository.dart';

class LiveChatController extends ChangeNotifier {
  LiveChatController(this._repository, this.entry) : _title = entry.title {
    if (_repository.pending(entry) case final saved?) {
      _pending = saved.message;
      _savedUserId = saved.savedId;
      _turnId = saved.turnId;
      _knownBeforeSend.addAll(saved.knownIds);
    }
  }

  final LiveChatRepository _repository;
  final ChatSessionSummary entry;
  final _messages = <ChatMessage>[];
  final _replyFiles = <ChatAttachment>[];
  final _reply = StringBuffer();
  final _knownBeforeSend = <String>{};
  List<ChatSessionSummary> _threads = const [];
  late String _title;
  String? _project;
  ChatMessage? _pending;
  String? _savedUserId;
  String? _turnId;
  String? _problem;
  Object? _channel;
  bool _loading = false;
  bool _stopping = false;
  bool _hasMore = false;
  bool _cached = false;
  bool _readingCache = false;
  bool _disposed = false;
  int _page = 1;
  int _generation = 0;
  int _historyRevision = 0;
  CancelToken? _cancellation;
  StreamSubscription<Map<String, dynamic>>? _stream;

  String get title => _title;
  String? get project => _project;
  String? get problem => _problem;
  bool get online => _channel != null;
  bool get loading => _loading || (_readingCache && !online);
  bool get stopping => _stopping;
  bool get hasMore => _hasMore;
  bool get cached => _cached;
  bool get streaming => _cancellation != null;
  bool get unconfirmed => _pending != null && !streaming;
  List<ChatSessionSummary> get threads => List.unmodifiable(_threads);

  List<ChatMessage> get messages {
    final streamingReply = _reply.isNotEmpty || _replyFiles.isNotEmpty;
    return [
      for (final message in _messages)
        if (!streamingReply ||
            _turnId == null ||
            message.fromUser ||
            message.turnId != _turnId)
          message,
      if (_pending case final pending?) pending,
      if (streamingReply)
        ChatMessage(
          text: _reply.toString(),
          fromUser: false,
          attachments: List.unmodifiable(_replyFiles),
        ),
    ];
  }

  void bind(Object? channel, {required bool authorized}) {
    if (_channel == channel && authorized) return;
    _generation++;
    _channel = channel;
    _loading = false;
    _readingCache = false;
    _stopping = false;
    _detach();
    if (!authorized) {
      _messages.clear();
      _pending = null;
      _threads = const [];
      _reply.clear();
      _replyFiles.clear();
      _savedUserId = null;
      _turnId = null;
      _knownBeforeSend.clear();
      _title = entry.title;
      _project = null;
      _problem = null;
      _page = 1;
      _hasMore = false;
      _cached = false;
    }
    notifyListeners();
    if (channel != null) unawaited(refresh());
  }

  Future<void> restore({bool older = false}) async {
    if (_readingCache ||
        (!older && _messages.isNotEmpty) ||
        (older && (online || !_hasMore)))
      return;
    final page = older ? _page + 1 : 1;
    final generation = _generation;
    final revision = _historyRevision;
    _readingCache = true;
    notifyListeners();
    try {
      final result = await _repository.cachedHistory(entry, page);
      if (!_current(generation) || revision != _historyRevision) return;
      if (result == null) {
        if (older) _hasMore = false;
        return;
      }
      _merge(result.messages);
      _title = result.session.title;
      _project = result.projectId;
      _threads = result.threads;
      _page = page;
      _hasMore = result.hasMore;
      _cached = true;
    } on AstrBotApiException {
      // A malformed cache page yields to the authenticated server result.
    } finally {
      if (_current(generation)) {
        _readingCache = false;
        notifyListeners();
      }
    }
  }

  Future<void> refresh({bool older = false, bool resume = true}) async {
    if (_disposed || !online || _loading || streaming || (older && !_hasMore))
      return;
    final generation = _generation;
    final page = older ? _page + 1 : 1;
    _loading = true;
    _problem = null;
    notifyListeners();
    ChatRunSnapshot? active;
    try {
      final result = await _repository.history(entry, page: page);
      if (!_current(generation)) return;
      _historyRevision++;
      if (!older) _messages.clear();
      _merge(result.messages);
      _page = page;
      _hasMore = result.hasMore;
      _cached = false;
      _title = result.session.title;
      _project = result.projectId;
      _threads = result.threads;
      _reconcilePending();
      if (!older && result.runs.isNotEmpty && resume) {
        active = result.runs.last;
      } else if (!older && result.runs.isEmpty) {
        final foundReply =
            _turnId != null &&
            _messages.any((m) => !m.fromUser && m.turnId == _turnId);
        if (foundReply || (_pending == null && _turnId == null)) _clearReply();
      }
    } on AstrBotApiException catch (error) {
      if (_current(generation)) _problem = error.problem.message;
    } finally {
      if (_current(generation)) {
        _loading = false;
        if (active != null) {
          _setSnapshot(active);
          _start(
            (token) => _repository.resume(active!.id, token),
            resumed: true,
          );
        } else {
          notifyListeners();
        }
      }
    }
  }

  bool send(
    String text,
    List<ChatAttachment> files, {
    String? provider,
    String? config,
  }) {
    if (!online ||
        _loading ||
        streaming ||
        unconfirmed ||
        (text.isEmpty && files.isEmpty))
      return false;
    _pending = ChatMessage(
      text: text,
      fromUser: true,
      at: DateTime.now(),
      attachments: List.unmodifiable(files),
    );
    _knownBeforeSend
      ..clear()
      ..addAll(_messages.map((m) => m.id).whereType<String>());
    _savedUserId = null;
    _turnId = null;
    _persistPending();
    _clearReply();
    _start(
      (token) => _repository.send(
        entry,
        text,
        files,
        provider: provider,
        config: config,
        cancellation: token,
      ),
    );
    return true;
  }

  void regenerate(String id, {String? provider}) {
    if (!online || loading || streaming || unconfirmed || entry.isThread)
      return;
    _turnId = null;
    _clearReply();
    _start(
      (token) => _repository.regenerate(
        entry.id,
        id,
        provider: provider,
        cancellation: token,
      ),
    );
  }

  void continueEdited(ChatMessage edited, {String? provider, String? config}) {
    final turn = edited.turnId;
    if (turn == null || !online || streaming || loading) {
      unawaited(refresh());
      return;
    }
    _turnId = turn;
    _clearReply();
    _messages.removeWhere(
      (message) =>
          message.at != null &&
          edited.at != null &&
          !message.at!.isBefore(edited.at!),
    );
    _merge([edited]);
    _start(
      (token) => _repository.send(
        entry,
        edited.text,
        edited.attachments,
        provider: provider,
        config: config,
        editedTurnId: turn,
        cancellation: token,
      ),
    );
  }

  ChatMessage? takeUnconfirmed() {
    if (!unconfirmed) return null;
    final draft = _pending;
    _pending = null;
    _savedUserId = null;
    _turnId = null;
    _knownBeforeSend.clear();
    _persistPending();
    _clearReply();
    notifyListeners();
    return draft;
  }

  Future<void> stop() async {
    final token = _cancellation;
    if (token == null || _stopping || !online) return;
    _stopping = true;
    notifyListeners();
    try {
      final stopped = await _repository.stop(entry.id);
      if (stopped && identical(token, _cancellation))
        _finish(token, ended: true);
    } on AstrBotApiException catch (error) {
      if (identical(token, _cancellation)) _problem = error.problem.message;
    } finally {
      if (!_disposed) {
        _stopping = false;
        notifyListeners();
      }
    }
  }

  void detachThreadStream() {
    if (!entry.isThread || !streaming) return;
    _detach();
    _problem = '已停止接收实时回复，服务器可能仍在生成。';
    notifyListeners();
  }

  void _start(
    Stream<Map<String, dynamic>> Function(CancelToken) open, {
    bool resumed = false,
  }) {
    final token = _cancellation = CancelToken();
    var ended = false;
    _problem = null;
    try {
      _stream = open(token).listen(
        (event) {
          if (!identical(token, _cancellation)) return;
          ended = ended || event['type'] == 'end';
          try {
            _event(event);
          } on AstrBotApiException catch (error) {
            _finish(
              token,
              ended: false,
              resumed: resumed,
              problem: error.problem.message,
            );
          }
        },
        onError: (Object error) => _finish(
          token,
          ended: false,
          resumed: resumed,
          problem: error is AstrBotApiException
              ? error.problem.message
              : AstrBotApiProblem.invalidResponse.message,
        ),
        onDone: () => _finish(token, ended: ended, resumed: resumed),
        cancelOnError: true,
      );
    } on AstrBotApiException catch (error) {
      _finish(
        token,
        ended: false,
        resumed: resumed,
        problem: error.problem.message,
      );
      return;
    }
    notifyListeners();
  }

  void _event(Map<String, dynamic> event) {
    final data = event['data'];
    switch (event['type']) {
      case 'user_message_saved':
        if (data is Map) {
          _savedUserId = data['id']?.toString();
          _turnId = chatString(data['turn_id']);
          _persistPending();
        }
      case 'run_started':
        if (data is Map) _turnId = chatString(data['turn_id']) ?? _turnId;
      case 'run_snapshot':
        if (data is Map<String, dynamic>)
          _setSnapshot(ChatRunSnapshot.fromJson(data));
      case 'plain':
        if ((event['chain_type'] == null || event['chain_type'] == 'plain') &&
            data is String) {
          _reply.write(data);
        }
      case 'attachment_saved':
        if (data is Map<String, dynamic>) {
          final attachment = ChatAttachment.fromJson(data);
          if (attachment.id != null &&
              !_replyFiles.any((a) => a.id == attachment.id)) {
            _replyFiles.add(attachment);
          }
        }
      case 'error':
        _problem = '服务器未完成回复。';
    }
    notifyListeners();
  }

  void _setSnapshot(ChatRunSnapshot snapshot) {
    _turnId = snapshot.turnId ?? _turnId;
    _clearReply();
    if (snapshot.reply case final reply?) {
      _reply.write(reply.text);
      _replyFiles.addAll(reply.attachments);
    }
    _reconcilePending();
  }

  void _finish(
    CancelToken token, {
    required bool ended,
    bool resumed = false,
    String? problem,
  }) {
    if (!identical(token, _cancellation)) return;
    _detach();
    final generation = _generation;
    final issue = problem ?? _problem ?? (ended ? null : '连接中断，正在核对服务器上的生成状态。');
    final updated = refresh(resume: !ended && !resumed);
    unawaited(
      updated.then((_) {
        if (!_current(generation) || streaming) return;
        _problem ??= issue;
        notifyListeners();
      }),
    );
  }

  void _merge(List<ChatMessage> incoming) {
    final merged = <String, ChatMessage>{};
    final withoutId = <ChatMessage>[];
    for (final message in [..._messages, ...incoming]) {
      if (message.id case final id?) {
        merged[id] = message;
      } else {
        withoutId.add(message);
      }
    }
    _messages
      ..clear()
      ..addAll(
        [...merged.values, ...withoutId]..sort((a, b) {
          final time = (a.at?.microsecondsSinceEpoch ?? 0).compareTo(
            b.at?.microsecondsSinceEpoch ?? 0,
          );
          return time != 0
              ? time
              : (int.tryParse(a.id ?? '') ?? 0).compareTo(
                  int.tryParse(b.id ?? '') ?? 0,
                );
        }),
      );
  }

  void _reconcilePending() {
    final pending = _pending;
    if (pending == null) return;
    for (final row in _messages.reversed) {
      if (!row.fromUser) continue;
      final sameId = row.id != null && row.id == _savedUserId;
      final sameTurn = row.turnId != null && row.turnId == _turnId;
      final sameRecentMessage =
          _savedUserId == null &&
          _turnId == null &&
          row.id != null &&
          !_knownBeforeSend.contains(row.id) &&
          row.at != null &&
          !row.at!.isBefore(
            pending.at!.subtract(const Duration(seconds: 30)),
          ) &&
          row.text == pending.text &&
          listEquals(
            row.attachments.map((a) => a.id).toList(),
            pending.attachments.map((a) => a.id).toList(),
          );
      if (sameId || sameTurn || sameRecentMessage) {
        _turnId ??= row.turnId;
        _pending = null;
        _persistPending();
        break;
      }
    }
  }

  void _persistPending() {
    final pending = _pending;
    _repository.rememberPending(
      entry,
      pending == null
          ? null
          : (
              message: pending,
              savedId: _savedUserId,
              turnId: _turnId,
              knownIds: Set.unmodifiable(_knownBeforeSend),
            ),
    );
  }

  bool _current(int generation) => !_disposed && _generation == generation;

  void _clearReply() {
    _reply.clear();
    _replyFiles.clear();
  }

  void _detach() {
    final token = _cancellation;
    _cancellation = null;
    token?.cancel();
    unawaited(_stream?.cancel());
    _stream = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _detach();
    super.dispose();
  }
}
