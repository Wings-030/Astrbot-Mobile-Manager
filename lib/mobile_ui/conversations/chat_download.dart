// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../screens/webui/web_downloads.dart' show webFiles;
import '../connected/dashboard_feedback.dart';

Future<void> saveChatDownload(
  BuildContext context,
  String name,
  Stream<List<int>> Function(ApiCallOptions) download,
) async {
  final cancellation = CancelToken();
  final progress = ValueNotifier<double?>(null);
  final navigator = Navigator.of(context, rootNavigator: true);
  final overlay = CupertinoDialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ValueListenableBuilder<double?>(
      valueListenable: progress,
      builder: (context, value, _) => CupertinoAlertDialog(
        title: const Text('正在下载'),
        content: value == null
            ? const CupertinoActivityIndicator()
            : Text('${(value * 100).floor()}%'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => cancellation.cancel(),
            child: const Text('取消'),
          ),
        ],
      ),
    ),
  );
  var finishing = false;
  final dialogClosed = navigator.push(overlay).then((_) {
    if (!finishing) cancellation.cancel();
  });
  void closeProgress() {
    finishing = true;
    if (overlay.isActive && navigator.mounted) navigator.removeRoute(overlay);
  }

  Directory? staging;
  String? result;
  try {
    staging = await (await getTemporaryDirectory()).createTemp('astrbot-chat-');
    if (cancellation.isCancelled) return;
    final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
    final filename = safe.isEmpty || safe == '.' || safe == '..'
        ? 'download'
        : String.fromCharCodes(safe.runes.take(180));
    final file = File('${staging.path}${Platform.pathSeparator}$filename');
    int? length;
    var received = 0;
    final chunks =
        download(
          ApiCallOptions(
            cancellation: cancellation,
            onDownloadHeaders: (_, _, bytes) => length = bytes,
          ),
        ).map((chunk) {
          received += chunk.length;
          if (length case final total? when total > 0) {
            progress.value = (received / total).clamp(0, 1).toDouble();
          }
          return chunk;
        });
    final sink = file.openWrite();
    try {
      await sink.addStream(chunks);
    } finally {
      await sink.close();
    }
    closeProgress();
    if (cancellation.isCancelled || !context.mounted) return;
    final saved = await webFiles.invokeMethod<bool>('saveFile', {
      'path': file.path,
      'name': filename,
    });
    if (saved == true) result = '文件已保存。';
  } on AstrBotApiException catch (error) {
    result = error.problem.message;
  } on FileSystemException {
    result = '无法写入文件。';
  } on PlatformException {
    result = '无法保存文件。';
  } on MissingPlatformDirectoryException {
    result = '无法访问本机临时目录。';
  } on MissingPluginException {
    result = '此平台无法保存文件。';
  } finally {
    closeProgress();
    await dialogClosed;
    // The transition can keep the listenable builder alive after removal.
    await overlay.completed;
    progress.dispose();
    if (staging != null) {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // The operating system can reclaim the temporary directory.
      }
    }
  }
  if (context.mounted && !cancellation.isCancelled && result != null) {
    await dashboardMessage(context, result);
  }
}
