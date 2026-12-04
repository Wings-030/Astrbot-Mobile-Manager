// SPDX-License-Identifier: AGPL-3.0-or-later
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
      final raw = await store.preferences.getString(ConnectionStore.profileKey);
      expect(raw, contains('example.org'));
      expect(raw, isNot(contains('test-only-password')));
      expect((await store.readCredentials())?.secret, 'test-only-password');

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
        (await store.readProfile())?.authentication,
        Authentication.privateKey,
      );
      expect((await store.readCredentials())?.passphrase, 'test-passphrase');
      expect(
        (await store.secureStorage.readAll()).values.single,
        contains('test-key'),
      );
      await store.deleteProfile();
      expect(await store.readProfile(), isNull);
      expect(await store.readCredentials(), isNull);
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

      final restored = (await store.readProfile())!;
      expect(restored.instanceId, profile.instanceId);
      expect((await store.readCredentials())?.secret, 'saved-password');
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
    await store.forgetPort();
    expect(await store.preferredPort(profile), isNull);
  });
}
