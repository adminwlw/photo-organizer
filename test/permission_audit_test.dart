import 'dart:async';
import 'dart:convert';

import 'package:album_cleaner/store.dart';
import 'package:album_cleaner/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'review_screen_test.dart'
    show ChangingAccessMedia, StartupAppStore, QueueAppStore, photo;

class SampleMedia extends ChangingAccessMedia {
  final sampleBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAABgAAAAYCAIAAABvFaqvAAAACXBIWXMAAAPoAAAD6AG1e1JrAAAAKElEQVQ4jWPQyPlOFcQwapDGaBhpjKajnNEskjNajHwfLSG/D2QtAgAYOHjunFPSawAAAABJRU5ErkJggg==',
  );
  @override
  Future<Uint8List?> thumbnail(String id, int width, int height) async =>
      access.hasAccess ? sampleBytes : null;
}

class LimitedStore extends StartupAppStore {
  LimitedStore(super.db);
  Set<String> ids = {photo.id};
  @override
  Future<Set<String>> indexedIds() async => Set.of(ids);
}

class SlowScan extends SampleMedia {
  final pending = Completer<void>();
  @override
  Future<void> scan(AppStore store, void Function(int) onProgress) =>
      pending.future;
}

class OutcomeMedia extends SampleMedia {
  OutcomeMedia(this.outcome);
  final String outcome;
  @override
  Future<Map<String, String>> deleteReviewedMedia(
    AppStore store,
    List<String> ids,
  ) async => {for (final id in ids) id: outcome};
}

void main() {
  late Database db;
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
  });
  tearDownAll(() => db.close());
  testWidgets(
    'Hide already loaded photo when permission is revoked while away',
    (tester) async {
      final repo = SampleMedia();
      final state = CleanerState(StartupAppStore(db), repo);
      await tester.pumpWidget(CleanerApp(state));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(HomeScreen));
      await tester.runAsync(
        () async => precacheImage(MemoryImage(repo.sampleBytes), context),
      );
      await tester.pump();
      if (!context.mounted) throw StateError('missing home');
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReviewScreen(state, Scope.all, source: const [photo]),
        ),
      );
      await tester.pumpAndSettle();
      final cachedImage = find.descendant(
        of: find.byType(ReviewScreen),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is MemoryImage &&
              identical((w.image as MemoryImage).bytes, repo.sampleBytes),
        ),
      );
      final pixels = find.descendant(
        of: cachedImage,
        matching: find.byWidgetPredicate(
          (w) => w is RawImage && w.image != null,
        ),
      );
      expect(pixels, findsWidgets);
      expect(cachedImage, findsWidgets);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      repo.access = PermissionState.denied;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(state.permissionState, PermissionState.denied);
      expect(find.byType(PermissionScreen), findsOneWidget);
      expect(find.byType(ReviewScreen, skipOffstage: false), findsNothing);
      expect(pixels, findsNothing);
    },
  );

  testWidgets(
    'Same limited count with different ids clears the previous route',
    (tester) async {
      final repo = SampleMedia()..access = PermissionState.limited;
      final store = LimitedStore(db);
      final state = CleanerState(store, repo);
      await tester.pumpWidget(CleanerApp(state));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(HomeScreen))).push(
        MaterialPageRoute<void>(
          builder: (_) => ReviewScreen(state, Scope.all, source: const [photo]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(ReviewScreen), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen), findsOneWidget);
      store.ids = {'replacement'};
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ReviewScreen, skipOffstage: false), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(state.permissionState, PermissionState.limited);
    },
  );

  testWidgets('An ongoing scan cannot postpone revocation or restore access', (
    tester,
  ) async {
    final repo = SlowScan();
    final state = CleanerState(StartupAppStore(db), repo);
    await tester.pumpWidget(CleanerApp(state));
    await tester.pumpAndSettle();
    expect(state.scanning, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    repo.access = PermissionState.denied;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(PermissionScreen), findsOneWidget);
    repo.pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(PermissionScreen), findsOneWidget);
    expect(state.scanRevision, 0);
  });

  testWidgets(
    'Reset confirmation lists local favorites and ignored similar groups',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(
            CleanerState(StartupAppStore(db), SampleMedia()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('清除本地整理记录'), 300);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('清除本地整理记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除本地整理记录'));
      await tester.pumpAndSettle();
      final dialog = find.bySubtype<AlertDialog>();
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining('应用内收藏和已忽略的相似分组'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.textContaining('不会更改系统收藏')),
        findsOneWidget,
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
    },
  );
  for (final (status, message) in [
    ('unknown', '结果未确认 1 项'),
    ('failed', '删除失败 1 项'),
    ('cancelled', '已取消 1 项'),
  ]) {
    testWidgets('Queue reports $status without overstating success', (
      tester,
    ) async {
      final store = QueueAppStore(db, ['photo']);
      await tester.pumpWidget(
        MaterialApp(
          home: QueueScreen(CleanerState(store, OutcomeMedia(status))),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('删除 1 项'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续删除'));
      await tester.pumpAndSettle();
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('清理完成'), findsNothing);
      expect(find.textContaining('预计涉及空间'), findsNothing);
      if (status != 'cancelled') {
        expect(find.textContaining('已取消'), findsNothing);
      }
      expect(store.ids, ['photo']);
    });
  }
}
