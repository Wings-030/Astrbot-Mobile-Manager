// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/overview/live_log_repository.dart';
import '../../screens/webui/web_downloads.dart' show webFiles;
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'log_page.dart';

Future<void> openLiveLogs(BuildContext context, DashboardSession session) =>
    pushPreviewPage(
      context,
      title: '日志',
      builder: (_) => _LiveLogPage(session),
    );

class _LiveLogPage extends StatefulWidget {
  const _LiveLogPage(this.session);

  final DashboardSession session;

  @override
  State<_LiveLogPage> createState() => _LiveLogPageState();
}

class _LiveLogPageState extends State<_LiveLogPage> {
  late final _repository = LiveLogRepository(
    () => widget.session.api.verifiedSdk,
  );
  CancelToken? _export;
  Object? _exportChannel;
  int? _exportAccount;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_syncSession);
    _syncSession();
  }

  void _syncSession() {
    final session = widget.session;
    final channel = session.verifiedChannel;
    if (channel != _exportChannel ||
        session.accountGeneration != _exportAccount) {
      _export?.cancel();
    }
    _repository.bind(
      channel,
      authorized: session.authenticated,
      accountGeneration: session.accountGeneration,
    );
  }

  @override
  void dispose() {
    widget.session.removeListener(_syncSession);
    _repository.dispose();
    _export?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LogPage(
    repository: _repository,
    onVisibilityChanged: _repository.setVisible,
    onReload: _repository.reload,
    onExportArchive: _exportArchive,
    exporting: _export != null,
  );

  Future<void> _exportArchive(int? startTime) async {
    final session = widget.session;
    final channel = session.verifiedChannel;
    if (_export != null || channel == null) return;
    final request = CancelToken();
    setState(() {
      _export = request;
      _exportChannel = channel;
      _exportAccount = session.accountGeneration;
    });
    Directory? staging;
    String? result;
    try {
      final cache = await getTemporaryDirectory();
      staging = await cache.createTemp('astrbot-diagnostics-');
      if (request.isCancelled) return;
      final stamp = DateTime.now()
          .toUtc()
          .toIso8601String()
          .substring(0, 19)
          .replaceAll(':', '');
      final name = 'astrbot-diagnostics-$stamp.zip';
      final file = File('${staging.path}${Platform.pathSeparator}$name');
      final sink = file.openWrite();
      try {
        await sink.addStream(
          _repository.exportArchive(
            startTime,
            ApiCallOptions(
              cancellation: request,
              onDownloadHeaders: (mime, _, _) {
                if (mime != 'application/zip' &&
                    mime != 'application/octet-stream') {
                  throw const AstrBotApiException(
                    AstrBotApiProblem.invalidResponse,
                  );
                }
              },
            ),
          ),
        );
      } finally {
        await sink.close();
      }
      if (!mounted ||
          request.isCancelled ||
          !TickerMode.valuesOf(context).enabled ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      final saved = await webFiles.invokeMethod<bool>('saveFile', {
        'path': file.path,
        'name': name,
      });
      if (saved == true) result = '诊断包已保存。';
    } on AstrBotApiException catch (error) {
      result = error.problem.message;
    } on FileSystemException {
      result = '无法写入诊断包。';
    } on MissingPlatformDirectoryException {
      result = '无法访问本机临时目录。';
    } on PlatformException {
      result = '无法保存诊断包。';
    } on MissingPluginException {
      result = '此平台无法保存诊断包。';
    } finally {
      if (staging != null) {
        try {
          await staging.delete(recursive: true);
        } on FileSystemException {
          // The OS can reclaim private cache files if cleanup fails.
        }
      }
      if (mounted) setState(() => _export = null);
    }
    if (mounted && !request.isCancelled && result != null) {
      await dashboardMessage(context, result);
    }
  }
}
