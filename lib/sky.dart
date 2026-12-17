part of 'main.dart';

const _skyBlue = Color(0xFF1269EE);
int _queueColumns(double width) =>
    width < 540 ? 3 : _photoGridColumnCount(width);
bool _night(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color _ink(BuildContext c) =>
    _night(c) ? const Color(0xFFEDF3FF) : _primaryLabel;
Color _muted(BuildContext c) =>
    _night(c) ? const Color(0xFFADBDD4) : _secondaryLabel;
Color _card(BuildContext c) =>
    _night(c) ? const Color(0xFF1B2637) : Colors.white;
Color _accent(BuildContext c) => _night(c) ? const Color(0xFF85BEFF) : _skyBlue;
SystemUiOverlayStyle _skyOverlay(BuildContext c) =>
    _night(c) ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
ThemeData _skyDarkTheme() => ThemeData(
  brightness: Brightness.dark,
  useMaterial3: true,
  scaffoldBackgroundColor: const Color(0xFF101723),
  colorScheme: const ColorScheme.dark(
    primary: Color(0xFF85BEFF),
    surface: Color(0xFF1B2637),
    onSurface: Color(0xFFEDF3FF),
    error: Color(0xFFFF8A87),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Color(0xff101723),
    foregroundColor: Colors.white,
  ),
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: Colors.transparent,
    indicatorColor: Colors.transparent,
    labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11)),
  ),
  cardTheme: const CardThemeData(color: Color(0xff1b2637), elevation: 0),
  checkboxTheme: const CheckboxThemeData(shape: CircleBorder()),
);
String _scopeName(Scope scope) {
  if (scope == Scope.screenshots) return '截图';
  if (scope == Scope.live) return '实况';
  if (scope.key.startsWith('month:') && scope.label != '时间未知') {
    final date = DateTime.tryParse('${scope.label}-01');
    if (date != null) return '${date.year} 年 ${date.month} 月';
  }
  return scope.label;
}

String _shortMonth(Scope scope) {
  final date = DateTime.tryParse('${scope.label}-01');
  return date == null
      ? scope.label
      : '${(date.year % 100).toString().padLeft(2, '0')}年${date.month}月';
}

String _batchMessage(int count, int requested) => count == requested
    ? '已将 $count 项加入待删除队列，可在队列中复核。'
    : '已加入 $count 项，跳过 ${requested - count} 项收藏或不可访问的内容。';
String _sizeSuffix(Iterable<String> ids, Map<String, int> sizes) {
  if (ids.isEmpty) return '';
  int bytes = 0, unknown = 0;
  for (final id in ids) {
    final n = sizes[id] ?? 0;
    if (n > 0) {
      bytes += n;
    } else {
      unknown++;
    }
  }
  if (bytes == 0) return ' · 大小待核对';
  return ' · ${_formatResultBytes(bytes)}${unknown > 0 ? "（部分）" : ""}';
}

class _ResumeData {
  const _ResumeData(
    this.scope,
    this.total,
    this.index,
    this.cover, {
    this.source,
  });
  final Scope scope;
  final int total, index;
  final MediaRecord? cover;
  final List<MediaRecord>? source;
}

Future<_ResumeData> _resumeFor(CleanerState app) async {
  final store = app.store;
  var scope = await store.latestScope();
  if (scope.key.startsWith('album:')) {
    final albums = await app.media.systemAlbums();
    final album = albums
        .where((v) => 'album:${v.path.id}' == scope.key)
        .firstOrNull;
    if (album != null) {
      final excluded = await store.reviewedIds(scope);
      final rows = (await app.media.recordsForAlbum(
        album.path,
        (_, _) {},
      )).where((v) => !excluded.contains(v.id)).toList();
      if (rows.isNotEmpty) {
        final id = await store.anchor(scope);
        final index = rows
            .indexWhere((v) => v.id == id)
            .clamp(0, rows.length - 1);
        return _ResumeData(
          Scope(scope.key, album.path.name),
          rows.length,
          index,
          rows[index],
          source: rows,
        );
      }
    }
    scope = Scope.all;
  }
  var total = await store.count(scope, unreviewedOnly: true);
  if (total == 0 && scope.key != 'all') {
    scope = Scope.all;
    total = await store.count(scope, unreviewedOnly: true);
  }
  final progress = await store.reviewProgress(scope);
  final anchor = await store.anchor(scope);
  final index = total == 0 || anchor == null
      ? 0
      : (await store.positionOf(
          scope,
          anchor,
          unreviewedOnly: true,
        )).clamp(0, total - 1);
  return _ResumeData(
    scope,
    total,
    progress == null && anchor == null ? -1 : index,
    total > 0 ? await store.at(scope, index, unreviewedOnly: true) : null,
  );
}

Future<List<MediaRecord>> _firstSimilar(
  CleanerState app,
  Future<SimilarPhotoStatus> pending,
) async {
  final status = await pending;
  if (!status.hasAnalysis || status.groupCount == 0) return [];
  return (await app.media.cachedSimilarPhotos(app.store))?.firstOrNull?.items
          .take(3)
          .toList() ??
      [];
}

class _SkyMark extends StatelessWidget {
  const _SkyMark({super.key});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 35,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: const Offset(-4, 2),
          child: Transform.rotate(
            angle: -.21,
            child: Container(
              width: 24,
              height: 26,
              decoration: BoxDecoration(
                color: const Color(0xff70c6ff),
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(3, -1),
          child: Transform.rotate(
            angle: .14,
            child: Container(
              width: 26,
              height: 29,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xff63d5ff), Color(0xff125cf9)],
                ),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: Colors.white, width: 1.6),
              ),
              child: const Icon(
                Icons.landscape_rounded,
                size: 19,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _SkyShortcuts extends StatelessWidget {
  const _SkyShortcuts({
    super.key,
    required this.app,
    required this.resume,
    required this.queue,
    required this.onOpen,
    required this.pending,
  });
  final CleanerState app;
  final Future<_ResumeData> resume;
  final Future<List<Map<String, Object?>>> queue;
  final Future<int>? pending;
  final Future<void> Function(Widget) onOpen;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      FutureBuilder<_ResumeData>(
        future: resume,
        builder: (context, s) {
          final data = s.data;
          final total = data?.total ?? 0;
          final p = data?.index ?? -1;
          final has = p >= 0 && total > 0;
          final item = data?.cover;
          final scope = data?.scope ?? Scope.all;
          final label = scope == Scope.all ? '' : '${_scopeName(scope)} · ';
          final text = s.hasError
              ? '重新读取相册'
              : data == null
              ? '正在读取相册'
              : has
              ? '$label第 ${p + 1} / $total 项'
              : '共 $total 项照片与视频';
          return Material(
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _night(context)
                      ? const [Color(0xff1647ac), Color(0xff6ab1ef)]
                      : const [Color(0xff095df2), Color(0xff86caff)],
                ),
              ),
              child: InkWell(
                key: const Key('review-hero'),
                onTap: item == null
                    ? null
                    : () => onOpen(
                        data!.source == null
                            ? ScopeScreen(app, scope, startReview: true)
                            : ReviewScreen(
                                app,
                                scope,
                                source: data.source,
                                initialIndex: p,
                              ),
                      ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final large =
                        MediaQuery.textScalerOf(context).scale(14) > 18;
                    final narrow = box.maxWidth < 355;
                    return Container(
                      constraints: const BoxConstraints(minHeight: 106),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        has ? '继续整理' : '开始整理',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          height: 1.2,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (!large)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 8),
                                        child: Icon(
                                          Icons.arrow_forward_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 11),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: has ? (p + 1) / total : 0,
                                    backgroundColor: Colors.white30,
                                    color: Colors.white,
                                    minHeight: 4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: narrow ? 12 : 30),
                          SizedBox(
                            width: box.maxWidth < 306 ? 67 : (narrow ? 80 : 96),
                            height: narrow ? 68 : 78,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                for (final angle in [-.16, .1])
                                  Transform.rotate(
                                    angle: angle,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: angle < 0
                                            ? const Color(0xffe3f1ff)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      child: angle < 0
                                          ? null
                                          : ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: item == null
                                                  ? const Icon(
                                                      Icons
                                                          .photo_library_outlined,
                                                      color: _skyBlue,
                                                    )
                                                  : MediaThumb(
                                                      app.media,
                                                      item.id,
                                                      key: ValueKey(
                                                        'home-resume-cover-${item.id}',
                                                      ),
                                                      width: 360,
                                                      height: 320,
                                                    ),
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
      const SizedBox(height: 11),
      if (app.downAction == DownSwipeAction.pending)
        Row(
          children: [
            Expanded(child: _queueShortcut(context, undecided: true)),
            const SizedBox(width: 10),
            Expanded(child: _queueShortcut(context)),
          ],
        )
      else
        _queueShortcut(context, wide: true),
    ],
  );
  Widget _queueShortcut(
    BuildContext context, {
    bool undecided = false,
    bool wide = false,
  }) {
    final icon = undecided
        ? const _SquareIcon(Icons.schedule_rounded, Color(0xff7857da))
        : const _SquareIcon(Icons.inbox_outlined, Color(0xffdb711e));
    Widget label(int? count) => Text.rich(
      TextSpan(
        text: undecided ? '待定' : '待删除',
        children: [
          if (count != null)
            TextSpan(
              text: ' $count 项',
              style: TextStyle(
                color: _muted(context),
                fontSize: 14,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
      maxLines: 1,
      style: TextStyle(
        color: _ink(context),
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
    return Material(
      color: _card(context),
      borderRadius: BorderRadius.circular(19),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key(undecided ? 'home-pending-shortcut' : 'home-queue-shortcut'),
        onTap: () => onOpen(
          undecided
              ? ScopeScreen(app, Scope.all, initialPendingOnly: true)
              : QueueScreen(app),
        ),
        child: Padding(
          padding: wide
              ? const EdgeInsets.fromLTRB(12, 11, 14, 11)
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(
            children: [
              icon,
              SizedBox(width: wide ? 10 : 7),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: undecided
                      ? FutureBuilder<int>(
                          future: pending,
                          builder: (_, s) => label(s.data),
                        )
                      : FutureBuilder<List<Map<String, Object?>>>(
                          future: queue,
                          builder: (_, s) => label(s.data?.length),
                        ),
                ),
              ),
              if (wide)
                _skyLink('去复核')
              else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: _muted(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _skyLink(String label, {IconData? icon, bool subtle = false}) => Builder(
  builder: (context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[
        Icon(icon, size: 17, color: _accent(context)),
        const SizedBox(width: 5),
      ],
      Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: subtle ? _muted(context) : _accent(context),
        ),
      ),
      Icon(
        Icons.chevron_right_rounded,
        color: subtle ? _muted(context) : _accent(context),
        size: 18,
      ),
    ],
  ),
);
Widget _skyHeading(String label, Widget action) => Padding(
  key: ValueKey('section-$label'),
  padding: const EdgeInsets.only(top: 20, bottom: 10),
  child: Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ),
      action,
    ],
  ),
);

class _SquareIcon extends StatelessWidget {
  const _SquareIcon(this.icon, this.color);
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      color: color.withValues(alpha: .12),
    ),
    child: Icon(
      icon,
      color: _night(context) ? Color.lerp(color, Colors.white, .4) : color,
      size: 21,
    ),
  );
}

class _SkyTile extends StatelessWidget {
  const _SkyTile({
    super.key,
    required this.label,
    required this.count,
    required this.onTap,
    required this.icon,
    this.accent = _skyBlue,
    this.preview,
  });
  final String label, count;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;
  final Widget? preview;
  @override
  Widget build(BuildContext context) => Material(
    color: _card(context),
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: BoxConstraints(minHeight: preview == null ? 66 : 72),
        child: Row(
          children: [
            preview ?? _SquareIcon(icon, accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    count,
                    style: TextStyle(fontSize: 12, color: _muted(context)),
                  ),
                ],
              ),
            ),
            if (preview != null &&
                MediaQuery.textScalerOf(context).scale(14) < 19)
              _skyLink('查看分组')
            else
              Icon(Icons.chevron_right, size: 16, color: _muted(context)),
          ],
        ),
      ),
    ),
  );
}

class _MiniStack extends StatelessWidget {
  const _MiniStack(this.media, this.items);
  final MediaRepository media;
  final List<MediaRecord> items;
  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const _SquareIcon(Icons.auto_awesome_mosaic_outlined, Color(0xff168b94))
      : SizedBox(
          width: 64,
          height: 45,
          child: Stack(
            children: [
              for (var i = 0; i < items.length; i++)
                Positioned(
                  left: 13.0 * i,
                  child: Transform.rotate(
                    angle: (i - 1) * .12,
                    child: Container(
                      width: 36,
                      height: 43,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: _card(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: MediaThumb(media, items[i].id),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
}

class _SkySettings extends StatelessWidget {
  const _SkySettings(this.app);
  final CleanerState app;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '外观',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Row(
                spacing: 6,
                children: [
                  for (final option in const [
                    (ThemeMode.system, Icons.brightness_auto_outlined, '跟随系统'),
                    (ThemeMode.light, Icons.wb_sunny_outlined, '浅色'),
                    (ThemeMode.dark, Icons.nightlight_outlined, '深色'),
                  ])
                    Expanded(
                      child: Material(
                        color: app.appearance == option.$1
                            ? _skyBlue.withValues(alpha: .12)
                            : _muted(context).withValues(alpha: .06),
                        shape: RoundedRectangleBorder(
                          side: BorderSide(
                            color: app.appearance == option.$1
                                ? _skyBlue
                                : Colors.transparent,
                          ),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: () => app.changeTheme(option.$1),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 10,
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  option.$2,
                                  color: app.appearance == option.$1
                                      ? _accent(context)
                                      : _muted(context),
                                  size: 18,
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  child: Text(
                                    option.$3,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: app.appearance == option.$1
                                          ? _accent(context)
                                          : _ink(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        SwitchListTile(
          value: app.protectFavorites,
          onChanged: app.changeProtection,
          title: const Text('批量操作时跳过收藏'),
          subtitle: const Text('保护应用内收藏及系统可识别的收藏照片和视频。'),
        ),
      ],
    ),
  );
}

Future<void> _monthSummary(
  BuildContext context,
  CleanerState app,
  Scope scope,
) async {
  final rows = await app.store.queue();
  final marked = rows.where((r) => r['month'] == scope.key.substring(6)).length;
  final kept = await app.store.count(scope);
  final remaining = await app.store.count(scope, unreviewedOnly: true);
  final progress = await app.store.reviewProgress(scope);
  final photos = await Future.wait([
    for (var i = 0; i < 3 && i < kept; i++) app.store.at(scope, i),
  ]);
  if (!context.mounted) return;
  final next = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_scopeName(scope)} · 本月回顾',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 20),
            if (photos.isNotEmpty)
              SizedBox(
                height: 146,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final photo in photos.whereType<MediaRecord>())
                        SizedBox(
                          child: Transform.rotate(
                            angle: (photos.indexOf(photo) - 1) * .09,
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: SizedBox(
                                  width: 90,
                                  height: 116,
                                  child: MediaThumb(app.media, photo.id),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              remaining == 0
                  ? '本月已整理完成'
                  : progress == null
                  ? '本月尚未开始整理'
                  : '浏览至第 ${(progress.position + 1).clamp(1, remaining)} 项',
              style: TextStyle(
                color: _ink(ctx),
                fontWeight: FontWeight.w700,
                fontSize: 19,
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                children: [
                  for (final stat in [
                    ('本月共计', kept + marked),
                    ('留在相册', kept),
                    ('待删除', marked),
                  ])
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '${stat.$2}',
                            style: TextStyle(
                              color: _ink(ctx),
                              fontWeight: FontWeight.w700,
                              fontSize: 21,
                            ),
                          ),
                          Text(
                            stat.$1,
                            style: TextStyle(color: _muted(ctx), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.pop(ctx, rows.isNotEmpty),
                child: Text(rows.isEmpty ? '返回本月' : '复核全部 ${rows.length} 项待删除'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (next == true && context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => QueueScreen(app)),
    );
  }
}

class _MonthShelf extends StatelessWidget {
  const _MonthShelf(this.app, {required this.header, required this.onOpen});
  final CleanerState app;
  final Widget header;
  final Future<void> Function(Widget) onOpen;
  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
    itemCount: app.months.length + 1,
    itemBuilder: (context, i) {
      if (i == 0) {
        return Column(
          children: [
            header,
            if (app.months.isEmpty)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Text('没有可显示的月份'),
              ),
          ],
        );
      }
      final entry = app.months[i - 1];
      final scope = Scope.month(entry.$1);
      return FutureBuilder<(MediaRecord?, ReviewProgress?)>(
        future: (app.store.at(scope, 0), app.store.reviewProgress(scope)).wait,
        builder: (context, s) {
          final cover = s.data?.$1;
          final progress = s.data?.$2;
          final caption = progress == null
              ? '未开始'
              : progress.total == 0
              ? '已整理'
              : '浏览至 ${((progress.position + 1) * 100 / progress.total).clamp(0, 100).floor()}%';
          return InkWell(
            onTap: () => onOpen(ScopeScreen(app, scope)),
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                children: [
                  SizedBox(
                    width:
                        (MediaQuery.textScalerOf(context).scale(17) * 4.65 + 4)
                            .clamp(95.0, 126.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _shortMonth(scope),
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.$2} 项',
                          style: TextStyle(color: _muted(context)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 110,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (cover != null)
                              MediaThumb(
                                app.media,
                                cover.id,
                                width: 680,
                                height: 340,
                              )
                            else
                              ColoredBox(color: _card(context)),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    caption,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
