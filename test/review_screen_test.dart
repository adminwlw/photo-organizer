import 'dart:async';
import 'dart:io';

import 'package:album_cleaner/main.dart';
import 'package:album_cleaner/media_repository.dart';
import 'package:album_cleaner/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeMediaRepository extends MediaRepository {
  int videoFileRequests = 0;
  int livePhotoFileRequests = 0;

  @override
  bool get supportsLivePhotoPlayback => true;

  @override
  Future<List<SystemAlbumSummary>> systemAlbums() async => const [];

  @override
  Future<List<SystemCategorySummary>> systemCategories() async => const [];

  @override
  Future<SimilarPhotoStatus> cachedSimilarPhotoStatus(AppStore store) async =>
      const SimilarPhotoStatus(
        hasAnalysis: false,
        groupCount: 0,
        photoCount: 0,
        needsUpdate: true,
        generatedAt: null,
      );

  @override
  Future<List<SimilarPhotoGroup>?> cachedSimilarPhotos(AppStore store) async =>
      null;

  @override
  Future<int?> cachedSimilarityGeneratedAt(AppStore store) async => null;

  @override
  Future<List<SimilarPhotoGroup>> findSimilarPhotos(
    AppStore store,
    void Function(int, int) onProgress, {
    bool Function()? shouldCancel,
  }) async => const [];

  @override
  Future<AssetEntity?> get(String id) async =>
      AssetEntity(id: id, typeInt: AssetType.image.index, width: 1, height: 1);

  @override
  Future<Uint8List?> thumbnail(String id, int width, int height) async => null;

  @override
  Future<File?> videoFile(String id) async {
    videoFileRequests++;
    return null;
  }

  @override
  Future<File?> livePhotoVideoFile(String id) async {
    livePhotoFileRequests++;
    return null;
  }
}

class StartupMediaRepository extends FakeMediaRepository {
  final scanCompleter = Completer<void>();
  int scanRequests = 0;
  int albumRequests = 0;
  int categoryRequests = 0;
  int cachedSimilarityRequests = 0;
  int fullSimilarityRequests = 0;

  @override
  Future<PermissionState> permission() async => PermissionState.authorized;

  @override
  Future<void> scan(AppStore store, void Function(int) onProgress) {
    scanRequests++;
    return scanCompleter.future;
  }

  @override
  Future<List<SystemAlbumSummary>> systemAlbums() async {
    albumRequests++;
    return const [];
  }

  @override
  Future<List<SystemCategorySummary>> systemCategories() async {
    categoryRequests++;
    return const [];
  }

  @override
  Future<SimilarPhotoStatus> cachedSimilarPhotoStatus(AppStore store) async {
    cachedSimilarityRequests++;
    return const SimilarPhotoStatus(
      hasAnalysis: false,
      groupCount: 0,
      photoCount: 0,
      needsUpdate: true,
      generatedAt: null,
    );
  }

  @override
  Future<List<SimilarPhotoGroup>> findSimilarPhotos(
    AppStore store,
    void Function(int, int) onProgress, {
    bool Function()? shouldCancel,
  }) async {
    fullSimilarityRequests++;
    return const [];
  }
}

class AlbumsMediaRepository extends FakeMediaRepository {
  @override
  Future<List<SystemAlbumSummary>> systemAlbums() async => [
    for (final name in ['Camera', 'QQ', 'Download'])
      SystemAlbumSummary(
        path: AssetPathEntity(id: name.toLowerCase(), name: name),
        count: 1,
        coverId: null,
        group: SystemAlbumGroup.album,
      ),
  ];
}

class QueuedAlbumsMediaRepository extends FakeMediaRepository {
  @override
  Future<List<SystemAlbumSummary>> systemAlbums() async => [
    SystemAlbumSummary(
      path: AssetPathEntity(id: 'camera', name: 'Camera'),
      count: 2,
      coverId: photo.id,
      group: SystemAlbumGroup.album,
    ),
  ];

  @override
  Future<List<MediaRecord>> recordsForAlbum(
    AssetPathEntity path,
    void Function(int, int) onProgress,
  ) async {
    onProgress(2, 2);
    return const [photo, livePhoto];
  }
}

class SimilarMediaRepository extends FakeMediaRepository {
  int fullSimilarityRequests = 0;

  @override
  Future<SimilarPhotoStatus> cachedSimilarPhotoStatus(AppStore store) async =>
      const SimilarPhotoStatus(
        hasAnalysis: true,
        groupCount: 1,
        photoCount: 2,
        needsUpdate: false,
        generatedAt: 1800000000000,
      );

  @override
  Future<List<SimilarPhotoGroup>?> cachedSimilarPhotos(AppStore store) async =>
      const [
        SimilarPhotoGroup([photo, nextPhoto]),
      ];

  @override
  Future<List<SimilarPhotoGroup>> findSimilarPhotos(
    AppStore store,
    void Function(int, int) onProgress, {
    bool Function()? shouldCancel,
  }) async {
    fullSimilarityRequests++;
    onProgress(2, 2);
    return const [
      SimilarPhotoGroup([photo, nextPhoto]),
    ];
  }

  @override
  Future<Map<String, int>> mediaSizes(Iterable<String> ids) async => {
    for (final id in ids) id: 2 * 1024 * 1024,
  };
}

class EmptyAnalyzedMediaRepository extends FakeMediaRepository {
  @override
  Future<SimilarPhotoStatus> cachedSimilarPhotoStatus(AppStore store) async =>
      const SimilarPhotoStatus(
        hasAnalysis: true,
        groupCount: 0,
        photoCount: 0,
        needsUpdate: false,
        generatedAt: 1800000000000,
      );

  @override
  Future<List<SimilarPhotoGroup>?> cachedSimilarPhotos(AppStore store) async =>
      const [];
}

class RefreshingSimilarMediaRepository extends SimilarMediaRepository {
  final refresh = Completer<List<SimilarPhotoGroup>>();

  @override
  Future<SimilarPhotoStatus> cachedSimilarPhotoStatus(AppStore store) async =>
      const SimilarPhotoStatus(
        hasAnalysis: true,
        groupCount: 1,
        photoCount: 2,
        needsUpdate: true,
        generatedAt: 1800000000000,
      );

  @override
  Future<List<SimilarPhotoGroup>?> cachedSimilarPhotos(AppStore store) async =>
      const [
        SimilarPhotoGroup([photo, nextPhoto]),
      ];

  @override
  Future<List<SimilarPhotoGroup>> findSimilarPhotos(
    AppStore store,
    void Function(int, int) onProgress, {
    bool Function()? shouldCancel,
  }) {
    onProgress(2, 3);
    return refresh.future;
  }
}

class CountingStorageMediaRepository extends FakeMediaRepository {
  int storageSummaryRequests = 0;

  @override
  Future<MediaStorageSummary> storageSummary(
    void Function(int, int) onProgress,
  ) async {
    storageSummaryRequests++;
    onProgress(4, 4);
    return const MediaStorageSummary(
      totalBytes: 100,
      photoBytes: 10,
      videoBytes: 40,
      screenshotBytes: 30,
      liveBytes: 20,
      unknownItems: 0,
      totalItems: 4,
    );
  }
}

class FakeAppStore extends AppStore {
  FakeAppStore(super.db, {this.queueCount = 0});

  final int queueCount;
  final ignoredGroups = <String>{};
  @override
  Future<Set<String>> ignoredSimilarGroups() async => Set.of(ignoredGroups);
  @override
  Future<void> setSimilarIgnored(String signature, bool ignored) async {
    if (ignored) {
      ignoredGroups.add(signature);
    } else {
      ignoredGroups.remove(signature);
    }
  }

  @override
  Future<void> markBatch(List<MediaRecord> items) async {
    for (final item in items) {
      await act(Scope.all, item, ReviewAction.delete);
    }
  }

  @override
  Future<Scope> latestScope() async => Scope.all;
  @override
  Future<Set<String>> favoriteIds() async => Set.of(favorites);
  final Set<String> favorites = {};

  @override
  Future<String?> anchor(Scope scope) async => null;

  @override
  Future<List<Map<String, Object?>>> queue() async =>
      List.generate(queueCount, (index) => {'media_id': 'queued-$index'});

  @override
  Future<void> saveAnchor(Scope scope, MediaRecord media) async {}

  @override
  Future<Set<String>> reviewedIds(Scope scope) async => const {};

  @override
  Future<bool> isFavorite(String id) async => favorites.contains(id);

  @override
  Future<void> setFavorite(String id, bool favorite) async {
    favorite ? favorites.add(id) : favorites.remove(id);
  }

  @override
  Future<List<(String, int)>> months() async => const [];

  @override
  Future<void> removeFromQueue(String id) async {}
}

class UndoAppStore extends FakeAppStore {
  UndoAppStore(super.db);

  int queued = 0;
  final List<String> undone = [];
  final List<ReviewAction> actions = [];
  final List<String> actedMediaIds = [];

  @override
  Future<List<Map<String, Object?>>> queue() async =>
      List.generate(queued, (index) => {'media_id': 'queued-$index'});

  @override
  Future<ActionSnapshot?> act(
    Scope scope,
    MediaRecord media,
    ReviewAction action,
  ) async {
    actions.add(action);
    actedMediaIds.add(media.id);
    if (action == ReviewAction.delete) queued++;
    return ActionSnapshot(media.id, scope.key, null, null, const [], null);
  }

  @override
  Future<void> undo(ActionSnapshot snapshot) async {
    queued--;
    undone.add(snapshot.mediaId);
  }
}

class DelayedUndoAppStore extends UndoAppStore {
  DelayedUndoAppStore(super.db);

  final undoResult = Completer<void>();
  int undoCalls = 0;

  @override
  Future<void> undo(ActionSnapshot snapshot) async {
    undoCalls++;
    await undoResult.future;
    await super.undo(snapshot);
  }
}

class DelayedActionStore extends UndoAppStore {
  DelayedActionStore(super.db);

  final actionResult = Completer<ActionSnapshot?>();

  @override
  Future<ActionSnapshot?> act(
    Scope scope,
    MediaRecord media,
    ReviewAction action,
  ) => actionResult.future;
}

class DelayedQueueActionStore extends UndoAppStore {
  DelayedQueueActionStore(super.db);

  final actionResult = Completer<ActionSnapshot?>();

  @override
  Future<ActionSnapshot?> act(
    Scope scope,
    MediaRecord media,
    ReviewAction action,
  ) => actionResult.future;

  void completeDelete(Scope scope, MediaRecord media) {
    queued++;
    actionResult.complete(
      ActionSnapshot(media.id, scope.key, null, null, const [], null),
    );
  }
}

class ScopeAppStore extends UndoAppStore {
  ScopeAppStore(super.db);

  static const items = [photo, nextPhoto];

  @override
  Future<ReviewProgress?> reviewProgress(Scope scope) async => null;

  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => items.length;

  @override
  Future<MediaRecord?> at(
    Scope scope,
    int index, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => index >= 0 && index < items.length ? items[index] : null;

  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => items;

  @override
  Future<int> positionOf(
    Scope scope,
    String mediaId, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => items.indexWhere((item) => item.id == mediaId);
}

class QueuedScopeAppStore extends ScopeAppStore {
  QueuedScopeAppStore(super.db, this.queuedIds);

  final List<String> queuedIds;

  @override
  Future<List<Map<String, Object?>>> queue() async => queuedIds
      .map((id) => <String, Object?>{'media_id': id, 'status': 'queued'})
      .toList();
}

class StartupAppStore extends ScopeAppStore {
  StartupAppStore(super.db, {this.onboarded = true});

  final bool onboarded;

  @override
  Future<String?> setting(String key) async => switch (key) {
    'onboarded' => onboarded ? '1' : null,
    'down_swipe_action' => 'undo',
    _ => null,
  };

  @override
  Future<List<(String, int)>> months() async => const [('2026-10', 2)];

  @override
  Future<void> close() async {}
}

class SixMediaAppStore extends ScopeAppStore {
  SixMediaAppStore(super.db);

  static const media = [
    photo,
    nextPhoto,
    thirdPhoto,
    fourthPhoto,
    fifthPhoto,
    sixthPhoto,
  ];

  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => media.length;

  @override
  Future<MediaRecord?> at(
    Scope scope,
    int index, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => index >= 0 && index < media.length ? media[index] : null;

  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => media;
}

class CategoryCountAppStore extends ScopeAppStore {
  CategoryCountAppStore(super.db);

  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => switch (scope.key) {
    'category:video' => 1,
    'category:screenshot' => 2,
    'category:selfie' => 0,
    'category:live' => 0,
    _ => super.count(
      scope,
      pendingOnly: pendingOnly,
      unreviewedOnly: unreviewedOnly,
    ),
  };
}

class ProgressScopeAppStore extends ScopeAppStore {
  ProgressScopeAppStore(super.db);

  @override
  Future<ReviewProgress?> reviewProgress(Scope scope) async =>
      const ReviewProgress(position: 1, total: 2, updatedAt: 1000);
}

class HomeResumeAppStore extends ProgressScopeAppStore {
  HomeResumeAppStore(super.db, {required this.anchorId});

  final String anchorId;

  @override
  Future<String?> anchor(Scope scope) async => anchorId;
}

class LongScopeAppStore extends ScopeAppStore {
  LongScopeAppStore(super.db, {required this.initialAnchor});

  final String initialAnchor;
  final items = List.generate(
    100,
    (index) => MediaRecord(
      id: 'photo-$index',
      takenAt: 100000 - index,
      month: '2026-10',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    ),
  );

  @override
  Future<String?> anchor(Scope scope) async => initialAnchor;

  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => items.length;

  @override
  Future<MediaRecord?> at(
    Scope scope,
    int index, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => index >= 0 && index < items.length ? items[index] : null;

  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => items;

  @override
  Future<int> positionOf(
    Scope scope,
    String mediaId, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => items.indexWhere((item) => item.id == mediaId);
}

class VideoScopeAppStore extends ScopeAppStore {
  VideoScopeAppStore(super.db);

  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => 1;

  @override
  Future<MediaRecord?> at(
    Scope scope,
    int index, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => index == 0 ? video : null;

  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => const [video];
}

class ReviewedVideoScopeAppStore extends ScopeAppStore {
  ReviewedVideoScopeAppStore(super.db);

  static const allItems = [photo, video, nextPhoto];
  static const unreviewedItems = [photo, nextPhoto];

  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => unreviewedOnly ? unreviewedItems.length : allItems.length;

  @override
  Future<MediaRecord?> at(
    Scope scope,
    int index, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async {
    final items = unreviewedOnly ? unreviewedItems : allItems;
    return index >= 0 && index < items.length ? items[index] : null;
  }

  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => unreviewedOnly ? unreviewedItems : allItems;

  @override
  Future<int> positionOf(
    Scope scope,
    String mediaId, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async {
    if (unreviewedOnly && mediaId == video.id) return 1;
    final items = unreviewedOnly ? unreviewedItems : allItems;
    return items.indexWhere((item) => item.id == mediaId);
  }
}

class QueueAppStore extends FakeAppStore {
  QueueAppStore(super.db, Iterable<String> ids) : ids = ids.toList();

  final List<String> ids;

  @override
  Future<List<Map<String, Object?>>> queue() async => ids
      .map((id) => <String, Object?>{'media_id': id, 'status': 'queued'})
      .toList();

  @override
  Future<void> removeFromQueue(String id) async {
    ids.remove(id);
  }

  @override
  Future<List<(String, int)>> months() async => const [];
}

class DeletingMediaRepository extends FakeMediaRepository {
  final deletedIds = <String>[];

  @override
  Future<PermissionState> permission() async => PermissionState.authorized;

  @override
  Future<void> scan(AppStore store, void Function(int) onProgress) async {}

  @override
  Future<bool> usesRecoverableTrash() async => false;

  @override
  Future<Map<String, int>> mediaSizes(Iterable<String> ids) async => {
    for (final id in ids) id: 2 * 1024 * 1024,
  };

  @override
  Future<Map<String, String>> deleteReviewedMedia(
    AppStore store,
    List<String> ids,
  ) async {
    deletedIds.addAll(ids);
    for (final id in ids) {
      await store.removeFromQueue(id);
    }
    return {for (final id in ids) id: 'confirmedRemoved'};
  }
}

class ChangingAccessMedia extends DeletingMediaRepository {
  final unavailable = <String>{};
  PermissionState access = PermissionState.authorized;
  @override
  Future<PermissionState> permission() async => access;
  @override
  Future<AssetEntity?> get(String id) async {
    if (unavailable.contains(id) || deletedIds.contains(id)) return null;
    return super.get(id);
  }
}

class PendingReviewStore extends QueueAppStore {
  PendingReviewStore(Database db) : super(db, []);
  int revision = 0;
  @override
  Future<ActionSnapshot?> act(
    Scope scope,
    MediaRecord media,
    ReviewAction action,
  ) async {
    ids.add(media.id);
    return ActionSnapshot(
      media.id,
      scope.key,
      null,
      null,
      const [],
      null,
      queuedAt: ++revision,
    );
  }

  @override
  Future<List<Map<String, Object?>>> queue() async => [
    for (final id in ids)
      {'media_id': id, 'status': 'queued', 'marked_at': revision},
  ];
  @override
  Future<void> undo(ActionSnapshot snapshot) async =>
      ids.remove(snapshot.mediaId);
}

class AlbumDetailMediaRepository extends FakeMediaRepository {
  final records = <MediaRecord>[photo, livePhoto];

  @override
  Future<List<MediaRecord>> recordsForAlbum(
    AssetPathEntity path,
    void Function(int, int) onProgress,
  ) async {
    onProgress(records.length, records.length);
    return List.of(records);
  }
}

class LongAlbumDetailMediaRepository extends FakeMediaRepository {
  final records = List.generate(
    100,
    (index) => MediaRecord(
      id: 'album-photo-$index',
      takenAt: 100000 - index,
      month: '2026-10',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    ),
  );

  @override
  Future<List<MediaRecord>> recordsForAlbum(
    AssetPathEntity path,
    void Function(int, int) onProgress,
  ) async {
    onProgress(records.length, records.length);
    return List.of(records);
  }
}

const photo = MediaRecord(
  id: 'photo',
  takenAt: 1000,
  month: '2026-10',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: false,
);

const nextPhoto = MediaRecord(
  id: 'next-photo',
  takenAt: 900,
  month: '2026-10',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: false,
);

const thirdPhoto = MediaRecord(
  id: 'third-photo',
  takenAt: 800,
  month: '2026-10',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: false,
);

const fourthPhoto = MediaRecord(
  id: 'fourth-photo',
  takenAt: 700,
  month: '2026-10',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: false,
);

const fifthPhoto = MediaRecord(
  id: 'fifth-photo',
  takenAt: 600,
  month: '2026-10',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: false,
);

const sixthPhoto = MediaRecord(
  id: 'sixth-photo',
  takenAt: 500,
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
  duration: 8,
  screenshot: false,
  selfie: false,
  live: false,
);

const livePhoto = MediaRecord(
  id: 'live-photo',
  takenAt: 1000,
  month: '2026-10',
  type: 1,
  duration: 0,
  screenshot: false,
  selfie: false,
  live: true,
);

class DecisionStore extends ScopeAppStore {
  DecisionStore(super.db);
  final pending = <MediaRecord>[photo, nextPhoto];
  final waiting = <String>[];
  @override
  Future<int> count(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => pendingOnly ? pending.length : 2;
  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => pendingOnly ? pending.toList() : ScopeAppStore.items;
  @override
  Future<MediaRecord?> at(
    Scope scope,
    int index, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async {
    final records = pendingOnly ? pending : ScopeAppStore.items;
    return index < 0 || index >= records.length ? null : records[index];
  }

  @override
  Future<void> restorePending(Iterable<String> ids) async =>
      pending.removeWhere((e) => ids.contains(e.id));
  @override
  Future<void> markBatch(List<MediaRecord> records) async {
    waiting.addAll(records.map((r) => r.id));
    pending.removeWhere((item) => waiting.contains(item.id));
  }

  @override
  Future<List<Map<String, Object?>>> queue() async => [
    for (final id in waiting) {'media_id': id, 'status': 'queued'},
  ];
  @override
  Future<ActionSnapshot?> act(
    Scope scope,
    MediaRecord item,
    ReviewAction action,
  ) async {
    if (action == ReviewAction.restore) {
      pending.removeWhere((m) => m.id == item.id);
    }
    if (action == ReviewAction.pending) {
      pending.add(item);
      return ActionSnapshot(
        item.id,
        scope.key,
        null,
        null,
        const [],
        null,
        pendingAt: 1,
      );
    }
    return super.act(scope, item, action);
  }
}

class VideoGalleryStore extends ScopeAppStore {
  VideoGalleryStore(super.db);
  final videos = List.generate(
    45,
    (i) => MediaRecord(
      id: 'v$i',
      takenAt: 10000 - i,
      month: '2026-11',
      type: 2,
      duration: 10 + i,
      screenshot: false,
      selfie: false,
      live: false,
      width: 1920,
      height: 1080,
    ),
  );
  @override
  Future<List<MediaRecord>> list(
    Scope scope, {
    bool pendingOnly = false,
    bool unreviewedOnly = false,
  }) async => videos;
}

class VideoGalleryMedia extends FakeMediaRepository {
  @override
  Future<Map<String, int>> mediaSizes(Iterable<String> ids) async => {
    for (final id in ids)
      id: (450 - 10 * int.parse(id.substring(1))) * 1024 * 1024,
  };
}

class SimilarReviewStore extends ScopeAppStore {
  SimilarReviewStore(super.db);
  final waiting = <String>{};
  @override
  Future<List<Map<String, Object?>>> queue() async => [
    for (final id in waiting) {'media_id': id, 'status': 'queued'},
  ];
  @override
  Future<ActionSnapshot?> act(
    Scope scope,
    MediaRecord item,
    ReviewAction action,
  ) async {
    if (action == ReviewAction.delete) waiting.add(item.id);
    return super.act(scope, item, action);
  }

  @override
  Future<void> removeFromQueue(String id) async {
    waiting.remove(id);
  }

  @override
  Future<void> undo(ActionSnapshot snapshot) async {
    waiting.remove(snapshot.mediaId);
    await super.undo(snapshot);
  }
}

class SeveralSimilarGroups extends SimilarMediaRepository {
  @override
  Future<List<SimilarPhotoGroup>?> cachedSimilarPhotos(AppStore store) async =>
      const [
        SimilarPhotoGroup([photo, nextPhoto, thirdPhoto]),
        SimilarPhotoGroup([fourthPhoto, fifthPhoto]),
      ];
}

void main() {
  late Database database;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    database = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
  });

  tearDownAll(() => database.close());
  testWidgets(
    'Huawei font scale keeps short month, day grid and recap usable',
    (tester) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(720, 1600);
      final app = CleanerState(ScopeAppStore(database), AlbumsMediaRepository())
        ..months = [('2026-12', 1), ('2026-10', 2)];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.15)),
            child: child!,
          ),
          home: HomeScreen(app),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('按月整理'));
      await tester.pumpAndSettle();
      expect(find.text('26年12月'), findsOneWidget);
      final date = tester.renderObject<RenderBox>(find.text('26年12月'));
      final visibleWidth =
          date.localToGlobal(date.size.topRight(Offset.zero)).dx -
          date.localToGlobal(Offset.zero).dx;
      expect(visibleWidth, inInclusiveRange(60.0, 95.01));
      await tester.tap(find.text('26年10月'));
      await tester.pumpAndSettle();
      expect(find.text('1月1日'), findsOneWidget);
      final tile = find.byKey(const ValueKey('scope-media-photo'));
      final origin = tester.getTopLeft(tile);
      await tester.tap(find.text('选择'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tile), origin);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tile), origin);
      await tester.tap(find.byTooltip('本月回顾'));
      await tester.pumpAndSettle();
      expect(find.text('本月共计'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'a consumed or superseded mark cannot be undone, a pending one can',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      await store.upsertMediaPage([photo, nextPhoto], 1);
      final first = (await store.act(Scope.all, photo, ReviewAction.delete))!;
      await store.undo(first);
      expect(await store.queue(), isEmpty);
      final second = (await store.act(Scope.all, photo, ReviewAction.delete))!;
      await expectLater(store.undo(first), throwsA(isA<ExpiredReviewAction>()));
      expect((await store.queue()).single['media_id'], photo.id);
      await store.confirmRemoval(photo.id);
      await expectLater(
        store.undo(second),
        throwsA(isA<ExpiredReviewAction>()),
      );
      expect(await store.queue(), isEmpty);
      expect((await store.at(Scope.all, 0))!.id, nextPhoto.id);
    },
  );

  test(
    'repair stale queue only with full access and a missing index row',
    () async {
      final store = await AppStore.open(path: inMemoryDatabasePath);
      addTearDown(store.close);
      final media = ChangingAccessMedia()..access = PermissionState.limited;
      media.unavailable.addAll([photo.id, nextPhoto.id]);
      await store.upsertMediaPage([photo, nextPhoto], 1);
      await store.markBatch([photo, nextPhoto]);
      await store.upsertMediaPage([nextPhoto], 2);
      await store.finishScan(2);
      await media.reconcileMissingMarks(store);
      expect(await store.queue(), hasLength(2));
      media.access = PermissionState.authorized;
      await media.reconcileMissingMarks(store);
      expect((await store.queue()).single['media_id'], nextPhoto.id);
      expect(media.deletedIds, isEmpty);
    },
  );

  testWidgets(
    'mark, undo, mark again, confirm deletion and return cannot revive stale preview',
    (tester) async {
      final store = PendingReviewStore(database);
      final media = ChangingAccessMedia();
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewScreen(
            CleanerState(store, media),
            Scope.all,
            source: const [photo, nextPhoto, thirdPhoto],
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> press(Finder target) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final mark = find.byKey(const Key('sky-mark-delete'));
      final undo = find.byKey(const Key('undo-control'));
      await press(mark);
      expect(store.ids, [photo.id]);
      await press(undo);
      expect(store.ids, isEmpty);
      expect(find.byKey(const ValueKey('review-media-photo')), findsOneWidget);
      await press(mark);
      await press(find.byTooltip('待删除队列'));
      await press(find.byKey(const ValueKey('queue-select-photo')));
      await press(find.text('删除 1 项'));
      await press(find.text('继续删除'));
      await press(find.text('知道了'));
      expect(media.deletedIds, [photo.id]);
      expect(store.ids, isEmpty);
      expect(find.byKey(const Key('queue-delete-selected')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(undo).onPressed, isNull);
      expect(
        find.byKey(const ValueKey('review-media-next-photo')),
        findsOneWidget,
      );
      await press(mark);
      expect(store.ids, [nextPhoto.id]);
      expect(media.deletedIds, [photo.id]);
    },
  );

  testWidgets(
    '14 marks with an unavailable item only select the 13 readable items',
    (tester) async {
      final store = QueueAppStore(database, List.generate(14, (i) => 'id-$i'));
      final media = ChangingAccessMedia()..unavailable.add('id-0');
      await tester.pumpWidget(
        MaterialApp(home: QueueScreen(CleanerState(store, media))),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 项暂不可读，已跳过'), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-item-id-0')), findsNothing);
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      expect(find.text('删除 13 项'), findsOneWidget);
      await tester.tap(find.text('删除 13 项'));
      await tester.pumpAndSettle();
      expect(find.text('删除 13 项？'), findsOneWidget);
      await tester.tap(find.text('返回复核'));
      await tester.pumpAndSettle();
      expect(media.deletedIds, isEmpty);
      expect(store.ids, hasLength(14));
      media.unavailable.clear();
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('queue-item-id-0')), findsOneWidget);
      expect(find.text('删除 13 项'), findsOneWidget);
    },
  );

  testWidgets('bulk marking skips favorites and does not remove originals', (
    tester,
  ) async {
    final store = ScopeAppStore(database);
    final app = CleanerState(store, FakeMediaRepository());
    await store.setFavorite(photo.id, true);
    final accepted = await app.queueBatch(Scope.all, [photo, nextPhoto]);
    expect(accepted.map((e) => e.id), [nextPhoto.id]);
    expect(store.actedMediaIds, [nextPhoto.id]);
    expect(await store.isFavorite(photo.id), isTrue);
  });
  testWidgets('queue mode switch retains selection and count', (tester) async {
    final store = QueueAppStore(database, [photo.id, nextPhoto.id]);
    await tester.pumpWidget(
      MaterialApp(
        home: QueueScreen(CleanerState(store, SimilarMediaRepository())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('queue-select-photo')));
    await tester.pumpAndSettle();
    expect(find.text('删除 1 项'), findsOneWidget);
    await tester.tap(find.byKey(const Key('queue-mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('focus-photo')), findsOneWidget);
    for (final key in ['queue-large-fullscreen', 'queue-large-toggle']) {
      final control = tester.widget<IconButton>(find.byKey(Key(key)));
      expect((control.icon as Icon).color, Colors.white);
      expect(control.style!.backgroundColor!.resolve({}), isNot(Colors.white));
    }
    expect(find.text('删除 1 项'), findsOneWidget);
    await tester.tap(find.byKey(const Key('queue-mode')));
    await tester.pumpAndSettle();
    expect(find.text('删除 1 项'), findsOneWidget);
    expect(store.ids, [photo.id, nextPhoto.id]);
  });
  testWidgets('a manual keeper replaces the suggested photo', (tester) async {
    final store = ScopeAppStore(database);
    await tester.pumpWidget(
      MaterialApp(
        home: SimilarPhotosScreen(
          CleanerState(store, SimilarMediaRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('双图对比'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('keep-next-photo')));
    await tester.pumpAndSettle();
    expect(find.text('锁定保留'), findsOneWidget);
    expect(store.actedMediaIds, isEmpty);
    expect(find.byKey(const ValueKey('similar-queue-photo')), findsNothing);
    expect(find.text('选择其余 1 张'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('similar-select-rest-photo')));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 张 · 2.0 MB'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('similar-queue-photo')));
    await tester.pumpAndSettle();
    expect(store.actedMediaIds, [photo.id]);
  });
  testWidgets('bootstrap paints branding before the database opens', (
    tester,
  ) async {
    final store = Completer<AppStore>();
    await tester.pumpWidget(
      BootstrapApp(
        openStore: () => store.future,
        createMedia: StartupMediaRepository.new,
      ),
    );

    expect(find.byKey(const Key('startup-brand')), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/brand/mark.png')),
      findsOneWidget,
    );

    store.complete(StartupAppStore(database, onboarded: false));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('onboarding-page-1')), findsOneWidget);
  });

  testWidgets('cached home paints while the startup scan continues', (
    tester,
  ) async {
    final media = StartupMediaRepository();
    final app = CleanerState(StartupAppStore(database), media);

    await tester.pumpWidget(CleanerApp(app));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('home-brand')), findsOneWidget);
    expect(find.textContaining('正在读取相册索引'), findsNothing);
    expect(app.months, const [('2026-10', 2)]);
    expect(media.scanRequests, 1);
    expect(app.scanning, isTrue);
    expect(media.fullSimilarityRequests, 0);
    expect(media.cachedSimilarityRequests, 1);
    expect(media.albumRequests, 0);

    media.scanCompleter.complete();
    await tester.pump();
    await tester.pump();
    expect(app.scanRevision, 1);
    expect(media.cachedSimilarityRequests, 2);

    await tester.tap(find.byKey(const Key('albums-tab')));
    await tester.pump();
    expect(media.albumRequests, 1);
  });

  Future<void> tapStep(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('release assets contain only the logo and tutorial image', (
    tester,
  ) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final resources = manifest.listAssets().where(
      (path) => path.startsWith('assets/'),
    );
    expect(
      resources,
      unorderedEquals(['assets/brand/mark.png', 'assets/tutorial/travel.webp']),
    );
  });

  final practice = find.byKey(const Key('tutorial-practice'));
  final continueLesson = find.byKey(const Key('onboarding-next'));
  Future<void> beginPractice(
    WidgetTester tester, {
    Future<void> Function(DownSwipeAction)? save,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          downAction: DownSwipeAction.undo,
          onSaveDownAction: save,
          onDone: () async {},
        ),
      ),
    );
    await tapStep(tester, continueLesson);
  }

  testWidgets(
    'tutorial slides both neighbors, recenters on cancellation and mirrors the filmstrip',
    (tester) async {
      await beginPractice(tester);
      Finder card(int i) => find.byKey(ValueKey('tutorial-card-$i'));
      double x(int i) => tester.getCenter(card(i)).dx;
      final center = x(2), right = x(3), left = x(1);
      final drag = await tester.startGesture(tester.getCenter(practice));
      await drag.moveBy(const Offset(-103, 0));
      await tester.pump();
      expect(x(2), lessThan(center - 65));
      expect(x(3), lessThan(right - 65));
      expect(x(3) - x(2), closeTo(right - center, .1));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(x(2), closeTo(center, .1));
      final swipe = await tester.startGesture(tester.getCenter(practice));
      await swipe.moveBy(const Offset(100, 0));
      await tester.pump();
      expect(x(1), greaterThan(left + 65));
      await swipe.up();
      await tester.pump(const Duration(milliseconds: 35));
      expect(x(1), lessThan(center));
      await tester.pumpAndSettle();
      expect(x(1), closeTo(center, .1));
      await tapStep(tester, find.byKey(const ValueKey('tutorial-thumb-4')));
      expect(x(4), closeTo(center, .1));
      await tester.drag(practice, const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(x(0), closeTo(center, .1));
    },
  );

  Finder sample(int photo, [int slot = 0]) =>
      find.byKey(ValueKey('practice-current-$slot-photo-$photo'));
  String? practiceCount(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('tutorial-count'))).data;
  Future<void> practiceSwipe(WidgetTester tester, double x, double y) async {
    await tester.drag(practice, Offset(x, y));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'tutorial marking follows the finger, locks the axis and cancels ambiguous drags',
    (tester) async {
      await beginPractice(tester);
      await tapStep(tester, continueLesson);
      final center = tester.getCenter(sample(0)).dx;
      final right = tester.getCenter(sample(1, 1)).dx;
      final drag = await tester.startGesture(tester.getCenter(practice));
      await drag.moveBy(const Offset(-105, 0));
      await tester.pump();
      final moved = center - tester.getCenter(sample(0)).dx;
      expect(moved, greaterThan(75));
      expect(right - tester.getCenter(sample(1, 1)).dx, closeTo(moved, .1));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(tester.getCenter(sample(0)).dx, closeTo(center, .1));
      await practiceSwipe(tester, -110, -110);
      await practiceSwipe(tester, -37, 0);
      expect(sample(0), findsOneWidget);
      final swipe = await tester.startGesture(tester.getCenter(practice));
      await swipe.moveBy(const Offset(-99, 0));
      await swipe.moveBy(const Offset(0, -151));
      await swipe.up();
      await tester.pumpAndSettle();
      expect(sample(1), findsOneWidget);
      await practiceSwipe(tester, 123, 0);
      expect(sample(0), findsOneWidget);
      expect(practiceCount(tester), '0');
    },
  );

  testWidgets(
    'tutorial restores the actual marked photos after browsing in both lessons',
    (tester) async {
      await beginPractice(tester);
      await tapStep(tester, continueLesson);
      await practiceSwipe(tester, -125, 0);
      expect(sample(1), findsOneWidget);
      await practiceSwipe(tester, 0, -125);
      expect(sample(5), findsOneWidget);
      await practiceSwipe(tester, 125, 0);
      expect(sample(0), findsOneWidget);
      expect(practiceCount(tester), '1');
      await practiceSwipe(tester, 0, -120);
      await tapStep(tester, continueLesson);
      expect(sample(5), findsOneWidget);
      await practiceSwipe(tester, -121, 3);
      expect(sample(4), findsOneWidget);
      expect(practiceCount(tester), '2');
      expect(find.byKey(const ValueKey('practice-undo-0')), findsOneWidget);
      await practiceSwipe(tester, 0, 122);
      expect(sample(0), findsOneWidget);
      await practiceSwipe(tester, 123, 0);
      expect(sample(9), findsOneWidget);
      expect(practiceCount(tester), '1');
      await practiceSwipe(tester, 0, 122);
      expect(sample(1), findsOneWidget);
      await practiceSwipe(tester, -123, 0);
      expect(sample(5), findsOneWidget);
      expect(practiceCount(tester), '0');
    },
  );

  testWidgets(
    'tutorial browsing leaves pending, return and no-action choices intact',
    (tester) async {
      final saved = <DownSwipeAction>[];
      await beginPractice(tester, save: (action) async => saved.add(action));
      await tapStep(tester, continueLesson);
      await tapStep(tester, continueLesson);
      Future<void> choose(DownSwipeAction action) =>
          tapStep(tester, find.byKey(ValueKey('tutorial-down-${action.name}')));
      await choose(DownSwipeAction.pending);
      await practiceSwipe(tester, -115, 4);
      expect(sample(1), findsOneWidget);
      expect(practiceCount(tester), '0');
      await practiceSwipe(tester, 1, 120);
      expect(sample(5), findsOneWidget);
      await practiceSwipe(tester, 122, 0);
      expect(sample(0), findsOneWidget);
      expect(practiceCount(tester), '1');
      await choose(DownSwipeAction.none);
      await practiceSwipe(tester, -120, 0);
      await practiceSwipe(tester, 0, 120);
      expect(sample(1), findsOneWidget);
      expect(find.textContaining('照片保持原位'), findsOneWidget);
      await choose(DownSwipeAction.returnToAlbum);
      await practiceSwipe(tester, 115, 0);
      expect(sample(9), findsOneWidget);
      await practiceSwipe(tester, 0, 120);
      expect(sample(9), findsNothing);
      expect(find.textContaining('已回到示例相册'), findsOneWidget);
      expect(saved, isEmpty);
    },
  );

  testWidgets(
    'tutorial finishes quick horizontal and vertical actions before changing lessons',
    (tester) async {
      await beginPractice(tester);
      await tapStep(tester, continueLesson);
      await tester.drag(practice, const Offset(-110, 0));
      await tester.pump(const Duration(milliseconds: 32));
      await tester.drag(practice, const Offset(0, -119));
      await tester.pump(const Duration(milliseconds: 32));
      await tapStep(tester, continueLesson);
      expect(find.byKey(const ValueKey('practice-undo-1')), findsOneWidget);
      await practiceSwipe(tester, 0, 113);
      expect(sample(1), findsOneWidget);
    },
  );

  testWidgets(
    'tutorial counts consecutive swipes during the settling animation but not a cancelled one',
    (tester) async {
      await beginPractice(tester);
      await tapStep(tester, continueLesson);
      final drag = await tester.startGesture(tester.getCenter(practice));
      await drag.moveBy(const Offset(0, -125));
      await tester.pump();
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      for (int i = 0; i < 3; i++) {
        await tester.drag(practice, const Offset(0, -110));
        await tester.pump(const Duration(milliseconds: 45));
      }
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
    },
  );

  testWidgets(
    'tutorial supports repeated marking, a full round, reset and matching consecutive undo',
    (tester) async {
      await beginPractice(tester);
      await tapStep(tester, continueLesson);
      String? count() => practiceCount(tester);
      Future<void> swipe(double dy) async {
        await tester.drag(practice, Offset(0, dy));
        await tester.pumpAndSettle();
      }

      await swipe(108);
      expect(count(), '0');
      for (int i = 1; i <= 9; i++) {
        await swipe(-125);
        expect(count(), '$i');
      }
      expect(find.text('本轮标记完成'), findsOneWidget);
      await tapStep(tester, find.text('再练一轮'));
      expect(count(), '0');
      for (int i = 0; i < 3; i++) {
        await swipe(-125);
      }
      await tapStep(tester, continueLesson);
      expect(count(), '3');
      for (int i = 2; i >= 0; i--) {
        await swipe(105);
        expect(count(), '$i');
      }
      expect(find.textContaining('已全部撤回'), findsOneWidget);
      await tapStep(tester, find.text('再试一次'));
      expect(count(), '3');
    },
  );

  testWidgets(
    'tutorial tries all down actions but persists only the explicitly saved one',
    (tester) async {
      final saved = <DownSwipeAction>[];
      await beginPractice(tester, save: (value) async => saved.add(value));
      await tapStep(tester, continueLesson);
      await tapStep(tester, continueLesson);
      for (final action in [
        DownSwipeAction.returnToAlbum,
        DownSwipeAction.none,
        DownSwipeAction.pending,
      ]) {
        await tapStep(
          tester,
          find.byKey(ValueKey('tutorial-down-${action.name}')),
        );
        await tester.drag(practice, const Offset(0, 125));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(switch (action) {
            DownSwipeAction.returnToAlbum => '已回到示例相册',
            DownSwipeAction.none => '照片保持原位',
            _ => '已加入待定',
          }),
          findsOneWidget,
        );
        expect(saved, isEmpty);
      }
      await tapStep(tester, find.byKey(const Key('tutorial-discard-setting')));
      expect(saved, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('保存设置并继续'), findsNothing);
      await tapStep(
        tester,
        find.byKey(const ValueKey('tutorial-down-pending')),
      );
      await tapStep(tester, find.text('保存设置并继续'));
      expect(saved, [DownSwipeAction.pending]);
      expect(find.text('模拟删除 2 项'), findsOneWidget);
    },
  );

  testWidgets(
    'tutorial settings shortcut returns to tips, handles reduced motion and a failed save',
    (tester) async {
      var attempts = 0;
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(1.15),
            ),
            child: OnboardingScreen(
              startInTips: true,
              downAction: DownSwipeAction.none,
              onSaveDownAction: (value) async {
                expect(value, DownSwipeAction.pending);
                if (++attempts == 1) throw StateError('storage busy');
              },
              onDone: () async => fail('no permission flow from tips'),
            ),
          ),
        ),
      );
      await tapStep(tester, find.text('下滑可以做什么'));
      await tapStep(
        tester,
        find.byKey(const ValueKey('tutorial-down-pending')),
      );
      await tester.ensureVisible(practice);
      await practiceSwipe(tester, -122, 0);
      expect(sample(1), findsOneWidget);
      expect(practiceCount(tester), '0');
      await tester.drag(practice, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(find.textContaining('已加入待定'), findsOneWidget);
      await tapStep(tester, find.text('保存设置'));
      expect(find.textContaining('设置未保存'), findsOneWidget);
      await tapStep(tester, find.text('保存设置'));
      expect(attempts, 2);
      expect(find.text('使用技巧'), findsOneWidget);
      await tester.ensureVisible(find.text('下滑可以做什么'));
      expect(find.textContaining('当前为待定'), findsOneWidget);
    },
  );

  testWidgets(
    'tutorial waits for gestures, models undo and only requests access at the end',
    (tester) async {
      var completed = 0;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingScreen(
            downAction: DownSwipeAction.undo,
            onDone: () async => completed++,
          ),
        ),
      );
      final next = find.byKey(const Key('onboarding-next'));
      final drag = find.byKey(const Key('tutorial-practice'));
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('开始练习'), findsOneWidget);
      await tapStep(tester, next);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('看演示'), findsNothing);
      expect(find.byKey(const Key('tutorial-secondary')), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      await tester.drag(drag, const Offset(-110, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('已切换照片'), findsOneWidget);
      await tester.tap(drag);
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tap(drag);
      await tester.pumpAndSettle();
      expect(find.textContaining('回到原图'), findsOneWidget);
      await tapStep(tester, next);
      await tester.drag(drag, const Offset(0, -95));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      await tapStep(tester, next);
      await tester.drag(drag, const Offset(0, 110));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);
      await tapStep(tester, next);
      await tapStep(tester, find.text('模拟删除 2 项'));
      await tapStep(tester, find.text('取消'));
      await tapStep(tester, find.text('模拟删除 2 项'));
      await tapStep(tester, find.text('确认模拟删除'));
      expect(find.textContaining('还剩 7 项'), findsOneWidget);
      await tapStep(tester, find.text('重置示例'));
      await tapStep(tester, find.text('移出待删'));
      expect(find.textContaining('已移出待删'), findsOneWidget);
      await tapStep(tester, next);
      expect(completed, 0);
      expect(find.text('继续授权'), findsOneWidget);
      await tapStep(tester, next);
      expect(completed, 1);
    },
  );

  testWidgets(
    'tips can replay with reduced motion and pending without asking for access',
    (tester) async {
      var finished = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: OnboardingScreen(
              startInTips: true,
              downAction: DownSwipeAction.pending,
              onDone: () async => finished++,
            ),
          ),
        ),
      );
      expect(find.text('使用技巧'), findsOneWidget);
      await tapStep(tester, find.text('相似照片怎么选'));
      await tapStep(tester, find.text('全选'));
      await tapStep(tester, find.text('模拟加入待删除'));
      expect(find.textContaining('已模拟将 2 张照片全部加入待删除'), findsOneWidget);
      await tapStep(tester, find.text('选择其余 1 张'));
      await tapStep(tester, find.text('保留这张').last);
      expect(find.text('模拟加入待删除'), findsNothing);
      expect(find.textContaining('已锁定第 2 张'), findsOneWidget);
      await tapStep(tester, find.text('返回使用技巧'));
      await tapStep(tester, find.text('从上次的位置继续'));
      await tapStep(tester, find.text('试试继续整理'));
      expect(find.text('已定位到第 36 项'), findsOneWidget);
      await tapStep(tester, find.text('返回使用技巧'));
      await tapStep(tester, find.textContaining('开始练习'));
      for (int i = 0; i < 2; i++) {
        expect(find.text('看演示'), findsNothing);
        await tester.ensureVisible(practice);
        await tester.drag(
          practice,
          i == 0 ? const Offset(-135, 0) : const Offset(0, -125),
        );
        await tester.pumpAndSettle();
        await tapStep(tester, find.byKey(const Key('onboarding-next')));
      }
      await tester.ensureVisible(practice);
      await tester.drag(practice, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(find.textContaining('已加入待定'), findsOneWidget);
      await tapStep(tester, find.text('完成'));
      expect(find.text('使用技巧'), findsOneWidget);
      expect(finished, 0);
    },
  );

  testWidgets(
    'iOS onboarding can defer access without making a permission request',
    (tester) async {
      var requested = 0, deferred = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: OnboardingScreen(
            downAction: DownSwipeAction.none,
            onDone: () async => requested++,
            onDefer: () async => deferred++,
          ),
        ),
      );
      await tapStep(tester, find.text('跳过'));
      expect(find.textContaining('部分照片'), findsOneWidget);
      await tapStep(tester, find.text('暂不授权'));
      expect(requested, 0);
      expect(deferred, 1);
    },
  );

  testWidgets(
    'home splits shortcuts only in pending mode and opens the global queue',
    (tester) async {
      final app = CleanerState(ScopeAppStore(database), FakeMediaRepository());
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> paint() async {
        await tester.pumpWidget(
          MaterialApp(theme: ThemeData.dark(), home: HomeScreen(app)),
        );
        await tester.pumpAndSettle();
      }

      final left = find.byKey(const Key('home-pending-shortcut')),
          right = find.byKey(const Key('home-queue-shortcut'));
      await paint();
      final height = tester.getSize(right).height;
      expect(left, findsNothing);
      app.downAction = DownSwipeAction.pending;
      await paint();
      expect(tester.getSize(left), tester.getSize(right));
      expect(tester.getSize(left).height, height);
      expect(tester.getTopLeft(left).dx, lessThan(tester.getTopLeft(right).dx));
      expect(find.text('待定 2 项', findRichText: true), findsOneWidget);
      await tester.tap(left);
      await tester.pumpAndSettle();
      expect(find.text('返回全部'), findsOneWidget);
      await tester.tap(find.byKey(const Key('media-header-back')));
      await tester.pumpAndSettle();
      app.downAction = DownSwipeAction.undo;
      await paint();
      expect(left, findsNothing);
      await tapStep(tester, find.byKey(const Key('home-tutorial')));
      expect(find.text('使用技巧'), findsOneWidget);
    },
  );

  testWidgets(
    'dark gallery text and selected time tabs have contrasting colors',
    (tester) async {
      final app = CleanerState(
        LongScopeAppStore(database, initialAnchor: 'photo-0'),
        AlbumsMediaRepository(),
      )..downAction = DownSwipeAction.pending;
      await tester.pumpWidget(
        MaterialApp(theme: ThemeData.dark(), home: ScopeScreen(app, Scope.all)),
      );
      await tester.pumpAndSettle();
      Color foreground(String key) => tester
          .widget<TextButton>(find.byKey(Key(key)))
          .style!
          .foregroundColor!
          .resolve({})!;
      expect(foreground('media-select-button'), const Color(0xffedf3ff));
      expect(foreground('pending-filter-entry'), const Color(0xff85beff));
      expect(
        tester.widget<Text>(find.textContaining('个项目')).style!.color,
        const Color(0xffadbdd4),
      );
      await tester.drag(
        find.byKey(const Key('scope-media-grid')),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      final all = find.byKey(const ValueKey('library-mode-all'));
      final bg = tester
          .widgetList<Material>(
            find.descendant(of: all, matching: find.byType(Material)),
          )
          .first
          .color!;
      final fg = tester
          .widget<Text>(find.descendant(of: all, matching: find.text('全部')))
          .style!
          .color!;
      expect(
        (fg.computeLuminance() + .05) / (bg.computeLuminance() + .05),
        greaterThan(4.5),
      );
    },
  );

  testWidgets('the active video preview starts playback automatically', (
    tester,
  ) async {
    final media = FakeMediaRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MediaView(media, video, autoplay: true)),
      ),
    );
    await tester.pump();

    expect(media.videoFileRequests, 1);
  });

  testWidgets('a preloaded neighboring video stays paused', (tester) async {
    final media = FakeMediaRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MediaView(media, video, autoplay: false)),
      ),
    );
    await tester.pump();

    expect(media.videoFileRequests, 0);
  });

  testWidgets('video controls start muted and expose a sound toggle', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaView(FakeMediaRepository(), video, autoplay: false),
        ),
      ),
    );

    expect(find.byKey(const Key('video-sound-toggle')), findsOneWidget);
    expect(find.byTooltip('开启声音'), findsOneWidget);
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
  });

  testWidgets('a hardware volume event enables sound for the active video', (
    tester,
  ) async {
    final volumeEvents = StreamController<void>.broadcast();
    addTearDown(volumeEvents.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaView(
            FakeMediaRepository(),
            video,
            autoplay: true,
            volumeButtonEvents: volumeEvents.stream,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('开启声音'), findsOneWidget);

    volumeEvents.add(null);
    await tester.pump();

    expect(find.byTooltip('关闭声音'), findsOneWidget);
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
  });

  testWidgets('a live photo requests its motion clip while held', (
    tester,
  ) async {
    final media = FakeMediaRepository();

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: MediaView(media, livePhoto))),
    );
    expect(find.byKey(const Key('live-photo-badge')), findsOneWidget);
    expect(find.text('实况'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('live-photo-hold-target')));
    await tester.pump();

    expect(media.livePhotoFileRequests, 1);
  });

  test('system category labels follow the requested language', () {
    expect(
      systemCategoryLabel(
        SystemCategoryKind.favorites,
        providerLabel: 'Favorites',
        languageCode: 'zh',
      ),
      '个人收藏',
    );
    expect(
      systemCategoryLabel(
        SystemCategoryKind.favorites,
        providerLabel: 'Favorites',
        languageCode: 'en',
      ),
      'Favorites',
    );
  });

  testWidgets('review shows only a shadowed media surface above controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.videos,
          source: const [video],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const Key('media-edge-blur')), findsNothing);
    final surface = tester.widget<DecoratedBox>(
      find.byKey(const Key('media-surface-shadow')),
    );
    final shadows = (surface.decoration as BoxDecoration).boxShadow!;
    expect(shadows, isNotEmpty);
    expect(shadows.single.color, const Color(0x3D000000));
    final progressPosition = tester.widget<Positioned>(
      find.byKey(const Key('video-progress')),
    );
    expect(progressPosition.left, 30);
    expect(progressPosition.right, 30);
    expect(progressPosition.bottom, 183);
    expect(
      tester.getBottomLeft(find.byKey(const Key('video-progress'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('review-filmstrip'))).dy),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('review leaves the full-width top area clear over the media', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.all,
          source: const [photo],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const Key('page-top-gradient')), findsNothing);
  });

  testWidgets('video controls use a scrubber thumb and bottom play button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.videos,
          source: const [video],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final progress = find.byKey(const Key('video-progress'));
    expect(
      find.descendant(
        of: progress,
        matching: find.byKey(const Key('video-play-pause')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: progress, matching: find.byType(Slider)),
      findsOneWidget,
    );
  });

  testWidgets('scrubbing the video does not browse to the next media', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.videos,
          source: const [video, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.drag(
      find.byKey(const Key('video-progress')),
      const Offset(-180, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('video')), findsOneWidget);
    expect(find.byKey(const ValueKey('next-photo')), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('media details opens from the middle bottom action', (
    tester,
  ) async {
    const detailedPhoto = MediaRecord(
      id: 'detailed-photo',
      takenAt: 1800000000000,
      width: 4032,
      height: 3024,
      month: '2027-01',
      type: 1,
      duration: 0,
      screenshot: false,
      selfie: false,
      live: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.all,
          source: const [detailedPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const Key('media-details-control')));
    await tester.pumpAndSettle();

    expect(find.text('照片详情'), findsOneWidget);
    expect(find.text('4032 × 3024'), findsOneWidget);
  });

  testWidgets('the filmstrip makes the current item distinctly wider', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selected = tester.getSize(
      find.byKey(const ValueKey('review-filmstrip-tile-photo')),
    );
    final inactive = tester.getSize(
      find.byKey(const ValueKey('review-filmstrip-tile-next-photo')),
    );
    expect(selected.width - inactive.width, greaterThanOrEqualTo(14));
  });

  testWidgets('the review queue count stays fully inside the viewport', (
    tester,
  ) async {
    final store = FakeAppStore(database, queueCount: 123);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final badge = find.byKey(const Key('queue-count-badge'));
    expect(badge, findsOneWidget);
    expect(tester.getSize(badge).width, greaterThan(22));
    final trash = find.descendant(
      of: find.byKey(const Key('review-delete-inbox')),
      matching: find.byIcon(Icons.delete_outline_rounded),
    );
    expect(
      tester.getBottomLeft(badge).dy,
      lessThanOrEqualTo(tester.getTopLeft(trash).dy),
    );
    expect(tester.getTopLeft(badge).dy, greaterThanOrEqualTo(0));
    expect(tester.getTopLeft(badge).dx, greaterThanOrEqualTo(0));
    expect(
      tester.getTopRight(badge).dx,
      lessThanOrEqualTo(
        tester.view.physicalSize.width / tester.view.devicePixelRatio,
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the next item follows the gesture in from the screen edge', (
    tester,
  ) async {
    final store = FakeAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final currentMedia = find.byKey(const ValueKey('photo'));
    final gesture = await tester.startGesture(tester.getCenter(currentMedia));
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();

    final translation = tester.widget<Transform>(
      find.byKey(const Key('incoming-media-translation')),
    );
    expect(translation.transform.storage[12], greaterThan(0));
    expect(
      translation.transform.storage[12],
      lessThan(tester.view.physicalSize.width / tester.view.devicePixelRatio),
    );
    final currentTransforms = tester.widgetList<Transform>(
      find.ancestor(of: currentMedia, matching: find.byType(Transform)),
    );
    expect(
      currentTransforms.every(
        (transform) =>
            transform.transform.storage[1].abs() < 0.000001 &&
            transform.transform.storage[4].abs() < 0.000001,
      ),
      isTrue,
    );

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a short fast horizontal flick advances to the next item', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.fling(
      find.byKey(const Key('review-gesture')),
      const Offset(-48, 0),
      1400,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);
  });

  testWidgets('edge swipes show one centered notice without queuing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(FakeAppStore(database), FakeMediaRepository()),
          Scope.all,
          source: const [photo],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (var attempt = 0; attempt < 2; attempt++) {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('review-gesture'))),
      );
      await gesture.moveBy(const Offset(100, 0));
      await tester.pump();
      expect(
        tester
            .widget<Transform>(find.byKey(const Key('media-drag-translation')))
            .transform
            .storage[12],
        greaterThan(0),
      );
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pump();
      expect(find.text('已经是第一张'), findsOneWidget);
    }

    final notice = find.byKey(const Key('edge-notice'));
    expect(notice, findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    final noticeDecoration =
        tester.widget<DecoratedBox>(notice).decoration as BoxDecoration;
    expect(noticeDecoration.color, const Color(0xE6FFFFFF));
    expect(noticeDecoration.border, isNull);
    expect(tester.widget<Text>(find.text('已经是第一张')).style?.color, Colors.black);
    expect(
      tester.widget<Text>(find.text('已经是第一张')).style?.decoration,
      TextDecoration.none,
    );
    expect(
      find.ancestor(of: notice, matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
    expect(
      tester.getCenter(notice).dy,
      closeTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio / 2,
        2,
      ),
    );

    final lastGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('review-gesture'))),
    );
    await lastGesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    await lastGesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump();
    expect(find.byKey(const Key('edge-notice')), findsOneWidget);
    expect(find.text('已经是第一张'), findsNothing);
    expect(find.text('已经是最后一张'), findsOneWidget);
  });

  testWidgets('an upward swipe keeps the previous scale-only delete feedback', (
    tester,
  ) async {
    final store = FakeAppStore(database, queueCount: 7);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();

    final control = tester.widget<Transform>(
      find.byKey(const Key('delete-control-scale')),
    );
    expect(control.transform.storage[0], greaterThan(1));
    expect(find.byKey(const Key('delete-perspective')), findsNothing);
    expect(find.text('已加入待删除'), findsNothing);

    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a swipe locks to one axis for the whole gesture', (
    tester,
  ) async {
    final store = FakeAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    var gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(-60, -35));
    await tester.pump();
    var translation = tester.widget<Transform>(
      find.byKey(const Key('media-drag-translation')),
    );
    expect(translation.transform.storage[12], lessThan(0));
    expect(translation.transform.storage[13], 0);
    await gesture.up();
    await tester.pumpAndSettle();

    gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(35, -60));
    await tester.pump();
    translation = tester.widget<Transform>(
      find.byKey(const Key('media-drag-translation')),
    );
    expect(translation.transform.storage[12], 0);
    expect(translation.transform.storage[13], lessThan(0));
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('deleting shrinks the media toward the top-right control', (
    tester,
  ) async {
    final store = UndoAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(25, -100));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));

    final scale = tester.widget<Transform>(
      find.byKey(const Key('action-media-scale')),
    );
    final translation = tester.widget<Transform>(
      find.byKey(const Key('media-drag-translation')),
    );
    expect(scale.transform.storage[0], lessThan(1));
    expect(translation.transform.storage[12], greaterThan(0));
    expect(translation.transform.storage[13], lessThan(0));

    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an acted item leaves a source-backed review list', (
    tester,
  ) async {
    final store = UndoAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('photo')), findsNothing);
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('undo can restore multiple actions in reverse order', (
    tester,
  ) async {
    final store = UndoAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (final id in ['photo', 'next-photo']) {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey(id))),
      );
      await gesture.moveBy(const Offset(0, -100));
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(store.queued, 2);
    await tester.tap(find.byKey(const Key('undo-control')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);

    await tester.tap(find.byKey(const Key('undo-control')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo')), findsOneWidget);
    expect(store.undone, ['next-photo', 'photo']);
    expect(store.queued, 0);
    final undoButton = tester.widget<IconButton>(
      find.byKey(const Key('undo-control')),
    );
    expect(undoButton.onPressed, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an action finishes without an extra post-animation pause', (
    tester,
  ) async {
    final store = UndoAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pump();

    final undoButton = tester.widget<IconButton>(
      find.byKey(const Key('undo-control')),
    );
    expect(undoButton.onPressed, isNotNull);
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an action animation starts before persistence finishes', (
    tester,
  ) async {
    final store = DelayedActionStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final translation = tester.widget<Transform>(
      find.byKey(const Key('media-drag-translation')),
    );
    expect(translation.transform.storage[13], lessThan(-100));

    store.actionResult.complete(null);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a gradual vertical action always advances to the next item', (
    tester,
  ) async {
    final store = UndoAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          initialIndex: 1,
          source: const [photo, nextPhoto, thirdPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('next-photo'))),
    );
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -100));
    await tester.pump();
    final dragged = tester.widget<Transform>(
      find.byKey(const Key('media-drag-translation')),
    );
    expect(dragged.transform.storage[13], lessThanOrEqualTo(-100));
    await gesture.up();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(store.actions, [ReviewAction.delete]);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('third-photo')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('favorite toggles and stays in the local store', (tester) async {
    final store = FakeAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const Key('favorite-control')));
    await tester.pump();
    expect(store.favorites, contains('photo'));
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the main review defaults a downward swipe to undo', (
    tester,
  ) async {
    final store = UndoAppStore(database);
    final app = CleanerState(store, FakeMediaRepository());
    expect(app.downAction, DownSwipeAction.undo);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(app, Scope.all, source: const [photo, nextPhoto]),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    var gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, 136));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.text('暂无可撤回的操作'), findsOneWidget);

    gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);
    expect(store.queued, 1);

    gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('next-photo'))),
    );
    await gesture.moveBy(const Offset(0, 48));
    await tester.pump();

    final currentTranslation = tester.widget<Transform>(
      find.byKey(const Key('media-drag-translation')),
    );
    expect(currentTranslation.transform.storage[13], 0);
    final returning = tester.widget<Transform>(
      find.byKey(const Key('undo-return-translation')),
    );
    expect(returning.transform.storage[12], greaterThan(0));
    expect(returning.transform.storage[13], lessThan(0));
    final returnScale = tester.widget<Transform>(
      find.byKey(const Key('undo-return-scale')),
    );
    expect(returnScale.transform.storage[0], closeTo(0.438, 0.01));
    final returnOpacity = tester.widget<Opacity>(
      find.byKey(const Key('undo-return-opacity')),
    );
    expect(
      returnOpacity.opacity,
      closeTo(Curves.easeOut.transform(48 / 128), 0.001),
    );
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);

    await gesture.moveBy(const Offset(0, 52));
    await tester.pump();
    expect(find.text('松开撤回上一张'), findsNothing);
    await gesture.moveBy(const Offset(0, 28));
    await tester.pump();
    expect(find.text('松开撤回上一张'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('photo')), findsOneWidget);
    expect(store.undone, ['photo']);
    expect(store.queued, 0);
    expect(find.text('已撤回 1 张'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('one downward gesture consumes only one undo entry', (
    tester,
  ) async {
    final store = UndoAppStore(database);
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto, thirdPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (final id in ['photo', 'next-photo']) {
      final deleteGesture = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey(id))),
      );
      await deleteGesture.moveBy(const Offset(0, -100));
      await deleteGesture.up();
      await tester.pumpAndSettle();
    }
    expect(store.queued, 2);

    final undoGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('third-photo'))),
    );
    await undoGesture.moveBy(const Offset(0, 136));
    await undoGesture.up();
    await tester.pumpAndSettle();

    expect(store.undone, ['next-photo']);
    expect(store.queued, 1);
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);
  });

  testWidgets('a pending undo ignores a second downward gesture', (
    tester,
  ) async {
    final store = DelayedUndoAppStore(database);
    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final deleteGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await deleteGesture.moveBy(const Offset(0, -100));
    await deleteGesture.up();
    await tester.pumpAndSettle();

    var undoGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('next-photo'))),
    );
    await undoGesture.moveBy(const Offset(0, 136));
    await undoGesture.up();
    await tester.pump(const Duration(milliseconds: 240));
    expect(store.undoCalls, 1);

    undoGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('review-gesture'))),
    );
    await undoGesture.moveBy(const Offset(0, 136));
    await undoGesture.up();
    await tester.pump();
    expect(store.undoCalls, 1);

    store.undoResult.complete();
    await tester.pumpAndSettle();
    expect(store.undone, ['photo']);
  });

  testWidgets('settings no longer offers a downward skip action', (
    tester,
  ) async {
    final app = CleanerState(FakeAppStore(database), FakeMediaRepository());

    await tester.pumpWidget(MaterialApp(home: SettingsScreen(app)));

    for (final action in [
      DownSwipeAction.undo,
      DownSwipeAction.none,
      DownSwipeAction.pending,
      DownSwipeAction.returnToAlbum,
    ]) {
      expect(
        find.byKey(ValueKey('down-action-${action.name}')),
        findsOneWidget,
      );
    }
    expect(find.text('撤回上一步'), findsOneWidget);
    expect(find.text('跳过'), findsNothing);
  });

  testWidgets('continue review returns down to the all-media grid', (
    tester,
  ) async {
    final store = ScopeAppStore(database);
    final app = CleanerState(store, FakeMediaRepository())
      ..downAction = DownSwipeAction.returnToAlbum;

    await tester.pumpWidget(
      MaterialApp(home: ScopeScreen(app, Scope.all, startReview: true)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReviewScreen), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReviewScreen), findsNothing);
    expect(find.byType(ScopeScreen), findsOneWidget);
    expect(find.text('全部照片与视频'), findsOneWidget);
    expect(store.actions, isEmpty);
  });

  testWidgets('returning from review locates the current item in the grid', (
    tester,
  ) async {
    final store = LongScopeAppStore(database, initialAnchor: 'photo-80');
    final app = CleanerState(store, FakeMediaRepository())
      ..downAction = DownSwipeAction.returnToAlbum;

    await tester.pumpWidget(
      MaterialApp(home: ScopeScreen(app, Scope.all, startReview: true)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('photo-80')), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo-80'))),
    );
    await gesture.moveBy(const Offset(0, 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReviewScreen), findsNothing);
    expect(find.byKey(const Key('focused-scope-item-80')), findsOneWidget);
    final gridRect = tester.getRect(find.byKey(const Key('scope-media-grid')));
    final focusedRect = tester.getRect(
      find.byKey(const ValueKey('scope-media-photo-80')),
    );
    expect((focusedRect.center.dy - gridRect.center.dy).abs(), lessThan(3));
  });

  testWidgets('acting on the last item selects the previous remaining item', (
    tester,
  ) async {
    final store = UndoAppStore(database);

    await tester.pumpWidget(
      MaterialApp(
        home: ReviewScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
          initialIndex: 1,
          source: const [photo, nextPhoto],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    var gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('next-photo'))),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('next-photo')), findsNothing);
    expect(find.byKey(const ValueKey('photo')), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('本范围已整理完成'), findsNothing);
  });

  testWidgets('completed review offers the delete queue before returning', (
    tester,
  ) async {
    final store = UndoAppStore(database);
    final app = CleanerState(store, FakeMediaRepository());

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              key: const Key('open-review'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ReviewScreen(app, Scope.all, source: const [photo]),
                ),
              ),
              child: const Text('打开整理'),
            ),
          ),
        ),
      ),
    );

    Future<void> completeReview() async {
      await tester.tap(find.byKey(const Key('open-review')));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('photo'))),
      );
      await gesture.moveBy(const Offset(0, -100));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('本范围已整理完成'), findsOneWidget);
    }

    await completeReview();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('别忘了删除照片'), findsOneWidget);
    await tester.tap(find.text('稍后再说'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-review')), findsOneWidget);

    await completeReview();
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('别忘了删除照片'), findsOneWidget);
    expect(find.textContaining('待删除队列中还有 2 项'), findsOneWidget);

    await tester.tap(find.text('进入待删除队列删除'));
    await tester.pumpAndSettle();
    expect(find.text('待删除队列'), findsOneWidget);
    expect(find.text('本范围已整理完成'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-review')), findsOneWidget);
  });

  testWidgets('system back during the final action still offers the queue', (
    tester,
  ) async {
    final store = DelayedQueueActionStore(database);
    final app = CleanerState(store, FakeMediaRepository());

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              key: const Key('open-review'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ReviewScreen(app, Scope.all, source: const [photo]),
                ),
              ),
              child: const Text('打开整理'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-review')));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('photo'))),
    );
    await gesture.moveBy(const Offset(0, -100));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(ReviewScreen), findsOneWidget);

    store.completeDelete(Scope.all, photo);
    await tester.pumpAndSettle();
    expect(find.text('别忘了删除照片'), findsOneWidget);
  });

  testWidgets('home follows the supplied album-thumbnail reference layout', (
    tester,
  ) async {
    final app = CleanerState(
      ReviewedVideoScopeAppStore(database),
      AlbumsMediaRepository(),
    );

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-brand')), findsOneWidget);
    expect(find.byKey(const Key('home-large-title')), findsNothing);
    expect(find.byKey(const Key('home-brand-logo')), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/brand/mark.png')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('home-settings')), findsNothing);
    expect(find.byKey(const Key('home-tutorial')), findsOneWidget);
    expect(find.text('留影有序'), findsOneWidget);
    expect(find.text('按月整理'), findsOneWidget);
    expect(find.byKey(const Key('home-hero-landscape')), findsNothing);
    expect(
      find.byKey(const ValueKey('home-resume-cover-photo')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('home-hero-photo-0')), findsNothing);
    expect(find.byKey(const ValueKey('category-all')), findsOneWidget);
    final allMediaSize = tester.getSize(
      find.byKey(const ValueKey('category-all')),
    );
    expect(allMediaSize.width, greaterThan(allMediaSize.height * 1.7));
    expect(allMediaSize.height, lessThan(160));
    expect(tester.getSize(find.byKey(const Key('review-hero'))).height, 106);
    expect(find.byKey(const Key('all-media-strip')), findsOneWidget);
    expect(find.text('整理进度'), findsNothing);
    expect(find.text('待删除队列'), findsNothing);
    expect(find.byKey(const Key('home-queue-shortcut')), findsOneWidget);
    expect(find.text('待删除 0 项', findRichText: true), findsOneWidget);
    expect(find.byKey(const ValueKey('all-media-cover-photo')), findsOneWidget);
    expect(find.byKey(const ValueKey('all-media-cover-video')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('all-media-cover-next-photo')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('all-media-cover-video-marker-video')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('all-media-strip')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('home-all-media-card'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('section-分类整理'))).dy,
      ),
    );
    expect(find.text('全部照片与视频'), findsOneWidget);
    final homeHeaderTop = tester
        .getTopLeft(find.byKey(const Key('home-root-header')))
        .dy;

    await tester.scrollUntilVisible(
      find.byKey(const Key('category-grid')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('category-grid')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('category-category:video')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('category-category:screenshot')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('category-category:selfie')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('category-category:live')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('category-similar')), findsOneWidget);
    final videoRect = tester.getRect(
      find.byKey(const ValueKey('category-category:video')),
    );
    final screenshotRect = tester.getRect(
      find.byKey(const ValueKey('category-category:screenshot')),
    );
    final selfieRect = tester.getRect(
      find.byKey(const ValueKey('category-category:selfie')),
    );
    final liveRect = tester.getRect(
      find.byKey(const ValueKey('category-category:live')),
    );
    final similarRect = tester.getRect(
      find.byKey(const ValueKey('category-similar')),
    );
    expect(screenshotRect.top, videoRect.top);
    expect(screenshotRect.left, lessThan(videoRect.left));
    expect(selfieRect.top, greaterThanOrEqualTo(videoRect.top));
    expect(liveRect.top, selfieRect.top);
    expect(similarRect.bottom, lessThan(screenshotRect.top));
    expect(selfieRect.width, moreOrLessEquals(videoRect.width, epsilon: 0.1));
    expect(
      screenshotRect.width,
      moreOrLessEquals(videoRect.width, epsilon: 0.1),
    );
    expect(liveRect.width, moreOrLessEquals(selfieRect.width, epsilon: 0.1));
    expect(similarRect.width, greaterThan(selfieRect.width));

    await tester.tap(find.byKey(const Key('albums-tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('album-all-media-hero')), findsOneWidget);
    expect(find.byKey(const Key('system-album-grid')), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('QQ'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.byKey(const ValueKey('section-待删除')), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('albums-large-title'))).dy,
      closeTo(homeHeaderTop, 22),
    );

    await tester.tap(find.byKey(const Key('profile-tab')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.getTopLeft(find.byKey(const Key('profile-large-title'))).dy,
      closeTo(homeHeaderTop, 1),
    );
  });

  testWidgets('all media shows a compact horizontal strip of four previews', (
    tester,
  ) async {
    final app = CleanerState(SixMediaAppStore(database), FakeMediaRepository());

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();

    for (final item in SixMediaAppStore.media.take(4)) {
      expect(
        find.byKey(ValueKey('all-media-cover-${item.id}')),
        findsOneWidget,
      );
    }
    for (final item in SixMediaAppStore.media.skip(4)) {
      expect(find.byKey(ValueKey('all-media-cover-${item.id}')), findsNothing);
    }
    final main = tester.getRect(
      find.byKey(const ValueKey('all-media-cover-cell-0')),
    );
    final sideTop = tester.getRect(
      find.byKey(const ValueKey('all-media-cover-cell-1')),
    );
    final sideBottom = tester.getRect(
      find.byKey(const ValueKey('all-media-cover-cell-2')),
    );
    expect(main.top, moreOrLessEquals(sideTop.top, epsilon: 0.1));
    expect(main.bottom, moreOrLessEquals(sideBottom.bottom, epsilon: 0.1));
    expect(sideTop.left, greaterThan(main.right));
    expect(sideBottom.left, greaterThan(sideTop.right));
    expect(sideBottom.top, main.top);
    expect(sideBottom.height, main.height);
    await tester.tap(find.byKey(const Key('all-media-strip')));
    await tester.pumpAndSettle();
    expect(find.byType(ScopeScreen), findsOneWidget);
  });

  testWidgets('storage summary is reused and largest media types lead', (
    tester,
  ) async {
    final media = CountingStorageMediaRepository();
    final app = CleanerState(ScopeAppStore(database), media);

    Future<void> openMy() async {
      await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile-tab')));
      await tester.pumpAndSettle();
    }

    await openMy();
    expect(media.storageSummaryRequests, 1);
    expect(
      tester.getTopLeft(find.text('视频')).dy,
      lessThan(tester.getTopLeft(find.text('实况')).dy),
    );
    expect(
      tester.getTopLeft(find.text('截图')).dy,
      lessThan(tester.getTopLeft(find.text('照片')).dy),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await openMy();
    expect(media.storageSummaryRequests, 1);
  });

  testWidgets(
    'my shows a pending queue only when downward pending is enabled',
    (tester) async {
      final app = CleanerState(
        ScopeAppStore(database),
        CountingStorageMediaRepository(),
      );
      await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile-tab')));
      await tester.pumpAndSettle();
      expect(find.text('待定队列'), findsNothing);

      app.downAction = DownSwipeAction.pending;
      await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile-tab')));
      await tester.pumpAndSettle();
      expect(find.text('待定队列'), findsOneWidget);
    },
  );

  testWidgets('home hides empty Android categories and shows similar status', (
    tester,
  ) async {
    final app = CleanerState(
      CategoryCountAppStore(database),
      SimilarMediaRepository(),
    );

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('category-grid')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );

    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('category-category:video')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('category-category:screenshot')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('category-category:selfie')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('category-category:live')), findsNothing);
    final similar = find.byKey(const ValueKey('category-similar'));
    expect(
      find.descendant(of: similar, matching: find.text('1 组 · 2 张')),
      findsOneWidget,
    );
  });

  testWidgets('home prompts for the first similarity analysis', (tester) async {
    final app = CleanerState(ScopeAppStore(database), FakeMediaRepository());

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('category-similar')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    final similar = find.byKey(const ValueKey('category-similar'));
    expect(
      find.descendant(of: similar, matching: find.text('点击分析')),
      findsOneWidget,
    );
  });

  testWidgets('home distinguishes an analyzed empty similarity result', (
    tester,
  ) async {
    final app = CleanerState(
      ScopeAppStore(database),
      EmptyAnalyzedMediaRepository(),
    );

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('category-similar')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();

    final similar = find.byKey(const ValueKey('category-similar'));
    expect(
      find.descendant(of: similar, matching: find.text('未发现')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: similar, matching: find.text('点击分析')),
      findsNothing,
    );
  });

  testWidgets('photo grids adapt from three to eight columns', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    Future<int> columnsAt(double logicalWidth) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(logicalWidth, 900);
      final app = CleanerState(ScopeAppStore(database), FakeMediaRepository());
      await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
      await tester.pumpAndSettle();
      final grid = tester.widget<GridView>(
        find.byKey(const Key('scope-media-grid')),
      );
      return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;
    }

    expect(await columnsAt(320), 3);
    expect(await columnsAt(390), 4);
    expect(await columnsAt(600), 6);
    expect(await columnsAt(800), 8);
  });

  testWidgets('album grids keep two columns on phones and scale to four', (
    tester,
  ) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    Future<int> columnsAt(double logicalWidth) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(logicalWidth, 900);
      final app = CleanerState(
        ScopeAppStore(database),
        AlbumsMediaRepository(),
      );
      await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('albums-tab')));
      await tester.pumpAndSettle();
      final grid = tester.widget<GridView>(
        find.byKey(const Key('system-album-grid')),
      );
      return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;
    }

    expect(await columnsAt(390), 2);
    expect(await columnsAt(600), 3);
    expect(await columnsAt(840), 4);
  });

  testWidgets('album cards do not overflow at 360 logical pixels', (
    tester,
  ) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    final app = CleanerState(ScopeAppStore(database), AlbumsMediaRepository());

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('albums-tab')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('all media multi-select adds items to the delete queue', (
    tester,
  ) async {
    final store = ScopeAppStore(database);
    await tester.pumpWidget(
      MaterialApp(
        home: ScopeScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('media-gradient-app-bar')), findsOneWidget);
    expect(find.byKey(const Key('media-header-gradient')), findsOneWidget);
    expect(find.byKey(const Key('media-browse-button')), findsOneWidget);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).extendBodyBehindAppBar,
      isTrue,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('media-browse-button')),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byKey(const Key('media-select-button')),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<AppBar>(find.byKey(const Key('media-gradient-app-bar')))
          .backgroundColor,
      Colors.transparent,
    );
    expect(find.text('2 个项目'), findsOneWidget);

    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('scope-select-photo')));
    await tester.tap(find.byKey(const ValueKey('scope-select-next-photo')));
    await tester.pump();
    expect(find.text('已选择 2 项'), findsOneWidget);
    expect(find.text('加入待删除 2 项'), findsOneWidget);

    await tester.tap(find.byKey(const Key('batch-queue-button')));
    await tester.pumpAndSettle();
    expect(find.text('已将 2 项加入待删除队列，可在队列中复核。'), findsOneWidget);
    expect(store.actions, [ReviewAction.delete, ReviewAction.delete]);
  });

  testWidgets('all media drag selects and deselects a range', (tester) async {
    final app = CleanerState(ScopeAppStore(database), FakeMediaRepository());
    await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<GridView>(find.byKey(const Key('scope-media-grid')))
          .physics,
      isNot(isA<NeverScrollableScrollPhysics>()),
    );

    final first = find.byKey(const ValueKey('scope-select-photo'));
    final second = find.byKey(const ValueKey('scope-media-next-photo'));
    var gesture = await tester.startGesture(tester.getCenter(first));
    await tester.pump();
    expect(
      tester
          .widget<GridView>(find.byKey(const Key('scope-media-grid')))
          .physics,
      isA<NeverScrollableScrollPhysics>(),
    );
    await gesture.moveTo(tester.getCenter(second));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(
      tester
          .widget<GridView>(find.byKey(const Key('scope-media-grid')))
          .physics,
      isNot(isA<NeverScrollableScrollPhysics>()),
    );
    expect(find.text('已选择 2 项'), findsOneWidget);

    gesture = await tester.startGesture(tester.getCenter(first));
    await gesture.moveTo(tester.getCenter(second));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(find.text('已选择 0 项'), findsOneWidget);
  });

  testWidgets('all media selection mode lets ordinary drags scroll', (
    tester,
  ) async {
    final app = CleanerState(
      LongScopeAppStore(database, initialAnchor: 'photo-0'),
      FakeMediaRepository(),
    );
    await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(
      find.byKey(const Key('scope-media-grid')),
    );
    expect(grid.physics, isNot(isA<NeverScrollableScrollPhysics>()));
    final before = grid.controller!.offset;
    final first = find.byKey(const ValueKey('scope-media-photo-0'));
    final start = tester.getRect(first).bottomLeft + const Offset(20, -20);
    await tester.dragFrom(start, const Offset(0, -240));
    await tester.pumpAndSettle();

    expect(grid.controller!.offset, greaterThan(before));
    expect(find.text('已选择 0 项'), findsOneWidget);
  });

  testWidgets('all media drag selection auto-scrolls at the grid edge', (
    tester,
  ) async {
    final store = LongScopeAppStore(database, initialAnchor: 'photo-0');
    await tester.pumpWidget(
      MaterialApp(
        home: ScopeScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.all,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pumpAndSettle();

    final gridFinder = find.byKey(const Key('scope-media-grid'));
    final grid = tester.widget<GridView>(gridFinder);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('scope-select-photo-0'))),
    );
    await gesture.moveTo(
      Offset(
        tester.getCenter(gridFinder).dx,
        tester.getBottomLeft(gridFinder).dy - 8,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(grid.controller!.offset, greaterThan(0));
    await gesture.up();
    await tester.pump();
  });

  testWidgets('canceling category selection keeps the grid position', (
    tester,
  ) async {
    final store = LongScopeAppStore(database, initialAnchor: 'photo-0');
    await tester.pumpWidget(
      MaterialApp(
        home: ScopeScreen(
          CleanerState(store, FakeMediaRepository()),
          Scope.screenshots,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pumpAndSettle();

    final grid = tester.widget<GridView>(
      find.byKey(const Key('scope-media-grid')),
    );
    grid.controller!.jumpTo(grid.controller!.position.maxScrollExtent);
    await tester.pump();
    final offsetBeforeCancel = grid.controller!.offset;

    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pumpAndSettle();

    expect(grid.controller!.offset, closeTo(offsetBeforeCancel, 0.1));
  });

  testWidgets('album detail shows live badge and queues selected items', (
    tester,
  ) async {
    final media = AlbumDetailMediaRepository();
    final store = UndoAppStore(database);
    final album = SystemAlbumSummary(
      path: AssetPathEntity(id: 'camera', name: '由我拍摄'),
      count: 2,
      coverId: 'photo',
      group: SystemAlbumGroup.album,
    );
    await tester.pumpWidget(
      MaterialApp(home: SystemAlbumScreen(CleanerState(store, media), album)),
    );
    await tester.pumpAndSettle();

    expect(find.text('由我拍摄'), findsOneWidget);
    expect(find.text('2 个项目'), findsOneWidget);
    expect(find.byKey(const Key('album-start-review')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('live-photo-marker-live-photo')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('album-select-photo')));
    await tester.tap(find.byKey(const ValueKey('album-select-live-photo')));
    await tester.pump();
    expect(find.text('已选择 2 项'), findsOneWidget);

    await tester.tap(find.byKey(const Key('batch-queue-button')));
    await tester.pumpAndSettle();

    expect(find.text('已将 2 项加入待删除队列，可在队列中复核。'), findsOneWidget);
    expect(store.actions, [ReviewAction.delete, ReviewAction.delete]);
    expect(find.text('0 个项目'), findsOneWidget);
  });

  testWidgets('album detail drag selects and deselects a range', (
    tester,
  ) async {
    final media = AlbumDetailMediaRepository();
    final album = SystemAlbumSummary(
      path: AssetPathEntity(id: 'camera', name: '由我拍摄'),
      count: 2,
      coverId: 'photo',
      group: SystemAlbumGroup.album,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SystemAlbumScreen(
          CleanerState(UndoAppStore(database), media),
          album,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pump();

    final first = find.byKey(const ValueKey('album-select-photo'));
    final second = find.byKey(const ValueKey('album-media-live-photo'));
    var gesture = await tester.startGesture(tester.getCenter(first));
    await gesture.moveTo(tester.getCenter(second));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(find.text('已选择 2 项'), findsOneWidget);

    gesture = await tester.startGesture(tester.getCenter(first));
    await gesture.moveTo(tester.getCenter(second));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(find.text('已选择 0 项'), findsOneWidget);
  });

  testWidgets('canceling album selection keeps the grid position', (
    tester,
  ) async {
    final media = LongAlbumDetailMediaRepository();
    final album = SystemAlbumSummary(
      path: AssetPathEntity(id: 'camera', name: '由我拍摄'),
      count: media.records.length,
      coverId: media.records.first.id,
      group: SystemAlbumGroup.album,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SystemAlbumScreen(
          CleanerState(UndoAppStore(database), media),
          album,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pump();

    final grid = tester.widget<GridView>(
      find.byKey(const Key('album-media-grid')),
    );
    grid.controller!.jumpTo(grid.controller!.position.maxScrollExtent);
    await tester.pump();
    final offsetBeforeCancel = grid.controller!.offset;

    await tester.tap(find.byKey(const Key('media-select-button')));
    await tester.pumpAndSettle();

    expect(grid.controller!.offset, closeTo(offsetBeforeCancel, 0.1));
  });

  testWidgets('direct ignore, undo and restore without changing the library', (
    tester,
  ) async {
    final store = SimilarReviewStore(database);
    final app = CleanerState(store, SimilarMediaRepository());
    await tester.pumpWidget(MaterialApp(home: SimilarPhotosScreen(app)));
    await tester.pumpAndSettle();
    expect(find.text('忽略此组'), findsOneWidget);
    await tester.tap(find.text('忽略此组'));
    await tester.pumpAndSettle();
    expect(find.text('相似照片已整理完'), findsOneWidget);
    expect(find.byKey(const ValueKey('similar-photo')), findsNothing);
    expect(store.ignoredGroups, hasLength(1));
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('similar-photo')), findsOneWidget);
    expect(store.ignoredGroups, isEmpty);
    await tester.tap(find.text('忽略此组'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('similar-ignored')));
    await tester.pumpAndSettle();
    expect(find.text('已忽略分组'), findsOneWidget);
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();
    expect(store.ignoredGroups, isEmpty);
    expect(store.waiting, isEmpty);
    expect(store.actions, isEmpty);
    expect(find.text('第 1 组 · 2 张'), findsOneWidget);
  });

  testWidgets('a pair closes after a swipe and reopens after restore', (
    tester,
  ) async {
    final store = SimilarReviewStore(database);
    await tester.pumpWidget(
      MaterialApp(
        home: SimilarPhotosScreen(
          CleanerState(store, SimilarMediaRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('similar-photo')));
    await tester.pumpAndSettle();
    final surface = find.byKey(const Key('review-gesture'));
    await tester.drag(surface, const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(store.waiting, {photo.id});
    expect(find.text('加入待删除'), findsOneWidget);
    await tester.tap(find.byKey(const Key('undo-control')));
    await tester.pumpAndSettle();
    expect(store.waiting, isEmpty);
    await tester.tap(find.byKey(const Key('sky-mark-delete')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('相似照片已整理完'), findsOneWidget);
    expect(find.text('待删除 1 张'), findsOneWidget);
    await tester.tap(find.text('查看待删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('queue-select-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('queue-restore-selected')));
    await tester.pumpAndSettle();
    expect(store.waiting, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('第 1 组 · 2 张'), findsOneWidget);
  });

  testWidgets(
    'queue updates only outstanding members, animated removal and undo retain other cards',
    (tester) async {
      final store = SimilarReviewStore(database);
      await tester.pumpWidget(
        MaterialApp(
          home: SimilarPhotosScreen(
            CleanerState(store, SeveralSimilarGroups()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('similar-select-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('similar-queue-photo')));
      await tester.pumpAndSettle();
      expect(store.waiting, {photo.id});
      expect(find.byKey(const ValueKey('similar-photo')), findsNothing);
      expect(find.text('第 1 组 · 2 张'), findsOneWidget);
      final nextThumb = find.descendant(
        of: find.byKey(const ValueKey('similar-fourth-photo')),
        matching: find.byType(MediaThumb),
      );
      final before = tester.state(nextThumb);
      await tester.tap(find.byKey(const ValueKey('ignore-photo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('similar-next-photo')), findsNothing);
      expect(tester.state(nextThumb), same(before));
      expect(
        find.byKey(const ValueKey('similar-fourth-photo')),
        findsOneWidget,
      );
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('similar-next-photo')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('similar-select-next-photo')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('similar-select-third-photo')),
      );
      await tester.pumpAndSettle();
      expect(find.text('整组加入待删除 · 2 张'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('similar-queue-next-photo')));
      await tester.pumpAndSettle();
      expect(store.waiting, {photo.id, nextPhoto.id, thirdPhoto.id});
      expect(find.byKey(const ValueKey('similar-next-photo')), findsNothing);
      expect(
        find.byKey(const ValueKey('similar-fourth-photo')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'select all and select the rest stay separate, including after comparing',
    (tester) async {
      final store = SimilarReviewStore(database);
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(640, 1472);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: SimilarPhotosScreen(
            CleanerState(store, SimilarMediaRepository()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('双图对比'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('keep-next-photo')));
      await tester.pumpAndSettle();
      expect(find.text('锁定保留'), findsOneWidget);
      final all = find.byKey(const ValueKey('similar-select-all-photo'));
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.text('锁定保留'), findsNothing);
      expect(find.text('推荐保留'), findsNothing);
      expect(find.text('整组加入待删除 · 2 张'), findsOneWidget);
      expect(store.waiting, isEmpty);
      await tester.tap(find.text('选择其余 1 张'));
      await tester.pumpAndSettle();
      expect(find.text('已选择 1 张 · 2.0 MB'), findsOneWidget);
      await tester.tap(all);
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消全选'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('similar-queue-photo')), findsNothing);
      await tester.tap(all);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('similar-queue-photo')));
      await tester.pumpAndSettle();
      expect(store.waiting, {photo.id, nextPhoto.id});
      expect(find.text('待删除 2 张'), findsOneWidget);
      expect(find.text('相似照片已整理完'), findsOneWidget);
    },
  );

  testWidgets(
    'two upward swipes can queue a whole pair, including the last photo',
    (tester) async {
      final store = SimilarReviewStore(database);
      await tester.pumpWidget(
        MaterialApp(
          home: SimilarPhotosScreen(
            CleanerState(store, SimilarMediaRepository()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('similar-photo')));
      await tester.pumpAndSettle();
      final surface = find.byKey(const Key('review-gesture'));
      await tester.drag(surface, const Offset(0, -260));
      await tester.pumpAndSettle();
      expect(store.waiting, {photo.id});
      expect(find.text('加入待删除'), findsOneWidget);
      await tester.drag(surface, const Offset(0, -260));
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsNothing);
      expect(find.text('待删除 2 张'), findsOneWidget);
      expect(store.waiting, {photo.id, nextPhoto.id});
    },
  );

  testWidgets(
    'explicit keeper can be unlocked in preview without auto-queuing a cancellation',
    (tester) async {
      final store = SimilarReviewStore(database);
      await tester.pumpWidget(
        MaterialApp(
          home: SimilarPhotosScreen(
            CleanerState(store, SimilarMediaRepository()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('双图对比'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('keep-next-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('similar-next-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('解锁并加入待删'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(store.waiting, isEmpty);
      await tester.drag(
        find.byKey(const Key('review-gesture')),
        const Offset(0, -260),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('加入待删除'));
      await tester.pumpAndSettle();
      expect(store.waiting, {nextPhoto.id});
    },
  );

  for (final left in [true, false]) {
    testWidgets(
      'preview returns from the ${left ? "left" : "right"} edge only on an intentional swipe',
      (tester) async {
        final store = SimilarReviewStore(database);
        await tester.pumpWidget(
          MaterialApp(
            home: SimilarPhotosScreen(
              CleanerState(store, SimilarMediaRepository()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('similar-photo')));
        await tester.pumpAndSettle();
        final rect = tester.getRect(find.byKey(const Key('review-gesture')));
        final origin = Offset(left ? 10 : rect.width - 10, rect.center.dy);
        final sign = left ? 1.0 : -1.0;
        await tester.dragFrom(origin, Offset(sign * 25, 0));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewScreen), findsOneWidget);
        await tester.dragFrom(
          Offset(rect.width - 40, rect.center.dy),
          const Offset(-160, 0),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('review-media-next-photo')),
          findsOneWidget,
        );
        final gesture = await tester.startGesture(origin);
        await gesture.moveBy(Offset(sign * 180, 0));
        await tester.pump();
        final slide = tester.widget<FractionalTranslation>(
          find.byKey(const Key('preview-route-slide')),
        );
        expect(slide.translation.dx * sign, greaterThan(.10));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.byType(ReviewScreen), findsNothing);
        expect(find.byType(SimilarPhotosScreen), findsOneWidget);
        expect(store.actions, isEmpty);
      },
    );
  }

  testWidgets('similar photo groups open the existing review screen', (
    tester,
  ) async {
    final app = CleanerState(ScopeAppStore(database), SimilarMediaRepository());

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('category-similar')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-similar')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('similar-groups')), findsOneWidget);
    expect(find.text('第 1 组 · 2 张'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('similar-photo')));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('photo')), findsOneWidget);
  });

  testWidgets('similar photo groups recommend a keeper and queue selections', (
    tester,
  ) async {
    final store = ScopeAppStore(database);
    final app = CleanerState(store, SimilarMediaRepository());

    await tester.pumpWidget(MaterialApp(home: SimilarPhotosScreen(app)));
    await tester.pumpAndSettle();

    expect(find.text('推荐保留'), findsOneWidget);
    expect(find.text('建议可释放 2.0 MB'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('similar-select-rest-photo')));
    await tester.pump();
    expect(find.text('已选择 1 张 · 2.0 MB'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('similar-queue-photo')));
    await tester.pumpAndSettle();

    expect(store.actedMediaIds.single, nextPhoto.id);
    expect((await store.queue()).length, 1);
    expect(find.text('已加入待删除队列'), findsOneWidget);
  });

  testWidgets('cached similarity results only refresh on request', (
    tester,
  ) async {
    final media = SimilarMediaRepository();
    final app = CleanerState(ScopeAppStore(database), media);

    await tester.pumpWidget(MaterialApp(home: SimilarPhotosScreen(app)));
    await tester.pumpAndSettle();

    expect(find.text('第 1 组 · 2 张'), findsOneWidget);
    expect(media.fullSimilarityRequests, 0);

    await tester.tap(find.byKey(const Key('similar-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();

    expect(media.fullSimilarityRequests, 1);
  });

  testWidgets('similar photos show cached groups while refreshing', (
    tester,
  ) async {
    final media = RefreshingSimilarMediaRepository();
    final app = CleanerState(ScopeAppStore(database), media);

    await tester.pumpWidget(MaterialApp(home: SimilarPhotosScreen(app)));
    await tester.pump();
    await tester.pump();

    expect(find.text('第 1 组 · 2 张'), findsOneWidget);
    expect(find.text('正在更新 2 / 3 张'), findsOneWidget);

    media.refresh.complete(const [
      SimilarPhotoGroup([photo, nextPhoto, thirdPhoto]),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('第 1 组 · 3 张'), findsOneWidget);
    expect(find.text('正在更新 2 / 3 张'), findsNothing);
  });

  testWidgets(
    'media grids hide dates and all media only exposes pending when enabled',
    (tester) async {
      final store = ScopeAppStore(database);
      final app = CleanerState(store, FakeMediaRepository());

      await tester.pumpWidget(
        MaterialApp(home: ScopeScreen(app, Scope.month('2026-10'))),
      );
      await tester.pumpAndSettle();
      expect(find.text('1970-01-01'), findsNothing);

      await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
      await tester.pumpAndSettle();
      expect(find.text('1970-01-01'), findsNothing);
      expect(find.byKey(const Key('pending-filter-entry')), findsNothing);

      app.downAction = DownSwipeAction.pending;
      await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pending-filter-entry')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pending-filter-entry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-view-toggle')), findsNothing);
      expect(find.byKey(const Key('library-time-controls')), findsNothing);
    },
  );

  testWidgets('home navigation uses a translucent native tab bar', (
    tester,
  ) async {
    final app = CleanerState(ScopeAppStore(database), AlbumsMediaRepository());

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).extendBody, isTrue);
    expect(find.byKey(const Key('page-top-gradient')), findsOneWidget);
    expect(find.byKey(const Key('home-glass-nav')), findsOneWidget);
    final topStyle = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.descendant(
            of: find.byKey(const Key('page-top-gradient')),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          ),
        )
        .single
        .value;
    expect(topStyle.statusBarIconBrightness, Brightness.dark);
    final topGradient =
        tester
                .widgetList<DecoratedBox>(
                  find.descendant(
                    of: find.byKey(const Key('page-top-gradient')),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .single
                .decoration
            as BoxDecoration;
    final gradient = topGradient.gradient! as LinearGradient;
    expect(gradient.colors, const [Color(0x99FFFFFF), Color(0x00FFFFFF)]);
    expect(gradient.stops, const [0, 1]);
    expect(
      tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: find.byKey(const Key('page-top-gradient')),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .heightFactor,
      1,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('page-top-gradient')),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('home-glass-reflection')), findsOneWidget);
    expect(find.byKey(const Key('home-selected-tab-circle')), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);
    expect(find.text('更多'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-glass-nav')),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('albums-tab')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byType(FadeTransition), findsWidgets);
    await tester.pumpAndSettle();
  });

  testWidgets('library controls collapse on scroll and switch time ranges', (
    tester,
  ) async {
    final app = CleanerState(
      LongScopeAppStore(database, initialAnchor: 'photo-0'),
      AlbumsMediaRepository(),
    );
    app.months = [('2026-10', 3), ('2026-09', 2)];

    await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-view-toggle')), findsOneWidget);
    expect(find.byKey(const Key('library-time-controls')), findsNothing);

    await tester.drag(
      find.byKey(const Key('scope-media-grid')),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-circle-button')), findsOneWidget);
    expect(find.byKey(const Key('library-time-controls')), findsOneWidget);
    final libraryGlass = tester
        .widgetList<DecoratedBox>(
          find.ancestor(
            of: find.byKey(const Key('library-circle-button')),
            matching: find.byType(DecoratedBox),
          ),
        )
        .first;
    expect(
      (libraryGlass.decoration as BoxDecoration).color,
      const Color(0x4DFFFFFF),
    );
    final libraryIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const Key('library-circle-button')),
        matching: find.byIcon(Icons.photo_library_outlined),
      ),
    );
    expect(libraryIcon.color, const Color(0xFF007AFF));
    final selectedMode = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byKey(const ValueKey('library-mode-all')),
            matching: find.byType(Material),
          ),
        )
        .first;
    expect(selectedMode.color, Colors.white);

    await tester.tap(find.byKey(const ValueKey('library-mode-month')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-month-grid')), findsOneWidget);
    expect(find.text('2026年10月'), findsOneWidget);
    expect(tester.getSize(find.text('2026年10月')).height, lessThan(28));

    await tester.tap(find.byKey(const Key('library-circle-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('相册'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-albums-view')), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('按相册浏览'), findsOneWidget);
    final toggleRect = tester.getRect(
      find.byKey(const Key('library-view-toggle')),
    );
    expect(
      toggleRect.center.dx,
      moreOrLessEquals(
        tester.view.physicalSize.width / tester.view.devicePixelRatio / 2,
        epsilon: 0.1,
      ),
    );
    final albumCover = tester.getRect(
      find.byKey(const ValueKey('library-album-cover-camera')),
    );
    expect(albumCover.width, moreOrLessEquals(albumCover.height, epsilon: 0.1));
    final albumGrid = tester.widget<GridView>(
      find.byKey(const ValueKey('library-album-grid-手机相册')),
    );
    expect(albumGrid.padding, EdgeInsets.zero);
  });

  testWidgets('album list counts only media not already queued for deletion', (
    tester,
  ) async {
    final app = CleanerState(
      QueuedScopeAppStore(database, const ['live-photo']),
      QueuedAlbumsMediaRepository(),
    );

    await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('相册'));
    await tester.pumpAndSettle();

    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('1 项'), findsOneWidget);
    expect(find.text('2 项'), findsNothing);
  });

  testWidgets('video thumbnails show duration at the bottom-right', (
    tester,
  ) async {
    final app = CleanerState(
      VideoScopeAppStore(database),
      FakeMediaRepository(),
    );

    await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.videos)));
    await tester.pumpAndSettle();

    expect(find.text('0:08'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_fill), findsNothing);
  });

  testWidgets('a reviewed video still opens the tapped video from all media', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ScopeScreen(
          CleanerState(
            ReviewedVideoScopeAppStore(database),
            FakeMediaRepository(),
          ),
          Scope.all,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('0:08'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const ValueKey('video')), findsOneWidget);
  });

  testWidgets(
    'pending grid offers only keep and mark for deletion and clears selected marks',
    (tester) async {
      final store = DecisionStore(database);
      final media = DeletingMediaRepository();
      final app = CleanerState(store, media)
        ..downAction = DownSwipeAction.pending;
      await tester.pumpWidget(
        MaterialApp(
          home: ScopeScreen(app, Scope.all, initialPendingOnly: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('保留'), findsOneWidget);
      expect(find.text('加入待删除'), findsOneWidget);
      expect(find.byKey(const Key('queue-delete-selected')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('scope-select-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保留'));
      await tester.pumpAndSettle();
      expect(store.pending.map((item) => item.id), ['next-photo']);
      expect(store.waiting, isEmpty);
      await tester.tap(find.byKey(const Key('pending-select-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('batch-queue-button')));
      await tester.pumpAndSettle();
      expect(store.waiting, ['next-photo']);
      expect(store.pending, isEmpty);
      expect(media.deletedIds, isEmpty);
    },
  );

  testWidgets(
    'ordinary preview pending controls mirror the setting and return to the same photo',
    (tester) async {
      final store = DecisionStore(database)..pending.clear();
      final app = CleanerState(store, FakeMediaRepository());
      final mark = find.byKey(const Key('review-mark-pending'));
      final inbox = find.byKey(const Key('review-pending-inbox'));
      Future<void> paint() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: ReviewScreen(
              app,
              Scope.all,
              source: const [photo, nextPhoto],
              includeReviewedSource: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(640, 1360);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await paint();
      expect(mark, findsNothing);
      expect(inbox, findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('sky-mark-delete')),
          matching: find.byIcon(Icons.delete_outline_rounded),
        ),
        findsOneWidget,
      );
      app.downAction = DownSwipeAction.pending;
      await paint();
      expect(mark, findsOneWidget);
      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(store.pending.single.id, 'photo');
      final badge = find.byKey(const Key('pending-count-badge'));
      expect(badge, findsOneWidget);
      final clock = find.descendant(
        of: inbox,
        matching: find.byIcon(Icons.schedule_rounded),
      );
      expect(
        tester.getBottomLeft(badge).dy,
        lessThanOrEqualTo(tester.getTopLeft(clock).dy),
      );
      expect(tester.getSize(badge).width, lessThan(22));
      expect(
        find.byKey(const ValueKey('review-media-next-photo')),
        findsOneWidget,
      );
      await tester.tap(inbox);
      await tester.pumpAndSettle();
      expect(find.text('保留'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('scope-media-photo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('review-mark-pending')), findsNothing);
      await tester.tap(find.text('加入待删除'));
      await tester.pumpAndSettle();
      expect(store.pending, isEmpty);
      expect(store.waiting, ['photo']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('review-media-next-photo')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('pending-count-badge')), findsNothing);
      expect(find.byKey(const Key('queue-count-badge')), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('undo-control')))
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'video thumbnails support long press, range selection, details, sorting and stable cancellation',
    (tester) async {
      final store = VideoGalleryStore(database)..favorites.add('v2');
      final app = CleanerState(store, VideoGalleryMedia());
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(720, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
      await tester.pumpAndSettle();
      await tapStep(
        tester,
        find.byKey(const ValueKey('category-category:video')),
      );
      final grid = find.byKey(const PageStorageKey('video-grid'));
      final first = find.byKey(const ValueKey('video-cell-v0'));
      expect(grid, findsOneWidget);
      expect(
        (tester.widget<GridView>(grid).gridDelegate
                as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        3,
      );
      expect(find.text('450 MB'), findsOneWidget);
      await tester.longPress(first);
      await tester.pumpAndSettle();
      expect(find.textContaining('加入待删除 1 项'), findsOneWidget);
      await tester.tap(find.byKey(const Key('video-clear-selection')));
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('video-select-v0'))),
      );
      await tester.pump();
      await drag.moveTo(
        tester.getCenter(find.byKey(const ValueKey('video-cell-v4'))),
      );
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.textContaining('加入待删除 4 项'), findsOneWidget);
      await tester.tap(find.byKey(const Key('video-layout')));
      await tester.pumpAndSettle();
      expect(find.byKey(const PageStorageKey('video-details')), findsOneWidget);
      expect(find.textContaining('加入待删除 4 项'), findsOneWidget);
      await tester.tap(find.byKey(const Key('video-layout')));
      await tester.pumpAndSettle();
      final controller = tester.widget<GridView>(grid).controller!;
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final before = controller.offset;
      await tester.tap(find.byKey(const Key('video-clear-selection')));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(before, .01));
      await tester.tap(find.text('按大小 ↓'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('按时长排序'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('video-cell-v44')), findsOneWidget);
      await tester.tap(find.text('≥500 MB'));
      await tester.pumpAndSettle();
      expect(find.text('没有符合条件的项目'), findsOneWidget);
    },
  );

  testWidgets('pending review can restore and down only returns to its list', (
    tester,
  ) async {
    final store = UndoAppStore(database);
    final app = CleanerState(store, FakeMediaRepository())
      ..downAction = DownSwipeAction.pending;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            key: const Key('open-pending-review'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ReviewScreen(
                  app,
                  Scope.all,
                  pendingOnly: true,
                  source: const [photo, nextPhoto],
                ),
              ),
            ),
            child: const Text('打开待定'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-pending-review')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('pending-restore-control')),
        matching: find.byIcon(Icons.check_circle_outline_rounded),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('pending-restore-control')));
    await tester.pumpAndSettle();
    expect(store.actions, [ReviewAction.restore]);
    expect(find.byKey(const ValueKey('next-photo')), findsOneWidget);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('next-photo'))),
    );
    await gesture.moveBy(const Offset(0, 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.byType(ReviewScreen), findsNothing);
    expect(store.actions, [ReviewAction.restore]);
  });

  testWidgets(
    'home preview matches the resumed media and stale anchors fall back',
    (tester) async {
      for (final anchor in [nextPhoto.id, 'missing-photo']) {
        final app = CleanerState(
          HomeResumeAppStore(database, anchorId: anchor),
          AlbumsMediaRepository(),
        );
        await tester.pumpWidget(
          MaterialApp(home: HomeScreen(app, key: ValueKey(anchor))),
        );
        await tester.pumpAndSettle();
        final expected = anchor == nextPhoto.id ? nextPhoto.id : photo.id;
        expect(
          find.byKey(ValueKey('home-resume-cover-$expected')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('review-hero')));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewScreen), findsOneWidget);
        expect(find.byKey(ValueKey(expected)), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'home queue entry opens review and refreshes its count on return',
    (tester) async {
      final queuedIds = [photo.id, nextPhoto.id];
      final app = CleanerState(
        QueuedScopeAppStore(database, queuedIds),
        AlbumsMediaRepository(),
      );
      await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
      await tester.pumpAndSettle();
      expect(find.text('待删除 2 项', findRichText: true), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-queue-shortcut')));
      await tester.pumpAndSettle();
      expect(find.byType(QueueScreen), findsOneWidget);
      queuedIds.clear();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('待删除 0 项', findRichText: true), findsOneWidget);
      expect(find.byType(QueueScreen), findsNothing);
    },
  );

  testWidgets(
    'compact home shortcuts fit small, large-text and tablet layouts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            CleanerState(ScopeAppStore(database), AlbumsMediaRepository()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Exercise only the changed region; the existing overview has a fixed height.
      final shortcuts = tester.widget(find.byKey(const Key('home-shortcuts')));
      for (final width in [320.0, 390.0, 768.0]) {
        for (final scale in [1.0, 1.6]) {
          tester.view.physicalSize = Size(width, 1024);
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(body: SingleChildScrollView(child: shortcuts)),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$width at text scale $scale',
          );
          expect(find.byKey(const Key('home-queue-shortcut')), findsOneWidget);
        }
      }
    },
  );

  testWidgets('home keeps one resume entry and the media grid has none', (
    tester,
  ) async {
    final app = CleanerState(
      ProgressScopeAppStore(database),
      AlbumsMediaRepository(),
    );

    await tester.pumpWidget(MaterialApp(home: HomeScreen(app)));
    await tester.pumpAndSettle();
    expect(find.text('继续整理'), findsOneWidget);
    expect(find.text('回到上次位置'), findsNothing);
    expect(tester.getSize(find.byKey(const Key('review-hero'))).height, 106);

    await tester.pumpWidget(MaterialApp(home: ScopeScreen(app, Scope.all)));
    await tester.pumpAndSettle();
    expect(find.text('继续整理'), findsNothing);
  });

  testWidgets(
    'review shows date and a tappable filmstrip and hides controls when zoomed',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewScreen(
            CleanerState(FakeAppStore(database), FakeMediaRepository()),
            Scope.all,
            source: const [photo, nextPhoto, thirdPhoto],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1970年1月1日'), findsOneWidget);
      expect(find.byKey(const Key('review-filmstrip')), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('review-filmstrip-third-photo')),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);

      final surface = find.byKey(const Key('review-gesture'));
      final point = tester.getCenter(surface);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('favorite-control')), findsNothing);
      expect(find.byKey(const Key('review-filmstrip')), findsNothing);

      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('favorite-control')), findsOneWidget);
    },
  );

  testWidgets(
    'review media reserves space between header and filmstrip controls',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewScreen(
            CleanerState(FakeAppStore(database), FakeMediaRepository()),
            Scope.all,
            source: const [photo, nextPhoto],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MediaView), findsOneWidget);
      final mediaPadding =
          tester
                  .widgetList<Padding>(
                    find.descendant(
                      of: find.byType(MediaView),
                      matching: find.byType(Padding),
                    ),
                  )
                  .single
                  .padding
              as EdgeInsets;
      expect(mediaPadding.top, greaterThanOrEqualTo(60));
      expect(mediaPadding.bottom, greaterThanOrEqualTo(120));
    },
  );

  testWidgets(
    'filmstrip center follows scrolling with extra space around selection',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewScreen(
            CleanerState(FakeAppStore(database), FakeMediaRepository()),
            Scope.all,
            initialIndex: 1,
            source: const [photo, nextPhoto, thirdPhoto],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final first = find.byKey(const ValueKey('review-filmstrip-tile-photo'));
      final selected = find.byKey(
        const ValueKey('review-filmstrip-tile-next-photo'),
      );
      final third = find.byKey(
        const ValueKey('review-filmstrip-tile-third-photo'),
      );
      expect(tester.getSize(first), const Size(40, 40));
      expect(tester.getSize(selected), const Size(56, 46));
      expect(
        tester.getTopLeft(selected).dx - tester.getTopRight(first).dx,
        greaterThanOrEqualTo(6),
      );
      expect(
        tester.getTopLeft(third).dx - tester.getTopRight(selected).dx,
        greaterThanOrEqualTo(6),
      );

      await tester.drag(
        find.byKey(const Key('review-filmstrip')),
        const Offset(-44, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      expect(find.byKey(const ValueKey('third-photo')), findsOneWidget);
    },
  );

  testWidgets('the delete queue restores selections', (tester) async {
    final store = QueueAppStore(database, ['photo', 'next-photo']);

    await tester.pumpWidget(
      MaterialApp(
        home: QueueScreen(CleanerState(store, FakeMediaRepository())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.restore_rounded), findsOneWidget);
    final queueAppBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(queueAppBar.primary, isTrue);
    expect(queueAppBar.titleTextStyle?.color, const Color(0xE61C1C1E));
    expect(find.text('移出待删 0 项'), findsOneWidget);
    expect(find.text('删除 0 项'), findsOneWidget);

    final firstItem = find.byKey(const ValueKey('queue-item-photo'));
    final firstSelector = find.byKey(const ValueKey('queue-select-photo'));
    expect(find.byKey(const ValueKey('queue-restore-photo')), findsNothing);
    expect(
      tester.getCenter(firstSelector).dx,
      greaterThan(tester.getCenter(firstItem).dx),
    );
    expect(
      tester.getCenter(firstSelector).dy,
      lessThan(tester.getCenter(firstItem).dy),
    );
    final restoreButton = find.byKey(const Key('queue-restore-selected'));
    final deleteButton = find.byKey(const Key('queue-delete-selected'));
    expect(
      tester.getSize(restoreButton).height,
      tester.getSize(deleteButton).height,
    );
    expect(
      tester.getSize(deleteButton).width / tester.getSize(restoreButton).width,
      moreOrLessEquals(1.0, epsilon: 0.03),
    );

    final gesture = await tester.startGesture(tester.getCenter(firstSelector));
    await tester.pump();
    expect(
      tester.widget<GridView>(find.byType(GridView)).physics,
      isA<NeverScrollableScrollPhysics>(),
    );
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('queue-item-next-photo'))),
    );
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(
      tester.widget<GridView>(find.byType(GridView)).physics,
      isNot(isA<NeverScrollableScrollPhysics>()),
    );
    expect(find.text('移出待删 2 项'), findsOneWidget);
    expect(find.text('删除 2 项'), findsOneWidget);

    await tester.tap(firstSelector);
    await tester.pump();
    expect(find.text('移出待删 1 项'), findsOneWidget);

    await tester.tap(find.text('移出待删 1 项'));
    await tester.pumpAndSettle();
    expect(store.ids, ['photo']);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('drag selection auto-scrolls while held at the queue edge', (
    tester,
  ) async {
    final store = QueueAppStore(
      database,
      List.generate(60, (index) => 'queued-$index'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: QueueScreen(CleanerState(store, FakeMediaRepository())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final gridFinder = find.byType(GridView);
    final grid = tester.widget<GridView>(gridFinder);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('queue-select-queued-0'))),
    );
    await gesture.moveTo(
      Offset(
        tester.getCenter(gridFinder).dx,
        tester.getBottomLeft(gridFinder).dy - 8,
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(grid.controller!.offset, greaterThan(0));

    await gesture.up();
    await tester.pump();
  });

  testWidgets(
    'queue preview stays fitted and down swipe returns to the queue',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => QueuePreviewScreen(
                    FakeMediaRepository(),
                    photo,
                    onKeep: () async => false,
                    onDelete: () async => false,
                  ),
                ),
              ),
              child: const Text('打开预览'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开预览'));
      await tester.pumpAndSettle();

      final viewer = tester.widget<InteractiveViewer>(
        find.byKey(const Key('queue-preview-zoom')),
      );
      expect(viewer.maxScale, 5);
      expect(viewer.panEnabled, isFalse);
      expect(viewer.boundaryMargin, EdgeInsets.zero);
      expect(find.byKey(const Key('queue-preview-back')), findsOneWidget);
      final backSize = tester.getSize(
        find.byKey(const Key('queue-preview-back')),
      );
      expect(backSize.width, backSize.height);
      expect(backSize.width, greaterThanOrEqualTo(44));
      expect(find.text('左右滑动浏览 · 下滑返回'), findsOneWidget);
      expect(find.text('移出待删'), findsOneWidget);
      expect(find.text('删除此项'), findsOneWidget);
      final mediaPadding =
          tester
                  .widgetList<Padding>(
                    find.descendant(
                      of: find.byType(MediaView),
                      matching: find.byType(Padding),
                    ),
                  )
                  .single
                  .padding
              as EdgeInsets;
      expect(mediaPadding.top, greaterThanOrEqualTo(60));
      expect(mediaPadding.bottom, greaterThanOrEqualTo(120));

      await tester.drag(
        find.byKey(const Key('queue-preview-surface')),
        const Offset(0, 130),
      );
      await tester.pumpAndSettle();
      expect(find.byType(QueuePreviewScreen), findsNothing);
    },
  );

  testWidgets('queue preview browses horizontally within the queue', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: QueuePreviewScreen(
          FakeMediaRepository(),
          photo,
          itemIds: const ['photo', 'next-photo'],
          onKeep: () async => false,
          onDelete: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 / 2'), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('queue-preview-surface')),
      const Offset(-140, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 / 2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('queue-preview-media-next-photo')),
      findsOneWidget,
    );
  });

  testWidgets('queue preview double tap zooms smoothly and toggles back', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: QueuePreviewScreen(
          FakeMediaRepository(),
          photo,
          onKeep: () async => false,
          onDelete: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final surface = find.byKey(const Key('queue-preview-surface'));
    final point = tester.getCenter(surface);
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(point);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    var viewer = tester.widget<InteractiveViewer>(
      find.byKey(const Key('queue-preview-zoom')),
    );
    final middleScale = viewer.transformationController!.value
        .getMaxScaleOnAxis();
    expect(middleScale, greaterThan(1));
    expect(middleScale, lessThan(2.5));
    await tester.pumpAndSettle();
    viewer = tester.widget<InteractiveViewer>(
      find.byKey(const Key('queue-preview-zoom')),
    );
    expect(
      viewer.transformationController!.value.getMaxScaleOnAxis(),
      moreOrLessEquals(2.5, epsilon: 0.01),
    );
    expect(find.byKey(const Key('queue-preview-back')), findsNothing);

    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(point);
    await tester.pumpAndSettle();
    viewer = tester.widget<InteractiveViewer>(
      find.byKey(const Key('queue-preview-zoom')),
    );
    expect(
      viewer.transformationController!.value.getMaxScaleOnAxis(),
      moreOrLessEquals(1, epsilon: 0.01),
    );
    expect(find.byKey(const Key('queue-preview-back')), findsOneWidget);
  });

  testWidgets('queue preview pinch zoom stays within the shared scale range', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: QueuePreviewScreen(
          FakeMediaRepository(),
          photo,
          onKeep: () async => false,
          onDelete: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final surface = find.byKey(const Key('queue-preview-surface'));
    final center = tester.getCenter(surface);
    final first = await tester.startGesture(center - const Offset(20, 0));
    final second = await tester.startGesture(center + const Offset(20, 0));
    await tester.pump();
    await first.moveTo(center - const Offset(70, 0));
    await second.moveTo(center + const Offset(70, 0));
    await tester.pump();

    final viewer = tester.widget<InteractiveViewer>(
      find.byKey(const Key('queue-preview-zoom')),
    );
    final scale = viewer.transformationController!.value.getMaxScaleOnAxis();
    expect(scale, greaterThan(1));
    expect(scale, lessThanOrEqualTo(5));

    await first.up();
    await second.up();
    await tester.pumpAndSettle();
  });

  testWidgets('queue preview can keep the current item', (tester) async {
    final store = QueueAppStore(database, ['photo']);
    await tester.pumpWidget(
      MaterialApp(
        home: QueueScreen(CleanerState(store, FakeMediaRepository())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const ValueKey('queue-item-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移出待删'));
    await tester.pumpAndSettle();

    expect(store.ids, isEmpty);
    expect(find.byType(QueuePreviewScreen), findsNothing);
  });

  testWidgets('queue preview deletion keeps both confirmation steps', (
    tester,
  ) async {
    final store = QueueAppStore(database, ['photo']);
    await tester.pumpWidget(
      MaterialApp(
        home: QueueScreen(CleanerState(store, DeletingMediaRepository())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const ValueKey('queue-item-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除此项'));
    await tester.pumpAndSettle();
    expect(find.text('删除 1 项？'), findsOneWidget);
    await tester.tap(find.text('继续删除'));
    await tester.pumpAndSettle();
    expect(find.text('清理完成'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();

    expect(store.ids, isEmpty);
    expect(find.byType(QueuePreviewScreen), findsNothing);
  });

  testWidgets('delete result reports cleaned items and estimated space', (
    tester,
  ) async {
    final store = QueueAppStore(database, ['photo']);
    await tester.pumpWidget(
      MaterialApp(
        home: QueueScreen(CleanerState(store, DeletingMediaRepository())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('删除 1 项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续删除'));
    await tester.pumpAndSettle();

    expect(find.text('清理完成'), findsOneWidget);
    expect(find.text('本次清理 1 项'), findsOneWidget);
    expect(find.text('预计涉及空间 2.0 MB'), findsOneWidget);
  });
}
