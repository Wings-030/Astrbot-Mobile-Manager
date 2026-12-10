// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:astrbot_mobile_manager/core/storage/connection_store.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_store.dart';

void main() {
  const profile = ConnectionProfile(host: 'example.org', username: 'alice');

  test(
    'Profile preferences contain no secret and both slots are erased',
    () async {
      final store = testStore();
      await store.save(profile, const SshCredentials('test-only-password'));
      final raw = await store.preferences.getString(ConnectionStore.catalogKey);
      expect(raw, contains('example.org'));
      expect(raw, isNot(contains('test-only-password')));
      expect(
        (await store.readCredentials(profile.instanceId))?.secret,
        'test-only-password',
      );

      const keyProfile = ConnectionProfile(
        host: 'example.org',
        username: 'alice',
        authentication: Authentication.privateKey,
      );
      await store.save(
        keyProfile,
        const SshCredentials('test-key', passphrase: 'test-passphrase'),
      );
      expect(
        (await store.readServers()).active?.authentication,
        Authentication.privateKey,
      );
      expect(
        (await store.readCredentials(profile.instanceId))?.passphrase,
        'test-passphrase',
      );
      expect(
        (await store.secureStorage.readAll()).values.single,
        contains('test-key'),
      );
      await store.deleteProfile(profile.instanceId);
      await store.finishServerCleanup((_) async {});
      expect((await store.readServers()).active, isNull);
      expect(await store.readCredentials(profile.instanceId), isNull);
      expect(await store.secureStorage.readAll(), isEmpty);
    },
  );

  test(
    'Previously saved SSH credentials and WebUI port remain readable',
    () async {
      final store = testStore();
      await store.preferences.setString(
        ConnectionStore.profileKey,
        '{"profile":{"host":"example.org","username":"alice","sshPort":22,'
        '"authentication":"password","dashboardHost":"127.0.0.1","dashboardPort":6185},'
        '"credentialsRef":"b"}',
      );
      await store.secureStorage.write(
        key: 'connection.credentials.b',
        value: '{"secret":"saved-password","passphrase":null}',
      );
      await store.preferences.setString(
        'webui.origin',
        r'{"identity":"ssh://example.org:22\nalice\n127.0.0.1\n6185","port":32000}',
      );

      final restored = (await store.readServers()).active!;
      expect(restored.instanceId, profile.instanceId);
      expect(
        (await store.readServers()).profiles.single.instanceId,
        profile.instanceId,
      );
      expect(
        await store.preferences.getString(ConnectionStore.profileKey),
        isNull,
      );
      expect(
        (await store.readCredentials(profile.instanceId))?.secret,
        'saved-password',
      );
      expect(await store.preferredPort(restored), 32000);
    },
  );

  test('Browser port is specific to the complete dashboard identity', () async {
    final store = testStore();
    await store.savePort(profile, 32000);
    expect(await store.preferredPort(profile), 32000);
    expect(
      await store.preferredPort(
        const ConnectionProfile(host: 'example.org', username: 'bob'),
      ),
      isNull,
    );
    await store.forgetPort(profile);
    expect(await store.preferredPort(profile), isNull);
  });

  test('A damaged legacy browser port falls back to a new port', () async {
    final store = testStore();
    for (final value in [
      '{',
      '[]',
      jsonEncode({'identity': profile.instanceId, 'port': '32000'}),
      jsonEncode({'identity': profile.instanceId, 'port': 70000}),
    ]) {
      await store.preferences.setString('webui.origin', value);
      expect(await store.preferredPort(profile), isNull);
    }
    await store.savePort(profile, 70000);
    expect(await store.preferredPort(profile), isNull);
  });

  test('Changing server identity clears only the retired server', () async {
    final store = testStore();
    const primary = ConnectionProfile(
      id: 'primary',
      host: 'example.org',
      username: 'alice',
    );
    const secondary = ConnectionProfile(
      id: 'secondary',
      host: 'example.org',
      username: 'bob',
    );
    final replacement = ConnectionProfile.direct(
      id: 'direct',
      method: ConnectionMethod.https,
      address: Uri.parse('https://bot.example.org/'),
    );
    const session = DashboardCredential(
      username: 'alice',
      token: 'fixture-token',
      hostPin: 'fixture-pin',
    );
    await store.save(primary, const SshCredentials('primary-password'));
    await store.save(
      secondary,
      const SshCredentials('secondary-password'),
      activate: false,
    );
    await store.saveDashboardCredential(primary.instanceId, session);
    await store.saveDashboardCredential(secondary.instanceId, session);
    await store.writeDashboardHome(
      primary.instanceId,
      'alice',
      'primary-alice',
    );
    await store.writeDashboardHome(
      primary.instanceId,
      'guest',
      'primary-guest',
    );
    await store.writeDashboardHome(
      secondary.instanceId,
      'alice',
      'secondary-alice',
    );
    await store.writePin(primary.sshPinKey, 'primary-pin');
    await store.writePin(secondary.sshPinKey, 'secondary-pin');
    await store.savePort(primary, 32000);
    await store.savePort(secondary, 32001);
    await store.selectServer(secondary.instanceId);
    expect(
      (await store.readCredentials(secondary.instanceId))?.secret,
      'secondary-password',
    );
    await store.selectServer(primary.instanceId);
    expect(
      (await store.readCredentials(primary.instanceId))?.secret,
      'primary-password',
    );

    await store.save(replacement, null, replacing: primary);
    await expectLater(
      store.finishServerCleanup(
        (_) async => throw StateError('cache unavailable'),
      ),
      throwsStateError,
    );
    final cleaned = <String>[];
    await store.finishServerCleanup((id) async => cleaned.add(id));
    expect(cleaned, [primary.instanceId]);
    expect(
      (await store.readServers()).active?.instanceId,
      replacement.instanceId,
    );
    expect(await store.readCredentials(primary.instanceId), isNull);
    expect(await store.readDashboardCredential(primary.instanceId), isNull);
    expect(await store.readDashboardHome(primary.instanceId, 'alice'), isNull);
    expect(await store.readDashboardHome(primary.instanceId, 'guest'), isNull);
    expect(
      await store.readDashboardHome(secondary.instanceId, 'alice'),
      'secondary-alice',
    );
    expect(await store.readPin(primary.sshPinKey), isNull);
    expect(await store.preferredPort(primary), isNull);
    expect(
      (await store.readCredentials(secondary.instanceId))?.secret,
      'secondary-password',
    );
    expect(
      (await store.readDashboardCredential(secondary.instanceId))?.token,
      'fixture-token',
    );
    expect(await store.readPin(secondary.sshPinKey), 'secondary-pin');
    expect(await store.preferredPort(secondary), 32001);
  });

  test('Cleartext direct connections only accept controlled IP literals', () {
    for (final uri in [
      'http://192.168.1.5:6185',
      'http://100.64.0.10:6185',
      'http://[fd7a:115c:a1e0::10]:6185',
    ]) {
      expect(
        parseDashboardAddress(ConnectionMethod.localHttp, uri).scheme,
        'http',
      );
    }
    for (final uri in [
      'http://example.org:6185',
      'http://100.128.0.10:6185',
      'http://8.8.8.8',
      'http://user@192.168.1.5',
      'http://192.168.1.5/?query=value',
      'http://192.168.1.5/redirect',
    ]) {
      expect(
        () => parseDashboardAddress(ConnectionMethod.localHttp, uri),
        throwsFormatException,
      );
    }
  });
}
