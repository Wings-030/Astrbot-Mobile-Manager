// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:astrbot_mobile_manager/core/storage/connection_store.dart';
import 'package:astrbot_mobile_manager/main_preview.dart' as preview;
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_data.dart';
import 'package:astrbot_mobile_manager/mobile_ui/demo/demo_store.dart';
import 'package:astrbot_mobile_manager/models/connection_profile.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

final class _RecordingPreferences extends InMemorySharedPreferencesAsync {
  _RecordingPreferences(super.data) : super.withData();

  final reads = <String>[];

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) {
    reads.add(key);
    return super.getString(key, options);
  }
}

final class _OfflineSockets extends IOOverrides {
  int attempts = 0;

  Never _reject() {
    attempts++;
    throw StateError('The preview tried to open a socket.');
  }

  @override
  Future<Socket> socketConnect(
    Object? host,
    int port, {
    Object? sourceAddress,
    int sourcePort = 0,
    Duration? timeout,
  }) => _reject();

  @override
  Future<ConnectionTask<Socket>> socketStartConnect(
    Object? host,
    int port, {
    Object? sourceAddress,
    int sourcePort = 0,
  }) => _reject();

  @override
  Future<ServerSocket> serverSocketBind(
    Object? address,
    int port, {
    int backlog = 0,
    bool v6Only = false,
    bool shared = false,
  }) => _reject();
}

void main() {
  test(
    'A scripted timeline advances explicitly and replays on reset',
    () async {
      final store = DemoStore();
      addTearDown(store.dispose);
      final events = <({DateTime at, DemoEvent event})>[];
      final subscription = store.events.listen(events.add);
      addTearDown(subscription.cancel);

      final normal = store.snapshot;
      expect(normal.todayMessages, 1284);
      expect(normal.todayTokens, 82600);
      expect(normal.onlinePlatforms, 2);
      expect(normal.availableProviders, 4);
      expect(normal.enabledPlugins, 12);

      store.setPluginEnabled('待办清单', true);
      expect(store.snapshot.enabledPlugins, 13);
      expect(normal.enabledPlugins, 12);

      store.advance(const Duration(minutes: 2));
      await Future<void>.delayed(Duration.zero);
      expect(events.map((event) => event.event), [
        isA<DemoActivityEvent>(),
        isA<DemoConnectionEvent>(),
      ]);
      expect(store.snapshot.connected, isFalse);
      expect(store.snapshot.todayTokens, 82780);
      expect(
        store.snapshot.lastUpdated,
        demoStart.add(const Duration(minutes: 1)),
      );
      store.setPluginEnabled('待办清单', false);
      expect(store.snapshot.enabledPlugins, 13);

      store.advance(const Duration(minutes: 1));
      expect(store.snapshot.connected, isTrue);
      expect(store.snapshot.lastUpdated, store.now);
      store.advance(const Duration(hours: 12));
      expect(store.snapshot.todayActivity, isEmpty);

      store.selectScenario(DemoScenario.normal);
      expect(store.now, demoStart);
      expect(store.snapshot.todayMessages, 1284);
      expect(store.snapshot.enabledPlugins, 12);
    },
  );

  testWidgets('Preview starts directly with or without saved SSH metadata', (
    tester,
  ) async {
    final original = SharedPreferencesAsyncPlatform.instance;
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = original);
    final originalOverrides = IOOverrides.current;
    final sockets = _OfflineSockets();
    IOOverrides.global = sockets;
    addTearDown(() => IOOverrides.global = originalOverrides);
    const secureStorage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    final credentialCalls = <String>[];
    final credentials = {
      'connection.credentials.a': jsonEncode({'secret': 'saved-test-password'}),
      'connection.hostKey.example.test:22': 'saved-test-fingerprint',
    };
    messenger.setMockMethodCallHandler(secureStorage, (call) async {
      credentialCalls.add(call.method);
      final key = (call.arguments as Map<Object?, Object?>)['key'] as String;
      switch (call.method) {
        case 'read':
          return credentials[key];
        case 'delete':
          credentials.remove(key);
        case 'write':
          credentials[key] =
              (call.arguments as Map<Object?, Object?>)['value'] as String;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(secureStorage, null));

    final saved = jsonEncode({
      'profile': const ConnectionProfile(
        host: 'example.test',
        username: 'demo',
      ).toJson(),
      'credentialsRef': 'a',
    });
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Future<void> tapRow(String label) async {
      final row = find.widgetWithText(PreviewRow, label).hitTestable();
      if (row.evaluate().isEmpty) {
        await tester.dragUntilVisible(
          row,
          find.byType(CustomScrollView).first,
          const Offset(0, -230),
        );
      }
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    Future<void> confirm(String action) async {
      await tester.tap(
        find.descendant(
          of: find.byType(CupertinoAlertDialog),
          matching: find.text(action),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final data in <Map<String, Object>>[
      {},
      {ConnectionStore.profileKey: saved},
    ]) {
      final preferences = _RecordingPreferences(data);
      SharedPreferencesAsyncPlatform.instance = preferences;
      preview.main();
      await tester.pumpAndSettle();

      expect(find.text('AstrBot 正常运行'), findsOneWidget);
      expect(find.text('1,284'), findsOneWidget);
      expect(find.text('82.6K'), findsOneWidget);
      expect(preferences.reads, isEmpty);
      if (data.containsKey(ConnectionStore.profileKey)) {
        await tester.tap(find.byKey(const ValueKey('tab-更多')));
        await tester.pumpAndSettle();
        await tapRow('服务器连接');
        await tapRow('断开样例连接');
        await tapRow('清除样例配置');
        await confirm('清除');
        expect(find.text('新建连接配置'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tapRow('重置离线样例');
        await confirm('重置');
        expect(preferences.reads, isEmpty);
        expect(credentialCalls, isEmpty);

        final formal = ConnectionStore(
          SharedPreferencesAsync(),
          const FlutterSecureStorage(),
        );
        final active = (await formal.readServers()).active!;
        expect(active.host, 'example.test');
        expect(
          (await formal.readCredentials(active.instanceId))?.secret,
          'saved-test-password',
        );
        expect(
          await formal.readPin('example.test:22'),
          'saved-test-fingerprint',
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(credentialCalls, ['read', 'read']);
    expect(sockets.attempts, 0);
  });

  testWidgets('All tabs read the same scenario and plugin state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    preview.main();
    await tester.pumpAndSettle();

    Future<void> tab(String label) async {
      await tester.tap(find.byKey(ValueKey('tab-$label')));
      await tester.pumpAndSettle();
    }

    await tab('更多');
    await tester.tap(find.widgetWithText(PreviewRow, '会话与聊天').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('每周资讯整理'), findsOneWidget);
    await tab('更多');
    await tab('扩展');
    await tester.tap(find.widgetWithText(CupertinoListTile, '已安装插件'));
    await tester.pumpAndSettle();
    final plugin = find.widgetWithText(CupertinoListTile, '待办清单');
    await tester.dragUntilVisible(
      plugin.hitTestable(),
      find.byType(CustomScrollView),
      const Offset(0, -300),
    );
    await tester.tap(
      find.descendant(of: plugin, matching: find.byType(CupertinoSwitch)),
    );
    await tester.pumpAndSettle();
    await tab('概览');
    await tester.dragUntilVisible(
      find.text('13 个').hitTestable(),
      find.byType(CustomScrollView),
      const Offset(0, -250),
    );

    for (final (option, result) in [
      ('无数据', '暂无数据'),
      ('部分服务异常', '部分服务异常'),
      ('连接中断', '香港服务器 · 最后更新 12:00'),
      ('正常', '12 个'),
    ]) {
      await tab('更多');
      if (find.text(option).hitTestable().evaluate().isEmpty) {
        final scroll = find.byType(CustomScrollView);
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        await tester.dragUntilVisible(
          find.text(option).hitTestable(),
          scroll,
          const Offset(0, -225),
        );
      }
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      await tab('概览');
      if (option == '正常') {
        await tester.dragUntilVisible(
          find.text(result).hitTestable(),
          find.byType(CustomScrollView),
          const Offset(0, -250),
        );
      } else {
        tester
            .state<ScrollableState>(find.byType(Scrollable))
            .position
            .jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.text(result), findsWidgets);
      }
    }
  });
}
