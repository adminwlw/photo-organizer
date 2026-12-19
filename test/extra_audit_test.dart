import 'dart:io';

import 'package:album_cleaner/media_repository.dart';
import 'package:album_cleaner/store.dart';
import 'package:album_cleaner/main.dart' show CleanerState;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class DemoMedia extends MediaRepository {
  DemoMedia({this.usesPhotoKit = false});
  @override
  final bool usesPhotoKit;
  PermissionState access = PermissionState.authorized;
  @override
  Future<PermissionState> permission() async => access;
  @override
  Future<bool> usesRecoverableTrash() async => true;
}

const sample = MediaRecord(
  id: 'demo',
  takenAt: 100,
  month: '2026-12',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: false,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.fluttercandies/photo_manager');
  final bus = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  const review = MethodChannel('com.sim360.albumcleaner/photo_review');
  tearDown(() {
    bus.setMockMethodCallHandler(channel, null);
    bus.setMockMethodCallHandler(review, null);
  });
  Future<AppStore> loaded() async {
    final s = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(s.close);
    await s.upsertMediaPage([sample], 1);
    await s.markBatch([sample]);
    return s;
  }

  for (final mode in [
    'cancel',
    'stillPresent',
    'permissionChange',
    'lookupException',
    'confirmedAbsent',
  ]) {
    test('Simulated PhotoManager response - $mode', () async {
      final s = await loaded();
      final m = DemoMedia();
      int lookups = 0, requests = 0;
      bus.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'fetchEntityProperties') {
          lookups++;
          if (lookups > 1) {
            if (mode == 'lookupException') {
              throw PlatformException(code: 'transient_read_error');
            }
            if (mode != 'stillPresent') return null;
          }
          return {'id': 'demo', 'width': 100, 'height': 100, 'type': 1};
        }
        if (call.method == 'deleteWithIds' || call.method == 'moveToTrash') {
          requests++;
          if (mode == 'permissionChange') m.access = PermissionState.limited;
          return mode == 'cancel' ? <String>[] : ['demo'];
        }
        throw StateError('Unexpected method ${call.method}');
      });
      final result = await m.deleteReviewedMedia(s, ['demo']);
      final rows = await s.queue();
      expect(requests, 1);
      expect(lookups, mode == 'cancel' || mode == 'permissionChange' ? 1 : 2);
      expect(
        result['demo'],
        mode == 'cancel'
            ? 'cancelled'
            : mode == 'confirmedAbsent'
            ? 'confirmedRemoved'
            : 'unknown',
      );
      expect(rows.length, mode == 'confirmedAbsent' ? 0 : 1);
    });
  }
  test(
    'Interrupted submission: reopen and perform full-access reconciliation',
    () async {
      final d = await Directory.systemTemp.createTemp('lyyx-sample-');
      addTearDown(() => d.delete(recursive: true));
      final file = '${d.path}/queue.db';
      final first = await AppStore.open(path: file);
      await first.upsertMediaPage([sample], 1);
      await first.markBatch([sample]);
      await first.setQueueStatus('demo', 'submitting');
      await first.close();
      final second = await AppStore.open(path: file);
      addTearDown(second.close);
      final repo = DemoMedia();
      await CleanerState(second, repo).initialize();
      await second.upsertMediaPage([sample], 2);
      await second.finishScan(2);
      await repo.reconcileMissingMarks(second);
      final status = (await second.queue()).single['status'];
      expect(status, 'unknown');
    },
  );
  test(
    'Missing cache and transient read failure should preserve local mark',
    () async {
      final store = await loaded();
      await store.finishScan(2);
      int n = 0;
      bus.setMockMethodCallHandler(channel, (call) async {
        n++;
        throw PlatformException(code: 'transient_error');
      });
      await DemoMedia().reconcileMissingMarks(store);
      final count = (await store.queue()).length;
      expect(n, 1);
      expect(count, 1);
    },
  );
  test('Characterize actual local reset scope', () async {
    final store = await loaded();
    await store.setFavorite('demo', true);
    await store.setSetting('down_swipe_action', 'pending');
    await store.setSimilarIgnored('pair', true);
    await store.clearRecords();
    expect(await store.ignoredSimilarGroups(), isEmpty);
    expect(await store.isFavorite('demo'), isFalse);
    expect(await store.count(Scope.all), 1);
    expect(await store.setting('down_swipe_action'), 'pending');
  });

  for (final (outcome, lookup, expected) in [
    ('completed', 'absent', 'confirmedRemoved'),
    ('completed', 'present', 'unknown'),
    ('completed', 'unknown', 'unknown'),
    ('completed', 'exception', 'unknown'),
    ('cancelled', 'unused', 'cancelled'),
    ('failed', 'unused', 'failed'),
    ('unknown', 'unused', 'unknown'),
    ('exception', 'unused', 'unknown'),
  ]) {
    test('PhotoKit $outcome with lookup $lookup returns $expected', () async {
      final store = await loaded();
      final media = DemoMedia(usesPhotoKit: true);
      var submissions = 0;
      final calls = <String>[];
      bus.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (submissions > 0) return null;
        return {'id': 'demo', 'width': 100, 'height': 100, 'type': 1};
      });
      bus.setMockMethodCallHandler(review, (call) async {
        calls.add(call.method);
        if (call.method == 'delete') {
          submissions++;
          if (outcome == 'exception') {
            throw PlatformException(code: 'lostCallback');
          }
          return outcome;
        }
        if (lookup == 'exception') {
          throw PlatformException(code: 'lookupFailed');
        }
        return lookup;
      });
      final result = await media.deleteReviewedMedia(store, ['demo']);
      expect(result, {'demo': expected});
      expect(submissions, 1);
      expect(calls, [
        'fetchEntityProperties',
        'delete',
        if (outcome == 'completed') ...['fetchEntityProperties', 'lookup'],
      ]);
      final queue = await store.queue();
      if (expected == 'confirmedRemoved') {
        expect(queue, isEmpty);
      } else {
        expect(
          queue.single['status'],
          expected == 'cancelled' ? 'queued' : 'unknown',
        );
      }
    });
  }

  test('Do not prune a mark during a platform request', () async {
    final s = await loaded();
    await s.setQueueStatus('demo', 'submitting');
    await s.finishScan(2);
    await DemoMedia().reconcileMissingMarks(s);
    expect((await s.queue()).single['status'], 'submitting');
  });
}
