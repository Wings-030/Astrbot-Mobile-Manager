// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';

import '../../core/api/astrbot_sdk.dart';
import 'live_content_repository.dart' show managementFile;
import 'live_core_management_repository.dart';

class LiveMaintenanceRepository {
  const LiveMaintenanceRepository(this._sdk);
  final AstrBotSdk Function() _sdk;
  AstrBotSdk get sdk => _sdk();

  Future<ConfigMap> backups(int page) async =>
      managementObject(await sdk.listBackups(page: page, pageSize: 25));
  Future<ConfigMap> createBackup() async =>
      managementObject(await sdk.createBackup(options: managementWrite));
  Future<ConfigMap> backupState(String id) async =>
      managementObject(await sdk.getBackupProgress(taskId: id));
  Future<ConfigMap> checkBackup(String filename) async =>
      managementObject(await sdk.checkBackup(filename: filename));
  Future<ConfigMap> restoreBackup(String filename) async => managementObject(
    await sdk.importBackup(
      filename: filename,
      body: BackupImportRequest(confirmed: true),
      options: managementWrite,
    ),
  );
  Future<Object?> renameBackup(String filename, String name) =>
      sdk.renameBackup(
        filename: filename,
        body: BackupRenameRequest(newName: name),
        options: managementWrite,
      );
  Future<Object?> deleteBackup(String filename) =>
      sdk.deleteBackup(filename: filename, options: managementWrite);
  Stream<List<int>> download(String filename, ApiCallOptions options) =>
      sdk.downloadBackup(filename: filename, options: options);

  Future<ConfigMap> uploadBackup(
    XFile file,
    CancelToken cancel,
    void Function(double) progress,
  ) async {
    final sdk = _sdk();
    final length = await file.length();
    if (length <= 0)
      throw const AstrBotApiException(AstrBotApiProblem.rejected);
    final options = ApiCallOptions(
      cancellation: cancel,
      retryOnReconnect: false,
      trackWriteOutcome: true,
    );
    if (length < 8 * 1024 * 1024) {
      return managementObject(
        await sdk.uploadBackup(
          body: BackupUploadRequest(file: await managementFile(file)),
          options: options,
        ),
      );
    }
    final session = managementObject(
      await sdk.initBackupUpload(
        body: BackupUploadInitRequest(filename: file.name, totalSize: length),
        options: options,
      ),
    );
    final id = managementText(session['upload_id']);
    if (id == null)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    final body = BackupUploadSessionRequest(uploadId: id);
    var completing = false;
    try {
      final size = session['chunk_size'];
      final count = session['total_chunks'];
      if (size is! int ||
          size < 1 ||
          count is! int ||
          count != (length + size - 1) ~/ size) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      for (var index = 0; index < count; index++) {
        final start = index * size;
        final end = math.min(start + size, length);
        try {
          await sdk.uploadBackupChunk(
            body: BackupChunkUploadRequest(
              uploadId: id,
              chunkIndex: index,
              chunk: MultipartFile.fromStream(
                () => file.openRead(start, end),
                end - start,
                filename: 'chunk',
              ),
            ),
            options: options,
          );
        } on AstrBotApiException catch (error) {
          if (cancel.isCancelled ||
              error.problem != AstrBotApiProblem.resultUnknown)
            rethrow;
          final state = managementObject(
            await sdk.statusBackupUpload(
              body: body,
              options: ApiCallOptions(cancellation: cancel),
            ),
          );
          final received = state['received_chunks'];
          if (received is! List || !received.contains(index)) rethrow;
        }
        progress(end / length);
      }
      if (cancel.isCancelled)
        throw const AstrBotApiException(AstrBotApiProblem.rejected);
      completing = true;
      return managementObject(
        await sdk.completeBackupUpload(body: body, options: options),
      );
    } finally {
      if (!completing) {
        try {
          await sdk.abortBackupUpload(body: body, options: managementWrite);
        } on AstrBotApiException {
          // A lost channel leaves the upload session to expire server-side.
        }
      }
    }
  }

  Future<ConfigMap> traces(
    int page,
    String query, {
    required bool errors,
    required bool models,
    required bool plugins,
  }) async => {
    ...managementObject(
      await sdk.listTraces(
        limit: 25,
        page: page,
        query: String.fromCharCodes(query.runes.take(256)),
        errors: errors,
        models: models,
        plugins: plugins,
      ),
    ),
    'page_size': 25,
  };
  Future<ConfigMap> trace(String id) async =>
      managementObject(await sdk.getTraceDetail(traceId: id));
  Future<bool> traceEnabled() async =>
      managementObject(await sdk.getTraceSettings())['trace_enable'] == true;
  Future<Object?> setTraceEnabled(bool enabled) => sdk.updateTraceSettings(
    body: TraceSettingsRequest(extra: {'trace_enable': enabled}),
    options: managementWrite,
  );

  Future<ConfigMap> checkUpdate(String type) async {
    final result = managementObject(await sdk.checkUpdate(typeValue: type));
    return managementObject(result['data']);
  }

  Future<List<ConfigMap>> releases() async =>
      managementRows(await sdk.listReleases());
  Future<ConfigMap> startUpdate(String version) async => managementObject(
    await sdk.updateCore(
      body: UpdateRequest(version: version, reboot: false),
      options: managementWrite,
    ),
  );
  Future<Object?> updateDashboard() =>
      sdk.updateDashboard(options: managementWrite);
  Future<ConfigMap> updateState(String id) async =>
      managementObject(await sdk.getUpdateProgress(taskId: id));
  Future<Object?> installPip(String package, String? mirror) =>
      sdk.installPipPackage(
        body: PipInstallRequest(package: package, mirror: mirror),
        options: managementWrite,
      );
  Future<Object?> restart() => sdk.restartCore(options: managementWrite);

  Future<ConfigMap> storage() async =>
      managementObject(await sdk.getStorageStatus());
  Future<ConfigMap> cleanupStorage(String target) async => managementObject(
    await sdk.cleanupStorage(
      body: StorageCleanupRequest(target: target),
      options: managementWrite,
    ),
  );
  Future<Object?> proxyProbe(String url, {required bool speed}) => speed
      ? sdk.measureGhproxySpeed(
          body: GhproxyTestRequest(proxyUrl: url),
          options: managementWrite,
        )
      : sdk.testGhproxyConnection(
          body: GhproxyTestRequest(proxyUrl: url),
          options: managementWrite,
        );
  Future<Object?> indexProbe(String url, {required bool speed}) => speed
      ? sdk.measurePypiIndexSpeed(
          body: PypiIndexTestRequest(indexUrl: url),
          options: managementWrite,
        )
      : sdk.testPypiIndexConnection(
          body: PypiIndexTestRequest(indexUrl: url),
          options: managementWrite,
        );

  Future<List<String>> changelogs() async {
    final versions = managementObject(
      await sdk.listChangelogVersions(),
    )['versions'];
    if (versions is! List || versions.any((version) => version is! String)) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
    return versions.cast<String>();
  }

  Future<ConfigMap> changelog(String version) async =>
      managementObject(await sdk.getChangelog(version: version));
  Future<ConfigMap> versions() async =>
      managementObject(await sdk.getPublicVersions());
  Future<ConfigMap> notice() async =>
      managementObject(await sdk.getFirstNotice(locale: 'zh-CN'));
}
