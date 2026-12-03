// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart';

enum DemoSignIn { setup, password, verification, signedIn }

class DemoApiKey {
  const DemoApiKey(this.id, this.label, this.value, {this.revoked = false});

  final int id;
  final String label;
  final String value;
  final bool revoked;
}

class DemoAccount extends ChangeNotifier {
  static const sampleUser = 'demo-admin';
  static const samplePassword = 'astrbot-demo';
  static const verificationCode = '123456';
  static const setupSeed = 'ASTRBOT PREVIEW';

  DemoSignIn _stage = DemoSignIn.setup;
  String? _username;
  String? _password;
  bool _totpEnabled = false;
  int _nextKey = 1;
  int _nextRecoveryBatch = 1;
  final _recovery = <String>{};
  final _keys = <int, DemoApiKey>{};

  DemoSignIn get stage => _stage;
  String? get username => _username;
  bool get totpEnabled => _totpEnabled;
  bool get signedIn => stage == DemoSignIn.signedIn;
  Iterable<String> get recoveryCodes => Set.unmodifiable(_recovery);
  Iterable<DemoApiKey> get keys => _keys.values.toList().reversed;
  DemoApiKey? key(int id) => _keys[id];

  void reset() {
    _stage = DemoSignIn.setup;
    _username = null;
    _password = null;
    _totpEnabled = false;
    _recovery.clear();
    _keys.clear();
    notifyListeners();
  }

  String? setup(String user, String password) {
    if (stage != DemoSignIn.setup) return '样例账号已初始化';
    final error = _identityError(user, password);
    if (error != null) return error;
    _username = user.trim();
    _password = password;
    _stage = DemoSignIn.password;
    notifyListeners();
    return null;
  }

  String? signIn(String user, String password) {
    if (stage != DemoSignIn.password) return '请返回账号页重新登录';
    if (user.trim() != _username || password != _password) {
      return '账号或密码错误，请重试';
    }
    _stage = _totpEnabled ? DemoSignIn.verification : DemoSignIn.signedIn;
    notifyListeners();
    return null;
  }

  String? verify(String code) {
    if (stage != DemoSignIn.verification) return '请先验证账号和密码';
    if (code.trim() != verificationCode) return '验证码错误，请重试';
    _stage = DemoSignIn.signedIn;
    notifyListeners();
    return null;
  }

  void signOut() {
    if (!signedIn && stage != DemoSignIn.verification) return;
    _stage = DemoSignIn.password;
    notifyListeners();
  }

  String? updateIdentity(String user, String current, String replacement) {
    if (!signedIn || current != _password) return '当前密码错误，请重试';
    final next = replacement.isEmpty ? current : replacement;
    final error = _identityError(user, next);
    if (error != null) return error;
    _username = user.trim();
    _password = next;
    notifyListeners();
    return null;
  }

  String? enableTotp(String code) {
    if (!signedIn || totpEnabled) return '当前无法启用双重验证';
    if (code.trim() != verificationCode) return '验证码错误，请重试';
    _totpEnabled = true;
    renewRecoveryCodes();
    return null;
  }

  String? recover(String code) {
    if (stage != DemoSignIn.verification ||
        !_recovery.remove(code.trim().toUpperCase())) {
      return '恢复码无效或已使用';
    }
    _stage = DemoSignIn.signedIn;
    notifyListeners();
    return null;
  }

  void renewRecoveryCodes() {
    if (!signedIn || !totpEnabled) return;
    final batch = _nextRecoveryBatch++;
    _recovery
      ..clear()
      ..addAll([
        for (var index = 1; index <= 4; index++) 'DEMO-$batch-000$index',
      ]);
    notifyListeners();
  }

  String? disableTotp(String password) {
    if (!signedIn || password != _password) return '当前密码错误，请重试';
    _totpEnabled = false;
    _recovery.clear();
    notifyListeners();
    return null;
  }

  DemoApiKey? issueKey(String label) {
    if (!signedIn ||
        label.trim().isEmpty ||
        keys.any((key) => key.label == label.trim())) {
      return null;
    }
    final id = _nextKey++;
    final key = DemoApiKey(id, label.trim(), 'demo_preview_key_$id');
    _keys[id] = key;
    notifyListeners();
    return key;
  }

  void revokeKey(int id) {
    final existing = _keys[id];
    if (!signedIn || existing == null || existing.revoked) return;
    _keys[id] = DemoApiKey(id, existing.label, existing.value, revoked: true);
    notifyListeners();
  }

  void removeKey(int id) {
    if (signedIn && _keys.remove(id) != null) notifyListeners();
  }

  String? _identityError(String user, String password) {
    if (user.trim().isEmpty) return '请输入样例账号';
    if (password.length < 6) return '样例密码至少需要 6 个字符';
    return null;
  }
}
