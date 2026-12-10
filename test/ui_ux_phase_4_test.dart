// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/management/live_core_management_repository.dart';
import 'package:astrbot_mobile_manager/data/management/live_plugin_management_repository.dart';
import 'package:astrbot_mobile_manager/data/management/profile_models.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_page.dart';
import 'package:astrbot_mobile_manager/mobile_ui/components/preview_style.dart';
import 'package:astrbot_mobile_manager/mobile_ui/management/live_admin_widgets.dart';
import 'package:astrbot_mobile_manager/mobile_ui/overview/overview_profile_models.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _row(String label) => find.widgetWithText(PreviewRow, label);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Widget _app(Widget home) => PreviewChrome(
  bottomInset: 0,
  theme: PreviewTheme.light,
  glassMode: GlassMode.solid,
  reduceTransparency: false,
  systemReduceTransparency: false,
  highContrast: false,
  child: CupertinoApp(
    home: home,
    builder: (_, child) =>
        DefaultAssetBundle(bundle: _ConfigAssets(), child: child!),
  ),
);

class _ConfigAssets extends CachingAssetBundle {
  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();

  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
}

ConfigMap _profile(String primary) => {
  'agent': {
    'runtime': 'astrbot',
    'config': {
      'model': {
        'provider_id': primary,
        'fallback_provider_ids': ['old', 'archived'],
        'request_max_retries': 5,
      },
      'unknown': {'nested': true},
    },
  },
  'unknown': [1, 2],
};

class _ConfigSdk extends Fake implements AstrBotSdk {
  final configs = {'default': _profile('old'), 'secondary': _profile('other')};
  final routes = {'origin': 'secondary'};
  final calls = <AstrBotOperation>[];
  final writes = <String>[];
  bool nextEnabled = true;
  bool failProviderList = false;
  bool loseWriteResult = false;

  @override
  Future<Object?> json(
    AstrBotOperation operation, {
    Map<String, String> path = const {},
    Map<String, Object?> query = const {},
    Map<String, String> headers = const {},
    Object? body,
    String? contentType,
    ApiCallOptions options = const ApiCallOptions(),
  }) async {
    calls.add(operation);
    final id = path['config_id'];
    switch (operation) {
      case AstrBotOperation.listConfigProfiles:
        return {
          'info_list': [
            {'id': 'secondary', 'name': '备用档案'},
            {'id': 'default', 'name': '默认档案'},
          ],
        };
      case AstrBotOperation.getConfigProfile:
        return {'config': configs[id]};
      case AstrBotOperation.listProviders:
        expect(query, {'capability': 'chat_completion', 'enabled': true});
        if (failProviderList) {
          throw const AstrBotApiException(AstrBotApiProblem.unavailable);
        }
        return {
          'providers': [
            {
              'id': 'old',
              'display_name': 'Preferred model',
              'model': 'Old model',
              'enable': true,
              'provider_type': 'chat_completion',
            },
            {
              'id': 'next-id',
              'display_name': ' ',
              'model': 'Next model',
              'enable': nextEnabled,
              'provider_type': 'chat_completion',
            },
            {
              'id': 'embed',
              'model': 'Embedding',
              'enable': true,
              'provider_type': 'embedding',
            },
            {
              'id': 'disabled',
              'display_name': 'Disabled model',
              'enable': false,
              'provider_type': 'chat_completion',
            },
            {
              'id': 'unnamed',
              'model': ' ',
              'enable': true,
              'provider_type': 'chat_completion',
            },
          ],
        };
      case AstrBotOperation.updateConfigProfileContent:
        expect(options.retryOnReconnect, isFalse);
        expect(options.trackWriteOutcome, isTrue);
        writes.add(id!);
        configs[id] = jsonDecode(jsonEncode(body)) as ConfigMap;
        if (loseWriteResult) {
          throw const AstrBotApiException(AstrBotApiProblem.resultUnknown);
        }
        return null;
      case AstrBotOperation.getPluginConfigById:
        return {
          'config': {'enable': false, 'mode': 'fast', 'unknown': 'keep'},
          'metadata': {
            'weather': {
              'items': {
                'enable': {'type': 'bool', 'description': 'Enable'},
                'mode': {
                  'type': 'string',
                  'options': ['fast', 'safe'],
                  'labels': ['Fast', 'Safe'],
                  'condition': {'enable': true},
                },
                'internal': {'invisible': true},
              },
            },
          },
          'i18n': {
            'zh-CN': {
              'config': {
                'enable': {'description': '启用天气插件'},
                'mode': {
                  'description': '查询模式',
                  'labels': ['快速', '安全'],
                  'subtitles': ['更快响应', '更保守的处理'],
                },
                'internal': {'description': '内部项'},
              },
            },
          },
        };
      default:
        throw StateError('Unexpected operation ${operation.name}');
    }
  }
}

void main() {
  test('profile reads resolve names for available chat models only', () async {
    final sdk = _ConfigSdk();
    final model =
        sdk.configs['default']!['agent']['config']['model'] as ConfigMap;
    final fallbacks = ['next-id', 'disabled', 'archived', 'unnamed', 'embed'];
    model['fallback_provider_ids'] = fallbacks;
    final repository = LiveProfileModelsRepository(
      LiveCoreManagementRepository(() => sdk),
    );

    final profile = await repository.read('default');
    expect(profile.primary, 'old');
    expect(profile.displayName(profile.primary), 'Preferred model');
    expect(profile.fallbacks, fallbacks);
    expect(profile.fallbacks!.map(profile.displayName), [
      'Next model',
      'disabled',
      'archived',
      'unnamed',
      'embed',
    ]);

    sdk.failProviderList = true;
    final unavailable = await repository.read('default');
    expect(unavailable.editable, isTrue);
    expect(unavailable.displayName(unavailable.primary), 'old');
    expect(unavailable.fallbacks!.map(unavailable.displayName), fallbacks);
  });

  test(
    'quick save merges only selected model fields on a fresh profile read',
    () async {
      final sdk = _ConfigSdk();
      final repository = LiveProfileModelsRepository(
        LiveCoreManagementRepository(() => sdk),
      );
      final original = await repository.read('secondary');
      final beforeDefault = jsonEncode(sdk.configs['default']);
      sdk.configs['secondary']!['unknown'] = ['server update'];
      final model =
          sdk.configs['secondary']!['agent']['config']['model'] as ConfigMap;
      model['fallback_provider_ids'] = ['still-current'];
      await repository.save('secondary', original, (
        primary: 'next-id',
        fallbacks: original.fallbacks,
      ));
      final updated = sdk.configs['secondary']!;
      expect(updated['unknown'], ['server update']);
      expect(updated['agent']['config']['unknown'], {'nested': true});
      expect(updated['agent']['config']['model'], {
        'provider_id': 'next-id',
        'fallback_provider_ids': ['still-current'],
        'request_max_retries': 5,
      });
      expect(jsonEncode(sdk.configs['default']), beforeDefault);
      expect(sdk.routes, {'origin': 'secondary'});
      expect(sdk.writes, ['secondary']);
      await expectLater(
        repository.save('secondary', original, (
          primary: 'old',
          fallbacks: original.fallbacks,
        )),
        throwsA(isA<ProfileModelsConflict>()),
      );
      sdk.nextEnabled = false;
      await expectLater(
        repository.save('default', await repository.read('default'), (
          primary: 'next-id',
          fallbacks: ['old', 'archived'],
        )),
        throwsA(isA<ProfileModelUnavailable>()),
      );
      expect(sdk.writes, ['secondary']);
    },
  );

  test(
    'legacy profiles keep the old field and external runtimes are read-only',
    () async {
      final sdk = _ConfigSdk();
      sdk.configs['default'] = {
        'provider_settings': {'default_provider_id': 'old', 'enable': true},
      };
      sdk.configs['secondary']!['agent']['runtime'] = 'dify';
      final repository = LiveProfileModelsRepository(
        LiveCoreManagementRepository(() => sdk),
      );
      final legacy = await repository.read('default');
      expect(legacy.schema, ProfileModelSchema.legacy);
      expect(legacy.displayName(legacy.primary), 'Preferred model');
      expect((await repository.read('secondary')).editable, isFalse);
      await repository.save('default', legacy, (
        primary: 'next-id',
        fallbacks: null,
      ));
      expect(sdk.configs['default'], {
        'provider_settings': {'default_provider_id': 'next-id', 'enable': true},
      });
    },
  );

  testWidgets(
    'grouped core metadata is translated, searchable and conditional',
    (tester) async {
      tester.binding.platformDispatcher.localeTestValue = const Locale(
        'zh',
        'CN',
      );
      addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);
      final config = configEditorData({
        'config': {
          'agent': {
            'runtime': 'astrbot',
            'config': {
              'model': {'provider_id': 'old'},
            },
          },
          'extra': {'preserve': true},
        },
        'metadata': {
          'ai_group': {
            'name': 'ai_group.name',
            'metadata': {
              'ai': {
                'description': 'ai_group.ai.description',
                'condition': {'agent.runtime': 'astrbot'},
                'items': {
                  'agent.config.model.provider_id': {
                    'description': 'ai_group.ai.agent.config.model.provider_id.description',
                    'type': 'string',
                    'collapsed': true,
                  },
                  'secret': {'invisible': true, 'description': '不可显示'},
                },
              },
            },
          },
        },
      });
      ConfigMap? saved;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => CupertinoButton(
              onPressed: () => editLiveConfiguration(context, '编辑档案', config, (
                values,
              ) async {
                saved = values;
              }, core: true),
              child: const Text('打开编辑器'),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('打开编辑器'));
      expect(_row('显示高级字段'), findsOneWidget);
      expect(_row('对话模型'), findsNothing);
      final search = find.byType(CupertinoSearchTextField);
      await tester.enterText(search, 'agent.config.model');
      await tester.pumpAndSettle();
      expect(_row('对话模型'), findsOneWidget);
      expect(find.text('不可显示'), findsNothing);
      await tester.enterText(search, 'chat model');
      await tester.pumpAndSettle();
      expect(_row('对话模型'), findsOneWidget);
      await _tap(tester, find.text('保存'));
      expect(saved, config.values);
    },
  );

  testWidgets(
    'plugin localization displays option hints and saves raw option values',
    (tester) async {
      tester.binding.platformDispatcher.localeTestValue = const Locale(
        'zh',
        'CN',
      );
      addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);
      final sdk = _ConfigSdk();
      final plugin = await LivePluginManagementRepository(() => sdk)
          .configuration('weather');
      ConfigMap? saved;
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => CupertinoButton(
              onPressed: () => editLiveConfiguration(
                context,
                '插件配置',
                (values: plugin.values, schema: plugin.schema),
                (next) async => saved = next,
                pluginTranslations: plugin.i18n,
              ),
              child: const Text('打开编辑器'),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('打开编辑器'));
      expect(_row('查询模式'), findsNothing);
      await _tap(tester, _row('启用天气插件'));
      expect(_row('查询模式'), findsOneWidget);
      await _tap(tester, _row('查询模式'));
      expect(find.text('更保守的处理'), findsOneWidget);
      await _tap(tester, _row('安全'));
      expect(find.text('内部项'), findsNothing);
      await _tap(tester, find.text('保存'));
      expect(saved, {'enable': true, 'mode': 'safe', 'unknown': 'keep'});
    },
  );

  testWidgets(
    'overview picker supports search, cancel and ordered fallback readback',
    (tester) async {
      final sdk = _ConfigSdk();
      final repository = LiveProfileModelsRepository(
        LiveCoreManagementRepository(() => sdk),
      );
      await tester.pumpWidget(
        _app(
          PreviewPage(
            title: '概览',
            sections: [
              OverviewProfileModels(
                repository: repository,
                online: true,
                refresh: 0,
                onOpenProfiles: null,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('默认档案'), findsOneWidget);
      expect(find.text('Preferred model'), findsOneWidget);
      expect(find.text('Preferred model → archived'), findsOneWidget);
      sdk.calls.clear();
      await _tap(tester, _row('对话模型'));
      expect(sdk.calls, [
        AstrBotOperation.getConfigProfile,
        AstrBotOperation.listProviders,
      ]);
      expect(_row('Preferred model'), findsOneWidget);
      await tester.enterText(find.byType(CupertinoSearchTextField), 'next-id');
      await tester.pumpAndSettle();
      expect(_row('Preferred model'), findsNothing);
      expect(_row('Embedding'), findsNothing);
      await _tap(tester, _row('Next model'));
      await _tap(tester, find.text('取消'));
      expect(sdk.writes, isEmpty);

      await _tap(tester, _row('回退模型'));
      await _tap(tester, _row('Next model'));
      final order = find.widgetWithText(PreviewSection, '回退顺序');
      final moveUp = find.descendant(
        of: order,
        matching: find.bySemanticsLabel('上移'),
      );
      await _tap(tester, moveUp.last);
      await _tap(tester, find.text('保存'));
      expect(sdk.writes, ['default']);
      expect(
        sdk.configs['default']!['agent']['config']['model']['fallback_provider_ids'],
        ['old', 'next-id', 'archived'],
      );
      expect(
        find.text('Preferred model → Next model → archived'),
        findsOneWidget,
      );
    },
  );

  testWidgets('a lost write response requires reload and does not resend', (
    tester,
  ) async {
    final sdk = _ConfigSdk()..loseWriteResult = true;
    final repository = LiveProfileModelsRepository(
      LiveCoreManagementRepository(() => sdk),
    );
    await tester.pumpWidget(
      _app(
        PreviewPage(
          title: '概览',
          sections: [
            OverviewProfileModels(
              repository: repository,
              online: true,
              refresh: 0,
              onOpenProfiles: null,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, _row('对话模型'));
    await _tap(tester, _row('Next model'));
    await _tap(tester, find.text('保存'));
    expect(sdk.writes, ['default']);
    expect(
      tester
          .widget<CupertinoButton>(find.widgetWithText(CupertinoButton, '保存'))
          .onPressed,
      isNull,
    );
    await _tap(tester, _row('重新载入配置和模型'));
    expect(tester.widget<PreviewRow>(_row('Next model')).selected, isTrue);
    expect(sdk.writes, ['default']);
  });
}
