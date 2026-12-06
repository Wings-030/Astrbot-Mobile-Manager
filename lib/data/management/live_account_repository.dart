// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/astrbot_sdk.dart';
import 'live_core_management_repository.dart';

class LiveAccountRepository {
  const LiveAccountRepository(this._sdk);
  final AstrBotSdk Function() _sdk;
  AstrBotSdk get sdk => _sdk();

  Future<Object?> updateAccount(
    String password, {
    String? username,
    String? nextPassword,
  }) => sdk.updateAuthAccount(
    body: UpdateAccountRequest(
      password: password,
      newUsername: username,
      newPassword: nextPassword,
      confirmPassword: nextPassword,
    ),
    options: managementWrite,
  );

  Future<List<ConfigMap>> keys() async =>
      managementRows(await sdk.listApiKeys());
  Future<ConfigMap> createKey(
    String name,
    List<String> scopes,
    int? days,
  ) async => managementObject(
    await sdk.createApiKey(
      body: CreateApiKeyRequest(
        name: name,
        scopes: scopes,
        expiresInDays: days,
      ),
      options: managementWrite,
    ),
  );
  Future<Object?> revokeKey(String id) =>
      sdk.revokeApiKey(keyId: id, options: managementWrite);
  Future<Object?> deleteKey(String id) =>
      sdk.deleteApiKey(keyId: id, options: managementWrite);

  Future<ConfigMap> system() async =>
      managementObject(managementObject(await sdk.getSystemConfig())['config']);

  ConfigMap totp(ConfigMap config) =>
      managementOptional(managementOptional(config['dashboard'])['totp']);

  Future<ConfigMap> setupTotp({String? code, String? secret}) async =>
      managementObject(
        await sdk.setupTotp(
          body: TotpSetupRequest(code: code, secret: secret),
          options: managementWrite,
        ),
      );
  Future<ConfigMap> newRecoveryCode() async =>
      managementObject(await sdk.recoverTotp(options: managementWrite));

  Future<Object?> saveTotp(
    ConfigMap current,
    ConfigMap changes, {
    String? code,
  }) {
    final dashboard = managementOptional(current['dashboard']);
    final next = {
      ...current,
      'dashboard': {
        ...dashboard,
        'totp': {...totp(current), ...changes},
      },
    };
    return sdk.json(
      AstrBotOperation.updateSystemConfig,
      body: next,
      headers: {if (code != null) 'X-2FA-Code': code},
      contentType: 'application/json',
      options: managementWrite,
    );
  }
}
