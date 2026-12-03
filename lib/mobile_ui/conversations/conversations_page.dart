// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../demo/demo_chat.dart';
import 'chat_controls.dart';
import 'chat_page.dart';

class ConversationsPage extends StatefulWidget {
  const ConversationsPage({
    super.key,
    required this.store,
    this.projectId,
    this.history = false,
  });

  final DemoChatStore store;
  final int? projectId;
  final bool history;

  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage> {
  final _selected = <int>{};
  String _query = '';
  String _platform = '';
  String _sender = '';
  bool _selecting = false;

  DemoChatStore get _store => widget.store;

  void _create(BuildContext context) {
    final session = _store.createSession(projectId: widget.projectId);
    openChatSession(context, _store, session.id);
  }

  Future<void> _filter(BuildContext context, {required bool byPlatform}) async {
    final options = _store.history
        .map((s) => byPlatform ? s.platform : s.sender)
        .toSet();
    final key = await chatOptions(context, byPlatform ? '按平台筛选' : '按发送者筛选', {
      '': '全部',
      for (final option in options) option: option,
    });
    if (key == null || !mounted) return;
    setState(() {
      if (byPlatform) {
        _platform = key;
      } else {
        _sender = key;
      }
      _selected.clear();
    });
  }

  Future<void> _delete(BuildContext context, List<int> ids) async {
    if (await confirmChatDelete(
          context,
          '删除选中的会话？',
          '将移除 ${ids.length} 条演示会话及其消息分支。',
        ) &&
        mounted) {
      _store.deleteSessions(ids);
      setState(_selected.clear);
    }
  }

  Future<void> _addToProject(BuildContext context, int projectId) async {
    final choices = {
      for (final session in _store.sessions)
        if (session.projectId != projectId) session.id: session.title,
    };
    if (choices.isEmpty) return;
    final id = await chatOptions(context, '移入会话', choices);
    if (id != null && mounted) _store.moveSession(id, projectId);
  }

  Future<void> _projectOptions(
    BuildContext context,
    DemoChatProject project,
  ) async {
    final choice = await chatOptions(context, project.title, {
      'rename': '重命名项目',
      'delete': '删除项目',
    });
    if (!context.mounted) return;
    if (choice == 'rename') {
      final name = await chatText(context, '重命名项目', initial: project.title);
      if (name != null && mounted) _store.renameProject(project.id, name);
      return;
    }
    if (choice == 'delete') {
      if (await confirmChatDelete(context, '删除项目？', '保留该项目下的会话。') &&
          context.mounted) {
        _store.deleteProject(project.id);
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _store,
    builder: (context, _) {
      final projectId = widget.projectId;
      final project = projectId == null ? null : _store.project(projectId);
      if (projectId != null && project == null) {
        return const PreviewPage(
          title: '项目',
          sections: [
            PreviewSection(rows: [PreviewRow(label: '项目已删除')]),
          ],
        );
      }
      final source = widget.history ? _store.history : _store.sessions;
      final query = _query.trim().toLowerCase();
      final items = source.where((item) {
        if (projectId != null && item.projectId != projectId) return false;
        if (widget.history &&
            _platform.isNotEmpty &&
            item.platform != _platform) {
          return false;
        }
        if (widget.history && _sender.isNotEmpty && item.sender != _sender) {
          return false;
        }
        return query.isEmpty ||
            item.title.toLowerCase().contains(query) ||
            (widget.history &&
                item.messages.any(
                  (message) => message.text.toLowerCase().contains(query),
                ));
      }).toList();
      final selected = items
          .where((item) => _selected.contains(item.id))
          .map((item) => item.id)
          .toList();

      return PreviewPage(
        title: project?.title ?? (widget.history ? '历史会话' : '会话'),
        trailing: widget.history
            ? null
            : ChatIconButton(
                label: '新建会话',
                icon: CupertinoIcons.square_pencil,
                onPressed: () => _create(context),
              ),
        sections: [
          CupertinoSearchTextField(
            placeholder: widget.history ? '搜索标题或消息' : '搜索会话',
            onChanged: (value) => setState(() {
              _query = value;
              _selected.clear();
            }),
          ),
          if (project != null)
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '工作区文件',
                  onTap: () => pushPreviewPage(
                    context,
                    title: '工作区文件',
                    builder: (_) => const _ProjectFilesPage(),
                  ),
                ),
                PreviewRow(
                  label: '移入现有会话',
                  onTap:
                      _store.sessions.any(
                        (session) => session.projectId != project.id,
                      )
                      ? () => _addToProject(context, project.id)
                      : null,
                ),
                PreviewRow(
                  label: '项目操作',
                  onTap: () => _projectOptions(context, project),
                ),
              ],
            )
          else if (widget.history)
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '平台',
                  value: _platform.isEmpty ? '全部' : _platform,
                  onTap: () => _filter(context, byPlatform: true),
                ),
                PreviewRow(
                  label: '发送者',
                  value: _sender.isEmpty ? '全部' : _sender,
                  onTap: () => _filter(context, byPlatform: false),
                ),
              ],
            )
          else
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '项目',
                  value: '${_store.projects.length}',
                  onTap: () => pushPreviewPage(
                    context,
                    title: '项目',
                    builder: (_) => _ProjectsPage(store: _store),
                  ),
                ),
                PreviewRow(
                  label: '历史会话',
                  onTap: () => pushPreviewPage(
                    context,
                    title: '历史会话',
                    builder: (_) =>
                        ConversationsPage(store: _store, history: true),
                  ),
                ),
              ],
            ),
          PreviewSection(
            title: widget.history ? '历史记录' : '最近会话',
            rows: [
              if (items.isEmpty)
                PreviewRow(label: query.isEmpty ? '暂无会话' : '没有找到匹配的会话')
              else
                for (final item in items)
                  PreviewRow(
                    key: ValueKey(item.id),
                    label: item.title,
                    detail: widget.history
                        ? '${item.platform} · ${item.sender}'
                        : null,
                    selected: _selecting ? _selected.contains(item.id) : null,
                    onTap: () {
                      if (!_selecting) {
                        openChatSession(context, _store, item.id);
                      } else {
                        setState(() {
                          if (!_selected.add(item.id)) {
                            _selected.remove(item.id);
                          }
                        });
                      }
                    },
                  ),
              PreviewRow(
                label: _selecting ? '结束批量管理' : '批量管理',
                onTap: _selecting || items.isNotEmpty
                    ? () => setState(() {
                        _selecting = !_selecting;
                        _selected.clear();
                      })
                    : null,
              ),
            ],
          ),
          if (_selecting && selected.isNotEmpty)
            PreviewSection(
              title: '已选 ${selected.length} 条',
              rows: [
                PreviewRow(
                  label: '导出所选会话',
                  onTap: () => openChatDocument(
                    context,
                    '导出预览',
                    _store.export(selected),
                  ),
                ),
                PreviewRow(
                  label: '删除所选会话',
                  onTap: () => _delete(context, selected),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _ProjectsPage extends StatelessWidget {
  const _ProjectsPage({required this.store});

  final DemoChatStore store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => PreviewPage(
      title: '项目',
      trailing: ChatIconButton(
        label: '新建项目',
        icon: CupertinoIcons.add,
        onPressed: () async {
          final value = await chatText(context, '新建项目');
          if (value != null && context.mounted) store.createProject(value);
        },
      ),
      sections: [
        PreviewSection(
          rows: [
            if (store.projects.isEmpty) const PreviewRow(label: '暂无项目'),
            for (final project in store.projects)
              PreviewRow(
                label: project.title,
                value:
                    '${store.sessions.where((session) => session.projectId == project.id).length} 个会话',
                onTap: () => pushPreviewPage(
                  context,
                  title: project.title,
                  builder: (_) =>
                      ConversationsPage(store: store, projectId: project.id),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _ProjectFilesPage extends StatelessWidget {
  const _ProjectFilesPage({this.inFolder = false});

  final bool inFolder;

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: inFolder ? '资料' : '工作区文件',
    sections: [
      PreviewSection(
        rows: [
          if (!inFolder)
            PreviewRow(
              label: '资料',
              leading: const Icon(CupertinoIcons.folder),
              onTap: () => pushPreviewPage(
                context,
                title: '资料',
                builder: (_) => const _ProjectFilesPage(inFolder: true),
              ),
            ),
          for (final file
              in inFolder ? DemoChatFile.values : [DemoChatFile.checklist])
            PreviewRow(
              label: file.name,
              leading: const Icon(CupertinoIcons.doc_text),
              onTap: () => openChatDocument(context, file.name, file.content),
            ),
        ],
      ),
    ],
  );
}
