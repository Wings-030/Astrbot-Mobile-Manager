// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/dashboard_shell.dart';
import '../components/preview_page.dart';
import '../components/preview_tabs.dart';

String dashboardError(Object? error) => error is AstrBotApiException
    ? error.problem.message
    : AstrBotApiProblem.invalidResponse.message;

class DashboardSignInPrompt extends StatelessWidget {
  const DashboardSignInPrompt({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: title,
    sections: [
      PreviewSection(
        rows: [
          PreviewRow(
            label: '登录 AstrBot 面板',
            onTap: () =>
                PreviewTabs.select(context, DashboardTab.overview.index),
          ),
        ],
      ),
    ],
  );
}

class DashboardFailure extends StatelessWidget {
  const DashboardFailure(this.error, {super.key, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => PreviewSection(
    rows: [
      PreviewRow(label: '读取或操作失败', detail: dashboardError(error)),
      if (onRetry != null) PreviewRow(label: '重试', onTap: onRetry),
    ],
  );
}

class DashboardData<T> extends StatefulWidget {
  const DashboardData({
    super.key,
    required this.future,
    required this.onRetry,
    required this.builder,
    this.keepDataOnError = false,
  });

  final Future<T> future;
  final VoidCallback? onRetry;
  final Widget Function(BuildContext, T) builder;
  final bool keepDataOnError;

  @override
  State<DashboardData<T>> createState() => _DashboardDataState<T>();
}

class _DashboardDataState<T> extends State<DashboardData<T>> {
  T? _lastData;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: widget.future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        if (_lastData case final T data when widget.keepDataOnError) {
          return widget.builder(context, data);
        }
        return const Center(child: CupertinoActivityIndicator());
      }
      if (snapshot.hasError) {
        final failure = DashboardFailure(
          snapshot.error,
          onRetry: widget.onRetry,
        );
        if (_lastData case final T data when widget.keepDataOnError) {
          return Column(
            children: [
              failure,
              const SizedBox(height: 8),
              widget.builder(context, data),
            ],
          );
        }
        return failure;
      }
      final data = snapshot.data as T;
      if (widget.keepDataOnError) _lastData = data;
      return widget.builder(context, data);
    },
  );
}

Future<void> dashboardMessage(BuildContext context, String message) =>
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('好'),
          ),
        ],
      ),
    );
