// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../data/management/profile_models.dart';
import '../components/preview_page.dart';
import '../connected/dashboard_feedback.dart';
import '../conversations/chat_controls.dart';
import '../management/profile_model_picker.dart';

class OverviewProfileModels extends StatefulWidget {
  const OverviewProfileModels({
    super.key,
    required this.repository,
    required this.online,
    required this.refresh,
    required this.onOpenProfiles,
  });

  final ProfileModelsRepository repository;
  final bool online;
  final int refresh;
  final VoidCallback? onOpenProfiles;

  @override
  State<OverviewProfileModels> createState() => _OverviewProfileModelsState();
}

typedef _ProfileOverview = ({
  List<ProfileChoice> profiles,
  ProfileChoice? selected,
  ProfileModels? models,
});

class _OverviewProfileModelsState extends State<OverviewProfileModels>
    with AutomaticKeepAliveClientMixin {
  Future<_ProfileOverview>? _loading;
  String? _selectedId;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.online) _loading = _load();
  }

  @override
  void didUpdateWidget(OverviewProfileModels oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.online &&
        (!oldWidget.online ||
            widget.refresh != oldWidget.refresh ||
            widget.repository != oldWidget.repository)) {
      _loading = _load();
    }
  }

  Future<_ProfileOverview> _load() async {
    final preferred = _selectedId;
    final repository = widget.repository;
    final profiles = await repository.profiles();
    final selected =
        profiles.where((item) => item.id == preferred).firstOrNull ??
        profiles.where((item) => item.id == 'default').firstOrNull ??
        profiles.firstOrNull;
    return (
      profiles: profiles,
      selected: selected,
      models: selected == null ? null : await repository.read(selected.id),
    );
  }

  void _refresh([String? selected]) {
    setState(() {
      _selectedId = selected ?? _selectedId;
      if (widget.online) _loading = _load();
    });
  }

  Future<void> _select(List<ProfileChoice> profiles) async {
    final id = await chatOptions(context, '选择配置档案', {
      for (final profile in profiles) profile.id: profile.name,
    });
    if (mounted && id != null) _refresh(id);
  }

  Future<void> _open(_ProfileOverview data, ModelTarget target) async {
    final id = await openProfileModelPicker(
      context,
      widget.repository,
      data.selected!,
      profiles: data.profiles,
      target: target,
    );
    if (mounted) _refresh(id);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<_ProfileOverview>(
      future: _loading,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final models = data?.models;
        final ready =
            widget.online && snapshot.connectionState == ConnectionState.done;
        final editable = ready && models?.editable == true;
        return PreviewSection(
          rows: [
            PreviewRow(
              label: '配置档案',
              value:
                  data?.selected?.name ??
                  (!widget.online
                      ? '等待连接'
                      : snapshot.hasError
                      ? '读取失败'
                      : ready
                      ? '暂无档案'
                      : '正在读取档案'),
              onTap: ready && (data?.profiles.length ?? 0) > 1
                  ? () => _select(data!.profiles)
                  : null,
            ),
            if (models?.editable == true)
              PreviewRow(
                label: ModelTarget.primary.label,
                value: models!.primary.isEmpty
                    ? '自动选择'
                    : models.displayName(models.primary),
                onTap: editable
                    ? () => _open(data!, ModelTarget.primary)
                    : null,
              ),
            if (models?.fallbacks case final fallbacks?)
              PreviewRow(
                label: ModelTarget.fallbacks.label,
                value: fallbacks.isEmpty
                    ? '未设置'
                    : fallbacks.map(models!.displayName).join(' → '),
                onTap: editable
                    ? () => _open(data!, ModelTarget.fallbacks)
                    : null,
              ),
            if (models?.editable == false)
              const PreviewRow(label: '该档案的 Agent 运行环境不支持快捷模型切换'),
            if (!widget.online && models != null)
              const PreviewRow(label: '连接中断，显示上次读取的模型'),
            if (ready && snapshot.hasError)
              PreviewRow(
                label: '重试读取模型配置',
                detail: dashboardError(snapshot.error),
                onTap: _refresh,
              ),
            PreviewRow(label: '管理配置档案', onTap: widget.onOpenProfiles),
          ],
        );
      },
    );
  }
}
