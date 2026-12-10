// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart' show SelectionArea;

import '../../mobile_ui/components/preview_page.dart';
import '../../models/connection_problem.dart';
import '../../services/connection_controller.dart';

class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus({
    super.key,
    required this.controller,
    required this.onEdit,
    required this.onServers,
  });

  final ConnectionController controller;
  final VoidCallback onEdit;
  final VoidCallback onServers;

  @override
  Widget build(BuildContext context) {
    final phase = controller.phase;
    final hostKey = controller.hostKey;
    final firstTrust = hostKey != null && hostKey.expected == null;
    final waiting =
        phase == ConnectionPhase.connecting ||
        phase == ConnectionPhase.retrying;
    final profile = controller.profile;
    final problem = controller.problem;
    final title = firstTrust
        ? '验证 SSH 主机指纹'
        : problem == ConnectionProblem.dashboardApiUnavailable
        ? '面板 API 暂不可用'
        : switch (phase) {
            ConnectionPhase.idle => '连接已断开',
            ConnectionPhase.connecting => '正在连接',
            ConnectionPhase.connected => '已连接',
            ConnectionPhase.retrying => '正在重新连接',
            ConnectionPhase.error => '连接失败',
          };
    return PreviewPage(
      title: '连接状态',
      sections: [
        PreviewStatusCard(
          status: title,
          detail: problem == null
              ? [
                  if (profile != null) profile.displayName,
                  if (profile != null) profile.endpointLabel,
                ].join('\n')
              : _problemText(problem, profile?.usesSsh == true),
          color: switch (phase) {
            ConnectionPhase.connected => CupertinoColors.systemGreen,
            ConnectionPhase.error => CupertinoColors.systemRed,
            ConnectionPhase.idle => CupertinoColors.systemGrey,
            _ => CupertinoColors.systemOrange,
          },
        ),
        if (waiting && !firstTrust) const CupertinoActivityIndicator(),
        if (hostKey != null)
          PreviewSection(
            title: hostKey.endpoint,
            rows: [
              _fingerprint('服务器提供的指纹', hostKey.received.pin),
              if (hostKey.expected case final expected?)
                _fingerprint('已保存的指纹', expected),
              PreviewRow(
                label: firstTrust ? '核对 SHA-256 指纹' : '主机密钥已变化',
                detail: firstTrust
                    ? '请从服务器控制台或管理员处核对指纹。'
                    : '请先向管理员核对新指纹，再在服务器设置里重置主机指纹。',
              ),
            ],
          ),
        if (firstTrust) ...[
          CupertinoButton.filled(
            onPressed: () => controller.answerHostTrust(true),
            child: const Text('已核对，信任并连接'),
          ),
          CupertinoButton(
            onPressed: () => controller.answerHostTrust(false),
            child: const Text('拒绝连接'),
          ),
        ] else
          PreviewSection(
            rows: [
              if (phase != ConnectionPhase.connecting &&
                  phase != ConnectionPhase.connected &&
                  hostKey?.expected == null)
                PreviewRow(label: '重新连接', onTap: controller.retry),
              if (waiting || phase == ConnectionPhase.connected)
                PreviewRow(
                  label: waiting ? '停止连接' : '断开连接',
                  onTap: controller.disconnect,
                ),
              PreviewRow(label: '编辑服务器', onTap: onEdit),
              PreviewRow(label: '服务器列表', onTap: onServers),
            ],
          ),
      ],
    );
  }

  Widget _fingerprint(String title, String value) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title),
        const SizedBox(height: 8),
        SelectionArea(
          child: Text(value, style: const TextStyle(fontFamily: 'monospace')),
        ),
      ],
    ),
  );
}

String _problemText(ConnectionProblem problem, bool viaSsh) =>
    switch (problem) {
      ConnectionProblem.unreachable => '无法访问 SSH 服务器。请检查网络、地址和端口。',
      ConnectionProblem.authentication => 'SSH 认证失败。请检查用户名和凭据。',
      ConnectionProblem.invalidPrivateKey => '无法读取 SSH 私钥。请检查格式和口令。',
      ConnectionProblem.hostKeyRejected => 'SSH 主机指纹未获确认。',
      ConnectionProblem.hostKeyChanged => 'SSH 主机指纹已变化。',
      ConnectionProblem.handshake => 'SSH 握手失败。请检查 SSH 服务和密钥算法。',
      ConnectionProblem.forwardingDenied => 'SSH 服务器拒绝了端口转发。',
      ConnectionProblem.dashboardUnavailable => '无法通过 SSH 访问面板。请检查服务、地址和端口。',
      ConnectionProblem.dashboardApiUnavailable =>
        viaSsh
            ? 'SSH 隧道可达，但 AstrBot 面板 API 返回服务错误。客户端会自动重试。'
            : 'AstrBot 面板 API 返回服务错误。客户端会自动重试。',
      ConnectionProblem.lost => 'SSH 连接已中断。',
      ConnectionProblem.storage => '无法读取连接配置或安全存储。',
      ConnectionProblem.localListener => '无法监听设备上的回环端口。',
      ConnectionProblem.directUnreachable =>
        '无法直连 AstrBot。请检查服务地址、设备网络或组网状态，在系统设置中确认已允许局域网访问。',
      ConnectionProblem.networkPermission =>
        '设备拒绝了网络访问。请在系统设置中检查 Astrbot 的局域网权限。',
      ConnectionProblem.cleartextBlocked => '设备网络策略阻止了明文 HTTP。可改用 HTTPS 或 SSH。',
      ConnectionProblem.certificateRejected =>
        'TLS 验证失败。请检查主机名和证书链，或向管理员核对私有证书的 SHA-256 指纹。',
      ConnectionProblem.certificateChanged => '服务器证书未通过指纹验证。请向管理员核对后再更新配置。',
      ConnectionProblem.invalidDashboard =>
        '此入口未返回 AstrBot 面板的初始化状态。请检查服务地址及反向代理配置。',
    };
