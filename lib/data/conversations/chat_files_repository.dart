// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'package:dio/dio.dart' show DioMediaType;
import 'package:file_selector/file_selector.dart';

import '../../core/api/astrbot_sdk.dart';
import 'chat_models.dart';

class ChatFilesRepository {
  ChatFilesRepository(this._sdk);

  static const maxFileBytes = 512 * 1024 * 1024;
  static const _chunkThreshold = 8 * 1024 * 1024;
  final AstrBotSdk Function() _sdk;

  Future<ChatAttachment> upload(
    XFile file,
    CancelToken cancellation,
    void Function(double fraction) progress,
  ) async {
    final sdk = _sdk();
    final size = await file.length();
    if (size <= 0 || size > maxFileBytes) {
      throw const AstrBotApiException(AstrBotApiProblem.rejected);
    }
    final options = ApiCallOptions(
      cancellation: cancellation,
      retryOnReconnect: false,
      trackWriteOutcome: true,
    );
    final media = _mime(file);
    if (size <= _chunkThreshold) {
      final result = await sdk.uploadFile(
        body: FileUploadRequest(file: _multipart(file, size, media)),
        options: options,
      );
      progress(1);
      return _attachment(result);
    }

    final init = chatObject(
      await sdk.initFileUpload(
        body: ChatUploadInitRequest(
          filename: file.name,
          totalSize: size,
          contentType: media,
        ),
        options: options,
      ),
    );
    final id = chatString(init['upload_id']);
    if (id == null)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    final session = ChatUploadSessionRequest(uploadId: id);
    var completing = false;
    try {
      final chunkSize = init['chunk_size'];
      if (chunkSize is! int ||
          chunkSize <= 0 ||
          init['total_chunks'] != (size + chunkSize - 1) ~/ chunkSize) {
        throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
      }
      for (var start = 0; start < size; start += chunkSize) {
        final end = math.min(start + chunkSize, size);
        final index = start ~/ chunkSize;
        try {
          await sdk.uploadFileChunk(
            body: ChatChunkUploadRequest(
              uploadId: id,
              chunkIndex: index,
              chunk: MultipartFile.fromStream(
                () => file.openRead(start, end),
                end - start,
                filename: file.name,
              ),
            ),
            options: options,
          );
        } on AstrBotApiException catch (error) {
          if (error.problem != AstrBotApiProblem.resultUnknown ||
              cancellation.isCancelled)
            rethrow;
          final status = chatObject(
            await sdk.statusFileUpload(
              body: session,
              options: ApiCallOptions(cancellation: cancellation),
            ),
          );
          final received = status['received_chunks'];
          if (received is! List || !received.contains(index)) rethrow;
        }
        progress(end / size);
      }
      completing = true;
      final result = await sdk.completeFileUpload(
        body: session,
        options: options,
      );
      return _attachment(result);
    } finally {
      if (!completing) {
        try {
          await sdk.abortFileUpload(
            body: session,
            options: const ApiCallOptions(retryOnReconnect: false),
          );
        } on AstrBotApiException {
          // Unreachable staging uploads expire on the server.
        }
      }
    }
  }

  Future<String> transcribe(
    XFile file, {
    String? provider,
    required CancelToken cancellation,
  }) async {
    final sdk = _sdk();
    final size = await file.length();
    if (size <= 0 || size > maxFileBytes) {
      throw const AstrBotApiException(AstrBotApiProblem.rejected);
    }
    final result = await sdk.transcribeChatAudio(
      body: TranscribeChatAudioBody(
        file: _multipart(file, size, _mime(file)),
        providerId: provider,
      ),
      options: ApiCallOptions(
        cancellation: cancellation,
        retryOnReconnect: false,
      ),
    );
    return result.text;
  }

  Future<void> discard(String id) async {
    await _sdk().deleteAttachment(
      attachmentId: id,
      options: const ApiCallOptions(
        retryOnReconnect: false,
        trackWriteOutcome: true,
      ),
    );
  }

  Stream<List<int>> download(
    ChatAttachment attachment,
    ApiCallOptions options,
  ) {
    final sdk = _sdk();
    if (attachment.id case final id?)
      return sdk.downloadAttachment(attachmentId: id, options: options);
    if (attachment.storedFilename case final name?)
      return sdk.getFileByName(filename: name, options: options);
    if (attachment.fileToken case final token?)
      return sdk.getTokenFile(fileToken: token, options: options);
    throw const AstrBotApiException(AstrBotApiProblem.unsupported);
  }

  Stream<List<int>> downloadWorkspace(
    String projectId,
    String path,
    ApiCallOptions options, {
    String? sessionId,
  }) => _sdk().downloadChatProjectWorkspaceFile(
    projectId: projectId,
    path: path,
    sessionId: sessionId,
    options: options,
  );

  static MultipartFile _multipart(XFile file, int size, String media) =>
      MultipartFile.fromStream(
        () => file.openRead(),
        size,
        filename: file.name,
        contentType: DioMediaType.parse(media),
      );

  static ChatAttachment _attachment(Object? value) {
    final attachment = ChatAttachment.fromJson(chatObject(value));
    if (attachment.id == null)
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    return attachment;
  }

  static String _mime(XFile file) =>
      file.mimeType ??
      switch (file.name.split('.').last.toLowerCase()) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'gif' => 'image/gif',
        'webp' => 'image/webp',
        'mp3' => 'audio/mpeg',
        'wav' => 'audio/wav',
        'm4a' => 'audio/mp4',
        'ogg' || 'opus' => 'audio/ogg',
        'mp4' => 'video/mp4',
        'mov' => 'video/quicktime',
        _ => 'application/octet-stream',
      };
}
