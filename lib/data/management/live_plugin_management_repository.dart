// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:file_selector/file_selector.dart';

import '../../core/api/astrbot_sdk.dart';
import 'live_core_management_repository.dart';
import 'plugin_workbench.dart';

String? installedPluginId(ConfigMap row) =>
    managementText(row['name']) ?? managementText(row['id']);

class LivePluginManagementRepository {
  LivePluginManagementRepository(this._sdk);

  final AstrBotSdk Function() _sdk;

  Future<List<ConfigMap>> installed() async =>
      (await _sdk().listPlugins(includeReserved: false))
          .map((row) => row.toJson())
          .toList();

  Future<List<ConfigMap>> revisionsWithErrors() async {
    final raw = managementObject(await _sdk().listFailedPlugins());
    final failed = raw['failed_plugins'] ?? raw;
    if (failed is List) return managementRows(failed);
    return [
      for (final item in managementObject(failed).entries)
        {
          'id': item.key,
          if (item.value case final Map<String, dynamic> detail) ...detail,
        },
    ];
  }

  Future<ConfigMap> plugin(String id) async {
    final raw = managementObject(await _sdk().getPluginById(pluginId: id));
    return managementOptional(raw['plugin']).isNotEmpty
        ? managementObject(raw['plugin'])
        : raw;
  }

  Future<({ConfigMap values, ConfigMap schema, ConfigMap i18n})> configuration(
    String id,
  ) async {
    final sdk = _sdk();
    final raw = managementObject(await sdk.getPluginConfigById(pluginId: id));
    if (raw['config'] == null)
      throw const AstrBotApiException(AstrBotApiProblem.unsupported);
    final metadata = managementOptional(raw['metadata']);
    final fallback = metadata.isEmpty
        ? managementObject(await sdk.getPluginConfigSchemaById(pluginId: id))
        : const <String, dynamic>{};
    final schema = metadata.isEmpty
        ? managementOptional(fallback['metadata'])
        : metadata;
    final wrapper = managementOptional(schema[id]);
    return (
      values: managementObject(raw['config']),
      schema: wrapper.containsKey('items')
          ? managementOptional(wrapper['items'])
          : schema,
      i18n: managementOptional(raw['i18n'] ?? fallback['i18n']),
    );
  }

  Future<Object?> storeConfiguration(String id, ConfigMap config) =>
      _sdk().updatePluginConfigById(
        body: UpdatePluginConfigByIdBody(pluginId: id, config: config),
        options: managementWrite,
      );
  Future<Object?> enable(String id, bool enabled) =>
      _sdk().setPluginEnabledById(
        body: SetPluginEnabledByIdBody(pluginId: id, enabled: enabled),
        options: managementWrite,
      );
  Future<Object?> reload(String id, {bool failed = false}) => failed
      ? _sdk().reloadFailedPlugin(pluginId: id, options: managementWrite)
      : _sdk().reloadPluginById(
          body: ReloadPluginByIdBody(pluginId: id),
          options: managementWrite,
        );
  Future<Object?> uninstall(
    String id, {
    bool failed = false,
    bool config = false,
    bool data = false,
  }) => failed
      ? _sdk().uninstallFailedPlugin(
          pluginId: id,
          body: UninstallFailedPluginBody(
            deleteConfig: config,
            deleteData: data,
          ),
          options: managementWrite,
        )
      : _sdk().uninstallPluginById(
          pluginId: id,
          body: UninstallPluginByIdBody(deleteConfig: config, deleteData: data),
          options: managementWrite,
        );
  Future<Object?> update({
    String? id,
    List<String>? ids,
    bool reinstall = false,
  }) => _sdk().updatePlugins(
    body: PluginBatchUpdateRequest(
      pluginId: id,
      pluginIds: ids,
      reinstall: reinstall,
    ),
    options: managementWrite,
  );
  Future<Object?> logLevel(String id, String? value) =>
      _sdk().updatePluginLogLevel(
        pluginId: id,
        body: UpdatePluginLogLevelBody(level: ApiField<String?>.value(value)),
        options: managementWrite,
      );

  Future<String> readDocument(String id, {required bool changelog}) async {
    final sdk = _sdk();
    final document = changelog
        ? await sdk.getPluginChangelogById(pluginId: id)
        : await sdk.getPluginReadmeById(pluginId: id);
    final raw = document.json;
    if (raw == null) return document.text;
    final root = managementObject(raw);
    final data = root['status'] == 'ok' ? managementObject(root['data']) : root;
    final text = data[changelog ? 'changelog' : 'readme'] ?? data['content'];
    if (text is String) return text;
    if (changelog && data.containsKey('content') && data['content'] == null)
      return '该插件没有更新记录。';
    throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
  }

  Future<List<ConfigMap>> market({
    String? registry,
    bool refresh = false,
  }) async {
    final raw = await _sdk().listPluginMarket(
      customRegistry: registry,
      forceRefresh: refresh,
    );
    if (raw is List) return managementRows(raw).map(_marketEntry).toList();
    return [
      for (final entry in managementObject(raw).entries)
        if (entry.key != r'$meta')
          if (entry.value case final Map<String, dynamic> row)
            _marketEntry(row, fallback: entry.key),
    ];
  }

  static ConfigMap _marketEntry(ConfigMap row, {String? fallback}) {
    final name =
        managementText(row['name']) ??
        (fallback != null && !fallback.contains('/') ? fallback : null);
    final author = managementText(row['author'])?.trim();
    final id =
        managementText(row['market_plugin_id'])?.trim() ??
        (author == null || name == null ? null : '$author/${name.trim()}');
    return {...row, if (name != null) 'name': name, 'market_id': id};
  }

  Future<List<ConfigMap>> sources() async {
    final data = managementObject(await _sdk().listPluginSources())['sources'];
    if (data is! List)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    return [
      for (final item in data)
        item is String ? {'url': item} : managementObject(item),
    ];
  }

  Future<Object?> addSource(String name, String url) =>
      _sdk().createPluginSource(
        body: PluginSourceRequest(name: name, url: url),
        options: managementWrite,
      );
  Future<Object?> storeSources(List<ConfigMap> values) =>
      _sdk().replacePluginSources(
        body: ReplacePluginSourcesBody(
          sources: values.map(PluginSourceRequest.fromJson).toList(),
        ),
        options: managementWrite,
      );
  Future<Object?> removeSource(String id) =>
      _sdk().deletePluginSourceById(sourceId: id, options: managementWrite);
  Future<Object?> bindSource(
    String id, {
    String? registry,
    String? marketId,
    String? method,
  }) => _sdk().bindPluginSource(
    pluginId: id,
    body: PluginSourceBindRequest(
      installMethod: method,
      registryUrl: ApiField<String?>.value(registry),
      marketPluginId: marketId,
    ),
    options: managementWrite,
  );

  Future<Object?> validate(String url) => _sdk().validatePluginRepo(
    body: PluginValidateRepoRequest(repository: url),
    options: managementWrite,
  );

  Future<Object?> verifyVersion(String range) =>
      _sdk().checkPluginVersionSupport(
        body: PluginVersionSupportRequest(astrbotVersion: range),
        options: managementWrite,
      );

  Future<Object?> install(
    String input, {
    required bool git,
    String? ref,
    String? registry,
    String? marketId,
  }) {
    final sdk = _sdk();
    final source = registry == null
        ? const ApiField<String?>.absent()
        : ApiField<String?>.value(registry);
    return git
        ? sdk.installPluginFromGit(
            body: PluginRepositoryInstallRequest(
              repository: input,
              ref: ref,
              registryUrl: source,
              marketPluginId: marketId,
            ),
            options: managementWrite,
          )
        : sdk.installPluginFromUrl(
            body: PluginUrlInstallRequest(
              url: input,
              registryUrl: source,
              marketPluginId: marketId,
            ),
            options: managementWrite,
          );
  }

  Future<Object?> installZip(XFile file) async {
    final sdk = _sdk();
    final upload = await _multipart(file);
    return sdk.installPluginFromUpload(
      body: PluginUploadInstallRequest(file: upload),
      options: managementWrite,
    );
  }

  Future<List<String>> files(String id, String field) async {
    final data = managementObject(
      await _sdk().listPluginConfigFilesById(pluginId: id, configKey: field),
    )['files'];
    if (data is! List)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    return data.whereType<String>().toList();
  }

  Future<Object?> uploadFiles(
    String id,
    String field,
    List<XFile> files,
  ) async {
    final sdk = _sdk();
    final parts = await Future.wait(files.map(_multipart));
    return sdk.uploadPluginConfigFilesById(
      pluginId: id,
      configKey: field,
      body: {for (final (index, part) in parts.indexed) 'file$index': part},
      options: managementWrite,
    );
  }

  Future<Object?> removeFile(String id, String path) =>
      _sdk().deletePluginConfigFileById(
        pluginId: id,
        body: PluginConfigFileDeleteRequest(path: path),
        options: managementWrite,
      );

  Future<List<ConfigMap>> pages(String id) async {
    final data = managementObject(
      await _sdk().listPluginViewsById(pluginId: id),
    );
    return managementRows(data['components'])
        .where(
          (row) =>
              row['type'] == 'page' && managementText(row['page_name']) != null,
        )
        .toList();
  }

  Future<PluginCatalog?> discoverPages(bool Function() isCurrent) async {
    const parallelRequests = 4;
    final plugins = <String, String>{};
    final failures = <String, Object>{};
    for (final row in await installed()) {
      final failed = row['failed'] == true;
      final id =
          installedPluginId(row) ??
          (failed ? managementText(row['root_dir_name']) : null);
      if (id == null) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      plugins[id] = managementText(row['display_name']) ?? id;
      if (failed) {
        failures[id] = const AstrBotApiException(AstrBotApiProblem.rejected);
      }
    }
    final pending = plugins.entries
        .where((plugin) => !failures.containsKey(plugin.key))
        .toList()
        .iterator;
    final discovered = <PluginPageId, PluginPage>{};

    Future<void> readPages() async {
      while (isCurrent() && pending.moveNext()) {
        final MapEntry(key: plugin, value: title) = pending.current;
        try {
          for (final row in await pages(plugin)) {
            final name = managementText(row['page_name'])!;
            final id = (plugin: plugin, name: name);
            discovered[id] = PluginPage(
              id,
              managementText(row['title']) ??
                  managementText(row['display_name']) ??
                  name,
              title,
              description: managementText(row['description']),
            );
          }
        } catch (error) {
          failures[plugin] = error;
        }
      }
    }

    await Future.wait(List.generate(parallelRequests, (_) => readPages()));
    return isCurrent()
        ? (
            installed: plugins.keys.toSet(),
            pages: discovered,
            failures: failures,
          )
        : null;
  }

  static Future<MultipartFile> _multipart(XFile file) async =>
      MultipartFile.fromStream(
        () => file.openRead(),
        await file.length(),
        filename: file.name,
      );
}
