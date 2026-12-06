// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/conversations/chat_models.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'chat_controls.dart';
import 'live_chat_page.dart' show LiveChatPage, LiveMessageBubble;
import 'live_conversation_groups.dart';

Future<void> openLiveCommunication(
  BuildContext context,
  DashboardSession session,
) => pushPreviewPage(
  context,
  title: '实时通信',
  builder: (context) => PreviewPage(
    title: '实时通信',
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(
            label: '实时语音',
            onTap: () => pushPreviewPage(
              context,
              title: '实时语音',
              builder: (_) => _CommunicationPage(session, voice: true),
            ),
          ),
          PreviewRow(
            label: '统一聊天',
            onTap: () => pushPreviewPage(
              context,
              title: '统一聊天',
              builder: (_) => _CommunicationPage(session, voice: false),
            ),
          ),
          PreviewRow(
            label: '发送平台消息',
            onTap: () => _sendPlatformMessage(context, session),
          ),
        ],
      ),
    ],
  ),
);

Future<void> _sendPlatformMessage(
  BuildContext context,
  DashboardSession session,
) async {
  try {
    final bots = await session.chatCommunication.imBots();
    if (!context.mounted) return;
    if (bots.isEmpty) {
      await dashboardMessage(context, '服务器没有已配置的消息平台。');
      return;
    }
    final bot = await chatOptions(context, '选择机器人', {
      for (final id in bots) id: id,
    });
    if (bot == null || !context.mounted) return;
    final origin = await pickLiveOrigin(
      context,
      session.chatRecords,
      platform: bot,
    );
    if (origin == null || !context.mounted) return;
    final text = await chatText(context, '输入平台消息');
    if (text == null || !context.mounted) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('发送平台消息？'),
        content: Text(origin),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('发送'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await session.chatCommunication.sendIm(origin, text);
    if (context.mounted) await dashboardMessage(context, '服务器已接受发送请求。');
  } on AstrBotApiException catch (error) {
    if (context.mounted) await dashboardMessage(context, error.problem.message);
  }
}

class _CommunicationPage extends StatefulWidget {
  const _CommunicationPage(this.session, {required this.voice});
  final DashboardSession session;
  final bool voice;

  @override
  State<_CommunicationPage> createState() => _CommunicationPageState();
}

class _CommunicationPageState extends State<_CommunicationPage> {
  final _draft = TextEditingController();
  final _messages = <ChatMessage>[];
  final _reply = StringBuffer();
  final _audioQueue = Queue<Uint8List>();
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  StreamSubscription<void>? _playback;
  StreamSubscription<Uint8List>? _frames;
  StreamSubscription<Map<String, dynamic>>? _incoming;
  Completer<void>? _framesDone;
  CancelToken? _socketRequest;
  DashboardWebSocket? _socket;
  ChatSessionSummary? _target;
  final _files = <ChatAttachment>[];
  String? _requestId;
  String? _stamp;
  String? _status;
  Timer? _responseTimer;
  Timer? _reconnect;
  Object? _channel;
  late final AppLifecycleListener _lifecycle;
  bool _connecting = false;
  bool _connectionRequested = false;
  bool _visible = false;
  bool _interrupted = false;
  int _reconnectAttempts = 0;
  bool _startingCapture = false;
  bool _recording = false;
  bool _endingCapture = false;
  bool _processing = false;
  bool _audioPlaying = false;
  int _audioGeneration = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _channel = widget.session.verifiedChannel;
    widget.session.addListener(_sessionChanged);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused) {
          _disconnect(status: '实时连接已暂停');
        } else if (state == AppLifecycleState.resumed) {
          _scheduleReconnect();
        }
      },
    );
  }

  void _sessionChanged() {
    final channel = widget.session.verifiedChannel;
    if (channel == _channel) return;
    _channel = channel;
    _disconnect(status: channel == null ? '等待面板连接恢复' : null);
    _scheduleReconnect();
    if (!widget.session.authenticated && mounted)
      setState(() {
        _messages.clear();
        _files.clear();
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_visible) {
        _scheduleReconnect();
      } else if (_socket != null || _connecting || _reconnect != null) {
        _disconnect(status: '实时连接已暂停');
      }
    });
  }

  bool get _canConnect =>
      _connectionRequested &&
      _visible &&
      _channel != null &&
      !_connecting &&
      _socket == null &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _scheduleReconnect() {
    if (!_canConnect || _reconnect != null) return;
    final delay = Duration(seconds: 1 << _reconnectAttempts);
    if (_reconnectAttempts < 5) _reconnectAttempts++;
    _reconnect = Timer(delay, () {
      _reconnect = null;
      unawaited(_connect());
    });
  }

  void _openSocket() {
    _connectionRequested = true;
    _reconnectAttempts = 0;
    unawaited(_connect());
  }

  void _closeSocket() {
    _connectionRequested = false;
    _disconnect();
  }

  Future<void> _connect() async {
    if (!_canConnect) return;
    setState(() {
      _connecting = true;
      _status = null;
    });
    final generation = _generation;
    final cancellation = _socketRequest = CancelToken();
    try {
      final repo = widget.session.chatCommunication;
      final socket = widget.voice
          ? await repo.voice(cancellation)
          : await repo.unified(cancellation);
      if (!_current(generation)) {
        await socket.close();
        return;
      }
      _socket = socket;
      _incoming = socket.messages.listen(
        (event) {
          if (_current(generation)) _receive(event);
        },
        onError: (Object error) {
          if (!_current(generation)) return;
          _disconnect(status: dashboardError(error));
          if (error is AstrBotApiException &&
              error.problem == AstrBotApiProblem.unavailable) {
            _scheduleReconnect();
          } else {
            _connectionRequested = false;
          }
        },
        onDone: () {
          if (!_current(generation)) return;
          _disconnect(status: '实时连接已结束');
          _scheduleReconnect();
        },
        cancelOnError: true,
      );
    } on AstrBotApiException catch (error) {
      if (_current(generation)) {
        _status = error.problem.message;
        if (error.problem != AstrBotApiProblem.unavailable) {
          _connectionRequested = false;
        }
      }
    } finally {
      if (_current(generation)) {
        setState(() => _connecting = false);
        if (_socket == null) _scheduleReconnect();
      }
    }
  }

  Future<void> _pickTarget() async {
    try {
      final entries = await widget.session.chat.sessions();
      if (!mounted) return;
      if (entries.isEmpty) {
        await dashboardMessage(context, '请先在会话标签页新建会话。');
        return;
      }
      final id = await chatOptions(context, '选择 WebChat 会话', {
        for (final entry in entries) entry.id: entry.title,
      });
      if (id != null && mounted)
        setState(() {
          _target = entries.firstWhere((entry) => entry.id == id);
          _messages.clear();
          _reply.clear();
          _files.clear();
          _interrupted = false;
        });
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
    }
  }

  void _sendText() {
    final text = _draft.text.trim();
    final socket = _socket;
    final target = _target;
    if (text.isEmpty || socket == null || target == null || _processing) return;
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    try {
      socket.send({
        'ct': 'chat',
        't': 'send',
        'session_id': target.id,
        'message_id': id,
        'message': [
          {'type': 'plain', 'text': text},
        ],
        'enable_streaming': true,
      });
    } on AstrBotApiException catch (error) {
      _disconnect(status: error.problem.message);
      return;
    }
    _draft.clear();
    setState(() {
      _status = null;
      _processing = true;
      _requestId = id;
      _append(ChatMessage(text: text, fromUser: true));
    });
    _watchResponse();
  }

  Future<void> _startVoice() async {
    final socket = _socket;
    if (socket == null || _recording || _processing || _startingCapture) return;
    final generation = _generation;
    final recorder = _recorder ??= AudioRecorder();
    setState(() => _startingCapture = true);
    try {
      final granted = await recorder.hasPermission();
      if (!_current(generation)) return;
      if (!granted) {
        _status = '需要麦克风权限才能开始说话。';
        return;
      }
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );
      if (!_current(generation)) {
        await recorder.cancel();
        return;
      }
      _stopAudio();
      final stamp = DateTime.now().microsecondsSinceEpoch.toString();
      socket.send({'t': 'start_speaking', 'stamp': stamp});
      _stamp = stamp;
      _framesDone = Completer<void>();
      _frames = stream.listen(
        (frame) {
          if (!_current(generation) || frame.isEmpty) return;
          try {
            socket.send({'t': 'speaking_part', 'data': base64Encode(frame)});
          } on AstrBotApiException catch (error) {
            _disconnect(status: error.problem.message);
          }
        },
        onError: (Object _) {
          if (_current(generation)) _disconnect(status: '麦克风音频读取失败。');
        },
        onDone: () {
          final done = _framesDone;
          if (done != null && !done.isCompleted) done.complete();
        },
      );
      _status = null;
      _recording = true;
    } on PlatformException {
      if (_current(generation)) _disconnect(status: '无法开启麦克风。');
    } on AstrBotApiException catch (error) {
      if (_current(generation)) _disconnect(status: error.problem.message);
    } finally {
      if (_current(generation)) setState(() => _startingCapture = false);
    }
  }

  Future<void> _endVoice() async {
    final stamp = _stamp;
    final socket = _socket;
    final done = _framesDone;
    if (!_recording || _endingCapture || socket == null || stamp == null)
      return;
    final generation = _generation;
    setState(() => _endingCapture = true);
    try {
      await _recorder?.stop();
      if (done != null)
        await done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
      if (!_current(generation)) return;
      await _frames?.cancel();
      if (!_current(generation)) return;
      _frames = null;
      _framesDone = null;
      socket.send({'t': 'end_speaking', 'stamp': stamp});
      setState(() {
        _recording = false;
        _endingCapture = false;
        _processing = true;
        _stamp = null;
      });
      _watchResponse();
    } on PlatformException {
      if (_current(generation)) _disconnect(status: '结束录音失败。');
    } on AstrBotApiException catch (error) {
      if (_current(generation)) _disconnect(status: error.problem.message);
    }
  }

  void _watchResponse() {
    _responseTimer?.cancel();
    _responseTimer = Timer(const Duration(seconds: 90), () {
      _disconnect(status: '实时回复等待超时，请检查服务器设置。');
      _scheduleReconnect();
    });
  }

  void _receive(Map<String, dynamic> event) {
    if (!widget.voice) {
      if (_requestId == null || event['message_id'] != _requestId) return;
    }
    final data = event['data'];
    final type = widget.voice ? event['t'] : event['type'] ?? event['t'];
    if (_processing && type != 'metrics') _watchResponse();
    setState(() {
      switch (type) {
        case 'user_msg':
          if (data case {'text': final String text})
            _append(ChatMessage(text: text, fromUser: true));
        case 'bot_msg' || 'bot_text_chunk':
          if (data case {'text': final String text}) _reply.write(text);
        case 'plain':
          if (data is String &&
              (event['chain_type'] == null || event['chain_type'] == 'plain'))
            _reply.write(data);
        case 'attachment_saved':
          if (data is Map<String, dynamic>) {
            final file = ChatAttachment.fromJson(data);
            if (file.id != null &&
                !_files.any((previous) => previous.id == file.id))
              _files.add(file);
          }
        case 'response' || 'audio_chunk':
          if (data is String) _enqueueAudio(data);
        case 'stop_play':
          _stopAudio();
          _finishReply();
        case 'end':
          _reconnectAttempts = 0;
          _finishReply();
        case 'error':
          _status = '服务器未完成实时回复，请检查模型与语音配置。';
          _finishReply();
      }
    });
  }

  void _finishReply() {
    _responseTimer?.cancel();
    _processing = false;
    _requestId = null;
    if (_reply.isNotEmpty || _files.isNotEmpty) {
      _append(
        ChatMessage(
          text: _reply.toString(),
          fromUser: false,
          attachments: List.unmodifiable(_files),
        ),
      );
    }
    _files.clear();
    _reply.clear();
  }

  void _append(ChatMessage message) {
    _messages.add(message);
    if (_messages.length > 60) _messages.removeAt(0);
  }

  void _enqueueAudio(String data) {
    if (data.length > 2 * 1024 * 1024 || _audioQueue.length >= 16) return;
    try {
      _audioQueue.add(base64Decode(data));
      unawaited(_playNext());
    } on FormatException {
      _status = '收到无法播放的音频。';
    }
  }

  Future<void> _playNext() async {
    if (_audioPlaying || _audioQueue.isEmpty) return;
    _audioPlaying = true;
    final generation = _audioGeneration;
    final player = _player ??= AudioPlayer();
    _playback ??= player.onPlayerComplete.listen((_) {
      _audioPlaying = false;
      unawaited(_playNext());
    });
    final clip = _audioQueue.removeFirst();
    try {
      final mime =
          clip.length >= 4 && String.fromCharCodes(clip.take(4)) == 'RIFF'
          ? 'audio/wav'
          : null;
      await player.play(BytesSource(clip, mimeType: mime));
    } on PlatformException {
      if (mounted && generation == _audioGeneration) {
        setState(() => _status = '当前设备无法播放这段回复音频。');
        _audioPlaying = false;
        unawaited(_playNext());
      }
    }
  }

  void _stopAudio() {
    _audioGeneration++;
    _audioQueue.clear();
    _audioPlaying = false;
    final player = _player;
    if (player != null) unawaited(_ignorePlatform(player.stop()));
  }

  void _disconnect({String? status}) {
    _reconnect?.cancel();
    _reconnect = null;
    if (_processing) _interrupted = true;
    _generation++;
    _socketRequest?.cancel();
    _socketRequest = null;
    final socket = _socket;
    _socket = null;
    unawaited(_incoming?.cancel());
    _incoming = null;
    unawaited(socket?.close());
    unawaited(_frames?.cancel());
    _frames = null;
    _framesDone = null;
    final recorder = _recorder;
    if (recorder != null) unawaited(_ignorePlatform(recorder.cancel()));
    _stopAudio();
    _finishReply();
    _connecting = false;
    _startingCapture = false;
    _endingCapture = false;
    _recording = false;
    _stamp = null;
    _status = status;
    if (mounted) setState(() {});
  }

  static Future<void> _ignorePlatform(Future<void> operation) async {
    try {
      await operation;
    } on PlatformException {
      // Background teardown can race the platform audio lifecycle.
    }
  }

  bool _current(int generation) => mounted && _generation == generation;

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    _lifecycle.dispose();
    _generation++;
    _responseTimer?.cancel();
    _reconnect?.cancel();
    _socketRequest?.cancel();
    unawaited(_incoming?.cancel());
    unawaited(_socket?.close());
    unawaited(_frames?.cancel());
    unawaited(_playback?.cancel());
    final recorder = _recorder;
    final player = _player;
    if (recorder != null) unawaited(_ignorePlatform(recorder.dispose()));
    if (player != null) unawaited(_ignorePlatform(player.dispose()));
    _audioQueue.clear();
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = _socket != null;
    final title = widget.voice ? '实时语音' : '统一聊天';
    return PreviewPage(
      title: title,
      sections: [
        PreviewSection(
          rows: [
            PreviewRow(
              label: connected
                  ? '断开实时连接'
                  : _connecting
                  ? '取消连接'
                  : _connectionRequested
                  ? '停止自动重连'
                  : '连接实时服务',
              onTap: _connectionRequested
                  ? _closeSocket
                  : _channel == null
                  ? null
                  : _openSocket,
            ),
            if (!widget.voice)
              PreviewRow(
                label: '会话',
                value: _target?.title,
                onTap: _processing || _channel == null ? null : _pickTarget,
              ),
            if (_interrupted) const PreviewRow(label: '上次实时请求结果未知'),
            if (_target case final entry? when _interrupted)
              PreviewRow(
                label: '查看会话历史',
                onTap: () => pushPreviewPage(
                  context,
                  title: entry.title,
                  builder: (_) =>
                      LiveChatPage(session: widget.session, entry: entry),
                ),
              ),
            if (widget.voice && connected && !_processing)
              PreviewRow(
                label: _recording ? '结束说话' : '开始说话',
                onTap: _startingCapture || _endingCapture
                    ? null
                    : _recording
                    ? _endVoice
                    : _startVoice,
              ),
            if (widget.voice && _audioPlaying)
              PreviewRow(label: '停止播放', onTap: () => setState(_stopAudio)),
            if (_processing) const PreviewRow(label: '正在等待实时回复'),
            if (_status case final status?) PreviewRow(label: status),
          ],
        ),
        if (!widget.voice && connected && _target != null)
          Row(
            children: [
              Expanded(
                child: CupertinoTextField(
                  controller: _draft,
                  placeholder: '输入消息',
                ),
              ),
              ChatIconButton(
                label: '发送',
                icon: CupertinoIcons.arrow_up_circle_fill,
                onPressed: _processing ? null : _sendText,
              ),
            ],
          ),
        for (final entry in _messages.reversed)
          LiveMessageBubble(message: entry),
        if (_reply.isNotEmpty || _files.isNotEmpty)
          LiveMessageBubble(
            message: ChatMessage(
              text: _reply.toString(),
              fromUser: false,
              attachments: _files,
            ),
          ),
      ],
    );
  }
}
