// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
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
            onTap: () => PreviewTabs.select(context, 0),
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

class DashboardData<T> extends StatelessWidget {
  const DashboardData({
    super.key,
    required this.future,
    required this.onRetry,
    required this.builder,
  });

  final Future<T> future;
  final VoidCallback onRetry;
  final Widget Function(BuildContext, T) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        return const Center(child: CupertinoActivityIndicator());
      }
      if (snapshot.hasError) {
        return DashboardFailure(snapshot.error, onRetry: onRetry);
      }
      return builder(context, snapshot.data as T);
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
