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
      _localId = saved.localId;
      _savedUserId = saved.savedId;
      _turnId = saved.turnId;
      _runId = saved.runId;
      _pendingRejected = saved.rejected;
    }
  }

  final LiveChatRepository _repository;
  final ChatSessionSummary entry;
  final _messages = <ChatMessage>[];
  final _replyFiles = <ChatAttachment>[];
  final _reply = StringBuffer();
  List<ChatSessionSummary> _threads = const [];
  late String _title;
  String? _project;
  ChatMessage? _pending;
  int? _localId;
  String? _savedUserId;
  String? _turnId;
  String? _runId;
  String? _problem;
  Object? _channel;
  bool _authorized = false;
  bool _pendingRejected = false;
  bool _loading = false;
  bool _stopping = false;
  bool _hasMore = false;
  bool _cached = false;
  bool _readingCache = false;
  bool _disposed = false;
  int _page = 1;
  int _generation = 0;
  int _historyRevision = 0;
  int _recoveryAttempts = 0;
  Timer? _recovery;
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
  bool get pendingSaved => _savedUserId != null;
  bool get pendingRejected => _pendingRejected;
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
    if (_channel == channel && _authorized == authorized) return;
    final interrupted = streaming;
    _generation++;
    _channel = channel;
    _authorized = authorized;
    _loading = false;
    _readingCache = false;
    _stopping = false;
    _detach();
    _cancelRecovery();
    if (interrupted && channel == null && authorized) {
      _problem = '实时回复已中断，连接恢复后将核对会话。';
    }
    if (!authorized) {
      _messages.clear();
      _pending = null;
      _localId = null;
      _pendingRejected = false;
      _threads = const [];
      _reply.clear();
      _replyFiles.clear();
      _savedUserId = null;
      _turnId = null;
      _runId = null;
      _title = entry.title;
      _project = null;
      _problem = null;
      _page = 1;
      _hasMore = false;
      _cached = false;
    }
    notifyListeners();
    if (channel != null) {
      unawaited(refresh());
    } else if (authorized) {
      unawaited(restore());
    }
  }

  Future<void> restore({bool older = false}) async {
    if (_disposed ||
        !_authorized ||
        _readingCache ||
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
    _recovery?.cancel();
    _recovery = null;
    final targetPage = older ? _page + 1 : _page;
    _loading = true;
    _problem = null;
    notifyListeners();
    ChatRunSnapshot? active;
    try {
      final result = await _repository.history(entry);
      if (!_current(generation)) return;
      final messages = [...result.messages];
      var page = 1;
      var more = result.hasMore;
      // History is offset-based. Re-read the loaded window before extending it.
      while (more && page < targetPage) {
        final previous = await _repository.history(
          entry,
          page: ++page,
          cache: result.runs.isEmpty,
        );
        if (!_current(generation)) return;
        messages.addAll(previous.messages);
        more = previous.hasMore;
      }
      if (!_current(generation)) return;
      _historyRevision++;
      _messages.clear();
      _merge(messages);
      _page = page;
      _hasMore = more;
      _cached = false;
      _title = result.session.title;
      _project = result.projectId;
      _threads = result.threads;
      _reconcilePending();
      if (!older && resume) {
        active = _recoverableRun(result.runs);
      }
      if (active == null && !older) {
        _cancelRecovery();
        final foundReply =
            _turnId != null &&
            _messages.any((m) => !m.fromUser && m.turnId == _turnId);
        if (foundReply) {
          _clearReply();
          _runId = _turnId = null;
          _problem = null;
        } else if (_reply.isNotEmpty || _replyFiles.isNotEmpty) {
          _problem = '以下为中断前收到的回复。可刷新核对服务器历史。';
        }
      }
    } on AstrBotApiException catch (error) {
      if (!_current(generation)) return;
      _problem = error.problem.message;
      if (error.problem == AstrBotApiProblem.unavailable && resume && !older) {
        _scheduleRecovery();
      } else if (error.problem == AstrBotApiProblem.notFound ||
          error.problem == AstrBotApiProblem.denied) {
        _messages.clear();
        _threads = const [];
        _hasMore = _cached = false;
        _clearReply();
      }
    } finally {
      if (_current(generation)) {
        _loading = false;
        if (active != null) {
          _setSnapshot(active);
          _start((token) => _repository.resume(active!.id, token));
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
        _repository.pending(entry) != null ||
        (text.isEmpty && files.isEmpty))
      return false;
    _pending = ChatMessage(
      text: text,
      fromUser: true,
      at: DateTime.now(),
      attachments: List.unmodifiable(files),
    );
    _cancelRecovery();
    _localId = _repository.nextLocalMessageId();
    _pendingRejected = false;
    _savedUserId = null;
    _runId = _turnId = null;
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
      sending: true,
    );
    return true;
  }

  void regenerate(String id, {String? provider}) {
    if (!online || loading || streaming || unconfirmed || entry.isThread)
      return;
    _cancelRecovery();
    _runId = _turnId = null;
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
    if (turn == null || !online || streaming || loading || unconfirmed) {
      unawaited(refresh());
      return;
    }
    _cancelRecovery();
    _runId = null;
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
    _cancelRecovery();
    _removePending();
    _savedUserId = null;
    _runId = _turnId = null;
    _clearReply();
    notifyListeners();
    return draft;
  }

  Future<void> stop() async {
    final token = _cancellation;
    if (token == null || _stopping || !online) return;
    _stopping = true;
    final generation = _generation;
    notifyListeners();
    try {
      final stopped = await _repository.stop(entry.id);
      if (stopped && identical(token, _cancellation))
        _finish(token, ended: true);
    } on AstrBotApiException catch (error) {
      if (identical(token, _cancellation)) _problem = error.problem.message;
    } finally {
      if (_current(generation)) {
        _stopping = false;
        notifyListeners();
      }
    }
  }

  void detachThreadStream() {
    if (!entry.isThread || !streaming) return;
    _detach();
    _cancelRecovery();
    _problem = '已停止接收实时回复，服务器可能仍在生成。';
    notifyListeners();
  }

  void _start(
    Stream<Map<String, dynamic>> Function(CancelToken) open, {
    bool sending = false,
  }) {
    final token = _cancellation = CancelToken();
    var ended = false;
    _problem = null;
    void failed(Object error) {
      if (!identical(token, _cancellation)) return;
      final problem = error is AstrBotApiException
          ? error.problem
          : AstrBotApiProblem.invalidResponse;
      if (sending &&
          _savedUserId == null &&
          (problem == AstrBotApiProblem.rejected ||
              error is AstrBotApiException &&
                  error.httpStatus != null &&
                  error.httpStatus! >= 400 &&
                  error.httpStatus! < 500 &&
                  problem != AstrBotApiProblem.resultUnknown)) {
        _pendingRejected = true;
        _persistPending();
      }
      _finish(
        token,
        ended: false,
        recover:
            problem == AstrBotApiProblem.unavailable ||
            problem == AstrBotApiProblem.resultUnknown ||
            !sending && problem == AstrBotApiProblem.notFound,
        problem: problem.message,
      );
    }

    try {
      _stream = open(token).listen(
        (event) {
          if (!identical(token, _cancellation)) return;
          ended = ended || event['type'] == 'end';
          try {
            _event(event);
          } on AstrBotApiException catch (error) {
            failed(error);
          }
        },
        onError: failed,
        onDone: () => _finish(token, ended: ended),
        cancelOnError: true,
      );
    } on AstrBotApiException catch (error) {
      failed(error);
      return;
    }
    notifyListeners();
  }

  void _event(Map<String, dynamic> event) {
    final data = event['data'];
    switch (event['type']) {
      case 'user_message_saved':
        if (data is Map) {
          _savedUserId = data['id']?.toString() ?? _savedUserId;
          _turnId = chatString(data['turn_id']) ?? _turnId;
          _persistPending();
        }
      case 'run_started':
        if (data is Map) {
          _turnId = chatString(data['turn_id']) ?? _turnId;
          _runId = chatString(data['run_id']) ?? _runId;
          _persistPending();
        }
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
    _runId = snapshot.id;
    _turnId = snapshot.turnId ?? _turnId;
    _clearReply();
    if (snapshot.reply case final reply?) {
      _reply.write(reply.text);
      _replyFiles.addAll(reply.attachments);
    }
    _persistPending();
    _reconcilePending();
  }

  ChatRunSnapshot? _recoverableRun(List<ChatRunSnapshot> runs) {
    for (final run in runs.reversed) {
      if (_runId == run.id || (_turnId != null && _turnId == run.turnId)) {
        return run;
      }
    }
    return _pending == null &&
            _turnId == null &&
            _runId == null &&
            _reply.isEmpty &&
            _replyFiles.isEmpty &&
            runs.isNotEmpty
        ? runs.last
        : null;
  }

  void _finish(
    CancelToken token, {
    required bool ended,
    bool recover = true,
    String? problem,
  }) {
    if (!identical(token, _cancellation)) return;
    _detach();
    _problem = problem ?? _problem ?? (ended ? null : '实时回复已中断，正在核对会话。');
    if (ended || !recover) {
      _cancelRecovery();
      final generation = _generation;
      final issue = _problem;
      unawaited(
        refresh(resume: false).then((_) {
          if (!_current(generation) || streaming) return;
          _problem ??= issue;
          notifyListeners();
        }),
      );
    } else {
      _scheduleRecovery();
      notifyListeners();
    }
  }

  void _scheduleRecovery() {
    if (!online || _recovery != null || _recoveryAttempts >= 4) return;
    _recovery = Timer(Duration(seconds: 1 << _recoveryAttempts++), () {
      _recovery = null;
      unawaited(refresh());
    });
  }

  void _cancelRecovery() {
    _recovery?.cancel();
    _recovery = null;
    _recoveryAttempts = 0;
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
    if (_pending == null) return;
    for (final row in _messages.reversed) {
      if (!row.fromUser) continue;
      final sameId = row.id != null && row.id == _savedUserId;
      final sameTurn = row.turnId != null && row.turnId == _turnId;
      if (sameId || sameTurn) {
        _turnId ??= row.turnId;
        _removePending();
        break;
      }
    }
  }

  void _persistPending() {
    final pending = _pending;
    final localId = _localId;
    if (pending == null || localId == null) return;
    _repository.rememberPending(entry, (
      localId: localId,
      message: pending,
      savedId: _savedUserId,
      turnId: _turnId,
      runId: _runId,
      rejected: _pendingRejected,
    ));
  }

  void _removePending() {
    if (_repository.pending(entry)?.localId == _localId) {
      _repository.rememberPending(entry, null);
    }
    _pending = null;
    _localId = null;
    _pendingRejected = false;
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
    _cancelRecovery();
    _detach();
    super.dispose();
  }
}
