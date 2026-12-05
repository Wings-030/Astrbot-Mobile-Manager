// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/conversations/chat_files_repository.dart';
import '../../data/conversations/chat_models.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import 'chat_download.dart';

Future<void> openChatMedia(
  BuildContext context,
  ChatFilesRepository repo,
  ChatAttachment file,
) {
  if (file.type != 'image' && file.type != 'record') {
    return saveChatDownload(
      context,
      file.title,
      (options) => repo.download(file, options),
    );
  }
  return pushPreviewPage(
    context,
    title: file.title,
    builder: (_) => _ChatMediaPage(repo, file),
  );
}

class _ChatMediaPage extends StatefulWidget {
  const _ChatMediaPage(this.repo, this.file);
  final ChatFilesRepository repo;
  final ChatAttachment file;

  @override
  State<_ChatMediaPage> createState() => _ChatMediaPageState();
}

class _ChatMediaPageState extends State<_ChatMediaPage> {
  static const _previewLimit = 12 * 1024 * 1024;
  CancelToken? _request;
  late Future<({Uint8List bytes, String? mime})> _content = _load();
  AudioPlayer? _player;
  StreamSubscription<void>? _finished;
  bool _playing = false;
  bool _saving = false;

  Future<({Uint8List bytes, String? mime})> _load() async {
    _request?.cancel();
    final token = _request = CancelToken();
    final buffer = BytesBuilder(copy: false);
    String? mime;
    await for (final chunk in widget.repo.download(
      widget.file,
      ApiCallOptions(
        cancellation: token,
        onDownloadHeaders: (type, _, bytes) {
          mime = type;
          if (bytes != null && bytes > _previewLimit) {
            throw const AstrBotApiException(AstrBotApiProblem.unsupported);
          }
        },
      ),
    )) {
      if (buffer.length + chunk.length > _previewLimit) {
        throw const AstrBotApiException(AstrBotApiProblem.unsupported);
      }
      buffer.add(chunk);
    }
    return (bytes: buffer.takeBytes(), mime: mime);
  }

  Future<void> _play(Uint8List bytes, String? mime) async {
    final player = _player ??= AudioPlayer();
    _finished ??= player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
    final wasPlaying = _playing;
    setState(() => _playing = !wasPlaying);
    try {
      if (wasPlaying) {
        await player.stop();
      } else {
        await player.play(BytesSource(bytes, mimeType: mime));
      }
    } on PlatformException {
      if (mounted) {
        setState(() => _playing = false);
        await dashboardMessage(context, '无法播放该音频，请尝试保存文件。');
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await saveChatDownload(
        context,
        widget.file.title,
        (options) => widget.repo.download(widget.file, options),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _request?.cancel();
    unawaited(_finished?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.file.title,
    sections: [
      DashboardData(
        future: _content,
        onRetry: () => setState(() => _content = _load()),
        builder: (context, content) => widget.file.type == 'image'
            ? Image.memory(
                content.bytes,
                cacheWidth: 2048,
                fit: BoxFit.contain,
                errorBuilder: (_, error, stack) =>
                    const Text('无法预览该图片，请尝试保存文件。'),
              )
            : CupertinoButton.filled(
                onPressed: () => _play(content.bytes, content.mime),
                child: Text(_playing ? '停止播放' : '播放语音'),
              ),
      ),
      PreviewSection(
        rows: [PreviewRow(label: '保存文件', onTap: _saving ? null : _save)],
      ),
    ],
  );
}
