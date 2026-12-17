import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:album_cleaner/media_repository.dart';
import 'package:album_cleaner/store.dart';

class CountingThumbnailRepository extends MediaRepository {
  int thumbnailRequests = 0;

  @override
  Future<Uint8List?> thumbnail(String id, int width, int height) async {
    thumbnailRequests++;
    return null;
  }
}

class FailingBackgroundGroupingRepository extends MediaRepository {
  int backgroundGroupingAttempts = 0;

  @override
  Future<List<List<String>>> groupSimilarPhotoHashesInBackground(
    Map<String, String> hashes, {
    int maxDistance = similarityMaxDistance,
  }) async {
    backgroundGroupingAttempts++;
    throw StateError('background isolate unavailable');
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'review marks, undo and local reset affect only review records',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      const newest = MediaRecord(
        id: 'new',
        takenAt: 2000,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      );
      const older = MediaRecord(
        id: 'old',
        takenAt: 1000,
        month: '2026-10',
        type: 2,
        duration: 5,
        screenshot: false,
        selfie: false,
        live: false,
      );
      await store.upsertMediaPage([newest, older], 1);
      await store.finishScan(1);

      expect(await store.count(Scope.all), 2);
      final month = Scope.month(newest.month);
      await store.saveAnchor(month, newest);
      expect((await store.latestScope()).key, month.key);
      expect((await store.reviewProgress(month))?.position, 0);
      expect((await store.reviewProgress(month))?.total, greaterThan(0));
      final counts = await store.mediaCounts();
      expect(counts.total, 2);
      expect(counts.photos, 1);
      expect(counts.videos, 1);
      expect((await store.at(Scope.all, 0))?.id, 'new');
      final change = await store.act(Scope.all, newest, ReviewAction.delete);
      expect(await store.status(Scope.all, 'new'), 'delete');
      expect((await store.queue()).single['media_id'], 'new');
      await store.undo(change!);
      expect(await store.status(Scope.all, 'new'), isNull);
      expect(await store.queue(), isEmpty);

      await store.act(Scope.all, newest, ReviewAction.pending);
      expect(await store.count(Scope.all, pendingOnly: true), 1);
      expect(await store.positionOf(Scope.all, 'new', pendingOnly: true), 0);
      await store.act(Scope.all, older, ReviewAction.pending);
      await store.act(Scope.all, older, ReviewAction.restore);
      expect(await store.status(Scope.all, 'old'), isNull);
      await store.setFavorite('old', true);
      expect(await store.isFavorite('old'), isTrue);
      final progress = await store.reviewProgress(Scope.all);
      expect(progress, isNotNull);
      expect(progress!.position, 0);
      expect(progress.total, 1);
      await store.clearRecords();
      expect(await store.count(Scope.all), 2);
      expect(await store.count(Scope.all, pendingOnly: true), 0);
      expect(await store.status(Scope.all, 'old'), isNull);
      expect(await store.isFavorite('old'), isFalse);
      expect(await store.reviewProgress(Scope.all), isNull);
    },
  );

  test(
    'global pending is a unique union of local queues and stays reversible',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      MediaRecord record(String id, int time) => MediaRecord(
        id: id,
        takenAt: time,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: true,
        selfie: false,
        live: false,
      );
      final a = record('a', 1000), b = record('b', 2000), c = record('c', 3000);
      await store.upsertMediaPage([a, b, c], 1);
      await store.finishScan(1);
      final month = Scope.month('2026-10');
      const album = Scope('album:example', '相册');
      await store.act(Scope.screenshots, a, ReviewAction.pending);
      await store.act(month, a, ReviewAction.pending);
      await store.act(album, b, ReviewAction.pending);
      await store.act(Scope.all, c, ReviewAction.pending);
      Future<List<String>> ids(Scope scope) async => (await store.list(
        scope,
        pendingOnly: true,
      )).map((item) => item.id).toList();
      expect(await ids(Scope.all), ['c', 'b', 'a']);
      expect(await ids(month), ['a']);
      expect(await ids(Scope.screenshots), ['a']);
      expect(await store.positionOf(Scope.all, 'b', pendingOnly: true), 1);
      expect((await store.at(Scope.all, 1, pendingOnly: true))?.id, 'b');
      await store.setSetting('down_swipe_action', 'undo');
      await store.setSetting('down_swipe_action', 'pending');
      expect(await store.count(Scope.all, pendingOnly: true), 3);
      final change = await store.act(Scope.all, a, ReviewAction.delete);
      expect(await ids(month), isEmpty);
      expect(await ids(Scope.all), ['c', 'b']);
      await store.undo(change!);
      expect(await ids(Scope.all), ['c', 'b', 'a']);
      expect(await ids(month), ['a']);
      await store.restorePending([b.id]);
      await store.act(Scope.all, a, ReviewAction.restore);
      expect(await ids(Scope.all), ['c']);
      expect(await ids(month), isEmpty);
      expect(await ids(Scope.screenshots), isEmpty);
      expect(await store.queue(), isEmpty);
    },
  );

  test('pending keep removes every scope mark without a fourth state or moving the resume anchor', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    MediaRecord photo(String id, int time) => MediaRecord(
      id: id,
      takenAt: time,
      month: '2026-12',
      type: 1,
      duration: 0,
      screenshot: true,
      selfie: false,
      live: false,
    );
    final a = photo('a', 300), b = photo('b', 200), c = photo('c', 100);
    await store.upsertMediaPage([a, b, c], 1);
    await store.finishScan(1);
    await store.act(Scope.screenshots, a, ReviewAction.pending);
    final stale = await store.act(Scope.all, a, ReviewAction.pending);
    await store.act(Scope.month(a.month), b, ReviewAction.pending);
    await store.setFavorite(a.id, true);
    await store.saveAnchor(Scope.all, c);
    expect(await store.count(Scope.all, unreviewedOnly: true), 1);
    expect(await store.status(Scope.all, b.id), 'pending');
    await store.restorePending([a.id, a.id, b.id]);
    expect(await store.status(Scope.screenshots, a.id), isNull);
    expect(await store.count(Scope.all, unreviewedOnly: true), 3);
    expect(await store.count(Scope.all, pendingOnly: true), 0);
    expect(await store.anchor(Scope.all), c.id);
    expect(await store.isFavorite(a.id), isTrue);
    expect(await store.db.query('media_review'), isEmpty);
    await store.act(Scope.all, a, ReviewAction.pending);
    await expectLater(store.undo(stale!), throwsA(isA<ExpiredReviewAction>()));
    await store.markBatch([a]);
    await expectLater(store.undo(stale), throwsA(isA<ExpiredReviewAction>()));
    expect(await store.status(Scope.all, a.id), 'delete');
    expect(await store.count(Scope.all, pendingOnly: true), 0);
    await store.removeFromQueue(a.id);
    expect(await store.count(Scope.all, unreviewedOnly: true), 3);
    expect(await store.queue(), isEmpty);
    expect(await store.isFavorite(a.id), isTrue);
  });

  test('similarity summary, cover and ignored sets survive queue changes and reanalysis', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    final photos = [
      for (var i = 0; i < 3; i++)
        MediaRecord(
          id: 'photo-$i',
          takenAt: 3 - i,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
    ];
    await store.upsertMediaPage(photos, 1);
    final media = MediaRepository();
    Future<void> save(List<String> ids) => store.replaceSimilarityGroups(
      [ids],
      algorithmVersion: similarityAlgorithmVersion,
      maxDistance: similarityMaxDistance,
    );
    final ids = photos.map((p) => p.id).toList();
    await save(ids);
    await store.markBatch([photos.first]);
    final status = await media.cachedSimilarPhotoStatus(store);
    expect(status.photoCount, 2);
    expect(status.cover.map((m) => m.id), ids.skip(1));
    await store.markBatch([photos[1]]);
    final done = await media.cachedSimilarPhotoStatus(store);
    expect(done.groupCount, 0);
    expect(done.hasGroups, true);
    expect(done.cover, isEmpty);
    await store.removeFromQueue(ids[1]);
    expect((await media.cachedSimilarPhotoStatus(store)).photoCount, 2);
    final key = SimilarPhotoGroup(photos.sublist(1)).signature;
    await store.setSimilarIgnored(key, true);
    expect((await media.cachedSimilarPhotoStatus(store)).photoCount, 0);
    await store.clearSimilarityAnalysis();
    await save(ids.reversed.toList());
    expect((await media.cachedSimilarPhotoStatus(store)).photoCount, 0);
    expect(await store.ignoredSimilarGroups(), {key});
    await store.removeFromQueue(ids.first);
    expect((await media.cachedSimilarPhotoStatus(store)).photoCount, 3);
    await save(ids.sublist(1));
    expect((await media.cachedSimilarPhotoStatus(store)).groupCount, 0);
    await store.setSimilarIgnored(key, false);
    expect((await media.cachedSimilarPhotoStatus(store)).photoCount, 2);
    expect(await store.queue(), isEmpty);
    expect(await store.count(Scope.all), 3);
  });

  test(
    'reading cached similarity status does not scan missing photos',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      const photos = [
        MediaRecord(
          id: 'a',
          takenAt: 3,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
        MediaRecord(
          id: 'b',
          takenAt: 2,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
        MediaRecord(
          id: 'uncached',
          takenAt: 1,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
      ];
      await store.upsertMediaPage(photos, 1);
      await store.finishScan(1);
      await store.saveSimilarityHash(
        photos[0],
        '0000000000000000',
        algorithmVersion: similarityAlgorithmVersion,
      );
      await store.saveSimilarityHash(
        photos[1],
        '0000000000000001',
        algorithmVersion: similarityAlgorithmVersion,
      );

      final media = CountingThumbnailRepository();
      final before = await media.cachedSimilarPhotoStatus(store);
      expect(before.hasAnalysis, isFalse);
      expect(before.needsUpdate, isTrue);
      final hashes = await store.similarityHashes(
        algorithmVersion: similarityAlgorithmVersion,
      );
      await store.replaceSimilarityGroups(
        groupSimilarPhotoHashes(hashes),
        algorithmVersion: similarityAlgorithmVersion,
        maxDistance: similarityMaxDistance,
      );
      final after = await media.cachedSimilarPhotoStatus(store);
      expect(after.photoCount, 2);
      expect(after.needsUpdate, isTrue);
      expect(media.thumbnailRequests, 0);
      expect(
        await store.similarityHashes(
          algorithmVersion: similarityAlgorithmVersion,
        ),
        hasLength(2),
      );
    },
  );

  test('similarity hashes expire when media metadata changes', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    const original = MediaRecord(
      id: 'photo',
      takenAt: 1,
      modifiedAt: 10,
      width: 100,
      height: 80,
      month: '2026-10',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    );
    await store.upsertMediaPage([original], 1);
    await store.saveSimilarityHash(
      original,
      '0000000000000000',
      algorithmVersion: similarityAlgorithmVersion,
    );

    expect(
      await store.similarityHashes(
        algorithmVersion: similarityAlgorithmVersion,
      ),
      {'photo': '0000000000000000'},
    );

    const edited = MediaRecord(
      id: 'photo',
      takenAt: 1,
      modifiedAt: 11,
      width: 100,
      height: 80,
      month: '2026-10',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    );
    await store.upsertMediaPage([edited], 2);

    expect(
      await store.similarityHashes(
        algorithmVersion: similarityAlgorithmVersion,
      ),
      isEmpty,
    );
  });

  test(
    'version 3 databases migrate without keeping unverifiable hashes',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'album-cleaner-store-test-',
      );
      final path = '${directory.path}${Platform.pathSeparator}legacy.db';
      final legacy = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await db.execute('''CREATE TABLE media_cache (
            id TEXT PRIMARY KEY, taken_at INTEGER NOT NULL, month TEXT NOT NULL,
            type INTEGER NOT NULL, duration INTEGER NOT NULL,
            screenshot INTEGER NOT NULL, selfie INTEGER NOT NULL,
            live INTEGER NOT NULL, last_seen_at INTEGER NOT NULL)''');
            await db.execute('''CREATE TABLE media_similarity (
            media_id TEXT PRIMARY KEY, hash TEXT NOT NULL)''');
            await db.execute('''CREATE TABLE app_settings (
            key TEXT PRIMARY KEY, value TEXT NOT NULL,
            updated_at INTEGER NOT NULL)''');
          },
        ),
      );
      await legacy.insert('media_cache', {
        'id': 'photo',
        'taken_at': 1,
        'month': '2026-10',
        'type': 1,
        'duration': 0,
        'screenshot': 0,
        'selfie': 0,
        'live': 0,
        'last_seen_at': 1,
      });
      await legacy.insert('media_similarity', {
        'media_id': 'photo',
        'hash': '0000000000000000',
      });
      await legacy.close();

      final store = await AppStore.open(path: path);
      addTearDown(() async {
        await store.close();
        await directory.delete(recursive: true);
      });

      final photo = (await store.photoRecords()).single;
      expect((photo.modifiedAt, photo.width, photo.height), (0, 0, 0));
      expect(
        await store.similarityHashes(
          algorithmVersion: similarityAlgorithmVersion,
        ),
        isEmpty,
      );
      expect(
        await store.similarityGroups(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        isNull,
      );
    },
  );

  test(
    'similarity group snapshots round-trip and prune missing media',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      final photos = [
        for (var index = 0; index < 3; index++)
          MediaRecord(
            id: 'photo-$index',
            takenAt: 3 - index,
            month: '2026-10',
            type: 1,
            duration: 0,
            screenshot: false,
            selfie: false,
            live: false,
          ),
      ];
      await store.upsertMediaPage(photos, 1);
      await store.finishScan(1);
      await store.replaceSimilarityGroups(
        [
          ['photo-0', 'photo-1'],
        ],
        algorithmVersion: similarityAlgorithmVersion,
        maxDistance: similarityMaxDistance,
      );

      expect(
        await store.similarityGroups(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        [
          ['photo-0', 'photo-1'],
        ],
      );
      expect(
        await store.similarityGeneratedAt(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        isNotNull,
      );
      expect(
        await store.similarityGroups(
          algorithmVersion: similarityAlgorithmVersion + 1,
          maxDistance: similarityMaxDistance,
        ),
        isNull,
      );

      await store.upsertMediaPage([photos[2]], 2);
      await store.finishScan(2);

      expect(
        await store.similarityGroups(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        isEmpty,
      );
      expect(
        await store.similarityGeneratedAt(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        isNotNull,
      );
      final status = await MediaRepository().cachedSimilarPhotoStatus(store);
      expect(status.hasAnalysis, isTrue);
      expect(status.groupCount, 0);
      expect(status.photoCount, 0);
      expect(status.needsUpdate, isTrue);

      await store.clearSimilarityAnalysis();
      expect(
        await store.similarityGroups(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        isNull,
      );
      expect(
        await store.similarityGeneratedAt(
          algorithmVersion: similarityAlgorithmVersion,
          maxDistance: similarityMaxDistance,
        ),
        isNull,
      );
    },
  );

  test('similarity scan can stop without replacing a snapshot', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    const photos = [
      MediaRecord(
        id: 'old-group-a',
        takenAt: 2,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      ),
      MediaRecord(
        id: 'old-group-b',
        takenAt: 1,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      ),
    ];
    await store.upsertMediaPage(photos, 1);
    await store.finishScan(1);
    await store.replaceSimilarityGroups(
      [photos.map((photo) => photo.id).toList()],
      algorithmVersion: similarityAlgorithmVersion,
      maxDistance: similarityMaxDistance,
    );

    await expectLater(
      () => MediaRepository().findSimilarPhotos(
        store,
        (_, _) {},
        shouldCancel: () => true,
      ),
      throwsA(isA<SimilarityScanCancelled>()),
    );
    expect(
      await store.similarityGroups(
        algorithmVersion: similarityAlgorithmVersion,
        maxDistance: similarityMaxDistance,
      ),
      [photos.map((photo) => photo.id).toList()],
    );
  });

  test('a valid group snapshot opens without reading thumbnails', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    final photos = [
      for (var index = 0; index < 2; index++)
        MediaRecord(
          id: 'photo-$index',
          takenAt: 2 - index,
          modifiedAt: 10,
          width: 100,
          height: 80,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
    ];
    await store.upsertMediaPage(photos, 1);
    await store.finishScan(1);
    for (final photo in photos) {
      await store.saveSimilarityHash(
        photo,
        photo.id == 'photo-0' ? '0000000000000000' : '0000000000000001',
        algorithmVersion: similarityAlgorithmVersion,
      );
    }
    await store.replaceSimilarityGroups(
      [
        ['photo-0', 'photo-1'],
      ],
      algorithmVersion: similarityAlgorithmVersion,
      maxDistance: similarityMaxDistance,
    );
    final repository = CountingThumbnailRepository();

    final groups = await repository.findSimilarPhotos(store, (_, _) {});

    expect(groups.single.items.map((item) => item.id), ['photo-0', 'photo-1']);
    expect(repository.thumbnailRequests, 0);
  });

  test('similarity scan falls back when background grouping fails', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    const photos = [
      MediaRecord(
        id: 'photo-a',
        takenAt: 2,
        modifiedAt: 10,
        width: 100,
        height: 80,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      ),
      MediaRecord(
        id: 'photo-b',
        takenAt: 1,
        modifiedAt: 10,
        width: 100,
        height: 80,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      ),
    ];
    await store.upsertMediaPage(photos, 1);
    await store.finishScan(1);
    await store.saveSimilarityHash(
      photos[0],
      '0000000000000000',
      algorithmVersion: similarityAlgorithmVersion,
    );
    await store.saveSimilarityHash(
      photos[1],
      '0000000000000001',
      algorithmVersion: similarityAlgorithmVersion,
    );
    final repository = FailingBackgroundGroupingRepository();

    final groups = await repository.findSimilarPhotos(store, (_, _) {});

    expect(repository.backgroundGroupingAttempts, 1);
    expect(groups.single.items.map((item) => item.id), ['photo-a', 'photo-b']);
    expect(
      await store.similarityGroups(
        algorithmVersion: similarityAlgorithmVersion,
        maxDistance: similarityMaxDistance,
      ),
      [
        ['photo-a', 'photo-b'],
      ],
    );
  });

  test('deleting a pending item removes it from the pending list', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    final items = List.generate(
      38,
      (index) => MediaRecord(
        id: 'photo-$index',
        takenAt: 1000 - index,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      ),
    );
    await store.upsertMediaPage(items, 1);
    await store.finishScan(1);
    for (final item in items) {
      await store.act(Scope.all, item, ReviewAction.pending);
    }

    expect(await store.count(Scope.all, pendingOnly: true), 38);
    final removed = await store.at(Scope.all, 0, pendingOnly: true);
    await store.act(Scope.all, removed!, ReviewAction.delete);

    expect(await store.count(Scope.all, pendingOnly: true), 37);
    expect(
      (await store.at(Scope.all, 0, pendingOnly: true))?.id,
      isNot(removed.id),
    );
  });

  test('queued media is hidden from the regular media list', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    const queued = MediaRecord(
      id: 'queued',
      takenAt: 2000,
      month: '2026-10',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    );
    const remaining = MediaRecord(
      id: 'remaining',
      takenAt: 1000,
      month: '2026-10',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    );
    await store.upsertMediaPage([queued, remaining], 1);
    await store.finishScan(1);

    await store.act(Scope.all, queued, ReviewAction.delete);

    expect(await store.count(Scope.all), 1);
    expect((await store.list(Scope.all)).map((item) => item.id), ['remaining']);
    expect((await store.queue()).single['media_id'], 'queued');
  });

  test(
    'restoring a pending item returns it to all media and can be undone',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      const item = MediaRecord(
        id: 'pending',
        takenAt: 1000,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      );
      await store.upsertMediaPage([item], 1);
      await store.finishScan(1);
      await store.act(Scope.all, item, ReviewAction.pending);

      final restored = await store.act(Scope.all, item, ReviewAction.restore);
      expect(await store.count(Scope.all, pendingOnly: true), 0);
      expect(await store.count(Scope.all, unreviewedOnly: true), 1);

      await store.undo(restored!);
      expect(await store.count(Scope.all, pendingOnly: true), 1);
    },
  );

  test('year scope includes every month in that year only', () async {
    final store = await AppStore.open(path: inMemoryDatabasePath);
    addTearDown(store.close);
    final items =
        [
              ('october', 3000, '2026-10'),
              ('january', 2000, '2026-01'),
              ('previous-year', 1000, '2025-12'),
            ]
            .map(
              (item) => MediaRecord(
                id: item.$1,
                takenAt: item.$2,
                month: item.$3,
                type: 1,
                duration: 0,
                screenshot: false,
                selfie: false,
                live: false,
              ),
            )
            .toList();
    await store.upsertMediaPage(items, 1);
    await store.finishScan(1);

    expect(await store.count(Scope.year('2026')), 2);
    expect((await store.at(Scope.year('2026'), 0))?.id, 'october');
    expect((await store.at(Scope.year('2026'), 1))?.id, 'january');
  });

  test(
    'reviewing 38 items removes each decision from the active list',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      final items = List.generate(
        38,
        (index) => MediaRecord(
          id: 'review-$index',
          takenAt: 2000 - index,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
      );
      await store.upsertMediaPage(items, 1);
      await store.finishScan(1);
      final seen = <String>{};

      for (var remaining = 38; remaining > 0; remaining--) {
        final current = await store.at(Scope.all, 0, unreviewedOnly: true);
        expect(current, isNotNull);
        expect(seen.add(current!.id), isTrue);
        await store.act(Scope.all, current, ReviewAction.pending);
        expect(
          await store.count(Scope.all, unreviewedOnly: true),
          remaining - 1,
        );
      }

      expect(seen, hasLength(38));
      expect(await store.at(Scope.all, 0, unreviewedOnly: true), isNull);
      expect(await store.count(Scope.all, pendingOnly: true), 38);
    },
  );

  test(
    'photo records and similarity hashes stay aligned after a scan',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      const photo = MediaRecord(
        id: 'photo',
        takenAt: 2000,
        month: '2026-10',
        type: 1,
        duration: 0,
        screenshot: false,
        selfie: false,
        live: false,
      );
      const video = MediaRecord(
        id: 'video',
        takenAt: 1000,
        month: '2026-10',
        type: 2,
        duration: 10,
        screenshot: false,
        selfie: false,
        live: false,
      );
      await store.upsertMediaPage([photo, video], 1);
      await store.saveSimilarityHash(
        photo,
        '0000000000000000',
        algorithmVersion: similarityAlgorithmVersion,
      );
      await store.saveSimilarityHash(
        const MediaRecord(
          id: 'missing',
          takenAt: 0,
          month: '2026-10',
          type: 1,
          duration: 0,
          screenshot: false,
          selfie: false,
          live: false,
        ),
        'ffffffffffffffff',
        algorithmVersion: similarityAlgorithmVersion,
      );

      expect((await store.photoRecords()).map((item) => item.id), ['photo']);
      await store.upsertMediaPage([photo], 2);
      await store.finishScan(2);
      expect(
        await store.similarityHashes(
          algorithmVersion: similarityAlgorithmVersion,
        ),
        {'photo': '0000000000000000'},
      );
    },
  );
}
