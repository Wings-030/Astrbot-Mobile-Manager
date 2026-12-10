// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:astrbot_mobile_manager/core/api/astrbot_sdk.dart';
import 'package:astrbot_mobile_manager/data/overview/diagnostic_archive.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory cache;
  setUp(
    () async =>
        cache = await Directory.systemTemp.createTemp('diagnostics-test-'),
  );
  tearDown(() => cache.delete(recursive: true));

  Future<void> stage(
    Stream<List<int>> Function(ApiCallOptions) download, {
    CancelToken? cancellation,
    Duration timeout = diagnosticArchiveTimeout,
    int maxBytes = 6,
    void Function(DiagnosticArchiveProgress)? progress,
    Future<void> Function(File)? save,
  }) => withDiagnosticArchive(
    cache: cache,
    download: download,
    cancellation: cancellation ?? CancelToken(),
    onProgress: progress ?? (_) {},
    save: save ?? (_) async => fail('An incomplete download cannot be saved'),
    maxBytes: maxBytes,
    timeout: timeout,
  );

  test('Rejects oversized Content-Length before reading the ZIP', () async {
    var readingBody = false;
    final result = stage((options) async* {
      options.onDownloadHeaders!('application/zip', null, 7);
      readingBody = true;
      yield [1];
    });
    await expectLater(result, throwsA(DiagnosticArchiveFailure.tooLarge));
    expect(readingBody, isFalse);
    expect(await cache.list().toList(), isEmpty);
  });

  for (final length in <int?>[null, 2]) {
    test('Bounds actual bytes even with Content-Length $length', () async {
      final updates = <DiagnosticArchiveProgress>[];
      await expectLater(
        stage((options) async* {
          options.onDownloadHeaders!('application/octet-stream', null, length);
          yield [1, 2, 3, 4];
          yield [5, 6, 7];
        }, progress: updates.add),
        throwsA(DiagnosticArchiveFailure.tooLarge),
      );
      expect(updates.last, (received: 4, total: length));
      expect(await cache.list().toList(), isEmpty);
    });
  }

  test(
    'Cancelling a stalled download closes the subscription and cleans up',
    () async {
      final received = Completer<void>();
      final stopped = Completer<void>();
      final body = StreamController<List<int>>(onCancel: stopped.complete);
      final cancellation = CancelToken();
      final result = stage(
        (options) {
          expect(options.cancellation, same(cancellation));
          options.onDownloadHeaders!('application/zip', null, null);
          body.add([1, 2]);
          return body.stream;
        },
        cancellation: cancellation,
        progress: (value) {
          if (value.received == 2) received.complete();
        },
      );
      final failed = expectLater(
        result,
        throwsA(DiagnosticArchiveFailure.cancelled),
      );
      await received.future;
      cancellation.cancel();
      await failed;
      expect(stopped.isCompleted, isTrue);
      await body.close();
      expect(await cache.list().toList(), isEmpty);
    },
  );

  test(
    'A stream that keeps sending bytes still hits the total deadline',
    () async {
      final cancellation = CancelToken();
      final body = StreamController<List<int>>();
      var received = 0;
      body.onListen = () {
        final timer = Timer.periodic(
          const Duration(milliseconds: 65),
          (timer) => body.add([timer.tick]),
        );
        body.onCancel = timer.cancel;
      };
      await expectLater(
        stage(
          (options) {
            options.onDownloadHeaders!('application/zip', null, null);
            return body.stream;
          },
          cancellation: cancellation,
          timeout: const Duration(milliseconds: 350),
          maxBytes: 1024,
          progress: (value) => received = value.received,
        ),
        throwsA(DiagnosticArchiveFailure.timedOut),
      );
      expect(cancellation.isCancelled, isTrue);
      expect(received, greaterThan(0));
      expect(await cache.list().toList(), isEmpty);
      await body.close();
    },
  );

  test(
    'Cleans orphaned staging without touching recent or active files',
    () async {
      final orphan = await cache.createTemp('astrbot-diagnostics-');
      final unrelated = await cache.createTemp('astrbot-chat-');
      await pruneDiagnosticArchives(cache: cache);
      expect(await orphan.exists(), isTrue);

      final received = <DiagnosticArchiveProgress>[];
      await stage(
        (options) async* {
          options.onDownloadHeaders!('application/zip', null, 6);
          yield [1, 2, 3];
          yield [4, 5, 6];
        },
        progress: received.add,
        save: (file) async {
          await pruneDiagnosticArchives(
            cache: cache,
            now: DateTime.now().add(const Duration(days: 2)),
          );
          expect(await orphan.exists(), isFalse);
          expect(await unrelated.exists(), isTrue);
          expect(await file.readAsBytes(), [1, 2, 3, 4, 5, 6]);
        },
      );
      expect(received.last, (received: 6, total: 6));
      expect(await cache.list().map((entry) => entry.path).toList(), [
        unrelated.path,
      ]);
    },
  );
}
