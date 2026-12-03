// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../conversations/chat_controls.dart';
import '../demo/demo_management.dart';
import 'managed_catalog.dart';
import 'managed_form.dart';

List<Widget> knowledgeSections(
  BuildContext context,
  DemoManagementStore store,
  ManagedItem base,
) {
  final documents = store.documents(base.id).toList();
  final tasks = store.imports(base.id).toList();
  return [
    PreviewSection(
      title: '文档',
      rows: [
        PreviewRow(
          label: '文档统计',
          value: '${documents.length} 份',
          detail:
              '共 ${documents.fold<int>(0, (total, document) => total + document.chunks.length)} 个分块',
        ),
        PreviewRow(
          label: '导入文档',
          onTap: store.connected
              ? () => _chooseImport(context, store, base.id)
              : null,
        ),
        PreviewRow(
          label: '检索',
          onTap: () => pushPreviewPage(
            context,
            title: '知识检索',
            builder: (_) => _KnowledgeSearch(store, base.id),
          ),
        ),
        if (documents.isEmpty) const PreviewRow(label: '暂无文档'),
        for (final document in documents)
          PreviewRow(
            key: ValueKey(document.id),
            label: document.name,
            detail: '${document.chunks.length} 个分块',
            onTap: () =>
                _openDocument(context, store, document.id, document.name),
          ),
      ],
    ),
    if (tasks.isNotEmpty)
      PreviewSection(
        title: '导入任务',
        rows: [
          for (final import in tasks) ...[
            ManagedFeedback(
              '${import.url ?? import.samples.map((sample) => sample.name).join('、')} · ${import.canceled
                  ? '已取消'
                  : import.active
                  ? '处理中 ${import.progress}%'
                  : '导入完成'}',
              key: ValueKey('knowledge-task-${import.id}'),
            ),
            if (import.active)
              PreviewRow(
                label: '取消导入',
                onTap: () => store.cancelImport(import.id),
              ),
            if (import.canceled)
              PreviewRow(
                label: '重试导入',
                onTap: store.connected
                    ? () => store.retryImport(import.id)
                    : null,
              ),
          ],
        ],
      ),
  ];
}

Future<void> _chooseImport(
  BuildContext context,
  DemoManagementStore store,
  int base,
) async {
  final mode = await chatOptions(context, '导入方式', {
    'one': '选择样例文件',
    'batch': '批量导入样例',
    'url': '从链接导入样例',
  });
  if (mode == null || !context.mounted) return;
  switch (mode) {
    case 'one':
      final sample = await chatOptions(context, '样例文件', {
        KnowledgeSample.meeting: KnowledgeSample.meeting.name,
        KnowledgeSample.guide: KnowledgeSample.guide.name,
      });
      if (sample != null && context.mounted) store.startImport(base, [sample]);
    case 'batch':
      store.startImport(base, [KnowledgeSample.meeting, KnowledgeSample.guide]);
    case 'url':
      final url = await chatText(
        context,
        '样例链接',
        initial: 'https://docs.example.invalid/announcement',
      );
      if (url == null || !context.mounted) return;
      if (!isDemoUrl(url)) {
        await showManagedResult(context, '链接无效', '请输入包含主机名的 HTTP 或 HTTPS 链接。');
      } else {
        store.startImport(base, [KnowledgeSample.link], url: url);
      }
  }
}

Future<void> _openDocument(
  BuildContext context,
  DemoManagementStore store,
  int id,
  String title, {
  int? highlight,
}) => pushPreviewPage(
  context,
  title: title,
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final document = store.document(id);
      return PreviewPage(
        title: document?.name ?? '文档',
        sections: [
          if (document == null)
            const PreviewSection(rows: [PreviewRow(label: '文档已移除')])
          else ...[
            if (highlight != null && document.chunks.containsKey(highlight))
              PreviewSection(
                title: '命中分块',
                rows: [ManagedFeedback(document.chunks[highlight]!)],
              ),
            PreviewSection(
              title: '分块',
              rows: [
                if (document.chunks.isEmpty) const PreviewRow(label: '暂无分块'),
                for (final chunk in document.chunks.entries)
                  PreviewRow(
                    label: '分块 ${chunk.key}',
                    detail: chunk.value,
                    onTap: () =>
                        _openChunk(context, store, id, chunk.key, chunk.value),
                  ),
              ],
            ),
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '查看文档正文',
                  onTap: () => openChatDocument(
                    context,
                    '文档正文',
                    document.chunks.values.join('\n\n'),
                  ),
                ),
                PreviewRow(
                  label: '删除文档',
                  onTap: store.connected
                      ? () async {
                          if (await confirmManagedAction(
                                context,
                                '删除文档？',
                                '此文档的分块也会从检索结果移除。',
                                '删除',
                              ) &&
                              context.mounted) {
                            store.removeDocument(id);
                            if (store.document(id) == null) {
                              Navigator.of(context).pop();
                            }
                          }
                        }
                      : null,
                ),
              ],
            ),
          ],
        ],
      );
    },
  ),
);

Future<void> _openChunk(
  BuildContext context,
  DemoManagementStore store,
  int document,
  int id,
  String text,
) => pushPreviewPage(
  context,
  title: '分块 $id',
  builder: (context) => PreviewPage(
    title: '分块 $id',
    sections: [
      PreviewSection(
        rows: [
          ManagedFeedback(text),
          PreviewRow(
            label: '删除分块',
            onTap: store.connected
                ? () async {
                    if (await confirmManagedAction(
                          context,
                          '删除分块？',
                          '检索结果将移除此分块。',
                          '删除',
                        ) &&
                        context.mounted) {
                      store.removeChunk(document, id);
                      if (store.document(document)?.chunks[id] == null) {
                        Navigator.of(context).pop();
                      }
                    }
                  }
                : null,
          ),
        ],
      ),
    ],
  ),
);

class _KnowledgeSearch extends StatefulWidget {
  const _KnowledgeSearch(this.store, this.base);
  final DemoManagementStore store;
  final int base;

  @override
  State<_KnowledgeSearch> createState() => _KnowledgeSearchState();
}

class _KnowledgeSearchState extends State<_KnowledgeSearch> {
  String _query = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final hits = widget.store.search(widget.base, _query);
      return PreviewPage(
        title: '知识检索',
        sections: [
          CupertinoSearchTextField(
            key: const ValueKey('knowledge-query'),
            placeholder: '搜索文档正文',
            padding: const EdgeInsets.all(PreviewStyle.pageInset - 2),
            onChanged: (text) => setState(() => _query = text),
          ),
          PreviewSection(
            title: _query.trim().isEmpty ? null : '${hits.length} 条命中',
            rows: [
              if (_query.trim().isEmpty)
                const PreviewRow(label: '输入关键词检索')
              else if (hits.isEmpty)
                const PreviewRow(label: '没有匹配的分块'),
              for (final hit in hits)
                PreviewRow(
                  label: hit.document.name,
                  detail: '分块 ${hit.chunk} · ${hit.text}',
                  value: hit.score.toStringAsFixed(2),
                  onTap: () => _openDocument(
                    context,
                    widget.store,
                    hit.document.id,
                    hit.document.name,
                    highlight: hit.chunk,
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}
