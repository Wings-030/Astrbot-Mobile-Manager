// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../../data/management/plugin_workbench.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../conversations/chat_controls.dart';

typedef OpenWorkbenchPlugin = void Function(BuildContext, PluginPageId);

const _title = '插件工作台';

Future<void> openPluginWorkbench(
  BuildContext context,
  PluginWorkbench workbench, {
  required OpenWorkbenchPlugin onOpenPage,
  VoidCallback? onOpenWebUi,
  List<Widget> Function(BuildContext)? extraSections,
}) {
  unawaited(workbench.browse());
  return pushPreviewPage(
    context,
    title: _title,
    builder: (_) => _WorkbenchPage(
      workbench: workbench,
      onOpenPage: onOpenPage,
      onOpenWebUi: onOpenWebUi,
      extraSections: extraSections,
    ),
  );
}

class _WorkbenchPage extends StatefulWidget {
  const _WorkbenchPage({
    required this.workbench,
    required this.onOpenPage,
    this.onOpenWebUi,
    this.extraSections,
  });

  final PluginWorkbench workbench;
  final OpenWorkbenchPlugin onOpenPage;
  final VoidCallback? onOpenWebUi;
  final List<Widget> Function(BuildContext)? extraSections;

  @override
  State<_WorkbenchPage> createState() => _WorkbenchPageState();
}

enum _FavoriteAction { toggle, pin, up, down }

class _WorkbenchPageState extends State<_WorkbenchPage> {
  String _query = '';
  PluginWorkbench get _workbench => widget.workbench;

  Future<void> _favoriteActions(
    PluginPage page,
    PluginFavorite? favorite,
  ) async {
    final selected = await chatOptions(
      context,
      '${page.pluginTitle} · ${page.title}',
      {
        _FavoriteAction.toggle: favorite == null ? '添加收藏' : '取消收藏',
        if (favorite != null) ...{
          _FavoriteAction.pin: favorite.pinned ? '取消置顶' : '置顶',
          if (_workbench.canMoveFavorite(page.id, -1)) _FavoriteAction.up: '上移',
          if (_workbench.canMoveFavorite(page.id, 1))
            _FavoriteAction.down: '下移',
        },
      },
    );
    if (!mounted) return;
    switch (selected) {
      case _FavoriteAction.toggle:
        await _workbench.toggleFavorite(page);
      case _FavoriteAction.pin:
        await _workbench.togglePinned(page.id);
      case _FavoriteAction.up:
        await _workbench.moveFavorite(page.id, -1);
      case _FavoriteAction.down:
        await _workbench.moveFavorite(page.id, 1);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _workbench,
    builder: (context, _) {
      final query = _query.trim().toLowerCase();
      final favorites = _workbench.favorites;
      final favoriteIds = favorites.map((entry) => entry.page.id).toSet();
      final duplicates = _duplicateTitles(
        {
          for (final favorite in favorites) favorite.page.id: favorite.page,
          for (final page in _workbench.pages) page.id: page,
        }.values,
      );
      final matchingFavorites = favorites.where(
        (favorite) => _workbench.currentPage(favorite.page).matches(query),
      );
      final otherPages =
          _workbench.pages
              .where(
                (page) => !favoriteIds.contains(page.id) && page.matches(query),
              )
              .toList()
            ..sort((a, b) {
              final plugin = a.pluginTitle.compareTo(b.pluginTitle);
              if (plugin != 0) return plugin;
              final title = a.title.compareTo(b.title);
              if (title != 0) return title;
              final id = a.id.plugin.compareTo(b.id.plugin);
              return id == 0 ? a.id.name.compareTo(b.id.name) : id;
            });

      PreviewRow row(PluginPage page, [PluginFavorite? favorite]) => _pluginRow(
        context,
        _workbench,
        page,
        widget.onOpenPage,
        pinned: favorite?.pinned ?? false,
        showIdentifier: duplicates.contains((page.pluginTitle, page.title)),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: Size.square(PreviewStyle.targetSize),
          onPressed: _workbench.preferencesReady && !_workbench.saving
              ? () => _favoriteActions(page, favorite)
              : null,
          child: Icon(
            CupertinoIcons.ellipsis,
            semanticLabel: '${page.pluginTitle} · ${page.title}收藏操作',
            size: 19,
          ),
        ),
      );

      return PreviewPage(
        title: _title,
        onRefresh: _workbench.online ? _workbench.browse : null,
        sections: [
          CupertinoSearchTextField(
            placeholder: '搜索插件或页面',
            onChanged: (value) => setState(() => _query = value),
          ),
          if (!_workbench.online)
            const PreviewSection(
              rows: [PreviewRow(label: '连接中断', detail: '可继续整理已收藏的页面')],
            )
          else if (_workbench.discoveryFailure != null ||
              _workbench.failures.isNotEmpty)
            PreviewSection(
              rows: [
                if (_workbench.discoveryFailure case final error?)
                  PreviewRow(label: '无法发现插件页面', detail: dashboardError(error))
                else
                  PreviewRow(
                    label: '${_workbench.failures.length} 个插件的页面读取失败',
                    detail: dashboardError(_workbench.failures.values.first),
                  ),
                PreviewRow(label: '重试发现页面', onTap: _workbench.browse),
                if (widget.onOpenWebUi != null)
                  PreviewRow(
                    label: '在 AstrBot WebUI 中查找',
                    onTap: widget.onOpenWebUi,
                  ),
              ],
            ),
          if (_workbench.refreshing && !_workbench.hasCatalog)
            const PreviewSection(rows: [PreviewRow(label: '正在发现插件页面')]),
          if (_workbench.storageFailed) homeStorageFeedback(_workbench),
          if (matchingFavorites.isNotEmpty)
            PreviewSection(
              title: '收藏',
              rows: [
                for (final entry in matchingFavorites)
                  row(_workbench.currentPage(entry.page), entry),
              ],
            ),
          if (otherPages.isNotEmpty)
            PreviewSection(
              title: matchingFavorites.isEmpty ? null : '其他页面',
              rows: [for (final page in otherPages) row(page)],
            )
          else if (_workbench.hasCatalog &&
              !_workbench.refreshing &&
              matchingFavorites.isEmpty)
            PreviewSection(
              rows: [
                PreviewRow(
                  label: query.isNotEmpty ? '没有匹配的页面' : '暂无可用的插件页面',
                  detail: query.isEmpty ? '插件提供独立页面后，会显示在这里。' : null,
                ),
              ],
            ),
          if (query.isEmpty) ...?widget.extraSections?.call(context),
        ],
      );
    },
  );
}

Widget homeStorageFeedback(PluginWorkbench workbench) => PreviewSection(
  rows: [
    if (workbench.preferencesReady)
      const PreviewRow(label: '本机保存失败', detail: '已恢复上一次设置，请重试刚才的操作。')
    else
      PreviewRow(label: '无法读取本机设置，点按重试', onTap: workbench.loadPreferences),
  ],
);

class PluginFavoritesSection extends StatelessWidget {
  const PluginFavoritesSection({
    super.key,
    required this.workbench,
    required this.onOpenPage,
    required this.onBrowse,
  });

  final PluginWorkbench workbench;
  final OpenWorkbenchPlugin onOpenPage;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final favorites = workbench.favorites
        .where((entry) => !workbench.isMissing(entry.page.id))
        .take(4)
        .map(
          (entry) =>
              (page: workbench.currentPage(entry.page), pinned: entry.pinned),
        )
        .toList();
    if (favorites.isEmpty) return const SizedBox.shrink();
    final duplicates = _duplicateTitles(favorites.map((entry) => entry.page));
    return PreviewSection(
      title: '常用插件',
      rows: [
        for (final (:page, :pinned) in favorites)
          _pluginRow(
            context,
            workbench,
            page,
            onOpenPage,
            pinned: pinned,
            showIdentifier: duplicates.contains((page.pluginTitle, page.title)),
          ),
        PreviewRow(label: '打开插件工作台', onTap: onBrowse),
      ],
    );
  }
}

Set<(String, String)> _duplicateTitles(Iterable<PluginPage> pages) {
  final seen = <(String, String)>{};
  return {
    for (final page in pages)
      if (!seen.add((page.pluginTitle, page.title)))
        (page.pluginTitle, page.title),
  };
}

PreviewRow _pluginRow(
  BuildContext context,
  PluginWorkbench workbench,
  PluginPage page,
  OpenWorkbenchPlugin onOpenPage, {
  required bool pinned,
  required bool showIdentifier,
  Widget? trailing,
}) {
  final availability = workbench.availability(page.id);
  final status = switch (availability) {
    PluginPageAvailability.available => null,
    PluginPageAvailability.offline => '离线',
    PluginPageAvailability.checking => '正在核对页面',
    PluginPageAvailability.failed => '读取失败',
    PluginPageAvailability.missing => '页面已不可用',
  };
  final detail = [
    if (page.title != page.pluginTitle) page.title,
    if (showIdentifier) '${page.id.plugin}/${page.id.name}',
    ?status,
    ?page.description,
  ];
  return PreviewRow(
    key: ValueKey(page.id),
    label: page.pluginTitle,
    leading: Icon(
      pinned ? CupertinoIcons.pin_fill : CupertinoIcons.square_grid_2x2,
      semanticLabel: pinned ? '已置顶' : null,
      size: 19,
    ),
    detail: detail.isEmpty ? null : detail.join(' · '),
    trailing: trailing,
    onTap: availability == PluginPageAvailability.available
        ? () {
            if (workbench.availability(page.id) ==
                PluginPageAvailability.available) {
              onOpenPage(context, page.id);
            }
          }
        : null,
  );
}
