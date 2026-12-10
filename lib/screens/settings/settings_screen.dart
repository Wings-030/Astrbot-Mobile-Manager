// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart'
    show SelectionArea, showLicensePage;
import 'package:url_launcher/url_launcher.dart';

import '../../core/storage/connection_store.dart';
import '../../mobile_ui/components/preview_page.dart';
import '../../mobile_ui/components/preview_style.dart';
import '../../models/connection_profile.dart';
import '../../services/connection_controller.dart';

class ServerListScreen extends StatelessWidget {
  const ServerListScreen({
    super.key,
    required this.servers,
    required this.connection,
    required this.onTheme,
    required this.onAdd,
    required this.onOpen,
  });

  final ValueListenable<SavedServers> servers;
  final ConnectionController connection;
  final ValueChanged<PreviewTheme> onTheme;
  final VoidCallback onAdd;
  final ValueChanged<ConnectionProfile> onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([servers, connection]),
    builder: (context, _) {
      final selection = servers.value;
      return PreviewPage(
        title: '服务器',
        sections: [
          PreviewSection(
            rows: [
              for (final profile in selection.profiles)
                PreviewRow(
                  label: profile.displayName,
                  detail: '${profile.method.label} · ${profile.endpointLabel}',
                  value: selection.active?.instanceId == profile.instanceId
                      ? connectionStatusLabel(connection.phase)
                      : null,
                  onTap: () => onOpen(profile),
                ),
              PreviewRow(
                label: '添加服务器',
                leading: const Icon(CupertinoIcons.add),
                onTap: onAdd,
              ),
            ],
          ),
          PreviewSection(
            title: '外观',
            rows: [
              for (final option in PreviewTheme.values)
                PreviewRow(
                  label: option.label,
                  selected: option == PreviewChrome.of(context).theme,
                  onTap: () => onTheme(option),
                ),
            ],
          ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '关于',
                onTap: () => pushPreviewPage(
                  context,
                  title: '关于',
                  builder: (_) => const _AboutScreen(),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

String connectionStatusLabel(ConnectionPhase phase) => switch (phase) {
  ConnectionPhase.idle => '已断开',
  ConnectionPhase.connecting => '连接中',
  ConnectionPhase.connected => '已连接',
  ConnectionPhase.retrying => '重连中',
  ConnectionPhase.error => '连接失败',
};

class ServerDetailsScreen extends StatefulWidget {
  const ServerDetailsScreen({
    super.key,
    required this.instanceId,
    required this.servers,
    required this.connection,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
    required this.onResetPin,
  });

  final String instanceId;
  final ValueListenable<SavedServers> servers;
  final ConnectionController connection;
  final Future<void> Function(ConnectionProfile) onSelect;
  final Future<void> Function(ConnectionProfile) onEdit;
  final Future<void> Function(ConnectionProfile) onDelete;
  final Future<void> Function(ConnectionProfile) onResetPin;

  @override
  State<ServerDetailsScreen> createState() => _ServerDetailsScreenState();
}

class _ServerDetailsScreenState extends State<ServerDetailsScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) setState(() => _error = '无法更新服务器配置，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm({
    required String title,
    required String detail,
    required String label,
    required Future<void> Function() action,
  }) => _run(() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await action();
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.servers, widget.connection]),
    builder: (context, _) {
      final selection = widget.servers.value;
      final profile = selection.profiles
          .where((item) => item.instanceId == widget.instanceId)
          .firstOrNull;
      if (profile == null) {
        return const CupertinoPageScaffold(
          navigationBar: CupertinoNavigationBar(middle: Text('服务器')),
          child: SizedBox.expand(),
        );
      }
      final active = selection.active?.instanceId == profile.instanceId;
      final requested = active && widget.connection.connectionRequested;
      return PreviewPage(
        title: profile.displayName,
        sections: [
          if (_error case final error?)
            PreviewStatusCard(
              status: '操作失败',
              detail: error,
              color: CupertinoColors.systemRed,
            ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: profile.method.label,
                detail: profile.endpointLabel,
                value: active
                    ? connectionStatusLabel(widget.connection.phase)
                    : '未选中',
              ),
              if (profile.certificateFingerprint case final fingerprint?)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('SHA-256 证书指纹'),
                      const SizedBox(height: 8),
                      SelectionArea(child: Text(fingerprint)),
                    ],
                  ),
                ),
            ],
          ),
          if (!active || !requested)
            CupertinoButton.filled(
              onPressed: _busy
                  ? null
                  : () => _run(() => widget.onSelect(profile)),
              child: Text(active ? '连接' : '切换并连接'),
            ),
          PreviewSection(
            rows: [
              PreviewRow(
                label: '编辑服务器',
                onTap: _busy ? null : () => _run(() => widget.onEdit(profile)),
              ),
              if (requested)
                PreviewRow(
                  label: '断开连接',
                  onTap: _busy
                      ? null
                      : () => _run(widget.connection.disconnect),
                ),
              if (profile.usesSsh)
                PreviewRow(
                  label: '重置 SSH 主机指纹',
                  onTap: _busy
                      ? null
                      : () => _confirm(
                          title: '重置 SSH 主机指纹？',
                          detail: '请先向管理员核对新指纹。此服务器的本机会话、缓存和草稿将被清除。',
                          label: '重置指纹',
                          action: () => widget.onResetPin(profile),
                        ),
                ),
            ],
          ),
          CupertinoButton(
            onPressed: _busy
                ? null
                : () => _confirm(
                    title: '删除服务器？',
                    detail: '将删除此服务器的本机配置、凭据、缓存和草稿。',
                    label: '删除',
                    action: () => widget.onDelete(profile),
                  ),
            child: Text(
              '删除服务器',
              style: TextStyle(
                color: CupertinoColors.systemRed.resolveFrom(context),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _AboutScreen extends StatelessWidget {
  const _AboutScreen();

  static const _links = {
    'AstrBot 官方网站': 'https://astrbot.app/',
    'AstrBot 上游源代码': 'https://github.com/AstrBotDevs/AstrBot',
    'AstrBot 最终用户许可协议':
        'https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md',
    'AstrBot 项目声明':
        'https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md',
  };

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: '关于',
    sections: [
      const PreviewSection(
        rows: [
          PreviewRow(
            label: 'Astrbot',
            detail: 'v0.4.0-beta · 非官方社区客户端\nAGPL-3.0-or-later',
          ),
        ],
      ),
      PreviewSection(
        rows: [
          for (final link in _links.entries)
            PreviewRow(
              label: link.key,
              onTap: () => launchUrl(
                Uri.parse(link.value),
                mode: LaunchMode.externalApplication,
              ),
            ),
          PreviewRow(
            label: '第三方软件许可',
            onTap: () =>
                showLicensePage(context: context, applicationName: 'Astrbot'),
          ),
        ],
      ),
    ],
  );
}
