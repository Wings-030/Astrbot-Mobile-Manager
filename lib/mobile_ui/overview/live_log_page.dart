// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/overview/diagnostic_archive.dart';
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
  bool _savingArchive = false;
  final _archiveProgress = ValueNotifier<DiagnosticArchiveProgress?>(null);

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
      _cancelExport();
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
    _cancelExport();
    _archiveProgress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LogPage(
    repository: _repository,
    onVisibilityChanged: _repository.setVisible,
    onReload: _repository.reload,
    onExportArchive: _exportArchive,
    archiveStatus: _export == null ? null : _archiveStatus(),
  );

  void _cancelExport() {
    if (_export case final request? when !request.isCancelled) request.cancel();
  }

  Widget _archiveStatus() {
    if (_savingArchive) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('等待选择诊断包保存位置'),
      );
    }
    final cancelling = _export?.isCancelled == true;
    return Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<DiagnosticArchiveProgress?>(
            valueListenable: _archiveProgress,
            builder: (context, value, _) =>
                Text(cancelling ? '正在停止下载…' : _archiveProgressText(value)),
          ),
        ),
        CupertinoButton(
          padding: const EdgeInsets.only(left: 12),
          onPressed: cancelling ? null : () => setState(_cancelExport),
          child: const Text('取消下载'),
        ),
      ],
    );
  }

  String _archiveProgressText(DiagnosticArchiveProgress? progress) {
    if (progress == null) return '正在准备诊断包…';
    final received = _sizeLabel(progress.received);
    final total = progress.total;
    if (total == null) return '下载诊断包 · 已接收 $received';
    final percent = (progress.received * 100 ~/ total).clamp(0, 100);
    return '下载诊断包 · $percent%\n$received / ${_sizeLabel(total)}';
  }

  String _sizeLabel(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    return '$bytes B';
  }

  Future<void> _exportArchive(int? startTime) async {
    final session = widget.session;
    final channel = session.verifiedChannel;
    if (_export != null || channel == null) return;
    final account = session.accountGeneration;
    final request = CancelToken();
    _archiveProgress.value = null;
    setState(() {
      _export = request;
      _exportChannel = channel;
      _exportAccount = account;
    });
    bool isCurrent() =>
        mounted &&
        session.verifiedChannel == channel &&
        session.accountGeneration == account &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;

    String? result;
    try {
      await withDiagnosticArchive(
        cache: await getTemporaryDirectory(),
        download: (options) => _repository.exportArchive(startTime, options),
        cancellation: request,
        onProgress: (progress) {
          if (mounted && !request.isCancelled) {
            _archiveProgress.value = progress;
          }
        },
        save: (file) async {
          if (!isCurrent()) return;
          setState(() => _savingArchive = true);
          final saved = await webFiles.invokeMethod<bool>('saveFile', {
            'path': file.path,
            'name': file.uri.pathSegments.last,
          });
          if (saved == true) result = '诊断包已保存。';
        },
      );
    } on DiagnosticArchiveFailure catch (failure) {
      result = switch (failure) {
        DiagnosticArchiveFailure.cancelled => null,
        DiagnosticArchiveFailure.tooLarge =>
          '诊断包超过 ${diagnosticArchiveMaxBytes ~/ (1024 * 1024)} MiB，已停止下载。请缩小时间范围后重试。',
        DiagnosticArchiveFailure.timedOut =>
          '下载超过 ${diagnosticArchiveTimeout.inMinutes} 分钟，已停止。请缩小时间范围后重试。',
      };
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
      if (mounted) {
        setState(() {
          _export = null;
          _savingArchive = false;
        });
      }
    }
    if (!mounted ||
        !isCurrent() ||
        (request.isCancelled &&
            request.cancelError?.error != DiagnosticArchiveFailure.timedOut)) {
      return;
    }
    if (result case final message?) {
      await dashboardMessage(context, message);
    }
  }
}
