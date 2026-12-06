// SPDX-License-Identifier: AGPL-3.0-or-later
enum AstrBotApiProblem {
  unavailable('无法访问 AstrBot，请检查 SSH 和面板连接后重试。'),
  unsupported('服务器未提供所需的 AstrBot v1 接口，请核对服务端版本。'),
  versionUnsupported('当前 AstrBot 版本不支持此功能，请更新服务端。'),
  notFound('服务器找不到请求的资源。'),
  unauthorized('此请求的凭据缺失或无效。'),
  invalidResponse('AstrBot 返回了无法识别的数据。'),
  expired('面板登录已失效，请重新登录。'),
  denied('面板拒绝了请求，请在 WebUI 检查账号状态与权限。'),
  setupRequired('请先在 WebUI 完成面板初始化或密码升级。'),
  verificationRequired('请输入验证器中的动态验证码。'),
  loginRejected('登录失败，请核对用户名、密码和验证码。'),
  rejected('AstrBot 未能完成这次请求，请重试。'),
  resultUnknown('服务器处理结果未知。请先刷新并核对服务器状态，再决定是否重新提交。'),
  credentialStorage('无法访问本机的面板登录凭据，请重试。'),
  cacheStorage('无法清理本机面板缓存，请重试。');

  const AstrBotApiProblem(this.message);
  final String message;
}

class AstrBotApiException implements Exception {
  const AstrBotApiException(this.problem, {this.httpStatus, this.data});
  final AstrBotApiProblem problem;
  final int? httpStatus;
  final Object? data;
}

enum DashboardMethod { get, post, patch, put, delete, head, options, trace }
