// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import '../../core/api/astrbot_sdk.dart';
import '../../data/management/profile_models.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../conversations/chat_controls.dart';
import 'managed_form.dart';

enum ModelTarget {
  primary('对话模型'),
  fallbacks('回退模型');

  const ModelTarget(this.label);
  final String label;
}

Future<String?> openProfileModelPicker(
  BuildContext context,
  ProfileModelsRepository repository,
  ProfileChoice profile, {
  List<ProfileChoice> profiles = const [],
  ModelTarget target = ModelTarget.primary,
}) => Navigator.of(context).push<String>(
  CupertinoPageRoute(
    fullscreenDialog: true,
    builder: (_) => _ProfileModelPicker(
      repository: repository,
      initialProfile: profile,
      profiles: profiles,
      target: target,
    ),
  ),
);

typedef _ModelOptions = ({
  ProfileModels original,
  List<ProfileModelChoice> choices,
});

class _ProfileModelPicker extends StatefulWidget {
  const _ProfileModelPicker({
    required this.repository,
    required this.initialProfile,
    required this.profiles,
    required this.target,
  });

  final ProfileModelsRepository repository;
  final ProfileChoice initialProfile;
  final List<ProfileChoice> profiles;
  final ModelTarget target;

  @override
  State<_ProfileModelPicker> createState() => _ProfileModelPickerState();
}

class _ProfileModelPickerState extends State<_ProfileModelPicker> {
  late ProfileChoice _profile = widget.initialProfile;
  late ModelTarget _target = widget.target;
  late Future<_ModelOptions> _loading = _load();
  final _search = TextEditingController();
  String? _primary;
  List<String>? _fallbacks;
  bool _saving = false;
  bool _reloadRequired = false;
  String? _problem;

  Future<_ModelOptions> _load() async {
    final id = _profile.id;
    final profile = await widget.repository.read(id, includeModelNames: false);
    return (
      original: profile,
      choices: profile.editable
          ? await widget.repository.choices()
          : const <ProfileModelChoice>[],
    );
  }

  void _reload() {
    _search.clear();
    setState(() {
      _primary = null;
      _fallbacks = null;
      _problem = null;
      _reloadRequired = false;
      _loading = _load();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _dirty(ProfileModels original) =>
      (_primary ?? original.primary) != original.primary ||
      !listEquals(_fallbacks ?? original.fallbacks, original.fallbacks);

  Future<void> _selectProfile() async {
    final next = await chatOptions(context, '选择配置档案', {
      for (final profile in widget.profiles) profile.id: profile.name,
    });
    if (!mounted || next == null || next == _profile.id) return;
    if ((_primary != null || _fallbacks != null) &&
        !await confirmChatDelete(
          context,
          '放弃当前模型改动？',
          '切换档案会清除尚未保存的选择。',
          confirmLabel: '放弃',
        )) {
      return;
    }
    if (!mounted) return;
    _profile = widget.profiles.firstWhere((item) => item.id == next);
    _reload();
  }

  Future<void> _save(ProfileModels original) async {
    if (_saving || _reloadRequired || !_dirty(original)) return;
    final draft = (
      primary: _primary ?? original.primary,
      fallbacks: _fallbacks ?? original.fallbacks,
    );
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      await widget.repository.save(_profile.id, original, draft);
      if (mounted) Navigator.of(context).pop(_profile.id);
    } on ProfileModelsConflict {
      _problem = '档案的模型配置已被修改，请重新载入后再选择。';
      _reloadRequired = true;
    } on ProfileModelUnavailable {
      _problem = '所选模型已停用、移除或类型有变，请重新载入。';
      _reloadRequired = true;
    } on AstrBotApiException catch (error) {
      _problem = error.problem.message;
      _reloadRequired = error.problem == AstrBotApiProblem.resultUnknown;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _moveFallback(List<String> values, int index, int offset) {
    final next = List<String>.of(values);
    final moved = next.removeAt(index);
    next.insert(index + offset, moved);
    setState(() => _fallbacks = next);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_ModelOptions>(
    future: _loading,
    builder: (context, snapshot) {
      final data = snapshot.connectionState == ConnectionState.done
          ? snapshot.data
          : null;
      final original = data?.original;
      final editEnabled =
          original?.editable == true && !_saving && !_reloadRequired;
      return PopScope(
        canPop: !_saving,
        child: PreviewPage(
          title: '快捷模型切换',
          largeTitle: false,
          leading: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          trailing: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: editEnabled && _dirty(original!)
                ? () => _save(original)
                : null,
            child: const Text('保存'),
          ),
          sections: [
            PreviewSection(
              rows: [
                PreviewRow(
                  label: '配置档案',
                  value: _profile.name,
                  onTap: !_saving && widget.profiles.length > 1
                      ? _selectProfile
                      : null,
                ),
              ],
            ),
            if (snapshot.connectionState != ConnectionState.done || _saving)
              const Center(child: CupertinoActivityIndicator()),
            if (snapshot.connectionState == ConnectionState.done &&
                snapshot.hasError)
              DashboardFailure(snapshot.error, onRetry: _reload),
            if (_problem case final message?) ManagedFeedback(message),
            if (_reloadRequired)
              PreviewSection(
                rows: [PreviewRow(label: '重新载入配置和模型', onTap: _reload)],
              ),
            if (original?.editable == false)
              const ManagedFeedback('当前档案的 Agent 运行环境不支持快捷切换模型。'),
            if (data != null && data.original.editable)
              ..._editor(data, editEnabled),
          ],
        ),
      );
    },
  );

  List<Widget> _editor(_ModelOptions data, bool enabled) {
    final original = data.original;
    final primary = _primary ?? original.primary;
    final fallbacks = _fallbacks ?? original.fallbacks;
    final useFallbacks = fallbacks != null && _target == ModelTarget.fallbacks;
    final names = {for (final choice in data.choices) choice.id: choice.name};
    final query = _search.text.trim().toLowerCase();
    final visible = data.choices.where(
      (choice) => '${choice.name} ${choice.id} ${choice.model ?? ''}'
          .toLowerCase()
          .contains(query),
    );
    return [
      if (fallbacks != null)
        CupertinoSlidingSegmentedControl<ModelTarget>(
          groupValue: _target,
          children: {
            for (final field in ModelTarget.values) field: Text(field.label),
          },
          onValueChanged: (target) {
            if (target == null || !enabled) return;
            _search.clear();
            setState(() => _target = target);
          },
        ),
      if (useFallbacks && fallbacks.isNotEmpty)
        PreviewSection(
          title: '回退顺序',
          rows: [
            for (final (index, id) in fallbacks.indexed)
              PreviewRow(
                label: names[id] ?? id,
                detail: names.containsKey(id) ? null : '当前不可选',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _fallbackAction(
                      CupertinoIcons.arrow_up,
                      '上移',
                      enabled && index > 0
                          ? () => _moveFallback(fallbacks, index, -1)
                          : null,
                    ),
                    _fallbackAction(
                      CupertinoIcons.arrow_down,
                      '下移',
                      enabled && index + 1 < fallbacks.length
                          ? () => _moveFallback(fallbacks, index, 1)
                          : null,
                    ),
                    _fallbackAction(
                      CupertinoIcons.minus_circle,
                      '移除',
                      enabled
                          ? () => setState(
                              () =>
                                  _fallbacks = [...fallbacks]..removeAt(index),
                            )
                          : null,
                    ),
                  ],
                ),
              ),
          ],
        ),
      CupertinoSearchTextField(
        controller: _search,
        placeholder: '搜索模型名称或 ID',
        onChanged: (_) => setState(() {}),
      ),
      PreviewSection(
        rows: [
          if (!useFallbacks && query.isEmpty)
            PreviewRow(
              label: '自动选择',
              detail: '使用服务端的默认选择',
              selected: primary.isEmpty,
              onTap: enabled ? () => setState(() => _primary = '') : null,
            ),
          if (!useFallbacks &&
              primary.isNotEmpty &&
              !names.containsKey(primary) &&
              query.isEmpty)
            PreviewRow(label: primary, detail: '当前不可选', selected: true),
          for (final choice in visible)
            PreviewRow(
              label: choice.name,
              detail: choice.model != null && choice.model != choice.name
                  ? choice.model
                  : choice.id == choice.name
                  ? null
                  : choice.id,
              selected: useFallbacks
                  ? fallbacks.contains(choice.id)
                  : primary == choice.id,
              onTap: enabled
                  ? () => setState(() {
                      if (useFallbacks) {
                        final next = [...fallbacks];
                        if (!next.remove(choice.id)) next.add(choice.id);
                        _fallbacks = next;
                      } else {
                        _primary = choice.id;
                      }
                    })
                  : null,
            ),
          if (visible.isEmpty)
            PreviewRow(label: query.isEmpty ? '暂无可用对话模型' : '没有匹配的模型'),
        ],
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: PreviewStyle.pageInset),
        child: Text(
          '更改仅保存到当前档案。实际使用的模型还取决于会话路由和覆盖规则。',
          style: TextStyle(
            color: PreviewStyle.secondaryText(context),
            fontSize: 13,
          ),
        ),
      ),
    ];
  }

  Widget _fallbackAction(
    IconData icon,
    String label,
    VoidCallback? onPressed,
  ) => CupertinoButton(
    padding: EdgeInsets.zero,
    onPressed: onPressed,
    child: Icon(icon, semanticLabel: label, size: 18),
  );
}
