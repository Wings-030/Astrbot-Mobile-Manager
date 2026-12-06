// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../core/api/astrbot_sdk.dart';
import 'live_core_management_repository.dart';

class LiveExtensionRepository {
  const LiveExtensionRepository(this._sdk);

  final AstrBotSdk Function() _sdk;
  AstrBotSdk get sdk => _sdk();

  Future<List<ConfigMap>> personas({String? folder}) async =>
      managementRows(await sdk.listPersonas(folderId: folder));

  Future<List<ConfigMap>> folders(String folder) async =>
      managementRows(await sdk.listPersonaFolders(parentId: folder));

  Future<List<ConfigMap>> personaTree() async =>
      managementRows(await sdk.getPersonaTree());

  Future<ConfigMap> persona(String id) async =>
      managementObject(await sdk.getPersonaById(personaId: id));

  Future<void> savePersona(ConfigMap fields, {required bool create}) async {
    if (create) {
      await sdk.createPersona(
        body: PersonaRequest.fromJson(fields),
        options: managementWrite,
      );
    } else {
      await sdk.updatePersonaById(
        body: UpdatePersonaByIdBody.fromJson(fields),
        options: managementWrite,
      );
    }
  }

  Future<Object?> movePersona(String id, String? folder) => sdk.movePersonaItem(
    body: PersonaMoveRequest(personaId: id, folderId: folder),
    options: managementWrite,
  );

  Future<Object?> removePersona(String id) =>
      sdk.deletePersonaById(personaId: id, options: managementWrite);

  Future<void> saveFolder(ConfigMap fields, {String? id}) async {
    final body = PersonaFolderRequest.fromJson(fields);
    if (id == null) {
      await sdk.createPersonaFolder(body: body, options: managementWrite);
    } else {
      await sdk.updatePersonaFolder(
        folderId: id,
        body: body,
        options: managementWrite,
      );
    }
  }

  Future<Object?> deleteFolder(String id) =>
      sdk.deletePersonaFolder(folderId: id, options: managementWrite);

  Future<Object?> reorderPersonas(List<ConfigMap> rows) =>
      sdk.reorderPersonaItems(
        body: ReorderRequest(
          items: [
            for (final (index, row) in rows.indexed)
              ReorderRequestItemsItem(
                id: row['persona_id'] as String? ?? row['folder_id'] as String,
                typeValue: row.containsKey('persona_id') ? 'persona' : 'folder',
                sortOrder: index,
              ),
          ],
        ),
        options: managementWrite,
      );

  Future<List<ConfigMap>> agents() async =>
      managementRows(await sdk.listAgentConfigs());
  Future<List<ConfigMap>> runtimes() async =>
      managementRows(await sdk.listAgentRuntimes());
  Future<ConfigMap> agent(String id) async =>
      managementObject(await sdk.getAgentConfig(configId: id));

  Future<void> saveAgent(ConfigMap fields, {String? id}) async {
    final body = AgentConfigRequest.fromJson(fields);
    if (id == null) {
      await sdk.createAgentConfig(body: body, options: managementWrite);
    } else {
      await sdk.updateAgentConfig(
        configId: id,
        body: body,
        options: managementWrite,
      );
    }
  }

  Future<Object?> deleteAgent(String id) =>
      sdk.deleteAgentConfig(configId: id, options: managementWrite);

  Future<List<ConfigMap>> jobs() async =>
      managementRows(await sdk.listCronJobs());

  Future<void> saveJob(ConfigMap fields, {String? id}) async {
    if (id == null) {
      await sdk.createCronJob(
        body: CronJobRequest.fromJson(fields),
        options: managementWrite,
      );
    } else {
      await sdk.updateCronJob(
        jobId: id,
        body: CronJobPatchRequest.fromJson(fields),
        options: managementWrite,
      );
    }
  }

  Future<Object?> toggleJob(String id, bool enabled) => sdk.updateCronJob(
    jobId: id,
    body: CronJobPatchRequest(enabled: enabled),
    options: managementWrite,
  );
  Future<Object?> runJob(String id) =>
      sdk.runCronJob(jobId: id, options: managementWrite);
  Future<Object?> deleteJob(String id) =>
      sdk.deleteCronJob(jobId: id, options: managementWrite);

  Future<List<ConfigMap>> mcp() async =>
      managementRows(await sdk.listMcpServers());

  Future<void> saveMcp(ConfigMap fields, {String? id}) async {
    if (id == null) {
      await sdk.createMcpServer(
        body: McpServerConfig.fromJson(fields),
        options: managementWrite,
      );
    } else {
      await sdk.updateMcpServerByName(
        body: UpdateMcpServerByNameBody(serverName: id, config: fields),
        options: managementWrite,
      );
    }
  }

  Future<Object?> toggleMcp(String id, bool enabled) =>
      sdk.setMcpServerEnabledByName(
        body: SetMcpServerEnabledByNameBody(serverName: id, enabled: enabled),
        options: managementWrite,
      );
  Future<Object?> testMcp(String id) => sdk.testMcpServerByName(
    body: TestMcpServerByNameBody(serverName: id),
    options: managementWrite,
  );
  Future<Object?> deleteMcp(String id) =>
      sdk.deleteMcpServerByName(serverName: id, options: managementWrite);
  Future<Object?> syncMcp(String token) => sdk.syncModelScopeMcpServers(
    body: ModelScopeSyncRequest(accessToken: token),
    options: managementWrite,
  );

  Future<List<ConfigMap>> templates() async =>
      managementRows(await sdk.listT2iTemplates());
  Future<ConfigMap> activeTemplate() async =>
      managementObject(await sdk.getActiveT2iTemplate());
  Future<ConfigMap> template(String name) async =>
      managementObject(await sdk.getT2iTemplate(name: name));

  Future<void> saveTemplate(
    String name,
    String content, {
    required bool create,
  }) async {
    if (create) {
      await sdk.createT2iTemplate(
        body: T2iTemplateRequest(name: name, content: content),
        options: managementWrite,
      );
    } else {
      await sdk.updateT2iTemplate(
        name: name,
        body: T2iTemplateContentRequest(content: content),
        options: managementWrite,
      );
    }
  }

  Future<Object?> selectTemplate(String name) => sdk.setActiveT2iTemplate(
    body: NameRequest(name: name),
    options: managementWrite,
  );
  Future<Object?> resetTemplate() =>
      sdk.resetDefaultT2iTemplate(options: managementWrite);
  Future<Object?> deleteTemplate(String name) =>
      sdk.deleteT2iTemplate(name: name, options: managementWrite);
}
