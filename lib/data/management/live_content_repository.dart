// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:file_selector/file_selector.dart';

import '../../core/api/astrbot_sdk.dart';
import 'live_core_management_repository.dart';

Future<MultipartFile> managementFile(XFile file) async =>
    MultipartFile.fromStream(
      () => file.openRead(),
      await file.length(),
      filename: file.name,
    );

class LiveKnowledgeRepository {
  const LiveKnowledgeRepository(this._sdk);
  final AstrBotSdk Function() _sdk;
  AstrBotSdk get sdk => _sdk();

  Future<ConfigMap> libraries(int page) async =>
      managementObject(await sdk.listKnowledgeBases(page: page, pageSize: 25));
  Future<ConfigMap> library(String id) async =>
      managementObject(await sdk.getKnowledgeBase(kbId: id));
  Future<ConfigMap> stats(String id) async =>
      managementObject(await sdk.getKnowledgeBaseStats(kbId: id));
  Future<Object?> deleteLibrary(String id) =>
      sdk.deleteKnowledgeBase(kbId: id, options: managementWrite);

  Future<void> saveLibrary(ConfigMap fields, {String? id}) async {
    if (id == null) {
      await sdk.createKnowledgeBase(
        body: KnowledgeBaseCreateRequest.fromJson(fields),
        options: managementWrite,
      );
    } else {
      await sdk.updateKnowledgeBase(
        kbId: id,
        body: KnowledgeBaseRequest.fromJson(fields),
        options: managementWrite,
      );
    }
  }

  Future<ConfigMap> documents(String id, int page, String query) async =>
      managementObject(
        await sdk.listKnowledgeDocuments(
          kbId: id,
          page: page,
          pageSize: 25,
          search: query,
        ),
      );
  Future<ConfigMap> document(String id, String doc) async => managementObject(
    await sdk.getKnowledgeDocument(kbId: id, documentId: doc),
  );
  Future<Object?> deleteDocument(String id, String doc) =>
      sdk.deleteKnowledgeDocument(
        kbId: id,
        documentId: doc,
        options: managementWrite,
      );
  Future<ConfigMap> chunks(String id, String doc, int page) async =>
      managementObject(
        await sdk.listKnowledgeChunks(
          kbId: id,
          documentId: doc,
          page: page,
          pageSize: 25,
        ),
      );
  Future<Object?> deleteChunk(String id, String doc, String chunk) =>
      sdk.deleteKnowledgeChunk(
        kbId: id,
        documentId: doc,
        chunkId: chunk,
        options: managementWrite,
      );

  Future<ConfigMap> upload(String id, List<XFile> files) async {
    final parts = await Future.wait(files.map(managementFile));
    return managementObject(
      await sdk.uploadKnowledgeDocument(
        kbId: id,
        body: KnowledgeDocumentUploadRequest.fromJson({
          for (final (index, file) in parts.indexed) 'file$index': file,
        }),
        options: managementWrite,
      ),
    );
  }

  Future<ConfigMap> importUrl(String id, String url) async => managementObject(
    await sdk.importKnowledgeDocumentFromUrl(
      kbId: id,
      body: KnowledgeDocumentUrlImportRequest(url: url),
      options: managementWrite,
    ),
  );
  Future<ConfigMap> importChunks(String id, List<ConfigMap> documents) async =>
      managementObject(
        await sdk.importKnowledgeDocuments(
          kbId: id,
          body: KnowledgeDocumentImportRequest.fromJson({
            'documents': documents,
          }),
          options: managementWrite,
        ),
      );
  Future<ConfigMap> task(String id) async =>
      managementObject(await sdk.getKnowledgeTask(taskId: id));
  Future<List<ConfigMap>> retrieve(
    String id,
    String name,
    String query,
    int top,
  ) async {
    final result = managementObject(
      await sdk.retrieveKnowledgeBase(
        kbId: id,
        body: KnowledgeRetrieveRequest.fromJson({
          'query': query,
          'kb_names': [name],
          'top_k': top,
        }),
        options: managementWrite,
      ),
    );
    return managementRows(result['results']);
  }
}

class LiveSkillsRepository {
  const LiveSkillsRepository(this._sdk);
  final AstrBotSdk Function() _sdk;
  AstrBotSdk get sdk => _sdk();

  Future<List<ConfigMap>> skills() async =>
      managementRows(managementObject(await sdk.listSkills())['skills']);
  Future<Object?> enable(String name, String? key, bool enabled) =>
      sdk.updateSkillByName(
        body: UpdateSkillByNameBody(
          skillName: name,
          resourceKey: key,
          active: enabled,
        ),
        options: managementWrite,
      );
  Future<Object?> delete(String name) =>
      sdk.deleteSkillByName(skillName: name, options: managementWrite);
  Stream<List<int>> archive(String name, ApiCallOptions options) =>
      sdk.downloadSkillByName(skillName: name, options: options);
  Future<List<ConfigMap>> files(String name, String path, String? key) async =>
      managementRows(
        managementObject(
          await sdk.listSkillFilesByName(
            skillName: name,
            path: path,
            resourceKey: key,
          ),
        )['entries'],
      );

  Future<ConfigMap> file(String name, String path, String? key) async {
    final response = await sdk.getSkillFileByName(
      skillName: name,
      path: path,
      resourceKey: key,
    );
    return managementObject(managementObject(response.json)['data']);
  }

  Future<Object?> writeFile(
    String name,
    String path,
    String? key,
    String content,
  ) => sdk.updateSkillFileByName(
    body: UpdateSkillFileByNameBody(
      skillName: name,
      path: path,
      content: content,
      resourceKey: key,
    ),
    options: managementWrite,
  );
  Future<Object?> upload(List<XFile> files) async {
    final parts = await Future.wait(files.map(managementFile));
    if (parts.length == 1) {
      return sdk.uploadSkill(
        body: SkillUploadRequest(file: parts.single),
        options: managementWrite,
      );
    }
    return sdk.uploadSkillsBatch(
      body: UploadSkillsBatchBody(files: parts),
      options: managementWrite,
    );
  }

  Future<List<ConfigMap>> candidates() async {
    final data = managementObject(await sdk.listNeoSkillCandidates());
    return managementRows(data['items'] ?? data['candidates']);
  }

  Future<List<ConfigMap>> releases() async {
    final data = managementObject(await sdk.listNeoSkillReleases());
    return managementRows(data['items'] ?? data['releases']);
  }

  Future<Object?> payload(String ref) =>
      sdk.getNeoSkillPayload(payloadRef: ref);
  Future<Object?> evaluate(String id, bool passed) =>
      sdk.evaluateNeoSkillCandidate(
        body: NeoCandidateActionRequest(
          candidateId: id,
          extra: {'passed': passed},
        ),
        options: managementWrite,
      );
  Future<Object?> promote(String id, String stage) =>
      sdk.promoteNeoSkillCandidate(
        body: NeoCandidateActionRequest(
          candidateId: id,
          extra: {'stage': stage, 'sync_to_local': false},
        ),
        options: managementWrite,
      );
  Future<Object?> deleteCandidate(String id) => sdk.deleteNeoSkillCandidate(
    body: NeoCandidateActionRequest(candidateId: id),
    options: managementWrite,
  );
  Future<Object?> syncRelease(String id) => sdk.syncNeoSkillRelease(
    body: NeoReleaseActionRequest(releaseId: id),
    options: managementWrite,
  );
  Future<Object?> rollbackRelease(String id) => sdk.rollbackNeoSkillRelease(
    body: NeoReleaseActionRequest(releaseId: id),
    options: managementWrite,
  );
  Future<Object?> deleteRelease(String id) => sdk.deleteNeoSkillRelease(
    body: NeoReleaseActionRequest(releaseId: id),
    options: managementWrite,
  );
}
