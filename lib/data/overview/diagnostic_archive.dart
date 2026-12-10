// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/api/astrbot_sdk.dart';

const diagnosticArchiveMaxBytes = 256 * 1024 * 1024;
const diagnosticArchiveTimeout = Duration(minutes: 5);
const _stagingPrefix = 'astrbot-diagnostics-';
const _staleAge = Duration(hours: 24);
final _activeStaging = <String>{};

typedef DiagnosticArchiveProgress = ({int received, int? total});

enum DiagnosticArchiveFailure implements Exception {
  cancelled,
  tooLarge,
  timedOut,
}

/// Keeps the ZIP available through system file selection and copying.
Future<void> withDiagnosticArchive({
  required Directory cache,
  required Stream<List<int>> Function(ApiCallOptions) download,
  required CancelToken cancellation,
  required void Function(DiagnosticArchiveProgress) onProgress,
  required Future<void> Function(File) save,
  int maxBytes = diagnosticArchiveMaxBytes,
  Duration timeout = diagnosticArchiveTimeout,
}) async {
  _checkCancellation(cancellation);
  final staging = await cache.createTemp(_stagingPrefix);
  _activeStaging.add(staging.path);
  try {
    final timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '');
    final file = File(
      '${staging.path}${Platform.pathSeparator}$_stagingPrefix$timestamp.zip',
    );
    try {
      await _downloadTo(
        file,
        download,
        cancellation,
        onProgress,
        maxBytes: maxBytes,
        timeout: timeout,
      );
    } catch (_) {
      // The transport can report cancellation while releasing its stream.
      _checkCancellation(cancellation);
      rethrow;
    }
    _checkCancellation(cancellation);
    await save(file);
  } finally {
    await _deleteStaging(staging);
    _activeStaging.remove(staging.path);
  }
}

Future<void> _downloadTo(
  File file,
  Stream<List<int>> Function(ApiCallOptions) download,
  CancelToken cancellation,
  void Function(DiagnosticArchiveProgress) onProgress, {
  required int maxBytes,
  required Duration timeout,
}) async {
  _checkCancellation(cancellation);
  final deadline = Timer(timeout, () {
    if (!cancellation.isCancelled) {
      cancellation.cancel(DiagnosticArchiveFailure.timedOut);
    }
  });
  RandomAccessFile? output;
  StreamIterator<List<int>>? active;
  Future<void>? stopped;
  unawaited(
    cancellation.whenCancel.then<void>((_) {
      if (active case final iterator?) {
        (stopped ??= iterator.cancel()).ignore();
      }
    }),
  );
  var received = 0;
  int? total;
  try {
    output = await file.open(mode: FileMode.write);
    _checkCancellation(cancellation);
    final iterator = active = StreamIterator(
      download(
        ApiCallOptions(
          cancellation: cancellation,
          onDownloadHeaders: (mime, _, length) {
            if (mime != 'application/zip' &&
                mime != 'application/octet-stream') {
              throw const AstrBotApiException(
                AstrBotApiProblem.invalidResponse,
              );
            }
            if (length != null && length > maxBytes) {
              throw DiagnosticArchiveFailure.tooLarge;
            }
            total = length != null && length > 0 ? length : null;
            onProgress((received: received, total: total));
          },
        ),
      ),
    );
    while (await iterator.moveNext()) {
      _checkCancellation(cancellation);
      final chunk = iterator.current;
      if (chunk.length > maxBytes - received) {
        throw DiagnosticArchiveFailure.tooLarge;
      }
      await output.writeFrom(chunk);
      received += chunk.length;
      onProgress((received: received, total: total));
    }
    _checkCancellation(cancellation);
    if (received == 0) {
      throw const AstrBotApiException(AstrBotApiProblem.invalidResponse);
    }
  } finally {
    deadline.cancel();
    final iterator = active;
    active = null;
    try {
      await (stopped ?? iterator?.cancel());
    } finally {
      await output?.close();
    }
  }
}

void _checkCancellation(CancelToken token) {
  if (token.isCancelled) {
    final reason = token.cancelError?.error;
    throw reason is DiagnosticArchiveFailure
        ? reason
        : DiagnosticArchiveFailure.cancelled;
  }
}

Future<void> pruneDiagnosticArchives({Directory? cache, DateTime? now}) async {
  try {
    final directory = cache ?? await getTemporaryDirectory();
    final cutoff = (now ?? DateTime.now()).subtract(_staleAge);
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is! Directory ||
          !entry.uri.pathSegments
              .where((part) => part.isNotEmpty)
              .last
              .startsWith(_stagingPrefix) ||
          _activeStaging.contains(entry.path)) {
        continue;
      }
      if ((await entry.stat()).modified.isBefore(cutoff)) {
        await _deleteStaging(entry);
      }
    }
  } on Exception {
    // An unavailable cache or a disappearing entry should not block startup.
  }
}

Future<void> _deleteStaging(Directory staging) async {
  try {
    await staging.delete(recursive: true);
  } on FileSystemException {
    // A later startup can reclaim the staging directory.
  }
}
