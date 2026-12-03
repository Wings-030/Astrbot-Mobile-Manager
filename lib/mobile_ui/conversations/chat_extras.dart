// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../demo/demo_chat.dart';
import 'chat_controls.dart';

Future<void> openChatTool(
  BuildContext context,
  DemoChatStore store,
  int id,
  int messageId,
) => pushPreviewPage(
  context,
  title: '工具结果',
  builder: (context) {
    final model = store.session(id)?.message(messageId)?.model;
    return PreviewPage(
      title: '工具结果',
      sections: [
        PreviewSection(
          title: '本地资料检索',
          rows: [
            PreviewRow(label: '使用模型', value: model ?? '暂无数据'),
            const PreviewRow(label: '检索结果', value: '找到 2 份样例'),
            for (final file in DemoChatFile.values)
              PreviewRow(
                label: file.name,
                onTap: () => openChatDocument(context, file.name, file.content),
              ),
            PreviewRow(
              label: '打开聊天工作台',
              onTap: () => openChatWorkbench(context, store, id),
            ),
          ],
        ),
      ],
    );
  },
);

Future<void> openChatPlugin(
  BuildContext context,
  DemoChatStore store,
  int id,
  int messageId,
) => pushPreviewPage(
  context,
  title: '检查清单',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final phase = store.session(id)?.message(messageId)?.pluginStatus;
      return PreviewPage(
        title: '检查清单',
        sections: [
          PreviewSection(
            rows: [
              const PreviewRow(label: '核对工具结果中的两份资料'),
              Padding(
                padding: const EdgeInsets.all(PreviewStyle.pageInset),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(switch (phase) {
                    DemoPluginStatus.idle => '尚未加入清单',
                    DemoPluginStatus.running => '正在保存…',
                    DemoPluginStatus.saved => '已添加到清单',
                    null => '样例已移除',
                  }),
                ),
              ),
              if (phase == DemoPluginStatus.idle)
                PreviewRow(
                  label: '添加到检查清单',
                  onTap: () => store.runPluginAction(id, messageId),
                ),
            ],
          ),
        ],
      );
    },
  ),
);

Future<void> openChatWorkbench(
  BuildContext context,
  DemoChatStore store,
  int id,
) => pushPreviewPage(
  context,
  title: '聊天工作台',
  builder: (_) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final session = store.session(id);
      final selected = session?.workbenchFile;
      return PreviewPage(
        title: '聊天工作台',
        sections: [
          PreviewSection(
            title: '样例资料',
            rows: [
              for (final file in DemoChatFile.values)
                PreviewRow(
                  label: file.name,
                  onTap: () =>
                      openChatDocument(context, file.name, file.content),
                ),
            ],
          ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '使用样例',
                value: selected?.name,
                onTap: selected == null
                    ? null
                    : () async {
                        final file = await chatOptions(context, '选择样例', {
                          for (final file in DemoChatFile.values)
                            file: file.name,
                        });
                        if (file != null && context.mounted) {
                          store.selectWorkbenchFile(id, file);
                        }
                      },
              ),
              PreviewRow(
                label: '填入草稿',
                onTap: selected == null
                    ? null
                    : () {
                        appendSampleDraft(store, id, selected.content);
                        Navigator.of(context).pop();
                      },
              ),
              PreviewRow(
                label: '发送样例到会话',
                onTap: selected == null || session!.hasActiveReply
                    ? null
                    : () {
                        store.sendWorkbench(id, selected.content);
                        Navigator.of(context).pop();
                      },
              ),
            ],
          ),
        ],
      );
    },
  ),
);

void appendSampleDraft(DemoChatStore store, int id, String text) {
  final draft = store.session(id)?.draft;
  if (draft == null) return;
  store.updateDraft(id, draft.trim().isEmpty ? text : '$draft\n$text');
}

Future<void> openDemoVoice(BuildContext context, DemoChatStore store, int id) =>
    pushPreviewPage(
      context,
      title: '实时对话',
      builder: (_) => _DemoVoicePage(store: store, id: id),
    );

enum _VoiceState {
  idle('已停止'),
  connecting('正在连接'),
  listening('等待样例语音'),
  replying('正在生成样例回复'),
  interrupted('已插话');

  const _VoiceState(this.label);
  final String label;
}

class _DemoVoicePage extends StatefulWidget {
  const _DemoVoicePage({required this.store, required this.id});

  final DemoChatStore store;
  final int id;

  @override
  State<_DemoVoicePage> createState() => _DemoVoicePageState();
}

class _DemoVoicePageState extends State<_DemoVoicePage> {
  static const _transcript = '请把会议纪要整理为三个行动项。';
  static const _reply = '确认周报结构、整理演示素材，并安排交叉检查。';
  _VoiceState _state = _VoiceState.idle;
  Timer? _event;
  bool _hasSample = false;
  bool _hasReply = false;

  void _transition(_VoiceState state, [_VoiceState? next]) {
    _event?.cancel();
    setState(() {
      if (_state == _VoiceState.replying && state == _VoiceState.listening) {
        _hasReply = true;
      }
      _state = state;
    });
    if (next != null) {
      _event = Timer(
        const Duration(milliseconds: 780),
        () => _transition(next),
      );
    }
  }

  @override
  void dispose() {
    _event?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '实时对话',
    sections: [
      PreviewSection(
        title: '样例语音',
        rows: [
          Padding(
            padding: const EdgeInsets.all(PreviewStyle.pageInset),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(_state.label),
            ),
          ),
          if (_state == _VoiceState.idle)
            PreviewRow(
              label: '开始实时对话',
              onTap: () =>
                  _transition(_VoiceState.connecting, _VoiceState.listening),
            )
          else ...[
            if (_state == _VoiceState.listening ||
                _state == _VoiceState.interrupted)
              PreviewRow(
                label: '发送样例语音',
                onTap: () {
                  _hasSample = true;
                  _hasReply = false;
                  _transition(_VoiceState.replying, _VoiceState.listening);
                },
              ),
            if (_state == _VoiceState.replying)
              PreviewRow(
                label: '插话',
                onTap: () => _transition(_VoiceState.interrupted),
              ),
            PreviewRow(
              label: '停止实时对话',
              onTap: () => _transition(_VoiceState.idle),
            ),
          ],
          if (_hasSample) const PreviewRow(label: '样例转写', detail: _transcript),
          if (_hasReply) const PreviewRow(label: '样例回复', detail: _reply),
          PreviewRow(
            label: '使用样例转写',
            onTap: () {
              appendSampleDraft(widget.store, widget.id, _transcript);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    ],
  );
}
