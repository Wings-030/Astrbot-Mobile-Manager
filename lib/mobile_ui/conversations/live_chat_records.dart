// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/astrbot_api.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';

Future<void> openLiveHistory(
  BuildContext context,
  DashboardSession session,
  Map<String, dynamic> entry,
) async {
  final id = dashboardLabel(entry['cid']);
  final user = dashboardLabel(entry['user_id']);
  if (id == null || user == null) return;
  final title = dashboardLabel(entry['title']) ?? '历史会话';
  await pushPreviewPage(
    context,
    title: title,
    builder: (_) => _LiveTextPage(
      title: title,
      fetch: () async {
        final result = dashboardObject(
          await session.api.request(
            '/conversations/${dashboardSegment(id)}',
            query: {'user_id': user},
          ),
        );
        final raw = result['history'];
        final history = raw is String ? jsonDecode(raw) : raw;
        return [
          for (final row in dashboardRecords(history))
            if (_historyText(row['content']) case final text?)
              '${switch (row['role']) {
                'user' => '用户',
                'assistant' => 'AstrBot',
                'tool' => '工具',
                _ => '系统',
              }}\n$text',
        ].join('\n\n');
      },
    ),
  );
}

String? _historyText(Object? content) {
  if (content is String) return dashboardLabel(content);
  if (content is! List) return null;
  return dashboardLabel(
    [
      for (final part in content)
        if (part is Map && part['type'] == 'text')
          ?dashboardLabel(part['text']),
    ].join('\n'),
  );
}

Future<void> openLiveWorkspace(
  BuildContext context,
  DashboardSession session,
  String projectId,
) => pushPreviewPage(
  context,
  title: '工作区文件',
  builder: (_) => _LiveWorkspacePage(session, projectId),
);

class _LiveWorkspacePage extends StatefulWidget {
  const _LiveWorkspacePage(this.session, this.projectId, {this.path = ''});

  final DashboardSession session;
  final String projectId;
  final String path;

  @override
  State<_LiveWorkspacePage> createState() => _LiveWorkspacePageState();
}

class _LiveWorkspacePageState extends State<_LiveWorkspacePage> {
  late Future<List<Map<String, dynamic>>> _files = _load();

  String get _endpoint =>
      '/chat/projects/${dashboardSegment(widget.projectId)}/workspace';

  Future<List<Map<String, dynamic>>> _load() async => dashboardRecords(
    dashboardObject(
      await widget.session.api.request(
        '$_endpoint/files',
        query: {'path': widget.path},
      ),
    )['entries'],
  );

  Future<void> _open(String name, String path, bool directory) =>
      pushPreviewPage(
        context,
        title: name,
        builder: (_) => directory
            ? _LiveWorkspacePage(widget.session, widget.projectId, path: path)
            : _LiveTextPage(
                title: name,
                fetch: () async {
                  final data = dashboardObject(
                    await widget.session.api.request(
                      '$_endpoint/file',
                      query: {'path': path},
                    ),
                  );
                  final content = data['content'];
                  if (content is! String) {
                    throw const AstrBotApiException(
                      AstrBotApiProblem.invalidResponse,
                    );
                  }
                  return content;
                },
              ),
      );

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.path.isEmpty ? '工作区文件' : widget.path.split('/').last,
    sections: [
      DashboardData(
        future: _files,
        onRetry: () => setState(() => _files = _load()),
        builder: (context, rows) => PreviewSection(
          rows: [
            if (rows.isEmpty) const PreviewRow(label: '暂无文件'),
            for (final row in rows)
              if ((dashboardLabel(row['name']), dashboardLabel(row['path']))
                  case (final name?, final path?))
                PreviewRow(
                  label: name,
                  leading: Icon(
                    row['type'] == 'directory'
                        ? CupertinoIcons.folder
                        : CupertinoIcons.doc,
                  ),
                  onTap: row['type'] == 'directory' || row['readable'] == true
                      ? () => _open(name, path, row['type'] == 'directory')
                      : null,
                ),
          ],
        ),
      ),
    ],
  );
}

class _LiveTextPage extends StatefulWidget {
  const _LiveTextPage({required this.title, required this.fetch});

  final String title;
  final Future<String> Function() fetch;

  @override
  State<_LiveTextPage> createState() => _LiveTextPageState();
}

class _LiveTextPageState extends State<_LiveTextPage> {
  late Future<String> _content = widget.fetch();

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    sections: [
      DashboardData(
        future: _content,
        onRetry: () => setState(() => _content = widget.fetch()),
        builder: (context, text) => Text(text.isEmpty ? '暂无可显示的文本' : text),
      ),
    ],
  );
}
