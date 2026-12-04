// SPDX-License-Identifier: AGPL-3.0-or-later
enum AstrBotApiProblem {
  unavailable('无法访问 AstrBot，请检查 SSH 和面板连接后重试。'),
  unsupported('服务器未提供所需的 AstrBot v1 接口，请核对服务端版本。'),
  invalidResponse('AstrBot 返回了无法识别的数据。'),
  expired('面板登录已失效，请重新登录。'),
  denied('面板拒绝了请求，请在 WebUI 检查账号状态与权限。'),
  setupRequired('请先在 WebUI 完成面板初始化或密码升级。'),
  verificationRequired('请输入验证器中的动态验证码。'),
  loginRejected('登录失败，请核对用户名、密码和验证码。'),
  rejected('AstrBot 未能完成这次请求，请重试。'),
  credentialStorage('无法访问本机的面板登录凭据，请重试。');

  const AstrBotApiProblem(this.message);
  final String message;
}

class AstrBotApiException implements Exception {
  const AstrBotApiException(this.problem);
  final AstrBotApiProblem problem;
}

enum DashboardMethod { get, post, patch, put, delete }
