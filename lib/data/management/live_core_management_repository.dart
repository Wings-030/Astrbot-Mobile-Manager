// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/astrbot_sdk.dart';

typedef ConfigMap = Map<String, dynamic>;
typedef ConfigEditorData = ({ConfigMap values, ConfigMap schema});
const managementWrite = ApiCallOptions(
  retryOnReconnect: false,
  trackWriteOutcome: true,
);

ConfigMap managementObject(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

ConfigMap managementOptional(Object? value) =>
    value is Map<String, dynamic> ? value : const {};

List<ConfigMap> managementRows(Object? value) {
  if (value is List) return value.map(managementObject).toList();
  throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
}

String? managementText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

ConfigEditorData configEditorData(Object? response) {
  final data = managementObject(response);
  final metadata = managementOptional(data['metadata']);
  final schema = <String, dynamic>{};
  for (final group in metadata.values) {
    for (final section in managementOptional(
      managementOptional(group)['metadata'],
    ).values) {
      for (final entry in managementOptional(
        managementOptional(section)['items'],
      ).entries) {
        final path = entry.key.split('.');
        var fields = schema;
        for (final key in path.take(path.length - 1)) {
          final field = fields.putIfAbsent(
            key,
            () => <String, dynamic>{'type': 'object'},
          ) as ConfigMap;
          fields = field.putIfAbsent(
            'items',
            () => <String, dynamic>{},
          ) as ConfigMap;
        }
        final previous = managementOptional(fields[path.last]);
        fields[path.last] = {...previous, ...managementOptional(entry.value)};
      }
    }
  }
  return (
    values: managementObject(data['config']),
    schema: schema.isEmpty ? metadata : schema,
  );
}

class LiveCoreManagementRepository {
  LiveCoreManagementRepository(this._sdk);

  final AstrBotSdk Function() _sdk;

  Future<ConfigMap> systemConfig() async => managementObject(
    managementObject(await _sdk().getSystemConfig())['config'],
  );

  Future<List<ConfigMap>> bots() async =>
      managementRows(managementObject(await _sdk().listBots())['bots']);
  Future<List<ConfigMap>> botTypes() async => managementRows(
    managementObject(await _sdk().listBotTypes())['bot_types'],
  );
  Future<List<ConfigMap>> botStatus() async => managementRows(
    managementObject(await _sdk().listBotStats())['platforms'],
  );
  Future<ConfigMap> bot(String id) async => managementObject(
    managementObject(await _sdk().getBotById(botId: id))['bot'],
  );

  Future<void> saveBot(ConfigMap config, {String? id}) async {
    final sdk = _sdk();
    if (id == null) {
      final type = managementText(config['type']);
      if (type == null)
        throw const AstrBotApiException(AstrBotApiProblem.rejected);
      await sdk.createBot(
        body: BotConfigRequest(typeValue: type, config: config),
        options: managementWrite,
      );
    } else {
      await sdk.updateBotById(
        body: UpdateBotByIdBody(botId: id, config: config),
        options: managementWrite,
      );
    }
  }

  Future<Object?> toggleBot(String id, bool enabled) =>
      _sdk().setBotEnabledById(
        body: SetBotEnabledByIdBody(botId: id, enabled: enabled),
        options: managementWrite,
      );
  Future<Object?> removeBot(String id, {List<String>? cleanup}) => _sdk()
      .deleteBotById(botId: id, cleanup: cleanup, options: managementWrite);
  Future<ConfigMap> registerBot(
    String type,
    String action,
    ConfigMap config, {
    String? registrationCode,
    String? taskId,
    String? bindKey,
  }) async => managementObject(
    await _sdk().registerBotType(
      botType: type,
      body: BotRegistrationRequest(
        action: action,
        platformConfig: config,
        registrationCode: registrationCode,
        extra: {
          if (taskId != null) 'task_id': taskId,
          if (bindKey != null) 'bind_key': bindKey,
        },
      ),
      options: managementWrite,
    ),
  );

  Future<List<ConfigMap>> providers({String? source}) async {
    final sdk = _sdk();
    final data = source == null
        ? await sdk.listProviders()
        : await sdk.listProvidersBySourceId(sourceId: source);
    return managementRows(managementObject(data)['providers']);
  }

  Future<ConfigMap> providerCatalog() async => managementObject(
    managementObject(
      managementObject(await _sdk().getProviderSchema())['config_schema'],
    )['provider'],
  );
  Future<ConfigMap> provider(String id) async => managementObject(
    managementObject(
      await _sdk().getProviderById(providerId: id, merged: false),
    )['provider'],
  );
  Future<List<ConfigMap>> modelSources() async => managementRows(
    managementObject(await _sdk().listProviderSources())['provider_sources'],
  );
  Future<ConfigMap> modelSource(String id) async => managementObject(
    managementObject(
      await _sdk().getProviderSourceById(sourceId: id),
    )['provider_source'],
  );
  Future<ConfigMap> discoverModels(String id) async =>
      managementObject(await _sdk().listProviderSourceModelsById(sourceId: id));

  Future<void> saveProvider(
    ConfigMap config, {
    String? id,
    String? source,
  }) async {
    final sdk = _sdk();
    if (id != null) {
      await sdk.updateProviderById(
        body: UpdateProviderByIdBody(providerId: id, config: config),
        options: managementWrite,
      );
    } else if (source != null) {
      await sdk.createProviderInSourceById(
        body: CreateProviderInSourceByIdBody(sourceId: source, config: config),
        options: managementWrite,
      );
    } else {
      await sdk.createProvider(
        body: ProviderConfigRequest(config: config),
        options: managementWrite,
      );
    }
  }

  Future<void> saveModelSource(ConfigMap config, {String? id}) async {
    final sdk = _sdk();
    if (id == null) {
      await sdk.createProviderSource(
        body: ProviderSourceConfigRequest(config: config),
        options: managementWrite,
      );
    } else {
      await sdk.upsertProviderSourceById(
        body: UpsertProviderSourceByIdBody(sourceId: id, config: config),
        options: managementWrite,
      );
    }
  }

  Future<Object?> toggleProvider(String id, bool enabled) =>
      _sdk().setProviderEnabledById(
        body: SetProviderEnabledByIdBody(providerId: id, enabled: enabled),
        options: managementWrite,
      );
  Future<Object?> removeProvider(String id) =>
      _sdk().deleteProviderById(providerId: id, options: managementWrite);
  Future<Object?> removeModelSource(String id) =>
      _sdk().deleteProviderSourceById(sourceId: id, options: managementWrite);
  Future<Object?> probeProvider(String id) => _sdk().testProviderById(
    body: TestProviderByIdBody(providerId: id),
    options: managementWrite,
  );
  Future<Object?> dimensions(String id) =>
      _sdk().getProviderEmbeddingDimensionById(
        body: GetProviderEmbeddingDimensionByIdBody(providerId: id),
        options: managementWrite,
      );

  Future<List<ConfigMap>> profiles() async => managementRows(
    managementObject(await _sdk().listConfigProfiles())['info_list'],
  );
  Future<ConfigEditorData> profile(String id) async =>
      configEditorData(await _sdk().getConfigProfile(configId: id));
  Future<ConfigEditorData> profileDefaults() async =>
      configEditorData(await _sdk().getConfigProfileSchema());

  Future<ConfigEditorData> system() async {
    final sdk = _sdk();
    final config = configEditorData(await sdk.getSystemConfig());
    if (config.schema.isNotEmpty) return config;
    final metadata = configEditorData(await sdk.getSystemConfigSchema());
    return (values: config.values, schema: metadata.schema);
  }

  Future<({int bots, int providers})> adapterCounts() async {
    final metadata = managementObject(
      managementObject(await _sdk().getSystemConfigRuntime())['metadata'],
    );
    int count(String group, String field) {
      final section = managementOptional(
        managementOptional(metadata[group])['metadata'],
      );
      final templates = managementOptional(
        managementOptional(section[field])['config_template'],
      );
      return templates.values
          .map((value) => managementText(managementOptional(value)['type']))
          .whereType<String>()
          .toSet()
          .length;
    }

    return (
      bots: count('platform_group', 'platform'),
      providers: count('provider_group', 'provider'),
    );
  }

  Future<Object?> createProfile(String name, ConfigMap config) =>
      _sdk().createConfigProfile(
        body: CreateConfigProfileRequest(name: name, config: config),
        options: managementWrite,
      );
  Future<Object?> renameProfile(String id, String name) =>
      _sdk().renameConfigProfile(
        configId: id,
        body: RenameRequest(name: name),
        options: managementWrite,
      );
  Future<Object?> removeProfile(String id) =>
      _sdk().deleteConfigProfile(configId: id, options: managementWrite);

  Future<Object?> writeConfig(ConfigMap values, {String? id}) {
    final sdk = _sdk();
    return id == null
        ? sdk.updateSystemConfig(body: values, options: managementWrite)
        : sdk.updateConfigProfileContent(
            configId: id,
            body: values,
            options: managementWrite,
          );
  }

  Future<Map<String, String>> routes() async =>
      managementObject(
        managementObject(await _sdk().listConfigRoutes())['routing'],
      ).map((key, value) {
        if (value is! String)
          throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
        return MapEntry(key, value);
      });
  Future<Object?> putRoute(String origin, String profile) =>
      _sdk().upsertConfigRoute(
        umo: origin,
        body: ConfigRouteUpsertRequest(configId: profile),
        options: managementWrite,
      );
  Future<Object?> removeRoute(String origin) =>
      _sdk().deleteConfigRoute(umo: origin, options: managementWrite);
  Future<Object?> writeRoutes(Map<String, String> routes) =>
      _sdk().replaceConfigRoutes(
        body: ConfigRoutesReplaceRequest(routing: routes),
        options: managementWrite,
      );

  Future<ConfigMap> commands({String? profile}) async =>
      managementObject(await _sdk().listCommands(configId: profile));
  Future<Object?> commandConflicts() => _sdk().listCommandConflicts();
  Future<Object?> changeCommand(
    String id, {
    bool? enabled,
    String? alias,
    List<String>? aliases,
    String? permission,
  }) => _sdk().updateCommand(
    commandId: id,
    body: CommandPatchRequest(
      enabled: enabled,
      alias: alias,
      aliases: aliases,
      permissionGroup: permission,
    ),
    options: managementWrite,
  );

  Future<List<ConfigMap>> tools() async =>
      managementRows(await _sdk().listTools(includeSaved: true));
  Future<Object?> toggleTool(String id, String? key, bool enabled) =>
      _sdk().setToolEnabled(
        toolId: id,
        body: SetToolEnabledBody(enabled: enabled, resourceKey: key),
        options: managementWrite,
      );
  Future<Object?> permitTool(String id, String? key, String permission) =>
      _sdk().setToolPermission(
        toolId: id,
        body: ToolPermissionPatch(permission: permission, resourceKey: key),
        options: managementWrite,
      );
  Future<Object?> clearSavedTool(String id, String? key) =>
      _sdk().deleteSavedToolSettings(
        toolName: id,
        resourceKey: key,
        options: managementWrite,
      );
}
