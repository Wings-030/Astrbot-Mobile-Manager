// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/management/live_content_repository.dart';
import '../../data/management/live_core_management_repository.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import '../conversations/chat_controls.dart';
import '../conversations/chat_download.dart';
import 'live_admin_pagination.dart';
import 'live_admin_widgets.dart';
import 'live_core_management_page.dart' show adminId, adminTitle;

Future<void> openLiveContent(
  BuildContext context,
  DashboardSession session, {
  required bool skills,
}) async {
  if (session.verifiedChannel == null) {
    await dashboardMessage(context, AstrBotApiProblem.unavailable.message);
    return;
  }
  final sdk = session.scopedSdk();
  if (skills) {
    await _SkillsPages(LiveSkillsRepository(sdk)).list(context);
  } else {
    await _KnowledgePages(
      LiveKnowledgeRepository(sdk),
      LiveCoreManagementRepository(sdk),
    ).list(context);
  }
}

Future<List<XFile>> pickManagementFiles(
  BuildContext context, {
  List<XTypeGroup> types = const [],
}) async {
  try {
    return await openFiles(acceptedTypeGroups: types);
  } on PlatformException {
    if (context.mounted) await dashboardMessage(context, '无法打开文件选择器。');
    return [];
  }
}

const managementZip = XTypeGroup(
  label: 'ZIP',
  extensions: ['zip'],
  mimeTypes: ['application/zip', 'application/x-zip-compressed'],
  uniformTypeIdentifiers: ['public.zip-archive'],
);

Future<void> _readJson(BuildContext context, String title, Object? value) =>
    openChatDocument(
      context,
      title,
      const JsonEncoder.withIndent('  ').convert(value),
    );

class _KnowledgePages {
  const _KnowledgePages(this.repo, this.core);
  final LiveKnowledgeRepository repo;
  final LiveCoreManagementRepository core;

  Future<void> list(BuildContext context) => pushPreviewPage(
    context,
    title: '知识库',
    builder: (_) => LiveAdminPagination(
      title: '知识库',
      load: (page, _) => repo.libraries(page),
      name: (row) => adminId(row, 'kb_name'),
      detail: (row) => managementText(row['description']),
      open: _openLibrary,
      controls: (context, run, changed, _) => [
        PreviewRow(
          label: '新建知识库',
          onTap: () => run(() => _editLibrary(context, changed)),
        ),
      ],
    ),
  );

  Future<void> _openLibrary(
    BuildContext context,
    ConfigMap row,
    VoidCallback changed,
  ) async {
    final id = adminId(row, 'kb_id');
    final name = adminId(row, 'kb_name');
    await openAdminActions(
      context,
      name,
      (context, run, _) => [
        PreviewRow(
          label: '查看索引统计',
          onTap: () => run(() async {
            final stats = await repo.stats(id);
            if (!context.mounted) return;
            await dashboardMessage(
              context,
              '${stats['doc_count'] ?? 0} 个文档，${stats['chunk_count'] ?? 0} 个文本块。',
            );
          }),
        ),
        PreviewRow(label: '文档与索引', onTap: () => _documents(context, id)),
        PreviewRow(
          label: '检索测试',
          onTap: () => run(() => _retrieve(context, id)),
        ),
        PreviewRow(
          label: '编辑知识库',
          onTap: () => run(() => _editLibrary(context, changed, id: id)),
        ),
        PreviewRow(
          label: '删除知识库',
          onTap: () => run(
            () => _delete(
              context,
              '删除知识库？',
              '$name 的文档和索引也会删除。',
              changed,
              () => repo.deleteLibrary(id),
            ),
          ),
        ),
      ],
      onResultUnknown: changed,
    );
  }

  static const _kbSchema = {
    'kb_name': {'description': '知识库名称'},
    'description': {'description': '说明', 'type': 'text'},
    'embedding_provider_id': {'description': '向量模型'},
    'rerank_provider_id': {'description': '排序模型'},
    'chunk_size': {'description': '文本块大小', 'type': 'int'},
    'chunk_overlap': {'description': '文本块重叠大小', 'type': 'int'},
    'top_k_dense': {'description': '向量检索数量', 'type': 'int'},
    'top_k_sparse': {'description': '关键词检索数量', 'type': 'int'},
    'top_m_final': {'description': '最终返回数量', 'type': 'int'},
  };

  Future<void> _editLibrary(
    BuildContext context,
    VoidCallback changed, {
    String? id,
  }) async {
    final original = id == null ? null : await repo.library(id);
    final providers = await core.providers();
    if (!context.mounted) return;
    final embeddings = [
      for (final row in providers)
        if (row['provider_type'] == 'embedding') adminId(row),
    ];
    final rerankers = [
      '',
      for (final row in providers)
        if (row['provider_type'] == 'rerank') adminId(row),
    ];
    final fields = <String, dynamic>{
      for (final name in [..._kbSchema.keys, 'emoji'])
        if (original?.containsKey(name) == true) name: original![name],
    };
    await editLiveConfiguration(
      context,
      '知识库配置',
      (
        values: fields,
        schema: {
          ..._kbSchema,
          'embedding_provider_id': {
            ..._kbSchema['embedding_provider_id']!,
            'options': embeddings,
          },
          'rerank_provider_id': {
            ..._kbSchema['rerank_provider_id']!,
            'options': rerankers,
            'labels': ['不使用排序模型', ...rerankers.skip(1)],
          },
        },
      ),
      (values) async {
        if (managementText(values['kb_name']) == null ||
            managementText(values['embedding_provider_id']) == null) {
          throw const AstrBotApiException(AstrBotApiProblem.rejected);
        }
        if (values['rerank_provider_id'] == '')
          values['rerank_provider_id'] = null;
        if (id != null) requireSameConfig(original, await repo.library(id));
        await repo.saveLibrary(values, id: id);
        changed();
      },
      onResultUnknown: changed,
    );
  }

  Future<void> _documents(BuildContext context, String id) => pushPreviewPage(
    context,
    title: '知识库文档',
    builder: (_) => LiveAdminPagination(
      title: '知识库文档',
      load: (page, query) => repo.documents(id, page, query),
      search: true,
      name: (row) => managementText(row['file_name']) ?? adminId(row, 'doc_id'),
      controls: (context, run, changed, _) => [
        PreviewRow(
          label: '导入文档',
          onTap: () => run(() => _import(context, id, changed)),
        ),
        PreviewRow(
          label: '查询已有导入任务',
          onTap: () => run(() async {
            final task = await chatText(context, '导入任务 ID');
            if (task != null && context.mounted) await _task(context, task);
          }),
        ),
      ],
      open: (context, row, changed) async {
        final doc = adminId(row, 'doc_id');
        final data = await repo.document(id, doc);
        if (!context.mounted) return;
        final name = managementText(data['file_name']) ?? doc;
        await openAdminActions(
          context,
          name,
          (context, run, _) => [
            PreviewRow(label: '类型', value: managementText(data['file_type'])),
            PreviewRow(label: '查看文本块', onTap: () => _chunks(context, id, doc)),
            PreviewRow(
              label: '删除文档',
              onTap: () => run(
                () => _delete(
                  context,
                  '删除文档及其索引？',
                  name,
                  changed,
                  () => repo.deleteDocument(id, doc),
                ),
              ),
            ),
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  Future<void> _chunks(BuildContext context, String id, String doc) =>
      pushPreviewPage(
        context,
        title: '文本块',
        builder: (_) => LiveAdminPagination(
          title: '文本块',
          load: (page, _) => repo.chunks(id, doc, page),
          name: (row) => '文本块 ${row['chunk_index'] ?? ''}',
          detail: (row) => '${row['char_count'] ?? '—'} 字符',
          open: (context, row, changed) async {
            final chunk = adminId(row, 'chunk_id');
            await openAdminActions(
              context,
              '文本块 ${row['chunk_index'] ?? ''}',
              (context, run, _) => [
                PreviewRow(
                  label: '查看内容',
                  onTap: () => openChatDocument(
                    context,
                    '文本块',
                    row['content'] as String? ?? '',
                  ),
                ),
                PreviewRow(
                  label: '删除文本块',
                  onTap: () => run(
                    () => _delete(
                      context,
                      '删除文本块？',
                      chunk,
                      changed,
                      () => repo.deleteChunk(id, doc, chunk),
                    ),
                  ),
                ),
              ],
              onResultUnknown: changed,
            );
          },
        ),
      );

  Future<void> _import(
    BuildContext context,
    String id,
    VoidCallback changed,
  ) async {
    final type = await chatOptions(context, '导入方式', {
      'file': '本地文件',
      'url': '文档链接',
      'json': '预切分 JSON',
    });
    if (type == null || !context.mounted) return;
    ConfigMap result;
    switch (type) {
      case 'file':
        final files = await pickManagementFiles(context);
        if (files.isEmpty || !context.mounted) return;
        try {
          result = await repo.upload(id, files);
        } on FileSystemException {
          if (context.mounted) await dashboardMessage(context, '无法读取所选文件。');
          return;
        }
      case 'url':
        final url = await adminInput<String>(
          context,
          '文档链接',
          parse: (text) {
            final uri = Uri.tryParse(text.trim());
            if (uri == null ||
                !const {'http', 'https'}.contains(uri.scheme) ||
                uri.host.isEmpty ||
                uri.userInfo.isNotEmpty) {
              throw const FormatException();
            }
            return uri.toString();
          },
        );
        if (url == null || !context.mounted) return;
        result = await repo.importUrl(id, url);
      default:
        final docs = await adminInput<List<ConfigMap>>(
          context,
          '预切分文档 JSON',
          multiline: true,
          initial: '[{"file_name":"文档.txt","chunks":["第一段内容"]}]',
          parse: (text) {
            final decoded = jsonDecode(text);
            if (decoded is! List ||
                decoded.isEmpty ||
                decoded.any(
                  (row) =>
                      row is! ConfigMap ||
                      managementText(row['file_name']) == null ||
                      row['chunks'] is! List ||
                      (row['chunks'] as List).isEmpty ||
                      (row['chunks'] as List).any(
                        (chunk) => managementText(chunk) == null,
                      ),
                )) {
              throw const FormatException();
            }
            return decoded.cast<ConfigMap>();
          },
        );
        if (docs == null || !context.mounted) return;
        result = await repo.importChunks(id, docs);
    }
    changed();
    if (context.mounted) await _task(context, adminId(result, 'task_id'));
  }

  Future<void> _task(BuildContext context, String id) async {
    var record = await repo.task(id);
    if (!context.mounted) return;
    await openAdminActions(
      context,
      '导入任务',
      (context, run, redraw) => [
        PreviewRow(label: '任务 ID', detail: id),
        PreviewRow(
          label: '状态',
          value: switch (record['status']) {
            'pending' => '排队中',
            'processing' => '正在建立索引',
            'completed' => '处理完成',
            'failed' => '处理失败',
            _ => '未知',
          },
        ),
        if (record['result'] case final result?)
          PreviewRow(
            label: '查看导入结果',
            onTap: () => _readJson(context, '导入结果', result),
          ),
        PreviewRow(
          label: '刷新任务状态',
          onTap: () => run(() async {
            record = await repo.task(id);
            redraw();
          }),
        ),
      ],
    );
  }

  Future<void> _retrieve(BuildContext context, String id) async {
    final query = await chatText(context, '检索词');
    if (query == null || !context.mounted) return;
    final library = await repo.library(id);
    final matches = await repo.retrieve(
      id,
      adminId(library, 'kb_name'),
      query,
      10,
    );
    if (!context.mounted) return;
    await _readJson(context, '检索结果', matches);
  }
}

class _SkillsPages {
  const _SkillsPages(this.repo);
  final LiveSkillsRepository repo;

  Future<void> list(BuildContext context) => pushPreviewPage(
    context,
    title: 'Skills',
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: 'Skills',
      load: repo.skills,
      name: adminTitle,
      detail: (row) =>
          managementText(row['plugin_display_name']) ??
          managementText(row['description']),
      controls: (context, run, reload) => [
        PreviewRow(
          label: '导入 ZIP',
          onTap: () => run(() async {
            final files = await pickManagementFiles(
              context,
              types: const [managementZip],
            );
            if (files.isEmpty || !context.mounted) return;
            if (!await confirmChatDelete(
                  context,
                  '导入技能？',
                  '所选 ${files.length} 个 ZIP 将安装到当前实例。',
                  confirmLabel: '导入',
                ) ||
                !context.mounted)
              return;
            try {
              final result = await repo.upload(files);
              if (context.mounted && files.length > 1)
                await _readJson(context, '导入结果', result);
              reload();
            } on FileSystemException {
              if (context.mounted)
                await dashboardMessage(context, '无法读取所选 ZIP。');
            }
          }),
        ),
        PreviewRow(
          label: 'Neo 候选技能',
          onTap: () => _neo(context, release: false),
        ),
        PreviewRow(
          label: 'Neo 技能发布',
          onTap: () =>
              run(() => _neo(context, release: true, skillsChanged: reload)),
        ),
      ],
      open: (context, row, changed) async {
        final name = adminId(row, 'name');
        final resource = managementOptional(row['resource']);
        final key = managementText(resource['key']);
        final browse =
            row['local_exists'] == true || row['source_type'] == 'plugin';
        final local =
            row['local_exists'] == true &&
            row['readonly'] != true &&
            row['source_type'] != 'plugin';
        var active = row['active'] == true;
        await openAdminActions(
          context,
          name,
          (context, run, redraw) => [
            PreviewRow(
              label: active ? '停用技能' : '启用技能',
              onTap: () => run(() async {
                await repo.enable(name, key, !active);
                changed();
                active = !active;
                redraw();
              }),
            ),
            if (browse)
              PreviewRow(
                label: '浏览文件',
                onTap: () => _files(context, name, key, '', changed),
              ),
            if (local) ...[
              PreviewRow(
                label: '下载 ZIP',
                onTap: () => run(
                  () => saveChatDownload(
                    context,
                    '$name.zip',
                    (options) => repo.archive(name, options),
                  ),
                ),
              ),
              PreviewRow(
                label: '删除技能',
                onTap: () => run(
                  () => _delete(
                    context,
                    '删除本地技能？',
                    name,
                    changed,
                    () => repo.delete(name),
                  ),
                ),
              ),
            ],
          ],
          onResultUnknown: changed,
        );
      },
    ),
  );

  Future<void> _files(
    BuildContext context,
    String skill,
    String? key,
    String path,
    VoidCallback onChanged,
  ) => pushPreviewPage(
    context,
    title: path.isEmpty ? skill : path,
    builder: (_) => LiveAdminCatalog<ConfigMap>(
      title: path.isEmpty ? skill : path,
      load: () => repo.files(skill, path, key),
      name: adminTitle,
      detail: (row) =>
          row['type'] == 'directory' ? '文件夹' : '${row['size'] ?? '—'} 字节',
      onChanged: onChanged,
      open: (context, row, changed) async {
        final path = adminId(row, 'path');
        if (row['type'] == 'directory') {
          await _files(context, skill, key, path, changed);
          return;
        }
        final file = await repo.file(skill, path, key);
        if (!context.mounted) return;
        final content = file['content'];
        if (content is! String)
          throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
        if (file['editable'] != true) {
          await openChatDocument(context, adminTitle(row), content);
          return;
        }
        final edited = await adminInput<String>(
          context,
          adminTitle(row),
          initial: content,
          multiline: true,
        );
        if (edited == null || edited == content || !context.mounted) return;
        requireSameConfig(file, await repo.file(skill, path, key));
        await repo.writeFile(skill, path, key, edited);
        changed();
      },
    ),
  );

  Future<void> _neo(
    BuildContext context, {
    required bool release,
    VoidCallback? skillsChanged,
  }) {
    final title = release ? 'Neo 技能发布' : 'Neo 候选技能';
    return pushPreviewPage(
      context,
      title: title,
      builder: (_) => LiveAdminCatalog<ConfigMap>(
        title: title,
        load: release ? repo.releases : repo.candidates,
        name: (row) => managementText(row['skill_key']) ?? adminTitle(row),
        detail: (row) => managementText(row[release ? 'stage' : 'status']),
        open: (context, row, changed) async {
          final id = adminId(row);
          void releaseChanged() {
            changed();
            skillsChanged?.call();
          }

          await openAdminActions(
            context,
            managementText(row['skill_key']) ?? id,
            (context, run, _) => [
              if (managementText(row['payload_ref']) case final ref?)
                PreviewRow(
                  label: '查看内容',
                  onTap: () => run(() async {
                    final payload = await repo.payload(ref);
                    if (context.mounted)
                      await _readJson(context, '技能内容', payload);
                  }),
                ),
              if (release) ...[
                PreviewRow(
                  label: '同步到当前实例',
                  onTap: () => run(
                    () => _neoAction(
                      context,
                      '同步到当前实例？',
                      id,
                      releaseChanged,
                      () => repo.syncRelease(id),
                    ),
                  ),
                ),
                PreviewRow(
                  label: '回滚发布',
                  onTap: () => run(
                    () => _neoAction(
                      context,
                      '回滚发布？',
                      id,
                      releaseChanged,
                      () => repo.rollbackRelease(id),
                    ),
                  ),
                ),
              ] else ...[
                PreviewRow(
                  label: '录入评估',
                  onTap: () => run(() async {
                    final result = await chatOptions(context, '评估结论', {
                      true: '通过',
                      false: '未通过',
                    });
                    if (result != null && context.mounted)
                      await _neoAction(
                        context,
                        '保存评估结论？',
                        id,
                        changed,
                        () => repo.evaluate(id, result),
                      );
                  }),
                ),
                PreviewRow(
                  label: '提升为发布版本',
                  onTap: () => run(() async {
                    final stage = await chatOptions(context, '发布阶段', {
                      'canary': '灰度',
                      'stable': '稳定',
                    });
                    if (stage != null && context.mounted)
                      await _neoAction(
                        context,
                        '提升为发布版本？',
                        id,
                        changed,
                        () => repo.promote(id, stage),
                      );
                  }),
                ),
              ],
              PreviewRow(
                label: '删除记录',
                onTap: () => run(
                  () => _delete(
                    context,
                    '删除 Neo 记录？',
                    id,
                    changed,
                    () => release
                        ? repo.deleteRelease(id)
                        : repo.deleteCandidate(id),
                  ),
                ),
              ),
            ],
            onResultUnknown: release ? releaseChanged : changed,
          );
        },
      ),
    );
  }

  Future<void> _neoAction(
    BuildContext context,
    String title,
    String id,
    VoidCallback changed,
    Future<Object?> Function() action,
  ) async {
    if (!await confirmChatDelete(context, title, id, confirmLabel: '确认') ||
        !context.mounted)
      return;
    await action();
    changed();
    if (context.mounted) Navigator.of(context).pop();
  }
}

Future<void> _delete(
  BuildContext context,
  String title,
  String detail,
  VoidCallback changed,
  Future<Object?> Function() remove,
) async {
  if (!await confirmChatDelete(context, title, detail) || !context.mounted)
    return;
  await remove();
  changed();
  if (context.mounted) Navigator.of(context).pop();
}
