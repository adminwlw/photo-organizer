part of 'main.dart';

class _CompareScreen extends StatefulWidget {
  const _CompareScreen(this.app, this.items, this.keeper);
  final CleanerState app;
  final List<MediaRecord> items;
  final MediaRecord keeper;
  @override
  State<_CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<_CompareScreen> {
  final left = TransformationController(), right = TransformationController();
  bool linked = true, syncing = false;
  late int a, b;
  final Map<String, int> fileSizes = {};
  bool changeLeft = true;
  @override
  void initState() {
    super.initState();
    b = widget.items.indexWhere((item) => item.id == widget.keeper.id);
    if (b < 0) b = 0;
    a = b == 0 ? 1 : 0;
    unawaited(_measure());
    left.addListener(() => _copy(left, right));
    right.addListener(() => _copy(right, left));
  }

  Future<void> _measure() async {
    final values = await widget.app.media.mediaSizes(
      widget.items.map((e) => e.id),
    );
    if (mounted) setState(() => fileSizes.addAll(values));
  }

  void _copy(TransformationController src, TransformationController dest) {
    if (!linked || syncing) return;
    syncing = true;
    dest.value = src.value.clone();
    syncing = false;
  }

  @override
  void dispose() {
    left.dispose();
    right.dispose();
    super.dispose();
  }

  Widget _pane(int i, TransformationController transform, String side) {
    final item = widget.items[i];
    return Expanded(
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  InteractiveViewer(
                    transformationController: transform,
                    maxScale: 6,
                    child: ColoredBox(
                      color: Colors.black,
                      child: MediaThumb(
                        widget.app.media,
                        item.id,
                        key: ValueKey('compare-${item.id}'),
                        fit: BoxFit.contain,
                        width: 1600,
                        height: 1600,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Chip(
                      label: Text(side),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.takenAt > 0
                        ? _formatMediaDateTime(item.takenAt).split(' ').last
                        : '时间未知',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _ink(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    (fileSizes[item.id] ?? 0) > 0
                        ? _formatResultBytes(fileSizes[item.id]!)
                        : item.width > 0
                        ? '${item.width} × ${item.height}'
                        : '大小未知',
                    style: TextStyle(fontSize: 12, color: _muted(context)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FilledButton.tonalIcon(
            key: ValueKey('keep-${item.id}'),
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              foregroundColor: _accent(context),
              backgroundColor: _night(context)
                  ? const Color(0xff223759)
                  : const Color(0xffe6efff),
              minimumSize: const Size.fromHeight(44),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => Navigator.pop(context, item),
            icon: const Icon(Icons.shield_outlined, size: 18),
            label: const Text('保留这张'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const _UnifiedAppBar(title: '双图对比'),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('本组 ${widget.items.length} 张')),
                const Text('同步缩放'),
                Switch(
                  value: linked,
                  onChanged: (v) {
                    setState(() => linked = v);
                    _copy(left, right);
                  },
                ),
              ],
            ),
            Expanded(
              child: Row(
                spacing: 8,
                children: [_pane(a, left, 'A'), _pane(b, right, 'B')],
              ),
            ),
            if (MediaQuery.sizeOf(context).height > 530) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('点缩略图替换 ${changeLeft ? "A" : "B"}'),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() => changeLeft = !changeLeft),
                    child: const Text('切换位置'),
                  ),
                ],
              ),
              SizedBox(
                height: 80,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () {
                      if (i != a && i != b) {
                        if (changeLeft) {
                          a = i;
                        } else {
                          b = i;
                        }
                        left.value = Matrix4.identity();
                        right.value = Matrix4.identity();
                        changeLeft = !changeLeft;
                      } else {
                        changeLeft = i == a;
                      }
                      setState(() {});
                    },
                    child: Container(
                      width: 72,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: i == a || i == b
                              ? _skyBlue
                              : Colors.transparent,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          MediaThumb(widget.app.media, widget.items[i].id),
                          if (i == a || i == b)
                            Align(
                              alignment: Alignment.topLeft,
                              child: ColoredBox(
                                color: _skyBlue,
                                child: Text(
                                  i == a ? ' A ' : ' B ',
                                  style: const TextStyle(color: Colors.white),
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
          ],
        ),
      ),
    ),
  );
}

class _QueueFocus extends StatelessWidget {
  const _QueueFocus({
    required this.app,
    required this.rows,
    required this.focus,
    required this.selected,
    required this.busy,
    required this.onFocus,
    required this.onPick,
    required this.onOpen,
    required this.onGroup,
  });
  final CleanerState app;
  final List<Map<String, Object?>> rows;
  final String focus;
  final Set<String> selected;
  final bool busy;
  final ValueChanged<String> onFocus, onPick, onOpen;
  final ValueChanged<List<String>> onGroup;
  @override
  Widget build(BuildContext context) {
    final byDay = <String, List<String>>{};
    final sorted = [...rows]
      ..sort(
        (a, b) => ((b['taken_at'] as int?) ?? 0).compareTo(
          (a['taken_at'] as int?) ?? 0,
        ),
      );
    for (final row in sorted) {
      final date = _formatMediaDate((row['taken_at'] as int?) ?? 0);
      (byDay[date] ??= []).add(row['media_id'] as String);
    }
    final groups = byDay.entries.toList();
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          if (box.maxHeight > 250)
            SizedBox(
              height: (box.maxHeight * .48).clamp(128.0, 400.0),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(15, 0, 15, 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GestureDetector(
                        onTap: busy ? null : () => onOpen(focus),
                        child: ColoredBox(
                          color: const Color(0xff101723),
                          child: MediaThumb(
                            app.media,
                            focus,
                            key: ValueKey('focus-$focus'),
                            width: 1200,
                            height: 1200,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: IconButton.filled(
                          key: const Key('queue-large-toggle'),
                          style: IconButton.styleFrom(
                            backgroundColor: selected.contains(focus)
                                ? _skyBlue
                                : Colors.black45,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: busy ? null : () => onPick(focus),
                          tooltip: selected.contains(focus) ? '取消勾选' : '勾选此项',
                          icon: Icon(
                            selected.contains(focus)
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: IconButton.filled(
                          key: const Key('queue-large-fullscreen'),
                          tooltip: '全屏查看',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black45,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: busy ? null : () => onOpen(focus),
                          icon: const Icon(
                            Icons.fullscreen,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: groups.length,
              itemBuilder: (context, i) {
                final list = groups[i].value;
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            groups[i].key,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: busy ? null : () => onGroup(list),
                          child: Text(
                            list.every(selected.contains) ? '取消当天' : '全选当天',
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      height: 86,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 5),
                        itemBuilder: (_, index) {
                          final id = list[index];
                          return GestureDetector(
                            onTap: busy
                                ? null
                                : () {
                                    if (box.maxHeight <= 250) {
                                      onOpen(id);
                                    } else {
                                      onFocus(id);
                                    }
                                  },
                            child: Container(
                              width: 72,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: id == focus
                                      ? _skyBlue
                                      : Colors.transparent,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  MediaThumb(app.media, id),
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: IconButton(
                                      onPressed: busy ? null : () => onPick(id),
                                      constraints:
                                          const BoxConstraints.tightFor(
                                            width: 36,
                                            height: 36,
                                          ),
                                      padding: EdgeInsets.zero,
                                      icon: _SelectionMarker(
                                        selected: selected.contains(id),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SpecialMedia extends StatefulWidget {
  const _SpecialMedia(this.app, this.scope);
  final CleanerState app;
  final Scope scope;
  @override
  State<_SpecialMedia> createState() => _SpecialMediaState();
}

class _SpecialMediaState extends State<_SpecialMedia> {
  final sizes = <String, int>{};
  final selected = <String>{};
  final protected = <String>{};
  List<MediaRecord> items = [];
  int cutoff = 0, minimum = 0, revision = 0;
  String sort = '大小';
  bool detailed = false;
  final videoGrid = ScrollController();
  @override
  void dispose() {
    videoGrid.dispose();
    super.dispose();
  }

  void _toggleAll(List<MediaRecord> list) {
    final available = list
        .map((e) => e.id)
        .where((id) => !protected.contains(id))
        .toSet();
    setState(() {
      if (selected.containsAll(available)) {
        selected.clear();
      } else {
        selected.addAll(available);
      }
    });
  }

  Widget _videoGrid(List<MediaRecord> list) {
    final labelHeight =
        MediaQuery.textScalerOf(context).scale(13).clamp(13.0, 21.0) + 16;
    return _DragSelectableGrid(
      gridKey: const PageStorageKey('video-grid'),
      controller: videoGrid,
      padding: const EdgeInsets.fromLTRB(10, 5, 10, 14),
      crossAxisCount: _queueColumns(MediaQuery.sizeOf(context).width),
      labelHeight: labelHeight,
      longPress: true,
      enabled: true,
      busy: busy || measuring,
      itemCount: list.length,
      selectionKeyBuilder: (index) =>
          ValueKey('video-select-${list[index].id}'),
      isSelected: (index) => selected.contains(list[index].id),
      canSelect: (index) => !protected.contains(list[index].id),
      onSelectionChanged: (indexes) => setState(() {
        selected
          ..clear()
          ..addAll(
            indexes
                .map((i) => list[i].id)
                .where((id) => !protected.contains(id)),
          );
      }),
      itemBuilder: (_, i) {
        final item = list[i], bytes = sizes[list[i].id] ?? 0;
        final marked = selected.contains(item.id);
        final sizeText = bytes > 0
            ? _formatResultBytes(bytes)
            : measuring
            ? '读取中…'
            : '大小未知';
        return Semantics(
          selected: marked,
          button: true,
          label: '视频，${_formatMediaDuration(item.duration)}，$sizeText',
          child: InkWell(
            key: ValueKey('video-cell-${item.id}'),
            borderRadius: BorderRadius.circular(12),
            onTap: busy ? null : () => _view(list, i),
            child: Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MediaThumb(
                          widget.app.media,
                          item.id,
                          width: 420,
                          height: 420,
                          fit: BoxFit.cover,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black45],
                              stops: [.56, 1],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: protected.contains(item.id)
                              ? const Tooltip(
                                  message: '已保护收藏',
                                  child: Icon(
                                    Icons.favorite_rounded,
                                    color: Color(0xffff527f),
                                    shadows: [
                                      Shadow(
                                        color: Colors.black54,
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                )
                              : _SelectionMarker(selected: marked),
                        ),
                        Positioned(
                          left: 6,
                          right: 6,
                          bottom: 6,
                          child: Row(
                            children: [
                              const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                              const Spacer(),
                              Flexible(
                                flex: 4,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: _VideoDurationBadge(item.duration),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (marked)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(width: 3, color: _skyBlue),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: labelHeight,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        sizeText,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: marked ? _accent(context) : _ink(context),
                        ),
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
  }

  bool loading = true, busy = false, measuring = false, failed = false;
  bool get videos => widget.scope == Scope.videos;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final run = ++revision;
    try {
      final records = await widget.app.store.list(widget.scope);
      final favorites = widget.app.protectFavorites
          ? await widget.app.store.favoriteIds()
          : <String>{};
      if (!mounted || run != revision) return;
      setState(() {
        items = records;
        selected.clear();
        protected
          ..clear()
          ..addAll(favorites);
        loading = false;
        failed = false;
        measuring = videos;
      });
      if (!videos) return;
      final known = <String, int>{};
      for (int i = 0; i < records.length; i += 48) {
        if (!mounted || run != revision) return;
        known.addAll(
          await widget.app.media.mediaSizes(
            records.skip(i).take(48).map((m) => m.id),
          ),
        );
      }
      if (mounted && run == revision) {
        setState(() {
          sizes
            ..clear()
            ..addAll(known);
          measuring = false;
        });
      }
    } catch (_) {
      if (mounted && run == revision) {
        setState(() {
          failed = true;
          loading = false;
          measuring = false;
        });
      }
    }
  }

  List<MediaRecord> _visible() {
    final when = DateTime.now()
        .subtract(Duration(days: cutoff))
        .millisecondsSinceEpoch;
    final result = items
        .where(
          (m) => videos
              ? minimum == 0 || (sizes[m.id] ?? 0) >= minimum * 1024 * 1024
              : cutoff == 0 || m.takenAt > 0 && m.takenAt < when,
        )
        .toList();
    if (videos && sort != '时间') {
      result.sort((a, b) {
        final rank = sort == '时长'
            ? b.duration.compareTo(a.duration)
            : (sizes[b.id] ?? 0).compareTo(sizes[a.id] ?? 0);
        return rank != 0 ? rank : b.takenAt.compareTo(a.takenAt);
      });
    }
    return result;
  }

  Future<void> _view(List<MediaRecord> list, int i) async {
    final before = selected.toSet();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewScreen(
          widget.app,
          widget.scope,
          source: list,
          initialIndex: i,
          includeReviewedSource: true,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (mounted) {
      setState(
        () => selected.addAll(
          _visible()
              .map((m) => m.id)
              .where((id) => before.contains(id) && !protected.contains(id)),
        ),
      );
    }
  }

  Future<void> _queue() async {
    if (busy || selected.isEmpty) return;
    setState(() => busy = true);
    try {
      final records = _visible().where((m) => selected.contains(m.id)).toList();
      final added = await widget.app.queueBatch(widget.scope, records);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 82),
          content: Text(_batchMessage(added.length, records.length)),
        ),
      );
      await _load();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _selector(MediaRecord item) {
    return protected.contains(item.id)
        ? const Tooltip(
            message: '已保护收藏',
            child: Icon(Icons.favorite, color: Colors.pink),
          )
        : IconButton(
            onPressed: busy || measuring
                ? null
                : () => setState(() {
                    if (!selected.remove(item.id)) selected.add(item.id);
                  }),
            icon: _SelectionMarker(selected: selected.contains(item.id)),
          );
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible();
    return Scaffold(
      appBar: _UnifiedAppBar(
        title: videos ? '视频' : '截图',
        actions: [
          if (videos)
            IconButton(
              key: const Key('video-layout'),
              tooltip: detailed ? '缩略图视图' : '详细列表',
              onPressed: busy
                  ? null
                  : () => setState(() => detailed = !detailed),
              icon: Icon(
                detailed ? Icons.grid_view_rounded : Icons.view_list_rounded,
                color: _accent(context),
              ),
            ),
          if (videos)
            PopupMenuButton<String>(
              tooltip: '排序',
              enabled: !busy && !measuring,
              initialValue: sort,
              onSelected: (s) {
                if (videoGrid.hasClients) videoGrid.jumpTo(0);
                setState(() => sort = s);
              },
              itemBuilder: (_) => [
                for (final name in ['大小', '时长', '时间'])
                  PopupMenuItem(value: name, child: Text('按$name排序')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
                child: Text(
                  '按$sort ↓',
                  style: TextStyle(color: _accent(context), fontSize: 14),
                ),
              ),
            ),
          if (!videos && selected.isNotEmpty)
            TextButton(
              onPressed: busy ? null : () => setState(selected.clear),
              child: const Text('取消'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final n
                      in videos ? [0, 100, 500, 1024] : [0, 30, 90, 365])
                    Material(
                      color: (videos ? minimum : cutoff) == n
                          ? _skyBlue
                          : _card(context),
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: busy || measuring
                            ? null
                            : () => setState(() {
                                if (videos) {
                                  if (videoGrid.hasClients) videoGrid.jumpTo(0);
                                  minimum = n;
                                } else {
                                  cutoff = n;
                                }
                                selected.clear();
                              }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          child: Text(
                            n == 0
                                ? '全部'
                                : videos
                                ? (n == 1024 ? '≥1 GB' : '≥$n MB')
                                : '早于 $n 天',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: (videos ? minimum : cutoff) == n
                                  ? Colors.white
                                  : _muted(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (videos)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        measuring
                            ? '正在读取文件大小…'
                            : '共 ${list.length} 项${_sizeSuffix(list.map((item) => item.id), sizes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _muted(context), fontSize: 13),
                      ),
                    ),
                    SizedBox(
                      height: 42,
                      child: selected.isNotEmpty
                          ? TextButton(
                              key: const Key('video-clear-selection'),
                              onPressed: busy
                                  ? null
                                  : () => setState(selected.clear),
                              child: const Text('取消选择'),
                            )
                          : Center(
                              child: Text(
                                widget.app.protectFavorites ? '跳过收藏' : '长按可多选',
                                style: TextStyle(
                                  color: _muted(context),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                    ),
                    if (list.isNotEmpty)
                      TextButton(
                        key: const Key('video-select-all'),
                        onPressed:
                            busy ||
                                measuring ||
                                list.every((e) => protected.contains(e.id))
                            ? null
                            : () => _toggleAll(list),
                        child: Text(
                          list.any((e) => !protected.contains(e.id)) &&
                                  list.every(
                                    (e) =>
                                        protected.contains(e.id) ||
                                        selected.contains(e.id),
                                  )
                              ? '取消全选'
                              : '全选',
                        ),
                      ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 5,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '共 ${list.length} 项',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: _muted(context)),
                      ),
                    ),
                    if (widget.app.protectFavorites)
                      Text(
                        '跳过收藏',
                        style: TextStyle(color: _accent(context), fontSize: 12),
                      ),
                  ],
                ),
              ),
            if (measuring) const LinearProgressIndicator(),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : failed
                  ? Center(
                      child: TextButton(
                        onPressed: _load,
                        child: const Text('重新加载'),
                      ),
                    )
                  : list.isEmpty
                  ? const Center(child: Text('没有符合条件的项目'))
                  : videos && !detailed
                  ? _videoGrid(list)
                  : videos
                  ? ListView.separated(
                      key: const PageStorageKey('video-details'),
                      padding: const EdgeInsets.all(14),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 7),
                      itemBuilder: (context, i) {
                        final item = list[i], size = sizes[list[i].id] ?? 0;
                        return Material(
                          key: ValueKey(item.id),
                          borderRadius: BorderRadius.circular(16),
                          color: _card(context),
                          child: InkWell(
                            onTap: busy ? null : () => _view(list, i),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 92,
                                    height: 76,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          MediaThumb(widget.app.media, item.id),
                                          Positioned(
                                            right: 4,
                                            bottom: 4,
                                            child: _VideoDurationBadge(
                                              item.duration,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          size == 0
                                              ? '大小未知'
                                              : _formatResultBytes(size),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 17,
                                          ),
                                        ),
                                        Text(
                                          _formatMediaDate(item.takenAt),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: _muted(context),
                                          ),
                                        ),
                                        if (item.width > 0)
                                          Text(
                                            '${item.width} × ${item.height}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: _muted(context),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  _selector(item),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 120,
                            crossAxisSpacing: 5,
                            mainAxisSpacing: 5,
                            childAspectRatio: .59,
                          ),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final item = list[i];
                        return GestureDetector(
                          onTap: busy ? null : () => _view(list, i),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                MediaThumb(
                                  widget.app.media,
                                  item.id,
                                  width: 360,
                                  height: 650,
                                  fit: BoxFit.contain,
                                ),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: _selector(item),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: _skyBlue,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: _muted(context),
                  disabledBackgroundColor: _night(context)
                      ? const Color(0xff263346)
                      : const Color(0xffe6edf7),
                ),
                onPressed: selected.isEmpty || busy ? null : _queue,
                icon: const Icon(Icons.delete_outline_rounded),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '加入待删除 ${selected.length} 项${videos ? _sizeSuffix(selected, sizes) : ""}',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
