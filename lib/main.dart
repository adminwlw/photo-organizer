import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import 'media_repository.dart';
import 'store.dart';
part 'sky.dart';
part 'organizer.dart';
part 'tutorial.dart';

const _systemBlue = Color(0xFF007AFF);
const _systemRed = Color(0xFFFF3B30);
const _systemBackground = Color(0xFFF4F7FC);
const _secondarySystemBackground = Color(0xFFFFFFFF);
const _primaryLabel = Color(0xFF142139);
const _secondaryLabel = Color(0xFF65758D);
const _tertiaryLabel = Color(0x4D3C3C43);
const _separator = Color(0x1F3C3C43);
const _appleGlass = Color(0x4DFFFFFF);
const _appleGlassBorder = Color(0x99FFFFFF);
const _appleGlassForeground = Color(0xE61C1C1E);
const _hardwareVolumeChannel = EventChannel(
  'com.sim360.albumcleaner/hardware_volume',
);
final Stream<void> _hardwareVolumeButtonEvents = _hardwareVolumeChannel
    .receiveBroadcastStream()
    .map((_) {});

enum DownSwipeAction { undo, none, pending, returnToAlbum }

extension on DownSwipeAction {
  ReviewAction? get reviewAction => switch (this) {
    DownSwipeAction.undo => null,
    DownSwipeAction.none => null,
    DownSwipeAction.pending => ReviewAction.pending,
    DownSwipeAction.returnToAlbum => null,
  };

  String get label => switch (this) {
    DownSwipeAction.undo => '撤回',
    DownSwipeAction.none => '无',
    DownSwipeAction.pending => '待定',
    DownSwipeAction.returnToAlbum => '返回相册',
  };
}

String _formatResultBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  final gb = bytes / (1024 * 1024 * 1024);
  if (gb >= 1) return '${gb.toStringAsFixed(gb >= 10 ? 1 : 2)} GB';
  final mb = bytes / (1024 * 1024);
  if (mb >= 1) return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  final kb = bytes / 1024;
  return '${kb.toStringAsFixed(kb >= 10 ? 0 : 1)} KB';
}

String _formatMediaDuration(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final remaining = seconds % 60;
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:'
        '${remaining.toString().padLeft(2, '0')}';
  }
  return '$minutes:${remaining.toString().padLeft(2, '0')}';
}

String _formatMediaDate(int milliseconds) {
  if (milliseconds <= 0) return '日期未知';
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  return '${date.year}年${date.month}月${date.day}日';
}

String _formatMediaDateTime(int milliseconds) {
  if (milliseconds <= 0) return '日期未知';
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${date.year}年${date.month}月${date.day}日 '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
}

String _formatSimilarityGeneratedAt(int milliseconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${date.year}/${twoDigits(date.month)}/${twoDigits(date.day)} '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
}

MediaRecord _mediaRecordFromAsset(String id, AssetEntity asset) => MediaRecord(
  id: id,
  takenAt: asset.createDateSecond == null ? 0 : asset.createDateSecond! * 1000,
  month: 'unknown',
  type: asset.type == AssetType.video ? 2 : 1,
  duration: asset.duration,
  screenshot: false,
  selfie: false,
  live: asset.isLivePhoto,
);

int _photoGridColumnCount(double logicalWidth) {
  const horizontalPadding = 40.0;
  const spacing = 6.0;
  const maxTileWidth = 100.0;
  final contentWidth = logicalWidth - horizontalPadding;
  return ((contentWidth + spacing) / (maxTileWidth + spacing)).ceil().clamp(
    3,
    8,
  );
}

int _albumGridColumnCount(double logicalWidth) {
  const horizontalPadding = 40.0;
  const spacing = 12.0;
  const maxTileWidth = 220.0;
  final contentWidth = logicalWidth - horizontalPadding;
  return ((contentWidth + spacing) / (maxTileWidth + spacing)).ceil().clamp(
    2,
    4,
  );
}

Future<Set<String>> _queuedMediaIds(AppStore store) async =>
    (await store.queue()).map((row) => row['media_id'] as String).toSet();

Future<List<MediaRecord>> _visibleAlbumRecords(
  MediaRepository media,
  AssetPathEntity path,
  Set<String> excludedIds,
) async {
  final records = await media.recordsForAlbum(path, (_, _) {});
  final visible = <String, MediaRecord>{};
  for (final record in records) {
    if (!excludedIds.contains(record.id)) {
      visible.putIfAbsent(record.id, () => record);
    }
  }
  return visible.values.toList();
}

Future<List<SystemAlbumSummary>> _loadVisibleSystemAlbums(
  CleanerState app,
) async {
  final summaries = await app.media.systemAlbums();
  final excludedIds = await _queuedMediaIds(app.store);
  if (excludedIds.isEmpty) return summaries;
  final result = <SystemAlbumSummary>[];
  for (final summary in summaries) {
    final visible = await _visibleAlbumRecords(
      app.media,
      summary.path,
      excludedIds,
    );
    if (visible.isEmpty) continue;
    result.add(
      SystemAlbumSummary(
        path: summary.path,
        count: visible.length,
        coverId: visible.first.id,
        group: summary.group,
      ),
    );
  }
  return result;
}

Future<List<SystemCategorySummary>> _loadVisibleSystemCategories(
  CleanerState app,
) async {
  final summaries = await app.media.systemCategories();
  final excludedIds = await _queuedMediaIds(app.store);
  if (excludedIds.isEmpty) return summaries;
  final result = <SystemCategorySummary>[];
  for (final summary in summaries) {
    final visible = await _visibleAlbumRecords(
      app.media,
      summary.path,
      excludedIds,
    );
    if (visible.isEmpty) continue;
    result.add(
      SystemCategorySummary(
        kind: summary.kind,
        label: summary.label,
        path: summary.path,
        count: visible.length,
        coverId: visible.first.id,
      ),
    );
  }
  return result;
}

double _appHeaderInset(BuildContext context) =>
    MediaQuery.paddingOf(context).top + 60;

const _immersiveHeaderPadding = EdgeInsets.fromLTRB(14, 8, 14, 14);

EdgeInsets _immersiveMediaPadding(BuildContext context) {
  final safeArea = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(16, safeArea.top + 64, 16, safeArea.bottom + 128);
}

class _SystemTopGradient extends StatelessWidget {
  const _SystemTopGradient({super.key, this.overMedia = false});

  final bool overMedia;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: _skyOverlay(context).copyWith(
      statusBarColor: Colors.transparent,
      systemStatusBarContrastEnforced: false,
    ),
    child: IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: FractionallySizedBox(
          widthFactor: 1,
          heightFactor: 1,
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: _night(context)
                        ? [
                            const Color(0xf0101723),
                            Color(overMedia ? 0xd4101723 : 0x00101723),
                          ]
                        : [const Color(0x99FFFFFF), const Color(0x00FFFFFF)],
                    stops: [0, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _GlassSurface extends StatelessWidget {
  const _GlassSurface({
    super.key,
    required this.child,
    this.color = _appleGlass,
    this.radius = 20,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final Color color;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0C173857),
          blurRadius: 13,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _night(context) && color == _appleGlass
                ? const Color(0xE91B2637)
                : color,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: _appleGlassBorder, width: 0.8),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    ),
  );
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    super.key,
    this.buttonKey,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.diameter = 42,
    this.iconSize = 20,
    this.color = _appleGlass,
    this.foregroundColor = _appleGlassForeground,
  });

  final Key? buttonKey;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final double diameter;
  final double iconSize;
  final Color color;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) => _GlassSurface(
    color: color,
    radius: diameter / 2,
    child: IconButton(
      key: buttonKey,
      tooltip: tooltip,
      onPressed: onPressed,
      color: _night(context) && foregroundColor == _appleGlassForeground
          ? Colors.white
          : foregroundColor,
      disabledColor: _night(context)
          ? const Color(0xff899bb3)
          : const Color(0x663C3C43),
      constraints: BoxConstraints.tightFor(width: diameter, height: diameter),
      padding: EdgeInsets.zero,
      icon: Icon(icon, size: iconSize),
    ),
  );
}

class _GlassActionButton extends StatelessWidget {
  const _GlassActionButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.foregroundColor = _appleGlassForeground,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) => _GlassSurface(
    radius: 26,
    child: TextButton.icon(
      key: buttonKey,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: onPressed == null
            ? null
            : foregroundColor == _systemRed
            ? Colors.white
            : _night(context)
            ? _accent(context)
            : const Color(0xff0a57cc),
        backgroundColor: foregroundColor == _systemRed
            ? const Color(0xFFC52E3C)
            : _night(context)
            ? const Color(0xff1d385a)
            : const Color(0xFFE5EFFF),
        disabledForegroundColor: _muted(context),
        disabledBackgroundColor: _night(context)
            ? const Color(0xff263346)
            : const Color(0xffe6edf7),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size.fromHeight(52),
        shape: const StadiumBorder(),
      ),
      icon: Icon(icon),
      label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    ),
  );
}

// The same route drives both directions, so cancelling returns to the exact
// photo and committing pops only the calling album (with its focus result).
class _PreviewRoute extends MaterialPageRoute<String> {
  _PreviewRoute({required super.builder});
  double? _side;

  @override
  bool get popGestureEnabled => false;

  void follow(double side, double progress) {
    if (!isCurrent) return;
    _side = side;
    controller!.value = (1 - progress).clamp(.01, .9999);
  }

  void cancelDrag() {
    if (isCurrent && _side != null) controller!.forward();
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (_, page) {
        if (animation.isCompleted) _side = null;
        final side = _side;
        final t = side == null
            ? Curves.easeOutCubic.transform(animation.value)
            : animation.value;
        return FractionalTranslation(
          key: const Key('preview-route-slide'),
          translation: Offset((1 - t) * (side ?? 1), 0),
          child: page,
        );
      },
    );
  }
}

class _AppleZoomableMedia extends StatefulWidget {
  const _AppleZoomableMedia({
    super.key,
    required this.child,
    this.surfaceKey,
    this.viewerKey,
    this.onSwipeUpdate,
    this.onSwipeEnd,
    this.onSwipeCancel,
    this.onZoomChanged,
    this.swipeEnabled = true,
    this.isSwipeBlocked,
  });

  final Widget child;
  final Key? surfaceKey;
  final Key? viewerKey;
  final ValueChanged<Offset>? onSwipeUpdate;
  final Future<void> Function(Velocity velocity)? onSwipeEnd;
  final VoidCallback? onSwipeCancel;
  final ValueChanged<bool>? onZoomChanged;
  final bool swipeEnabled;
  final bool Function()? isSwipeBlocked;

  @override
  State<_AppleZoomableMedia> createState() => _AppleZoomableMediaState();
}

class _AppleZoomableMediaState extends State<_AppleZoomableMedia>
    with SingleTickerProviderStateMixin {
  static const _doubleTapScale = 2.5;
  static const _maxScale = 5.0;

  final transformation = TransformationController();
  final pointers = <int>{};
  late final AnimationController animation;
  Animation<Matrix4>? matrixAnimation;
  VelocityTracker? velocityTracker;
  int? swipePointer;
  Offset? doubleTapPosition;
  double swipeDistance = 0;
  bool zoomed = false;
  bool swipeBlockedUntilPointerUp = false;
  Offset? edgeStart;
  double edgeSide = 0;
  double edgeDistance = 0;
  bool returning = false;
  _PreviewRoute? previewRoute;

  void _cancelEdge() {
    if (returning) previewRoute?.cancelDrag();
    edgeStart = null;
    returning = false;
    previewRoute = null;
  }

  void _startEdge(Offset position) {
    _cancelEdge();
    final width = MediaQuery.sizeOf(context).width;
    if (position.dx > 24 && position.dx < width - 24) return;
    final route = ModalRoute.of(context);
    if (route == null ||
        !route.isCurrent ||
        route.isFirst ||
        route.animation?.isCompleted != true) {
      return;
    }
    edgeStart = position;
    edgeSide = position.dx <= 24 ? 1 : -1;
    edgeDistance = 0;
    if (route is _PreviewRoute) previewRoute = route;
  }

  // Hold only edge starts until direction is clear. A vertical edge swipe
  // still belongs to normal review, and a second finger cancels the return.
  bool _moveEdge(Offset position) {
    final origin = edgeStart;
    if (origin == null) return false;
    final delta = position - origin;
    if (!returning) {
      if (delta.distance < 8) return true;
      if (delta.dx * edgeSide <= delta.dy.abs() * 1.25) {
        _cancelEdge();
        widget.onSwipeUpdate?.call(delta);
        return true;
      }
      returning = true;
    }
    final width = MediaQuery.sizeOf(context).width;
    edgeDistance = (delta.dx * edgeSide).clamp(0.0, width);
    previewRoute?.follow(edgeSide, edgeDistance / width);
    return true;
  }

  void _endEdge(Velocity velocity, bool active) {
    final speed = velocity.pixelsPerSecond;
    final inward = speed.dx * edgeSide;
    final threshold = (MediaQuery.sizeOf(context).width * .26).clamp(
      72.0,
      120.0,
    );
    final finish =
        active &&
        inward > -550 &&
        (edgeDistance >= threshold ||
            (edgeDistance >= 32 &&
                inward >= 750 &&
                inward > speed.dy.abs() * 1.2));
    if (!finish || ModalRoute.of(context)?.isCurrent != true) {
      _cancelEdge();
      return;
    }
    returning = false;
    _cancelEdge();
    unawaited(Navigator.maybePop(context));
  }

  @override
  void initState() {
    super.initState();
    animation =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
        )..addListener(() {
          final current = matrixAnimation;
          if (current == null) return;
          transformation.value = current.value;
          _syncZoom();
        });
  }

  @override
  void dispose() {
    animation.dispose();
    transformation.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _AppleZoomableMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.swipeEnabled && !widget.swipeEnabled) {
      _cancelEdge();
      swipeBlockedUntilPointerUp = true;
      swipePointer = null;
      velocityTracker = null;
      swipeDistance = 0;
      widget.onSwipeCancel?.call();
    }
  }

  void _syncZoom() {
    final next = transformation.value.getMaxScaleOnAxis() > 1.01;
    if (next == zoomed) return;
    zoomed = next;
    widget.onZoomChanged?.call(next);
    if (mounted) setState(() {});
  }

  void _animateTo(Matrix4 target) {
    animation.stop();
    matrixAnimation = Matrix4Tween(
      begin: transformation.value.clone(),
      end: target,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
    animation.forward(from: 0);
  }

  void _onDoubleTap() {
    if (zoomed) {
      _animateTo(Matrix4.identity());
      return;
    }
    final point = doubleTapPosition ?? Offset.zero;
    final target = Matrix4.diagonal3Values(_doubleTapScale, _doubleTapScale, 1)
      ..setTranslationRaw(
        -point.dx * (_doubleTapScale - 1),
        -point.dy * (_doubleTapScale - 1),
        0,
      );
    _animateTo(target);
  }

  void _pointerDown(PointerDownEvent event) {
    pointers.add(event.pointer);
    if (widget.isSwipeBlocked?.call() == true) {
      swipeBlockedUntilPointerUp = true;
      return;
    }
    if (pointers.length == 1 && !zoomed && widget.swipeEnabled) {
      _startEdge(event.position);
      swipePointer = event.pointer;
      swipeDistance = 0;
      velocityTracker = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.position);
      return;
    }
    if (pointers.length == 2 && swipePointer != null) {
      _cancelEdge();
      swipePointer = null;
      velocityTracker = null;
      swipeDistance = 0;
      widget.onSwipeCancel?.call();
    }
  }

  void _pointerMove(PointerMoveEvent event) {
    if (widget.isSwipeBlocked?.call() == true) {
      _cancelEdge();
      swipeBlockedUntilPointerUp = true;
      swipePointer = null;
      velocityTracker = null;
      swipeDistance = 0;
      return;
    }
    if (event.pointer != swipePointer ||
        pointers.length != 1 ||
        zoomed ||
        !widget.swipeEnabled ||
        swipeBlockedUntilPointerUp) {
      return;
    }
    velocityTracker?.addPosition(event.timeStamp, event.position);
    swipeDistance += event.delta.distance;
    if (_moveEdge(event.position)) return;
    widget.onSwipeUpdate?.call(event.delta);
  }

  void _pointerUp(PointerUpEvent event) {
    final blocked = swipeBlockedUntilPointerUp;
    final active =
        event.pointer == swipePointer &&
        !zoomed &&
        widget.swipeEnabled &&
        !blocked;
    velocityTracker?.addPosition(event.timeStamp, event.position);
    final velocity = velocityTracker?.getVelocity() ?? Velocity.zero;
    pointers.remove(event.pointer);
    if (pointers.isEmpty) swipeBlockedUntilPointerUp = false;
    swipePointer = null;
    velocityTracker = null;
    if (returning) {
      _endEdge(velocity, active);
    } else if (active && edgeStart == null && swipeDistance >= 2) {
      final callback = widget.onSwipeEnd;
      if (callback != null) unawaited(callback(velocity));
    }
    swipeDistance = 0;
  }

  void _pointerCancel(PointerCancelEvent event) {
    pointers.remove(event.pointer);
    if (pointers.isEmpty) swipeBlockedUntilPointerUp = false;
    if (event.pointer != swipePointer) return;
    _cancelEdge();
    swipePointer = null;
    velocityTracker = null;
    swipeDistance = 0;
    widget.onSwipeCancel?.call();
  }

  @override
  Widget build(BuildContext context) => Listener(
    key: widget.surfaceKey,
    behavior: HitTestBehavior.opaque,
    onPointerDown: _pointerDown,
    onPointerMove: _pointerMove,
    onPointerUp: _pointerUp,
    onPointerCancel: _pointerCancel,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTapDown: (details) => doubleTapPosition = details.localPosition,
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        key: widget.viewerKey,
        transformationController: transformation,
        minScale: 1,
        maxScale: _maxScale,
        panEnabled: zoomed,
        boundaryMargin: EdgeInsets.zero,
        onInteractionStart: (_) => animation.stop(),
        onInteractionUpdate: (_) => _syncZoom(),
        onInteractionEnd: (_) {
          if (transformation.value.getMaxScaleOnAxis() <= 1.01) {
            _animateTo(Matrix4.identity());
          } else {
            _syncZoom();
          }
        },
        child: SizedBox.expand(child: widget.child),
      ),
    ),
  );
}

class _SelectedNavIcon extends StatelessWidget {
  const _SelectedNavIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('home-selected-tab-circle'),
    width: 38,
    height: 38,
    decoration: const BoxDecoration(shape: BoxShape.circle),
    alignment: Alignment.center,
    child: Icon(
      icon,
      color: _night(context) ? _accent(context) : _systemBlue,
      size: 23,
    ),
  );
}

class _UnifiedAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _UnifiedAppBar({required this.title, this.subtitle, this.actions});

  final String title;
  final String? subtitle;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) => AppBar(
    key: const Key('media-gradient-app-bar'),
    primary: true,
    toolbarHeight: 60,
    centerTitle: true,
    automaticallyImplyLeading: false,
    forceMaterialTransparency: true,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    systemOverlayStyle: _skyOverlay(context).copyWith(
      statusBarColor: Colors.transparent,
      systemStatusBarContrastEnforced: false,
    ),
    titleTextStyle: TextStyle(
      color: _night(context) ? _ink(context) : _appleGlassForeground,
      fontSize: 17,
      fontWeight: FontWeight.w600,
    ),
    flexibleSpace: const _SystemTopGradient(
      key: Key('media-header-gradient'),
      overMedia: true,
    ),
    leadingWidth: 58,
    leading: Navigator.canPop(context)
        ? Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Center(
              child: _GlassIconButton(
                key: const Key('media-header-back'),
                tooltip: '返回',
                icon: Icons.arrow_back_ios_new_rounded,
                onPressed: () => Navigator.maybePop(context),
                diameter: 44,
                iconSize: 19,
              ),
            ),
          )
        : null,
    titleSpacing: Navigator.canPop(context) ? 0 : 16,
    title: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _ink(context),
            fontSize: 17,
            fontWeight: FontWeight.w600,
            height: 1.12,
          ),
        ),
        if (subtitle case final subtitle?) ...[
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _muted(context),
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ],
    ),
    actions: actions,
  );
}

class _HeaderSelectButton extends StatelessWidget {
  const _HeaderSelectButton({required this.selecting, required this.onPressed});

  final bool selecting;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: Center(
      child: _GlassSurface(
        radius: 18,
        child: TextButton(
          key: const Key('media-select-button'),
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: _night(context)
                ? _ink(context)
                : _appleGlassForeground,
            disabledForegroundColor: _night(context)
                ? const Color(0xff899bb3)
                : const Color(0x663C3C43),
            backgroundColor: Colors.transparent,
            minimumSize: const Size(62, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: Text(selecting ? '取消' : '选择'),
        ),
      ),
    ),
  );
}

class _HeaderBrowseButton extends StatelessWidget {
  const _HeaderBrowseButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Center(
      child: _GlassIconButton(
        tooltip: '左右滑动浏览',
        icon: Icons.swipe_rounded,
        onPressed: onPressed,
        diameter: 44,
        iconSize: 20,
      ),
    ),
  );
}

class _LivePhotoBadge extends StatelessWidget {
  const _LivePhotoBadge({this.showLabel = false});

  final bool showLabel;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: showLabel ? 8 : 5, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xB3000000),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: const Color(0x66FFFFFF)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.motion_photos_on_rounded,
          color: Colors.white,
          size: 15,
        ),
        if (showLabel) ...[
          const SizedBox(width: 4),
          const Text(
            '实况',
            style: TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ],
      ],
    ),
  );
}

List<Widget> _gridMediaLayers(
  MediaRepository media,
  MediaRecord item, {
  required bool selecting,
  required bool isSelected,
}) => [
  MediaThumb(media, item.id),
  if (item.live)
    Positioned(
      key: ValueKey('live-photo-marker-${item.id}'),
      left: 6,
      top: 6,
      child: const _LivePhotoBadge(),
    ),
  if (item.type == 2)
    Positioned(right: 7, bottom: 7, child: _VideoDurationBadge(item.duration)),
  if (selecting) ...[
    Positioned(right: 6, top: 6, child: _SelectionMarker(selected: isSelected)),
    if (isSelected)
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: _systemBlue, width: 3),
            ),
          ),
        ),
      ),
  ],
];

class _SelectionMarker extends StatelessWidget {
  const _SelectionMarker({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      color: selected ? _skyBlue : const Color(0x290A1836),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: selected
        ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
        : null,
  );
}

class _PendingActions extends StatelessWidget {
  const _PendingActions({
    required this.onKeep,
    required this.onQueue,
    this.batch = false,
  });
  final VoidCallback? onKeep, onQueue;
  final bool batch;
  @override
  Widget build(BuildContext context) {
    Widget button(bool keep) {
      final dark = _night(context);
      return Expanded(
        child: FilledButton(
          key: Key(
            keep
                ? (batch ? 'pending-keep-selected' : 'pending-restore-control')
                : (batch ? 'batch-queue-button' : 'sky-mark-delete'),
          ),
          onPressed: keep ? onKeep : onQueue,
          style: FilledButton.styleFrom(
            shape: const StadiumBorder(),
            minimumSize: const Size.fromHeight(50),
            foregroundColor: keep
                ? (dark ? const Color(0xff82ebca) : const Color(0xff00634f))
                : Colors.white,
            backgroundColor: keep
                ? (dark ? const Color(0xff153e38) : const Color(0xffddf6ed))
                : _skyBlue,
            disabledForegroundColor: _muted(context),
            disabledBackgroundColor: dark
                ? const Color(0xff263346)
                : const Color(0xffe6edf7),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  keep
                      ? Icons.check_circle_outline_rounded
                      : Icons.delete_outline_rounded,
                  size: 21,
                ),
                const SizedBox(width: 6),
                Text(
                  keep ? '保留' : '加入待删除',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [button(true), const SizedBox(width: 10), button(false)],
    );
  }
}

class _BatchQueueBar extends StatelessWidget {
  const _BatchQueueBar({
    required this.selectedCount,
    required this.busy,
    required this.onQueue,
    this.onKeep,
  });

  final int selectedCount;
  final bool busy;
  final VoidCallback onQueue;
  final VoidCallback? onKeep;

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: EdgeInsets.zero,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: ClipRect(
        key: const Key('batch-queue-bar'),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: 66,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            decoration: BoxDecoration(
              color: _night(context)
                  ? const Color(0xf0101723)
                  : const Color(0xE6F9F9F9),
              border: const Border(
                top: BorderSide(color: _separator, width: 0.5),
              ),
            ),
            child: onKeep != null
                ? _PendingActions(
                    batch: true,
                    onKeep: busy || selectedCount == 0 ? null : onKeep,
                    onQueue: busy || selectedCount == 0 ? null : onQueue,
                  )
                : SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('batch-queue-button'),
                      onPressed: busy || selectedCount == 0 ? null : onQueue,
                      style: FilledButton.styleFrom(
                        backgroundColor: _skyBlue,
                        foregroundColor: Colors.white,
                        disabledForegroundColor: _muted(context),
                        disabledBackgroundColor: _night(context)
                            ? const Color(0xff263346)
                            : const Color(0xffe6edf7),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text(busy ? '正在加入…' : '加入待删除 $selectedCount 项'),
                    ),
                  ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BootstrapApp());
}

class BootstrapApp extends StatefulWidget {
  const BootstrapApp({super.key, this.openStore, this.createMedia});

  final Future<AppStore> Function()? openStore;
  final MediaRepository Function()? createMedia;

  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  CleanerState? app;
  Object? error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() => error = null);
    try {
      final store = await (widget.openStore ?? AppStore.open)();
      if (!mounted) {
        await store.close();
        return;
      }
      setState(() {
        app = CleanerState(
          store,
          (widget.createMedia ?? MediaRepository.new)(),
        );
      });
    } catch (caught) {
      if (mounted) setState(() => error = caught);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = app;
    if (current != null) return CleanerApp(current);
    return _StartupScreen(error: error, onRetry: _open);
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '留影有序',
    debugShowCheckedModeBanner: false,
    home: _StartupBrand(error: error, onRetry: onRetry),
  );
}

class _StartupBrand extends StatelessWidget {
  const _StartupBrand({this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _systemBackground,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 84,
          child: _SystemTopGradient(key: Key('page-top-gradient')),
        ),
        SafeArea(
          child: Center(
            child: Column(
              key: const Key('startup-brand'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF35C9F2), Color(0xFF246BEB)],
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.photo_library_rounded,
                    color: Colors.white,
                    size: 46,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '留影有序',
                  style: TextStyle(
                    color: _primaryLabel,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                if (error == null)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else ...[
                  const Text(
                    '启动失败，请重试',
                    style: TextStyle(color: _secondaryLabel),
                  ),
                  const SizedBox(height: 8),
                  TextButton(onPressed: onRetry, child: const Text('重试')),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class CleanerState extends ChangeNotifier {
  CleanerState(this.store, this.media);
  final AppStore store;
  final MediaRepository media;
  bool ready = false;
  bool onboarded = false;
  bool scanning = false;
  bool scanFailed = false;
  int scanRevision = 0;
  int accessRevision = 0;
  bool checkingAccess = false;
  int _accessTicket = 0;
  Set<String>? _limitedIds;
  Future<void>? _activeScan;
  Future<Map<String, String>>? _submission;

  Future<Map<String, String>> submitReviewed(List<String> ids) async {
    if (_submission != null) throw StateError('删除确认尚未结束');
    final request = media.deleteReviewedMedia(store, ids);
    _submission = request;
    try {
      final result = await request;
      // Do not dismiss the result screen for our own confirmed removals.
      _limitedIds?.removeAll(result.keys.where((id) => result[id] == 'confirmedRemoved'));
      return result;
    } finally {
      _submission = null;
    }
  }

  PermissionState? permissionState;
  ThemeMode appearance = ThemeMode.system;
  bool protectFavorites = true;
  Future<void> changeTheme(ThemeMode mode) async {
    await store.setSetting('sky_theme', mode.name);
    appearance = mode;
    notifyListeners();
  }

  Future<void> changeProtection(bool value) async {
    await store.setSetting('protect_favorites', value ? '1' : '0');
    protectFavorites = value;
    notifyListeners();
  }

  Future<Set<String>> protectedIds(Iterable<String> ids) async {
    final protected = protectFavorites ? await store.favoriteIds() : <String>{};
    final targets = ids.toSet().difference(protected).toList();
    for (var index = 0; index < targets.length; index += 12) {
      await Future.wait(
        targets.skip(index).take(12).map((id) async {
          final asset = await media.readable(id);
          if (asset == null || (protectFavorites && asset.isFavorite)) {
            protected.add(id);
          }
        }),
      );
    }
    return protected;
  }

  Future<List<MediaRecord>> queueBatch(
    Scope scope,
    Iterable<MediaRecord> records,
  ) async {
    final items = records.toList();
    final protected = await protectedIds(items.map((i) => i.id));
    final accepted = items.where((i) => !protected.contains(i.id)).toList();
    await store.markBatch(accepted);
    return accepted;
  }

  DownSwipeAction downAction = DownSwipeAction.undo;
  List<(String, int)> months = [];
  MediaStorageSummary? storageSummary;
  Future<MediaStorageSummary>? _storageSummaryFuture;

  Future<MediaStorageSummary> loadStorageSummary(
    void Function(int, int) onProgress,
  ) async {
    final cached = storageSummary;
    if (cached != null) return cached;
    final pending = _storageSummaryFuture;
    if (pending != null) return pending;
    final request = media.storageSummary(onProgress);
    _storageSummaryFuture = request;
    try {
      final result = await request;
      if (identical(_storageSummaryFuture, request)) storageSummary = result;
      return result;
    } finally {
      if (identical(_storageSummaryFuture, request)) _storageSummaryFuture = null;
    }
  }

  void invalidateStorageSummary() {
    storageSummary = null;
    _storageSummaryFuture = null;
  }

  Future<void> initialize() async {
    final onboardedRequest = store.setting('onboarded');
    final downActionRequest = store.setting('down_swipe_action');
    final monthsRequest = store.months();
    final permissionRequest = _readAccess();
    appearance = switch (await store.setting('sky_theme')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    protectFavorites = await store.setting('protect_favorites') != '0';
    onboarded = await onboardedRequest == '1';
    downAction = switch (await downActionRequest) {
      'undo' || 'revoke' => DownSwipeAction.undo,
      'pending' || 'undecided' => DownSwipeAction.pending,
      'keep' || 'returnToAlbum' || 'skip' => DownSwipeAction.returnToAlbum,
      'none' => DownSwipeAction.none,
      _ => DownSwipeAction.undo,
    };
    months = await monthsRequest;
    permissionState = await permissionRequest;
    checkingAccess = onboarded && permissionState == PermissionState.limited;
    ready = true;
    notifyListeners();
  }

  Future<void> finishOnboarding({bool requestAccess = true}) async {
    await store.setSetting('onboarded', '1');
    if (requestAccess) await media.requestPermission();
    onboarded = true;
    await refresh(revalidate: true);
  }

  Future<void> requestPermission() async {
    await media.requestPermission();
    await refresh(revalidate: true);
  }

  Future<void> managePermission() async {
    await media.managePermission(permissionState!);
    await refresh(revalidate: true);
  }

  Future<void> setDownAction(DownSwipeAction action) async {
    await store.setSetting('down_swipe_action', action.name);
    downAction = action;
    notifyListeners();
  }

  Future<PermissionState> _readAccess() async {
    try {
      return await media.permission();
    } catch (_) {
      return PermissionState.denied;
    }
  }

  void _dropMediaViews() {
    accessRevision++;
    invalidateStorageSummary();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }

  Future<void> refresh({bool revalidate = false}) async {
    // Never let an existing library scan delay a permission check.
    final ticket = ++_accessTicket;
    if (revalidate && !checkingAccess) {
      checkingAccess = true;
      notifyListeners();
    }
    final next = await _readAccess();
    if (ticket != _accessTicket) return;
    final previous = permissionState;
    permissionState = next;
    if (previous != next) {
      _limitedIds = null;
      _dropMediaViews();
    }
    // A limited grant can change its contents without changing the enum.
    final wasChecking = checkingAccess;
    checkingAccess = next == PermissionState.limited;
    if (!next.hasAccess) {
      months = [];
      notifyListeners();
      return;
    }
    if (wasChecking || previous != next || checkingAccess) notifyListeners();
    final pending = _activeScan;
    if (pending != null) await pending;
    if (ticket != _accessTicket) return;
    final scan = _scanLibrary(ticket, next);
    _activeScan = scan;
    await scan;
    if (identical(_activeScan, scan)) _activeScan = null;
  }

  Future<void> _scanLibrary(int ticket, PermissionState access) async {
    scanning = true;
    scanFailed = false;
    try {
      // The native confirmation dialog can also trigger a foreground event.
      if (access == PermissionState.limited && _submission != null) {
        await _submission;
        if (ticket != _accessTicket) return;
      }
      await media.scan(store, (_) {});
      if (ticket != _accessTicket) return;
      final updated = await store.months();
      if (access == PermissionState.limited) {
        final ids = await store.indexedIds();
        final latest = await _readAccess();
        if (ticket != _accessTicket) return;
        if (latest != access) {
          _limitedIds = null;
          permissionState = latest;
          _dropMediaViews();
          return;
        }
        final old = _limitedIds;
        if (old != null && (old.length != ids.length || !old.containsAll(ids))) {
          _dropMediaViews();
        }
        _limitedIds = ids;
      }
      if (ticket != _accessTicket) return;
      months = updated;
      scanRevision++;
    } catch (_) {
      if (ticket != _accessTicket) return;
      scanFailed = true;
      if (access == PermissionState.limited) {
        _limitedIds = null;
        _dropMediaViews();
      }
    } finally {
      scanning = false;
      if (ticket == _accessTicket) {
        checkingAccess = false;
        notifyListeners();
      }
    }
  }

  bool get limitedIndexUnavailable =>
      permissionState == PermissionState.limited && _limitedIds == null;
}

class CleanerApp extends StatefulWidget {
  const CleanerApp(this.state, {super.key});
  final CleanerState state;

  @override
  State<CleanerApp> createState() => _CleanerAppState();
}

class _CleanerAppState extends State<CleanerApp> with WidgetsBindingObserver {
  bool _away = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    await widget.state.initialize();
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.state.onboarded &&
          widget.state.permissionState?.hasAccess == true) {
        unawaited(widget.state.refresh());
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.state.store.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.state.onboarded) return;
    final away = state != AppLifecycleState.resumed;
    if (!away) unawaited(widget.state.refresh(revalidate: true));
    if (_away != away) setState(() => _away = away);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.state,
    builder: (context, _) => MaterialApp(
      // Changing home alone leaves routes pushed above it visible.
      key: ValueKey(widget.state.accessRevision),
      builder: (context, navigator) {
        final shield = _away || widget.state.checkingAccess;
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              TickerMode(
                enabled: !shield,
                child: Offstage(offstage: shield, child: navigator),
              ),
              if (shield && !_away)
                const Center(child: CircularProgressIndicator()),
            ],
          ),
        );
      },
      title: '留影有序',
      themeMode: widget.state.appearance,
      darkTheme: _skyDarkTheme(),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: const ColorScheme.light(
          primary: _systemBlue,
          onPrimary: Colors.white,
          secondary: _systemBlue,
          onSecondary: Colors.white,
          surface: _secondarySystemBackground,
          onSurface: _primaryLabel,
          error: _systemRed,
          onError: Colors.white,
        ),
        scaffoldBackgroundColor: _systemBackground,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: _primaryLabel,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          toolbarHeight: 52,
          titleTextStyle: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: _primaryLabel,
          ),
        ),
        cardTheme: CardThemeData(
          color: _secondarySystemBackground,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _systemBlue,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 50),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: _systemBlue,
            backgroundColor: Colors.transparent,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _systemBlue,
            backgroundColor: _secondarySystemBackground,
            minimumSize: const Size(44, 50),
            side: const BorderSide(color: _separator),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            foregroundColor: _systemBlue,
            backgroundColor: _secondarySystemBackground,
            elevation: 0,
            minimumSize: const Size(44, 50),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: _systemBlue,
            minimumSize: const Size(44, 44),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: _separator,
          thickness: 0.5,
          space: 0.5,
        ),
        listTileTheme: const ListTileThemeData(
          iconColor: _systemBlue,
          textColor: _primaryLabel,
          minTileHeight: 56,
          contentPadding: EdgeInsets.symmetric(horizontal: 16),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: const Color(0xF2FFFFFF),
          surfaceTintColor: Colors.transparent,
          elevation: 18,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: _secondarySystemBackground,
          surfaceTintColor: Colors.transparent,
          showDragHandle: true,
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xE61C1C1E),
          contentTextStyle: TextStyle(color: Colors.white),
        ),
        checkboxTheme: CheckboxThemeData(
          shape: const CircleBorder(),
          fillColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? _systemBlue
                : Colors.transparent,
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          height: 52,
          backgroundColor: Colors.transparent,
          indicatorColor: Colors.transparent,
          iconTheme: WidgetStateProperty.fromMap({
            WidgetState.selected: IconThemeData(color: _systemBlue, size: 25),
            WidgetState.any: IconThemeData(color: _secondaryLabel, size: 24),
          }),
          labelTextStyle: WidgetStateProperty.fromMap({
            WidgetState.selected: TextStyle(
              color: _systemBlue,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
            WidgetState.any: TextStyle(
              color: _secondaryLabel,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          }),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: CupertinoPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          },
        ),
        useMaterial3: true,
      ),
      home: AnimatedBuilder(
        animation: widget.state,
        builder: (context, _) {
          final app = widget.state;
          if (!app.ready) {
            return const _StartupBrand();
          }
          if (!app.onboarded) {
            return OnboardingScreen(
              downAction: app.downAction,
              onSaveDownAction: app.setDownAction,
              onDone: app.finishOnboarding,
              onDefer: () => app.finishOnboarding(requestAccess: false),
            );
          }
          if (!app.permissionState!.hasAccess) return PermissionScreen(app);
          if (app.limitedIndexUnavailable) {
            return Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => app.refresh(revalidate: true),
                  child: const Text('无法核对已授权的照片，点此重试'),
                ),
              ),
            );
          }
          return HomeScreen(app);
        },
      ),
    ),
  );
}

class PermissionScreen extends StatelessWidget {
  const PermissionScreen(this.app, {super.key});
  final CleanerState app;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: const _UnifiedAppBar(title: '照片访问权限'),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 60, 28, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5F2FF),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(
                  Icons.photo_library_outlined,
                  color: _systemBlue,
                  size: 42,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                '允许访问照片',
                style: TextStyle(
                  color: _ink(context),
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '需要照片访问权限才能整理相册。你也可以只选择部分照片。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted(context),
                  fontSize: 17,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: app.requestPermission,
                  child: const Text('继续'),
                ),
              ),
              TextButton(
                onPressed: app.managePermission,
                child: const Text('前往系统设置'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

OnboardingScreen _tutorialTips(BuildContext context, CleanerState app) =>
    OnboardingScreen(
      startInTips: true,
      downAction: app.downAction,
      onSaveDownAction: app.setDownAction,
      onDone: () async {
        if (context.mounted) Navigator.pop(context);
      },
    );

List<Widget> _albumCaption(BuildContext context, SystemAlbumSummary album) => [
  const SizedBox(height: 8),
  Text(
    album.path.name.trim().isEmpty ? '未命名相册' : album.path.name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontWeight: FontWeight.w700),
  ),
  Text(
    '${album.count} 项',
    style: TextStyle(color: _muted(context), fontSize: 12),
  ),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen(this.app, {super.key});
  final CleanerState app;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  Future<List<SystemAlbumSummary>>? systemAlbums;
  late Future<List<SystemCategorySummary>> systemCategories;
  late Future<List<MediaRecord>> allMediaCover;
  late Future<List<int>> localCategoryCounts;
  late Future<SimilarPhotoStatus> similarPhotoStatus;
  late Future<_ResumeData> homeReview;
  bool byMonth = false;
  late Future<int> allCount;
  late Future<List<MediaRecord>> similarCover;
  late Future<List<Map<String, Object?>>> homeQueue;
  Future<int>? homePending;
  late int observedScanRevision;
  MediaStorageSummary? storage;
  bool storageLoading = false;
  int storageProcessed = 0;
  int storageTotal = 0;

  CleanerState get app => widget.app;

  @override
  void initState() {
    super.initState();
    storage = app.storageSummary;
    observedScanRevision = app.scanRevision;
    systemCategories = Platform.isIOS
        ? _loadSystemCategoriesAfterFirstFrame()
        : Future.value(const []);
    allMediaCover = _loadAllMediaCover();
    localCategoryCounts = _loadLocalCategoryCounts();
    similarPhotoStatus = _loadSimilarPhotoStatus();
    _reloadHomeShortcuts();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((homePending != null) != (app.downAction == DownSwipeAction.pending)) {
      _reloadPending();
    }
    if (observedScanRevision == app.scanRevision) return;
    observedScanRevision = app.scanRevision;
    app.invalidateStorageSummary();
    storage = null;
    allMediaCover = _loadAllMediaCover();
    localCategoryCounts = _loadLocalCategoryCounts();
    similarPhotoStatus = _loadSimilarPhotoStatus();
    _reloadHomeShortcuts();
    if (systemAlbums != null) systemAlbums = _loadVisibleSystemAlbums(app);
    if (Platform.isIOS) systemCategories = _loadVisibleSystemCategories(app);
  }

  Future<List<SystemCategorySummary>>
  _loadSystemCategoriesAfterFirstFrame() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return const [];
    return _loadVisibleSystemCategories(app);
  }

  void _ensureAlbumsLoaded() {
    systemAlbums ??= _loadVisibleSystemAlbums(app);
  }

  Future<List<MediaRecord>> _loadAllMediaCover() async => (await Future.wait([
    for (var index = 0; index < 4; index++) app.store.at(Scope.all, index),
  ])).whereType<MediaRecord>().toList();

  Future<List<int>> _loadLocalCategoryCounts() => Future.wait([
    app.store.count(Scope.screenshots),
    app.store.count(Scope.videos),
    app.store.count(Scope.selfies),
    app.store.count(Scope.live),
  ]);

  Future<SimilarPhotoStatus> _loadSimilarPhotoStatus() =>
      app.media.cachedSimilarPhotoStatus(app.store);

  void _reloadHomeShortcuts() {
    allCount = app.store.count(Scope.all);
    similarCover = similarPhotoStatus.then((status) => status.cover);
    homeReview = _resumeFor(app);
    homeQueue = app.store.queue();
    _reloadPending();
  }

  void _reloadPending() {
    homePending = app.downAction == DownSwipeAction.pending
        ? app.store.count(Scope.all, pendingOnly: true)
        : null;
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(
      context,
      screen is ReviewScreen
          ? _PreviewRoute(builder: (_) => screen)
          : MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) {
      setState(() {
        allMediaCover = _loadAllMediaCover();
        localCategoryCounts = _loadLocalCategoryCounts();
        similarPhotoStatus = _loadSimilarPhotoStatus();
        _reloadHomeShortcuts();
        if (systemAlbums != null) systemAlbums = _loadVisibleSystemAlbums(app);
        if (Platform.isIOS) {
          systemCategories = _loadVisibleSystemCategories(app);
        }
      });
    }
  }

  Future<void> _calculateStorage() async {
    if (storageLoading || storage != null) return;
    if (app.storageSummary case final cached?) {
      setState(() => storage = cached);
      return;
    }
    setState(() => storageLoading = true);
    try {
      final result = await app.loadStorageSummary((processed, total) {
        if (mounted) {
          setState(() {
            storageProcessed = processed;
            storageTotal = total;
          });
        }
      });
      if (mounted) setState(() => storage = result);
    } finally {
      if (mounted) setState(() => storageLoading = false);
    }
  }

  Future<void> _refreshAll() async {
    await app.refresh();
    if (!mounted) return;
    storageProcessed = 0;
    storageTotal = 0;
    if (tab == 2) await _calculateStorage();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    final gb = bytes / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(gb >= 10 ? 1 : 2)} GB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  }

  Widget _sectionTitle(
    String title, {
    String? subtitle,
    double topPadding = 22,
  }) => Padding(
    key: ValueKey('section-$title'),
    padding: EdgeInsets.fromLTRB(0, topPadding, 0, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(subtitle, style: TextStyle(color: _muted(context))),
          ),
      ],
    ),
  );

  Widget _brandHeader() => Row(
    key: const Key('home-brand'),
    children: [
      const _SkyMark(key: Key('home-brand-logo')),
      const SizedBox(width: 9),
      const Expanded(
        child: Text(
          '留影有序',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.55,
          ),
        ),
      ),
      _GlassIconButton(
        buttonKey: const Key('home-tutorial'),
        tooltip: '使用教程',
        icon: Icons.help_outline_rounded,
        foregroundColor: _night(context) ? _accent(context) : _systemBlue,
        diameter: 40,
        iconSize: 21,
        onPressed: () => _open(_tutorialTips(context, app)),
      ),
    ],
  );

  Widget _scopeTile(
    Scope scope,
    IconData icon, {
    int? knownCount,
    String? title,
  }) => FutureBuilder<int>(
    future: knownCount == null
        ? app.store.count(scope)
        : Future.value(knownCount),
    builder: (context, count) => _compactCategoryTile(
      key: ValueKey('scope-${scope.key}'),
      icon: icon,
      label: title ?? scope.label,
      count: count.data,
      onTap: () => scope == Scope.videos
          ? _openCategory(scope)
          : _open(ScopeScreen(app, scope)),
    ),
  );

  Widget _tileGrid(List<Widget> children) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: ColoredBox(
      color: _card(context),
      child: Column(
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) const Divider(indent: 56),
            children[index],
          ],
        ],
      ),
    ),
  );

  Widget _queueCard() => FutureBuilder<List<Map<String, Object?>>>(
    future: app.store.queue(),
    builder: (context, queue) => Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        leading: const Icon(Icons.inbox_outlined, size: 22),
        title: const Text(
          '待删除',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              queue.hasData ? '${queue.data!.length} 项' : '读取中',
              style: TextStyle(color: _muted(context)),
            ),
            const Icon(Icons.chevron_right, size: 19),
          ],
        ),
        onTap: () => _open(QueueScreen(app)),
      ),
    ),
  );

  Widget _pendingQueueCard() => FutureBuilder<int>(
    future: homePending,
    builder: (context, count) => Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 12,
        ),
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFFFF5E8),
          child: Icon(Icons.schedule_outlined, color: Color(0xFFC76A00)),
        ),
        title: const Text(
          '待定队列',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(count.hasData ? '${count.data} 项待稍后决定' : '正在读取'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () =>
            _open(ScopeScreen(app, Scope.all, initialPendingOnly: true)),
      ),
    ),
  );

  Widget _homeHeader() => _SkyShortcuts(
    key: const Key('home-shortcuts'),
    app: app,
    resume: homeReview,
    queue: homeQueue,
    pending: homePending,
    onOpen: _open,
  );

  String _categoryLabel(SystemCategorySummary category) => systemCategoryLabel(
    category.kind,
    providerLabel: category.label,
    languageCode: ui.PlatformDispatcher.instance.locale.languageCode,
  );

  IconData _categoryIcon(SystemCategoryKind kind) => switch (kind) {
    SystemCategoryKind.generic => Icons.auto_awesome_outlined,
    SystemCategoryKind.panoramas => Icons.panorama_horizontal_outlined,
    SystemCategoryKind.videos => Icons.play_circle_outline,
    SystemCategoryKind.favorites => Icons.favorite_border_rounded,
    SystemCategoryKind.timelapses => Icons.timelapse_rounded,
    SystemCategoryKind.recentlyAdded => Icons.update_rounded,
    SystemCategoryKind.bursts => Icons.burst_mode_outlined,
    SystemCategoryKind.slowMotion => Icons.slow_motion_video_rounded,
    SystemCategoryKind.screenshots => Icons.screenshot_outlined,
    SystemCategoryKind.live => Icons.motion_photos_on_outlined,
    SystemCategoryKind.selfies => Icons.face_outlined,
    SystemCategoryKind.depthEffect => Icons.blur_on_rounded,
    SystemCategoryKind.animated => Icons.animation_rounded,
    SystemCategoryKind.longExposures => Icons.shutter_speed_rounded,
    SystemCategoryKind.raw => Icons.raw_on_outlined,
    SystemCategoryKind.cinematic => Icons.movie_filter_outlined,
    SystemCategoryKind.spatial => Icons.view_in_ar_outlined,
    SystemCategoryKind.screenRecordings => Icons.screen_share_outlined,
    SystemCategoryKind.receipts => Icons.receipt_long_outlined,
    SystemCategoryKind.handwriting => Icons.draw_outlined,
    SystemCategoryKind.illustrations => Icons.brush_outlined,
    SystemCategoryKind.qrCodes => Icons.qr_code_rounded,
  };

  Widget _systemCategoryTile(SystemCategorySummary category) {
    final label = _categoryLabel(category);
    return _compactCategoryTile(
      key: ValueKey('category-${category.kind.name}'),
      icon: _categoryIcon(category.kind),
      label: label,
      count: category.count,
      onTap: () => switch (category.kind) {
        SystemCategoryKind.videos => _openCategory(Scope.videos),
        SystemCategoryKind.screenshots => _openCategory(Scope.screenshots),
        _ => _open(
          SystemAlbumScreen(
            app,
            SystemAlbumSummary(
              path: category.path,
              count: category.count,
              coverId: category.coverId,
              group: SystemAlbumGroup.smart,
            ),
            title: label,
          ),
        ),
      },
    );
  }

  Widget _compactCategoryTile({
    required Key key,
    required IconData icon,
    required String label,
    required int? count,
    required VoidCallback onTap,
    String? countText,
    Color accent = _systemBlue,
  }) => _SkyTile(
    key: key,
    icon: icon,
    label: label,
    count: countText ?? (count == null ? '读取中' : '$count 项'),
    onTap: onTap,
    accent: accent,
  );

  Widget _allMediaCoverCell(MediaRecord item, int index) => ClipRect(
    child: ColoredBox(
      key: ValueKey('all-media-cover-cell-$index'),
      color: Colors.white,
      child: Stack(
        fit: StackFit.expand,
        children: [
          MediaThumb(
            app.media,
            item.id,
            key: ValueKey('all-media-cover-${item.id}'),
            width: 520,
            height: 260,
          ),
          if (item.type == 2)
            Center(
              child: Container(
                key: ValueKey('all-media-cover-video-marker-${item.id}'),
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: Color(0x99000000),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _allMediaMosaic(List<MediaRecord> items) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 4.0;
      final sideWidth = constraints.maxWidth * 0.36;
      final mainWidth = constraints.maxWidth - sideWidth - gap;
      final sideHeight = (constraints.maxHeight - gap) / 2;
      Widget cell(int index) => index < items.length
          ? _allMediaCoverCell(items[index], index)
          : const ColoredBox(
              color: Color(0xFFEAF2FF),
              child: Icon(
                Icons.image_outlined,
                color: Color(0xFFAAC3F8),
                size: 24,
              ),
            );
      return Stack(
        key: const Key('all-media-art-mosaic'),
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: mainWidth,
            child: cell(0),
          ),
          Positioned(
            right: 0,
            top: 0,
            width: sideWidth,
            height: sideHeight,
            child: cell(1),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            width: sideWidth,
            height: sideHeight,
            child: cell(2),
          ),
        ],
      );
    },
  );

  Widget _allMediaCategoryTile() => InkWell(
    key: const ValueKey('category-all'),
    borderRadius: BorderRadius.circular(16),
    onTap: () => _open(ScopeScreen(app, Scope.all)),
    child: Column(
      key: const Key('home-all-media-card'),
      children: [
        _skyHeading(
          '全部照片与视频',
          FutureBuilder<int>(
            future: allCount,
            builder: (_, snapshot) => _skyLink(
              snapshot.hasData ? '${snapshot.data} 项' : '读取中',
              subtle: true,
            ),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: SizedBox(
            height: 96,
            child: FutureBuilder<List<MediaRecord>>(
              future: allMediaCover,
              builder: (_, s) {
                final items = s.data ?? [];
                if (items.isEmpty) {
                  return const ColoredBox(
                    color: Color(0x192579F2),
                    child: Center(child: Icon(Icons.photo_library_outlined)),
                  );
                }
                return Row(
                  key: const Key('all-media-strip'),
                  spacing: 4,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: SizedBox.expand(
                          child: _allMediaCoverCell(items[i], i),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
  Widget _similarCategoryTile() => FutureBuilder<SimilarPhotoStatus>(
    future: similarPhotoStatus,
    builder: (context, s) {
      final v = s.data;
      final label = v == null
          ? '读取中'
          : !v.hasAnalysis
          ? '点击分析'
          : v.needsUpdate
          ? '可更新'
          : v.photoCount == 0
          ? (v.hasGroups ? '已整理完' : '未发现')
          : '${v.groupCount} 组 · ${v.photoCount} 张';
      return _SkyTile(
        key: const ValueKey('category-similar'),
        icon: Icons.auto_awesome_mosaic_outlined,
        label: '相似照片',
        count: label,
        preview: FutureBuilder<List<MediaRecord>>(
          future: similarCover,
          builder: (_, images) =>
              _MiniStack(app.media, images.data ?? const []),
        ),
        onTap: () => _open(SimilarPhotosScreen(app)),
      );
    },
  );
  Widget _compactCategoryList(List<Widget> children) => LayoutBuilder(
    builder: (context, box) {
      final single =
          box.maxWidth < 295 || MediaQuery.textScalerOf(context).scale(14) > 18;
      final cols = single
          ? 1
          : box.maxWidth >= 680
          ? 4
          : 2;
      return Wrap(
        key: const Key('category-grid'),
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final child in children)
            SizedBox(
              width: (box.maxWidth - 10 * (cols - 1)) / cols,
              child: child,
            ),
        ],
      );
    },
  );
  void _openCategory(Scope category) {
    _open(
      category == Scope.videos || category == Scope.screenshots
          ? _SpecialMedia(app, category)
          : ScopeScreen(app, category),
    );
  }

  Widget _categoryGrid() {
    if (!Platform.isIOS) {
      const categories = [
        (Scope.screenshots, Icons.screenshot_outlined, Color(0xff8054DA)),
        (Scope.videos, Icons.videocam_outlined, Color(0xff008f8b)),
        (Scope.selfies, Icons.face_outlined, Color(0xffe8567e)),
        (Scope.live, Icons.motion_photos_on_outlined, Color(0xff1269ee)),
      ];
      return FutureBuilder<List<int>>(
        future: localCategoryCounts,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final counts = snapshot.data!;
          return _compactCategoryList([
            for (var index = 0; index < categories.length; index++)
              if (counts[index] > 0)
                _compactCategoryTile(
                  key: ValueKey('category-${categories[index].$1.key}'),
                  icon: categories[index].$2,
                  label: categories[index].$1.label,
                  count: counts[index],
                  accent: categories[index].$3,
                  onTap: () => _openCategory(categories[index].$1),
                ),
          ]);
        },
      );
    }
    return FutureBuilder<List<SystemCategorySummary>>(
      future: systemCategories,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final categories = snapshot.data ?? const <SystemCategorySummary>[];
        return _compactCategoryList([...categories.map(_systemCategoryTile)]);
      },
    );
  }

  Widget _home() => ListView(
    key: const Key('home-scroll'),
    padding: const EdgeInsets.only(top: 4, bottom: 112),
    children: [
      Padding(
        key: const Key('home-root-header'),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: _brandHeader(),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: _homeHeader(),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (app.scanFailed)
              Card(
                child: ListTile(
                  title: const Text('相册读取失败'),
                  trailing: TextButton(
                    onPressed: app.refresh,
                    child: const Text('重试'),
                  ),
                ),
              ),
            if (app.permissionState == PermissionState.limited)
              Card(
                child: ListTile(
                  title: const Text('当前仅整理已授权的媒体'),
                  trailing: TextButton(
                    onPressed: app.managePermission,
                    child: const Text('扩充范围'),
                  ),
                ),
              ),
            _allMediaCategoryTile(),
            _skyHeading(
              '分类整理',
              InkWell(
                onTap: () {
                  _ensureAlbumsLoaded();
                  setState(() {
                    tab = 1;
                    byMonth = true;
                  });
                },
                child: _skyLink('按月整理', icon: Icons.calendar_month_outlined),
              ),
            ),
            _similarCategoryTile(),
            const SizedBox(height: 10),
            _categoryGrid(),
            if (Platform.isAndroid)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Text(
                  '自拍及动态照片可在“全部照片与视频”中查看。',
                  style: TextStyle(color: _muted(context), fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _albumCard(SystemAlbumSummary album) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => _open(SystemAlbumScreen(app, album)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 1.2,
            child: album.coverId == null
                ? const ColoredBox(
                    color: Color(0xFFEAF0FF),
                    child: Icon(
                      Icons.photo_library_outlined,
                      color: _systemBlue,
                    ),
                  )
                : MediaThumb(app.media, album.coverId!),
          ),
        ),
        ..._albumCaption(context, album),
      ],
    ),
  );

  Widget _albumGrid(
    String title,
    List<SystemAlbumSummary> albums, {
    Key? key,
    double topPadding = 22,
  }) {
    if (albums.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(title, topPadding: topPadding),
        GridView.builder(
          key: key,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: albums.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _albumGridColumnCount(
              MediaQuery.sizeOf(context).width,
            ),
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
            childAspectRatio: 0.84,
          ),
          itemBuilder: (context, index) => _albumCard(albums[index]),
        ),
      ],
    );
  }

  Widget _albumAllMediaHero() => FutureBuilder<int>(
    future: app.store.count(Scope.all),
    builder: (context, count) => Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('album-all-media-hero'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _open(ScopeScreen(app, Scope.all)),
        child: Ink(
          height: 118,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _card(context),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 90,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: FutureBuilder<List<MediaRecord>>(
                    future: allMediaCover,
                    builder: (context, snapshot) =>
                        _allMediaMosaic(snapshot.data ?? const []),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '全部照片与视频',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      count.hasData ? '${count.data} 项' : '读取中',
                      style: TextStyle(color: _muted(context), fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: _muted(context),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _albumCategories() => FutureBuilder<List<SystemAlbumSummary>>(
    future: systemAlbums,
    builder: (context, snapshot) {
      final albums = snapshot.data ?? const <SystemAlbumSummary>[];
      final personal = albums
          .where((album) => album.group == SystemAlbumGroup.album)
          .toList();
      final people = albums
          .where((album) => album.group == SystemAlbumGroup.people)
          .toList();
      final smart = albums
          .where((album) => album.group == SystemAlbumGroup.smart)
          .toList();
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 112),
        children: [
          _albumTitle(),
          const SizedBox(height: 16),
          _albumAllMediaHero(),
          if (snapshot.connectionState == ConnectionState.waiting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 26),
              child: Center(child: CircularProgressIndicator()),
            ),
          _albumGrid('手机相册', personal, key: const Key('system-album-grid')),
          _albumGrid('人物', people),
          _albumGrid('系统分类', smart, topPadding: 6),
          if (!Platform.isIOS) ...[
            _sectionTitle('媒体类型'),
            _tileGrid([
              _scopeTile(Scope.screenshots, Icons.screenshot_outlined),
              _scopeTile(Scope.videos, Icons.play_circle_outline),
            ]),
          ],
        ],
      );
    },
  );

  Widget _albumTitle() => Row(
    children: [
      const Expanded(
        child: Text(
          '相册',
          key: Key('albums-large-title'),
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
      ),
      Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: _night(context)
              ? const Color(0xff263346)
              : const Color(0xffe6effc),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            for (final by in [true, false])
              Material(
                color: byMonth == by ? _card(context) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => byMonth = by),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8,
                    ),
                    child: Text(
                      by ? '按月' : '相簿',
                      style: TextStyle(
                        fontSize: 13,
                        color: byMonth == by
                            ? _accent(context)
                            : _muted(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
  Widget _albums() {
    if (byMonth) return _MonthShelf(app, header: _albumTitle(), onOpen: _open);
    _ensureAlbumsLoaded();
    return _albumCategories();
  }

  List<(String, int?, Color)> _storageMetrics() {
    final metrics = <(String, int?, Color)>[
      ('照片', storage?.photoBytes, _systemBlue),
      ('视频', storage?.videoBytes, const Color(0xFFFF9B37)),
      ('截图', storage?.screenshotBytes, const Color(0xFF7C4DFF)),
      ('实况', storage?.liveBytes, const Color(0xFF2F8A67)),
    ];
    metrics.sort((left, right) => (right.$2 ?? 0).compareTo(left.$2 ?? 0));
    return metrics;
  }

  Widget _storageOverview() {
    final metrics = _storageMetrics();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '相册空间',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text(
              storage != null
                  ? _formatBytes(storage!.totalBytes)
                  : storageLoading
                  ? '正在计算授权媒体…'
                  : '等待计算',
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            if (storageLoading)
              LinearProgressIndicator(
                value: storageTotal == 0
                    ? null
                    : storageProcessed / storageTotal,
                borderRadius: BorderRadius.circular(8),
              )
            else if (storage != null && storage!.totalBytes > 0)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Row(
                  children: [
                    for (final metric in metrics)
                      if ((metric.$2 ?? 0) > 0)
                        Expanded(
                          flex: metric.$2!,
                          child: ColoredBox(
                            color: metric.$3,
                            child: const SizedBox(height: 14),
                          ),
                        ),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _storageMetric(
                    metrics[0].$1,
                    metrics[0].$2,
                    metrics[0].$3,
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(
                  child: _storageMetric(
                    metrics[1].$1,
                    metrics[1].$2,
                    metrics[1].$3,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _storageMetric(
                    metrics[2].$1,
                    metrics[2].$2,
                    metrics[2].$3,
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(
                  child: _storageMetric(
                    metrics[3].$1,
                    metrics[3].$2,
                    metrics[3].$3,
                  ),
                ),
              ],
            ),
            if (storage?.unknownItems case final unknown? when unknown > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '$unknown 项暂时无法取得大小，以上为当前授权范围的估算值。',
                  style: TextStyle(color: _muted(context), fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _storageMetric(String label, int? bytes, Color color) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 7),
      Text(label, style: const TextStyle(color: Color(0xFF565D69))),
      const Spacer(),
      Text(
        bytes == null ? '计算中' : _formatBytes(bytes),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ],
  );

  Widget _more() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 112),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Expanded(
            child: Text(
              '我的',
              key: Key('profile-large-title'),
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: '整理设置',
            onPressed: () => _open(SettingsScreen(app)),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _storageOverview(),
      _sectionTitle('待处理'),
      _queueCard(),
      if (app.downAction == DownSwipeAction.pending) ...[
        const SizedBox(height: 12),
        _pendingQueueCard(),
      ],
      _sectionTitle('偏好与帮助'),
      Card(
        margin: EdgeInsets.zero,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('整理设置'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '下滑${app.downAction.label}',
                    style: TextStyle(fontSize: 12, color: _muted(context)),
                  ),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
              onTap: () => _open(SettingsScreen(app)),
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('使用教程'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(_tutorialTips(context, app)),
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('管理照片权限'),
              trailing: const Icon(Icons.chevron_right),
              onTap: app.managePermission,
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(
          '照片仅在本机读取',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted(context), fontSize: 12),
        ),
      ),
    ],
  );

  Widget _tabBody() => AnimatedSwitcher(
    duration: const Duration(milliseconds: 240),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.035, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
    child: RefreshIndicator(
      key: ValueKey(tab),
      onRefresh: _refreshAll,
      child: switch (tab) {
        0 => _home(),
        1 => _albums(),
        _ => _more(),
      },
    ),
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: _skyOverlay(context).copyWith(
      statusBarColor: Colors.transparent,
      systemStatusBarContrastEnforced: false,
    ),
    child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (tab == 0)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topRight,
                    radius: 1.0,
                    colors: _night(context)
                        ? const [Color(0xFF193E6B), Color(0xFF101723)]
                        : const [Color(0xFFC9E7FF), Color(0xFFF4F7FC)],
                  ),
                ),
              ),
            ),
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 84,
            child: _SystemTopGradient(key: Key('page-top-gradient')),
          ),
          SafeArea(bottom: false, child: _tabBody()),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: _GlassSurface(
          key: const Key('home-glass-nav'),
          radius: 30,
          color: _night(context)
              ? const Color(0xF41B2637)
              : const Color(0xfaffffff),
          child: Stack(
            children: [
              NavigationBar(
                height: 62,
                selectedIndex: tab,
                onDestinationSelected: (index) {
                  if (index == 1) _ensureAlbumsLoaded();
                  setState(() => tab = index);
                  if (index == 2) _calculateStorage();
                },
                backgroundColor: Colors.transparent,
                elevation: 0,
                destinations: const [
                  NavigationDestination(
                    key: Key('home-tab'),
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: _SelectedNavIcon(Icons.home_rounded),
                    label: '首页',
                  ),
                  NavigationDestination(
                    key: Key('albums-tab'),
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: _SelectedNavIcon(Icons.grid_view_rounded),
                    label: '相册',
                  ),
                  NavigationDestination(
                    key: Key('profile-tab'),
                    icon: Icon(Icons.person_outline_rounded),
                    selectedIcon: _SelectedNavIcon(Icons.person_rounded),
                    label: '我的',
                  ),
                ],
              ),
              const Positioned(
                key: Key('home-glass-reflection'),
                left: 24,
                right: 24,
                top: 1,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0x00FFFFFF),
                        Color(0xFFFFFFFF),
                        Color(0x00FFFFFF),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// Picking, auto scrolling and restoring an anchor all use the same section
// geometry so switching between browse and multi-select cannot move the tiles.
class _PhotoDay {
  const _PhotoDay(this.label, this.start, this.count);
  final String label;
  final int start, count;
  static const header = 44.0;
  double height(int columns, double stride) =>
      header + ((count + columns - 1) ~/ columns) * stride - 4;

  static List<_PhotoDay> group(List<MediaRecord> records) {
    final result = <_PhotoDay>[];
    var start = 0;
    while (start < records.length) {
      final label = _formatMediaDate(records[start].takenAt);
      var end = start + 1;
      while (end < records.length &&
          _formatMediaDate(records[end].takenAt) == label) {
        end++;
      }
      result.add(
        _PhotoDay(
          label.replaceFirst(RegExp(r'^\d{4}年'), ''),
          start,
          end - start,
        ),
      );
      start = end;
    }
    return result;
  }
}

// Both selection grids scroll at the same rate near the viewport edges.
bool _scrollSelectionAtEdge(
  ScrollController controller,
  RenderBox box,
  Offset position,
) {
  final local = box.globalToLocal(position);
  const edge = 72.0;
  double delta = 0;
  if (local.dy < edge) {
    delta = -((edge - local.dy) / edge * 14).clamp(3, 14).toDouble();
  } else if (local.dy > box.size.height - edge) {
    delta = ((local.dy - (box.size.height - edge)) / edge * 14)
        .clamp(3, 14)
        .toDouble();
  }
  if (delta == 0) return false;
  final next = (controller.offset + delta)
      .clamp(
        controller.position.minScrollExtent,
        controller.position.maxScrollExtent,
      )
      .toDouble();
  if (next == controller.offset) return false;
  controller.jumpTo(next);
  return true;
}

class _DragSelectableGrid extends StatefulWidget {
  const _DragSelectableGrid({
    required this.gridKey,
    required this.controller,
    required this.padding,
    required this.crossAxisCount,
    required this.itemCount,
    required this.itemBuilder,
    required this.selectionKeyBuilder,
    required this.enabled,
    required this.busy,
    required this.isSelected,
    required this.onSelectionChanged,
    this.days = const [],
    this.labelHeight = 0,
    this.longPress = false,
    this.canSelect,
  });

  final List<_PhotoDay> days;
  final double labelHeight;
  final bool longPress;
  final bool Function(int index)? canSelect;
  final Key gridKey;
  final ScrollController controller;
  final EdgeInsets padding;
  final int crossAxisCount;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Key Function(int index) selectionKeyBuilder;
  final bool enabled;
  final bool busy;
  final bool Function(int index) isSelected;
  final ValueChanged<Set<int>> onSelectionChanged;

  @override
  State<_DragSelectableGrid> createState() => _DragSelectableGridState();
}

class _DragSelectableGridState extends State<_DragSelectableGrid> {
  final surfaceKey = GlobalKey();
  int? pointer;
  int? startIndex;
  Offset? startPosition;
  Set<int> selectionBase = {};
  bool dragActive = false;
  bool dragValue = true;
  Timer? autoScrollTimer;
  Offset? dragPosition;

  @override
  void didUpdateWidget(covariant _DragSelectableGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.busy) _resetDrag();
  }

  @override
  void dispose() {
    autoScrollTimer?.cancel();
    super.dispose();
  }

  int? _indexAt(Offset globalPosition) {
    final box = surfaceKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final local = box.globalToLocal(globalPosition);
    final usableWidth = box.size.width - widget.padding.horizontal;
    const spacing = 4.0;
    final extent =
        (usableWidth - spacing * (widget.crossAxisCount - 1)) /
        widget.crossAxisCount;
    final stride = extent + spacing;
    final rowStride = stride + widget.labelHeight;
    final x = local.dx - widget.padding.left;
    if (x < 0 || x >= usableWidth) return null;
    final column = (x / stride).floor();
    if (column >= widget.crossAxisCount || x - column * stride > extent) {
      return null;
    }
    var y = local.dy + widget.controller.offset - widget.padding.top;
    if (y < 0) return null;
    if (widget.days.isNotEmpty) {
      for (final day in widget.days) {
        final h = day.height(widget.crossAxisCount, stride);
        if (y >= h) {
          y -= h;
          continue;
        }
        y -= _PhotoDay.header;
        if (y < 0 || y % stride > extent) return null;
        final offset = (y / stride).floor() * widget.crossAxisCount + column;
        return offset < day.count ? day.start + offset : null;
      }
      return null;
    }
    final row = (y / rowStride).floor();
    if (y - row * rowStride > extent + widget.labelHeight) return null;
    final index = row * widget.crossAxisCount + column;
    return index < widget.itemCount ? index : null;
  }

  void _pointerDown(int index, PointerDownEvent event) {
    if (!widget.enabled || widget.busy || pointer != null) return;
    setState(() {
      pointer = event.pointer;
      startIndex = index;
      startPosition = event.position;
      selectionBase = {
        for (var item = 0; item < widget.itemCount; item++)
          if (widget.isSelected(item)) item,
      };
      dragActive = false;
      dragPosition = null;
    });
  }

  void _applySelection(Offset position) {
    final start = startIndex;
    final target = _indexAt(position);
    if (start == null || target == null) return;
    final next = Set<int>.of(selectionBase);
    final first = start < target ? start : target;
    final last = start > target ? start : target;
    for (var index = first; index <= last; index++) {
      if (widget.canSelect?.call(index) == false) continue;
      dragValue ? next.add(index) : next.remove(index);
    }
    widget.onSelectionChanged(next);
  }

  void _startAutoScroll() {
    autoScrollTimer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      final position = dragPosition;
      final box = surfaceKey.currentContext?.findRenderObject() as RenderBox?;
      if (!dragActive ||
          position == null ||
          box == null ||
          !box.hasSize ||
          !widget.controller.hasClients) {
        return;
      }
      if (_scrollSelectionAtEdge(widget.controller, box, position)) {
        _applySelection(position);
      }
    });
  }

  void _pointerMove(PointerMoveEvent event) {
    final origin = startPosition;
    final start = startIndex;
    if (event.pointer != pointer || origin == null || start == null) return;
    if (!dragActive && (event.position - origin).distance < 6) return;
    if (!dragActive) {
      dragActive = true;
      dragValue = !selectionBase.contains(start);
      _startAutoScroll();
    }
    dragPosition = event.position;
    _applySelection(event.position);
  }

  void _pointerEnd(PointerEvent event) {
    if (event.pointer != pointer) return;
    setState(_resetDrag);
  }

  void _toggleSelection(int index) {
    if (widget.busy || widget.canSelect?.call(index) == false) return;
    final next = {
      for (var item = 0; item < widget.itemCount; item++)
        if (widget.isSelected(item)) item,
    };
    if (!next.add(index)) next.remove(index);
    widget.onSelectionChanged(next);
  }

  void _resetDrag() {
    pointer = null;
    startIndex = null;
    startPosition = null;
    dragActive = false;
    dragPosition = null;
    autoScrollTimer?.cancel();
    autoScrollTimer = null;
  }

  @override
  Widget build(BuildContext context) => Listener(
    key: surfaceKey,
    child: widget.days.isNotEmpty
        ? CustomScrollView(
            key: widget.gridKey,
            controller: widget.controller,
            physics: pointer == null
                ? null
                : const NeverScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: widget.padding.top)),
              for (final day in widget.days) ...[
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: _PhotoDay.header,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Text(
                            day.label,
                            style: TextStyle(
                              color: _ink(context),
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${day.count} 项',
                            style: TextStyle(
                              color: _muted(context),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.only(
                    left: widget.padding.left,
                    right: widget.padding.right,
                  ),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: widget.crossAxisCount,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                    itemCount: day.count,
                    itemBuilder: (context, i) => _cell(context, day.start + i),
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: SizedBox(height: widget.padding.bottom),
              ),
            ],
          )
        : LayoutBuilder(
            builder: (context, box) => GridView.builder(
              key: widget.gridKey,
              controller: widget.controller,
              physics: pointer == null
                  ? null
                  : const NeverScrollableScrollPhysics(),
              padding: widget.padding,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: widget.crossAxisCount,
                crossAxisSpacing: 4,
                childAspectRatio: widget.labelHeight == 0
                    ? 1
                    : _tileAspect(box.maxWidth),
                mainAxisSpacing: 4,
              ),
              itemCount: widget.itemCount,
              itemBuilder: _cell,
            ),
          ),
  );
  double _tileAspect(double availableWidth) {
    final width = availableWidth - widget.padding.horizontal;
    final tile =
        (width - 4 * (widget.crossAxisCount - 1)) / widget.crossAxisCount;
    return tile / (tile + widget.labelHeight);
  }

  void _longStart(int index, LongPressStartDetails details) {
    if (widget.busy ||
        pointer != null ||
        widget.canSelect?.call(index) == false) {
      return;
    }
    setState(() {
      pointer = -1;
      startIndex = index;
      dragActive = true;
      dragPosition = details.globalPosition;
      selectionBase = {
        for (var i = 0; i < widget.itemCount; i++)
          if (widget.isSelected(i)) i,
      };
      dragValue = !selectionBase.contains(index);
    });
    _applySelection(details.globalPosition);
    _startAutoScroll();
  }

  Widget _cell(BuildContext context, int index) {
    final item = widget.itemBuilder(context, index);
    if (!widget.enabled || widget.canSelect?.call(index) == false) return item;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.longPress)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPressStart: (d) => _longStart(index, d),
            onLongPressMoveUpdate: (d) {
              if (pointer == -1) {
                dragPosition = d.globalPosition;
                _applySelection(d.globalPosition);
              }
            },
            onLongPressEnd: (_) {
              if (pointer == -1) setState(_resetDrag);
            },
            onLongPressCancel: () {
              if (pointer == -1) setState(_resetDrag);
            },
            child: item,
          )
        else
          item,
        Positioned(
          right: 0,
          top: 0,
          child: Listener(
            key: widget.selectionKeyBuilder(index),
            onPointerDown: (event) => _pointerDown(index, event),
            onPointerMove: _pointerMove,
            onPointerUp: _pointerEnd,
            onPointerCancel: _pointerEnd,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.busy ? null : () => _toggleSelection(index),
              child: const SizedBox.square(dimension: 44),
            ),
          ),
        ),
      ],
    );
  }
}

class SystemAlbumScreen extends StatefulWidget {
  const SystemAlbumScreen(this.app, this.album, {super.key, this.title});

  final CleanerState app;
  final SystemAlbumSummary album;
  final String? title;

  @override
  State<SystemAlbumScreen> createState() => _SystemAlbumScreenState();
}

class _SystemAlbumScreenState extends State<SystemAlbumScreen> {
  final gridController = ScrollController();
  List<MediaRecord>? records;
  final selected = <String, MediaRecord>{};
  int loaded = 0;
  int total = 0;
  bool selecting = false;
  bool queueing = false;

  String get title =>
      widget.title ??
      (widget.album.path.name.trim().isEmpty
          ? '未命名相册'
          : widget.album.path.name);

  Scope get scope => Scope('album:${widget.album.path.id}', title);

  @override
  void initState() {
    super.initState();
    total = widget.album.count;
    _load();
  }

  Future<void> _load() async {
    final result = await widget.app.media.recordsForAlbum(widget.album.path, (
      value,
      maximum,
    ) {
      if (mounted) {
        setState(() {
          loaded = value;
          total = maximum;
        });
      }
    });
    final queuedIds = (await widget.app.store.queue())
        .map((row) => row['media_id'] as String)
        .toSet();
    final visible = result
        .where((record) => !queuedIds.contains(record.id))
        .toList();
    if (mounted) {
      setState(() {
        records = visible;
        total = visible.length;
        selected.removeWhere(
          (id, _) => !visible.any((record) => record.id == id),
        );
      });
    }
  }

  Future<void> _review([int? initialIndex]) async {
    final items = records;
    if (items == null || items.isEmpty) return;
    await Navigator.push(
      context,
      _PreviewRoute(
        builder: (_) => ReviewScreen(
          widget.app,
          scope,
          initialIndex: initialIndex,
          source: items,
          includeReviewedSource: initialIndex != null,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  void _toggleSelecting() => setState(() {
    selecting = !selecting;
    selected.clear();
  });

  void _toggleSelected(MediaRecord item) => setState(() {
    selected.containsKey(item.id)
        ? selected.remove(item.id)
        : selected[item.id] = item;
  });

  void _updateSelectedIndexes(Set<int> indexes) {
    final items = records;
    if (items == null) return;
    setState(() {
      selected
        ..clear()
        ..addEntries(
          indexes.map((index) => MapEntry(items[index].id, items[index])),
        );
    });
  }

  @override
  void dispose() {
    gridController.dispose();
    super.dispose();
  }

  Future<void> _queueSelected() async {
    if (queueing || selected.isEmpty) return;
    final requested = selected.length;
    setState(() => queueing = true);
    try {
      final items = await widget.app.queueBatch(scope, selected.values);
      final added = items.map((item) => item.id).toSet();
      if (!mounted) return;
      setState(() {
        records = records?.where((item) => !added.contains(item.id)).toList();
        total = records?.length ?? 0;
        selected.clear();
        selecting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_batchMessage(items.length, requested))),
      );
    } finally {
      if (mounted) setState(() => queueing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: true,
    extendBodyBehindAppBar: true,
    appBar: _UnifiedAppBar(
      title: title,
      subtitle: selecting
          ? '已选择 ${selected.length} 项'
          : '${records?.length ?? total} 个项目',
      actions: [
        if (!selecting)
          _HeaderBrowseButton(
            key: const Key('album-start-review'),
            onPressed: records?.isNotEmpty == true && !queueing
                ? _review
                : null,
          ),
        _HeaderSelectButton(
          selecting: selecting,
          onPressed: records == null || queueing ? null : _toggleSelecting,
        ),
      ],
    ),
    body: Stack(
      children: [
        if (records == null)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 14),
                Text('正在读取 $loaded / $total 项'),
              ],
            ),
          )
        else if (records!.isEmpty)
          const Center(child: Text('这个相册没有可访问的媒体'))
        else
          _DragSelectableGrid(
            gridKey: const Key('album-media-grid'),
            controller: gridController,
            padding: EdgeInsets.fromLTRB(
              4,
              _appHeaderInset(context) + 6,
              4,
              82,
            ),
            crossAxisCount: _photoGridColumnCount(
              MediaQuery.sizeOf(context).width,
            ),
            itemCount: records!.length,
            selectionKeyBuilder: (index) =>
                ValueKey('album-select-${records![index].id}'),
            enabled: selecting,
            busy: queueing,
            isSelected: (index) => selected.containsKey(records![index].id),
            onSelectionChanged: _updateSelectedIndexes,
            itemBuilder: (context, index) {
              final item = records![index];
              final isSelected = selected.containsKey(item.id);
              return ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: InkWell(
                  key: ValueKey('album-media-${item.id}'),
                  onTap: selecting
                      ? () => _toggleSelected(item)
                      : () => _review(index),
                  child: Stack(
                    fit: StackFit.expand,
                    children: _gridMediaLayers(
                      widget.app.media,
                      item,
                      selecting: selecting,
                      isSelected: isSelected,
                    ),
                  ),
                ),
              );
            },
          ),
        if (selecting)
          _BatchQueueBar(
            selectedCount: selected.length,
            busy: queueing,
            onQueue: _queueSelected,
          ),
      ],
    ),
  );
}

class SimilarPhotosScreen extends StatefulWidget {
  const SimilarPhotosScreen(this.app, {super.key});

  final CleanerState app;

  @override
  State<SimilarPhotosScreen> createState() => _SimilarPhotosScreenState();
}

enum _SimilarityAction { checkUpdates, rebuild }

class _SimilarPhotosScreenState extends State<SimilarPhotosScreen> {
  List<SimilarPhotoGroup>? groups;
  int processed = 0;
  int total = 0;
  int? generatedAt;
  int loadToken = 0;
  bool failed = false;
  bool refreshing = false;
  bool cancelRequested = false;
  bool cancelled = false;

  SimilarPhotoReview review = SimilarPhotoReview(const [], {}, {});
  final removed = <String>{};
  List<SimilarPhotoGroup>? displayedSource;
  var listKey = GlobalKey<SliverAnimatedListState>();
  int revision = 0;
  bool saving = false;

  Future<void> _sync({List<SimilarPhotoGroup>? source, int? scan}) async {
    final data = source ?? groups;
    if (data == null || !mounted) return;
    if (source != null) groups = source;
    final request = ++revision;
    final next = await SimilarPhotoReview.load(
      widget.app.store,
      data,
      removed: removed,
    );
    if (!mounted ||
        request != revision ||
        (scan != null && scan != loadToken)) {
      return;
    }
    final old = review.visible;
    final rows = next.visible;
    final list = listKey.currentState;
    if (!identical(data, displayedSource) || list == null || rows.isEmpty) {
      listKey = GlobalKey<SliverAnimatedListState>();
    } else {
      // A decision only changes membership, never the order of a scan.
      final live = rows.map((g) => g.sourceId).toSet();
      final before = old.map((g) => g.sourceId).toSet();
      for (int i = old.length - 1; i >= 0; i--) {
        final card = old[i];
        if (live.contains(card.sourceId)) continue;
        final index = i;
        list.removeItem(
          i,
          (_, animation) => IgnorePointer(
            child: _animatedCard(card, index, animation, leaving: true),
          ),
          duration: const Duration(milliseconds: 235),
        );
      }
      for (int i = 0; i < rows.length; i++) {
        if (!before.contains(rows[i].sourceId)) {
          list.insertItem(i, duration: const Duration(milliseconds: 235));
        }
      }
    }
    displayedSource = data;
    setState(() => review = next);
  }

  Future<void> _setIgnored(SimilarPhotoGroup group, bool value) async {
    if (saving || !mounted) return;
    saving = true;
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();
    try {
      await widget.app.store.setSimilarIgnored(group.signature, value);
      await _sync();
      if (!mounted || !value) return;
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: const Text('已忽略此组，原图仍在相册中'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => _setIgnored(group, false),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('未能更新分组，请重试')));
      }
    } finally {
      saving = false;
    }
  }

  Future<void> _showIgnored() async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final entries = review.ignored;
    final choice = await showModalBottomSheet<SimilarPhotoGroup>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: _card(context),
      builder: (sheet) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '已忽略分组',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: _ink(sheet),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: entries.length,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                itemBuilder: (_, i) {
                  final group = entries[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 60,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: group.items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 5),
                              itemBuilder: (_, j) => SizedBox.square(
                                dimension: 60,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: MediaThumb(
                                    widget.app.media,
                                    group.items[j].id,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${group.items.length} 张',
                          style: TextStyle(color: _muted(sheet)),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => Navigator.pop(sheet, group),
                          child: const Text('恢复'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (choice != null && mounted) await _setIgnored(choice, false);
  }

  Future<void> _openQueue() async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QueueScreen(widget.app, onRemoved: removed.addAll),
      ),
    );
    if (mounted) await _sync();
  }

  Widget _animatedCard(
    SimilarPhotoGroup group,
    int index,
    Animation<double> animation, {
    bool leaving = false,
  }) {
    final curve = animation.drive(CurveTween(curve: Curves.easeInOutCubic));
    return SizeTransition(
      key: ValueKey((group.sourceId, leaving)),
      sizeFactor: curve,
      child: FadeTransition(
        opacity: curve,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _SimilarPhotoGroupCard(
            key: ValueKey('similar-group-${group.sourceId}'),
            app: widget.app,
            group: group,
            groupIndex: index,
            onReview: (i, locked) => _review(group, i, locked),
            onIgnore: () => _setIgnored(group, true),
            onQueued: () => _sync(),
          ),
        ),
      ),
    );
  }

  Widget _complete() => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOut,
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: child),
    ),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _accent(context).withValues(alpha: .1),
              ),
              child: Icon(
                Icons.check_circle_rounded,
                color: _accent(context),
                size: 62,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              '相似照片已整理完',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: _ink(context),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 15,
              runSpacing: 6,
              children: [
                Text(
                  '已整理 ${review.completed} 组',
                  style: TextStyle(color: _muted(context)),
                ),
                Text(
                  '已忽略 ${review.ignored.length} 组',
                  style: TextStyle(color: _muted(context)),
                ),
                Text(
                  '待删除 ${review.queued} 张',
                  style: TextStyle(color: _muted(context)),
                ),
              ],
            ),
            const SizedBox(height: 34),
            if (review.queued > 0)
              FilledButton.icon(
                onPressed: _openQueue,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(220, 50),
                  backgroundColor: _skyBlue,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('查看待删除'),
              ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('返回首页'),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final token = ++loadToken;
    setState(() {
      failed = false;
      refreshing = true;
      cancelRequested = false;
      cancelled = false;
      processed = 0;
      total = 0;
    });
    try {
      final status = await widget.app.media.cachedSimilarPhotoStatus(
        widget.app.store,
      );
      final cached = status.hasAnalysis
          ? await widget.app.media.cachedSimilarPhotos(widget.app.store)
          : null;
      if (mounted && token == loadToken && cached != null) {
        await _sync(source: cached, scan: token);
        if (!mounted || token != loadToken) return;
        setState(() => generatedAt = status.generatedAt);
      }
      if (!force && status.hasAnalysis && !status.needsUpdate) {
        if (mounted && token == loadToken) {
          setState(() => refreshing = false);
        }
        return;
      }
      final result = await widget.app.media.findSimilarPhotos(
        widget.app.store,
        (value, maximum) {
          if (!mounted || token != loadToken) return;
          setState(() {
            processed = value;
            total = maximum;
          });
        },
        shouldCancel: () => cancelRequested || !mounted || token != loadToken,
      );
      final refreshedAt = await widget.app.media.cachedSimilarityGeneratedAt(
        widget.app.store,
      );
      if (mounted && token == loadToken) {
        await _sync(source: result, scan: token);
        if (!mounted || token != loadToken) return;
        setState(() {
          generatedAt = refreshedAt;
          refreshing = false;
        });
      }
    } on SimilarityScanCancelled {
      if (mounted && token == loadToken) {
        setState(() {
          cancelled = true;
          refreshing = false;
        });
      }
    } catch (_) {
      if (mounted && token == loadToken) {
        setState(() {
          failed = true;
          refreshing = false;
        });
      }
    }
  }

  void _cancel() {
    if (!refreshing || cancelRequested) return;
    setState(() => cancelRequested = true);
  }

  Future<void> _rebuildAnalysis() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重新分析全部照片？'),
        content: const Text('这会清除现有分析缓存并重新检查全部照片，照片较多时可能需要较长时间。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('重新分析'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.app.store.clearSimilarityAnalysis();
      if (!mounted) return;
      setState(() {
        groups = null;
        generatedAt = null;
      });
      await _load(force: true);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void _selectAction(_SimilarityAction action) {
    switch (action) {
      case _SimilarityAction.checkUpdates:
        unawaited(_load(force: true));
        break;
      case _SimilarityAction.rebuild:
        unawaited(_rebuildAnalysis());
        break;
    }
  }

  @override
  void dispose() {
    cancelRequested = true;
    loadToken++;
    super.dispose();
  }

  Future<void> _review(
    SimilarPhotoGroup group,
    int index,
    String? locked,
  ) async {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    await Navigator.push(
      context,
      _PreviewRoute(
        builder: (_) => ReviewScreen(
          widget.app,
          Scope('similar:${group.sourceId}', '相似照片'),
          initialIndex: index,
          source: group.items,
          includeReviewedSource: true,
          similarGroup: true,
          lockedKeeper: locked,
          onRemoved: removed.addAll,
        ),
      ),
    );
    if (mounted) await _sync();
  }

  Widget _loading() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 14),
        Text(total == 0 ? '正在读取照片' : '正在分析 $processed / $total 张'),
        const SizedBox(height: 8),
        Text(
          '仅在本机分析缩略图，不会上传照片',
          style: TextStyle(color: _muted(context), fontSize: 12),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: cancelRequested ? null : _cancel,
          child: Text(cancelRequested ? '正在停止…' : '停止分析'),
        ),
      ],
    ),
  );

  Widget _results() {
    final currentGroups = review.visible;
    return CustomScrollView(
      key: const Key('similar-groups'),
      slivers: [
        SliverToBoxAdapter(child: SizedBox(height: _appHeaderInset(context))),
        if (currentGroups.isNotEmpty || review.ignored.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              Text(
                                currentGroups.isEmpty
                                    ? '本次分析'
                                    : '${currentGroups.length} 组',
                                style: TextStyle(
                                  color: _ink(context),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
                                ),
                              ),
                              if (currentGroups.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Text(
                                  '共 ${review.photoCount} 张',
                                  style: TextStyle(color: _muted(context)),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (generatedAt != null) ...[
                          const SizedBox(height: 5),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '最近分析 ${_formatSimilarityGeneratedAt(generatedAt!)}',
                              style: TextStyle(
                                color: _muted(context),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (review.ignored.isNotEmpty)
                    TextButton.icon(
                      key: const Key('similar-ignored'),
                      onPressed: _showIgnored,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        foregroundColor: _accent(context),
                        minimumSize: const Size(0, 44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.chevron_right_rounded, size: 17),
                      label: Text('已忽略 ${review.ignored.length} 组'),
                    )
                  else ...[
                    const SizedBox(height: 44),
                    Icon(
                      Icons.shield_outlined,
                      size: 16,
                      color: _accent(context),
                    ),
                    Text(
                      ' 本机分析',
                      style: TextStyle(color: _accent(context), fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (refreshing) ...[
          const SliverToBoxAdapter(
            child: LinearProgressIndicator(minHeight: 2),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      total == 0
                          ? '正在检查新增或修改的照片'
                          : '正在更新 $processed / $total 张',
                      style: TextStyle(color: _muted(context), fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: cancelRequested ? null : _cancel,
                    child: Text(cancelRequested ? '正在停止…' : '停止'),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (cancelled)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
              child: Row(
                children: [
                  const Expanded(child: Text('分析已停止，当前显示上次结果')),
                  TextButton(
                    onPressed: () => _load(force: true),
                    child: const Text('继续分析'),
                  ),
                ],
              ),
            ),
          ),
        if (failed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
              child: Row(
                children: [
                  const Expanded(child: Text('更新失败，当前显示上次结果')),
                  TextButton(
                    onPressed: () => _load(force: true),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          ),
        if (currentGroups.isEmpty && !refreshing)
          SliverFillRemaining(
            hasScrollBody: false,
            child: review.completed > 0 || review.ignored.isNotEmpty
                ? _complete()
                : const Center(child: Text('暂未发现相似照片')),
          )
        else if (currentGroups.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 56),
            sliver: SliverAnimatedList(
              key: listKey,
              initialItemCount: currentGroups.length,
              findChildIndexCallback: (key) {
                if (key is! ValueKey<(String, bool)> || key.value.$2) {
                  return null;
                }
                final index = currentGroups.indexWhere(
                  (g) => g.sourceId == key.value.$1,
                );
                return index < 0 ? null : index;
              },
              itemBuilder: (_, i, animation) =>
                  _animatedCard(currentGroups[i], i, animation),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: _UnifiedAppBar(
      title: '相似照片',
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Center(
            child: _GlassSurface(
              radius: 22,
              child: PopupMenuButton<_SimilarityAction>(
                key: const Key('similar-actions'),
                tooltip: '分析选项',
                enabled: !refreshing,
                padding: EdgeInsets.zero,
                onSelected: _selectAction,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _SimilarityAction.checkUpdates,
                    child: Text('检查更新'),
                  ),
                  PopupMenuItem(
                    value: _SimilarityAction.rebuild,
                    child: Text('重新分析全部照片'),
                  ),
                ],
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(Icons.more_horiz_rounded, size: 22),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
    body: groups != null
        ? _results()
        : failed
        ? Padding(
            padding: EdgeInsets.only(top: _appHeaderInset(context)),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('相似照片分析失败'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _load(force: true),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          )
        : cancelled
        ? Padding(
            padding: EdgeInsets.only(top: _appHeaderInset(context)),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('已停止相似照片分析'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _load(force: true),
                    child: const Text('继续分析'),
                  ),
                ],
              ),
            ),
          )
        : Padding(
            padding: EdgeInsets.only(top: _appHeaderInset(context)),
            child: _loading(),
          ),
  );
}

class _SimilarPhotoGroupCard extends StatefulWidget {
  const _SimilarPhotoGroupCard({
    super.key,
    required this.app,
    required this.group,
    required this.groupIndex,
    required this.onReview,
    required this.onIgnore,
    required this.onQueued,
  });

  final CleanerState app;
  final SimilarPhotoGroup group;
  final int groupIndex;
  final void Function(int, String?) onReview;
  final VoidCallback onIgnore;
  final Future<void> Function() onQueued;

  @override
  State<_SimilarPhotoGroupCard> createState() => _SimilarPhotoGroupCardState();
}

class _SimilarPhotoGroupCardState extends State<_SimilarPhotoGroupCard>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => chosenKeeper != null;
  final selected = <String>{};
  Map<String, int>? sizes;
  int sizeLoadToken = 0;
  bool queueing = false;

  String get itemSignature => widget.group.signature;

  MediaRecord? chosenKeeper;
  MediaRecord get keeper =>
      chosenKeeper ?? recommendedSimilarPhotoKeeper(widget.group.items);
  Future<void> _compare() async {
    final result = await Navigator.push<MediaRecord>(
      context,
      MaterialPageRoute(
        builder: (_) => _CompareScreen(widget.app, widget.group.items, keeper),
      ),
    );
    if (!mounted ||
        result == null ||
        !widget.group.items.any((m) => m.id == result.id)) {
      return;
    }
    setState(() {
      chosenKeeper = result;
      // Picking A or B is not consent to select every unseen photo.
      selected.clear();
    });
    updateKeepAlive();
  }

  @override
  void initState() {
    super.initState();
    _loadSizes();
  }

  @override
  void didUpdateWidget(covariant _SimilarPhotoGroupCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.signature != itemSignature) {
      if (!widget.group.items.any((i) => i.id == chosenKeeper?.id)) {
        chosenKeeper = null;
      }
      selected.clear();
      updateKeepAlive();
      sizes = null;
      _loadSizes();
    }
  }

  Future<void> _loadSizes() async {
    final token = ++sizeLoadToken;
    final result = await widget.app.media.mediaSizes(
      widget.group.items.map((item) => item.id),
    );
    if (mounted && token == sizeLoadToken) setState(() => sizes = result);
  }

  void _toggle(String id) {
    if (id == chosenKeeper?.id) return;
    setState(() {
      selected.contains(id) ? selected.remove(id) : selected.add(id);
    });
  }

  bool get allSelected => selected.length == widget.group.items.length;

  void _toggleAll() {
    setState(() {
      if (allSelected) {
        selected.clear();
      } else {
        // Explicitly selecting the whole group supersedes a comparison pick.
        chosenKeeper = null;
        selected.addAll(widget.group.items.map((item) => item.id));
      }
    });
    updateKeepAlive();
  }

  void _toggleRest() {
    final rest = widget.group.items
        .where((item) => item.id != keeper.id)
        .map((item) => item.id)
        .toSet();
    setState(() {
      if (!allSelected && rest.every(selected.contains)) {
        selected.removeAll(rest);
      } else {
        selected
          ..clear()
          ..addAll(rest);
      }
    });
  }

  Future<void> _queueSelected() async {
    if (queueing || selected.isEmpty) {
      return;
    }
    final items = widget.group.items
        .where((item) => selected.contains(item.id))
        .toList();
    setState(() => queueing = true);
    try {
      final scope = Scope('similar:${widget.group.sourceId}', '相似照片');
      final added = await widget.app.queueBatch(
        scope,
        items.where((m) => m.id != chosenKeeper?.id),
      );
      if (!mounted) return;
      setState(selected.clear);
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              added.length == items.length
                  ? '已加入待删除队列'
                  : _batchMessage(added.length, items.length),
            ),
          ),
        );
      if (added.isNotEmpty) await widget.onQueued();
    } finally {
      if (mounted) setState(() => queueing = false);
    }
  }

  String _spaceSummary() {
    if (sizes == null) return '正在估算可释放空间';
    final ids = selected.isEmpty
        ? widget.group.items
              .where((item) => item.id != keeper.id)
              .map((item) => item.id)
        : selected;
    var bytes = 0;
    var unknown = 0;
    for (final id in ids) {
      final size = sizes![id] ?? 0;
      if (size > 0) {
        bytes += size;
      } else {
        unknown++;
      }
    }
    final prefix = selected.isEmpty
        ? '建议可释放 ${_formatResultBytes(bytes)}'
        : '已选择 ${selected.length} 张 · ${_formatResultBytes(bytes)}';
    return unknown == 0 ? prefix : '$prefix · $unknown 张大小待估算';
  }

  @override
  void dispose() {
    sizeLoadToken++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rest = widget.group.items.where((item) => item.id != keeper.id);
    final allRestSelected =
        !allSelected && rest.every((item) => selected.contains(item.id));
    final columns = widget.group.items.length == 2 ? 2 : 3;
    final tileSize =
        ((MediaQuery.sizeOf(context).width - 64 - (columns - 1) * 8) / columns)
            .clamp(78.0, columns == 2 ? 207.0 : 148.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _card(context),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '第 ${widget.groupIndex + 1} 组 · ${widget.group.items.length} 张',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        chosenKeeper != null && selected.isEmpty
                            ? '已锁定 1 张 · 其余未勾选'
                            : _spaceSummary(),
                        style: TextStyle(color: _muted(context), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        key: ValueKey(
                          'similar-select-rest-${widget.group.items.first.id}',
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        onPressed: queueing ? null : _toggleRest,
                        child: Text(
                          allRestSelected ? '清空' : '选择其余 ${rest.length} 张',
                        ),
                      ),
                      Container(
                        height: 14,
                        width: 1,
                        color: _muted(context).withValues(alpha: .28),
                      ),
                      TextButton(
                        key: ValueKey(
                          'similar-select-all-${widget.group.sourceId}',
                        ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        onPressed: queueing ? null : _toggleAll,
                        child: Text(allSelected ? '取消全选' : '全选'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: tileSize,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.group.items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = widget.group.items[index];
                  final isKeeper = item.id == keeper.id;
                  final isSelected = selected.contains(item.id);
                  return SizedBox.square(
                    dimension: tileSize,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Material(
                            color: _systemBackground,
                            child: InkWell(
                              key: ValueKey('similar-${item.id}'),
                              onTap: queueing
                                  ? null
                                  : () => widget.onReview(
                                      index,
                                      chosenKeeper?.id,
                                    ),
                              child: MediaThumb(widget.app.media, item.id),
                            ),
                          ),
                        ),
                        if (isSelected)
                          IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: _systemBlue,
                                  width: 3,
                                ),
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                          ),
                        if (isKeeper && !isSelected)
                          Positioned(
                            left: 7,
                            bottom: 7,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xD9000000),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                child: Text(
                                  chosenKeeper == null ? '推荐保留' : '锁定保留',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (item.id != chosenKeeper?.id)
                          Positioned(
                            right: 0,
                            top: 0,
                            child: SizedBox.square(
                              dimension: 48,
                              child: IconButton(
                                key: ValueKey('similar-select-${item.id}'),
                                onPressed: queueing
                                    ? null
                                    : () => _toggle(item.id),
                                padding: const EdgeInsets.all(10),
                                icon: _SelectionMarker(selected: isSelected),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextButton.icon(
                    key: ValueKey('ignore-${widget.group.sourceId}'),
                    onPressed: queueing ? null : widget.onIgnore,
                    style: TextButton.styleFrom(
                      foregroundColor: _ink(context),
                      backgroundColor: _muted(context).withValues(alpha: .09),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(Icons.visibility_off_outlined, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('忽略此组', maxLines: 1),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton.icon(
                    onPressed: queueing ? null : _compare,
                    style: TextButton.styleFrom(
                      foregroundColor: _accent(context),
                      backgroundColor: _accent(context).withValues(alpha: .10),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 44),
                    ),
                    icon: const Icon(Icons.compare_outlined, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('双图对比', maxLines: 1),
                    ),
                  ),
                ),
              ],
            ),
            if (selected.isNotEmpty) const SizedBox(height: 8),
            if (selected.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: ValueKey('similar-queue-${widget.group.items.first.id}'),
                  onPressed: selected.isEmpty || queueing
                      ? null
                      : _queueSelected,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(
                    queueing
                        ? '正在加入…'
                        : allSelected
                        ? '整组加入待删除 · ${selected.length} 张'
                        : '加入待删除',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _VideoDurationBadge extends StatelessWidget {
  const _VideoDurationBadge(this.seconds);

  final int seconds;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xB3000000),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Text(
        _formatMediaDuration(seconds),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
    ),
  );
}

class ScopeScreen extends StatefulWidget {
  const ScopeScreen(
    this.app,
    this.scope, {
    super.key,
    this.startReview = false,
    this.initialPendingOnly = false,
    this.queueOnly = false,
  });
  final CleanerState app;
  final Scope scope;
  final bool startReview;
  final bool initialPendingOnly;
  final bool queueOnly;

  @override
  State<ScopeScreen> createState() => _ScopeScreenState();
}

enum _LibraryTimeMode { year, month, all }

class _ScopeScreenState extends State<ScopeScreen> {
  final ScrollController gridController = ScrollController();
  final selected = <String, MediaRecord>{};
  List<MediaRecord>? selectionItems;
  bool pendingOnly = false;
  bool reviewStarted = false;
  List<MediaRecord>? monthItems;
  List<_PhotoDay> days = const [];
  int _loadVersion = 0;
  bool libraryMenuExpanded = true;
  bool showingAlbums = false;
  bool selecting = false;
  bool selectionLoading = false;
  bool queueing = false;
  _LibraryTimeMode libraryTimeMode = _LibraryTimeMode.all;
  int count = 0;
  int pendingCount = 0;
  int? focusedIndex;

  @override
  void initState() {
    super.initState();
    pendingOnly = widget.initialPendingOnly;
    _refresh();
  }

  @override
  void dispose() {
    gridController.dispose();
    super.dispose();
  }

  Future<void> _refresh({String? focusId}) async {
    final request = ++_loadVersion;
    if (widget.app.downAction != DownSwipeAction.pending && pendingOnly) {
      pendingOnly = false;
    }
    final pendingRows = pendingOnly
        ? await widget.app.store.list(widget.scope, pendingOnly: true)
        : null;
    final total =
        pendingRows?.length ?? await widget.app.store.count(widget.scope);
    final pending =
        pendingRows?.length ??
        (widget.app.downAction == DownSwipeAction.pending
            ? await widget.app.store.count(widget.scope, pendingOnly: true)
            : 0);
    final monthly = widget.scope.key.startsWith('month:') && !pendingOnly;
    final monthRecords = monthly
        ? await widget.app.store.list(widget.scope)
        : null;
    if (monthly && focusId == null && !widget.startReview) {
      focusId = await widget.app.store.anchor(widget.scope);
    }
    final focus = focusId == null
        ? null
        : await widget.app.store.positionOf(
            widget.scope,
            focusId,
            pendingOnly: pendingOnly,
          );
    if (!mounted || request != _loadVersion) return;
    setState(() {
      if (pendingRows != null) {
        selectionItems = pendingRows;
        final ids = pendingRows.map((item) => item.id).toSet();
        selected.removeWhere((id, _) => !ids.contains(id));
      }
      monthItems = monthRecords;
      days = monthRecords == null ? const [] : _PhotoDay.group(monthRecords);
      count = monthRecords?.length ?? total;
      pendingCount = pending;
      focusedIndex = focus != null && focus >= 0 && focus < total
          ? focus
          : null;
    });
    if (focusedIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !gridController.hasClients ||
            focusedIndex == null ||
            request != _loadVersion) {
          return;
        }
        final columns = _photoGridColumnCount(MediaQuery.sizeOf(context).width);
        const horizontalPadding = 8.0;
        final topPadding = _appHeaderInset(context) + (_showFilter ? 50 : 6);
        const spacing = 4.0;
        final itemExtent =
            (MediaQuery.sizeOf(context).width -
                horizontalPadding -
                spacing * (columns - 1)) /
            columns;
        var relative = focusedIndex!;
        var position = topPadding;
        for (final day in days) {
          if (relative < day.count) {
            position += _PhotoDay.header;
            break;
          }
          relative -= day.count;
          position += day.height(columns, itemExtent + spacing);
        }
        final itemCenter =
            position +
            (relative ~/ columns) * (itemExtent + spacing) +
            itemExtent / 2;
        final offset =
            (itemCenter - gridController.position.viewportDimension / 2)
                .clamp(
                  gridController.position.minScrollExtent,
                  gridController.position.maxScrollExtent,
                )
                .toDouble();
        gridController.animateTo(
          offset,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      });
    }
    if (widget.startReview && !reviewStarted && total > 0) {
      reviewStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(null);
      });
    }
  }

  Future<void> _open(int? index) async {
    // Keep pending review on the live query, including after queue changes.
    final source = index == null || pendingOnly
        ? null
        : await widget.app.store.list(widget.scope);
    if (!mounted) return;
    final focusId = await Navigator.push<String>(
      context,
      _PreviewRoute(
        builder: (_) => ReviewScreen(
          widget.app,
          widget.scope,
          initialIndex: index,
          pendingOnly: pendingOnly,
          source: source,
          includeReviewedSource: index != null,
        ),
      ),
    );
    await _refresh(focusId: focusId);
  }

  Future<void> _toggleSelecting() async {
    if (selecting) {
      setState(_leaveSelection);
      return;
    }
    if (selectionLoading) return;
    setState(() => selectionLoading = true);
    final items =
        monthItems ??
        await widget.app.store.list(widget.scope, pendingOnly: pendingOnly);
    if (!mounted) return;
    setState(() {
      selectionItems = items;
      selecting = true;
      selectionLoading = false;
      selected.clear();
    });
  }

  void _decisionNotice(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          margin: EdgeInsets.fromLTRB(
            14,
            0,
            14,
            pendingOnly && count > 0 ? 80 : 14,
          ),
        ),
      );
  }

  Future<void> _keepPending() async {
    if (!pendingOnly || queueing || selected.isEmpty) return;
    final ids = selected.keys.toList();
    setState(() => queueing = true);
    try {
      await widget.app.store.restorePending(ids);
      if (!mounted) return;
      setState(_leaveSelection);
      await _refresh();
      if (mounted) {
        _decisionNotice('已保留 ${ids.length} 项，原件仍在相册中');
      }
    } finally {
      if (mounted) setState(() => queueing = false);
    }
  }

  void _toggleAllPending() {
    final list = selectionItems;
    if (!pendingOnly || queueing || list == null) return;
    setState(() {
      if (selected.length == list.length) {
        selected.clear();
      } else {
        selected.addEntries(list.map((item) => MapEntry(item.id, item)));
      }
    });
  }

  void _toggleSelected(MediaRecord item) => setState(() {
    selected.containsKey(item.id)
        ? selected.remove(item.id)
        : selected[item.id] = item;
  });

  void _leaveSelection() {
    selecting = false;
    selectionItems = null;
    selected.clear();
  }

  void _updateSelectedIndexes(Set<int> indexes) {
    final items = selectionItems;
    if (items == null) return;
    setState(() {
      if (queueing) return;
      selected
        ..clear()
        ..addEntries(
          indexes.map((index) => MapEntry(items[index].id, items[index])),
        );
    });
  }

  Future<void> _queueSelected() async {
    if (queueing || selected.isEmpty) return;
    setState(() => queueing = true);
    final requested = selected.length;
    try {
      final items = await widget.app.queueBatch(widget.scope, selected.values);
      if (!mounted) return;
      setState(_leaveSelection);
      await _refresh();
      if (!mounted) return;
      _decisionNotice(_batchMessage(items.length, requested));
    } finally {
      if (mounted) setState(() => queueing = false);
    }
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth == 0 &&
        notification is ScrollStartNotification &&
        libraryMenuExpanded &&
        !showingAlbums &&
        mounted) {
      setState(() => libraryMenuExpanded = false);
    }
    return false;
  }

  List<(Scope, String, int)> _periods() {
    if (libraryTimeMode == _LibraryTimeMode.month) {
      return [
        for (final row in widget.app.months)
          (
            Scope.month(row.$1),
            row.$1 == 'unknown'
                ? '时间未知'
                : '${row.$1.substring(0, 4)}年'
                      '${int.parse(row.$1.substring(5, 7))}月',
            row.$2,
          ),
      ];
    }
    final totals = <String, int>{};
    for (final row in widget.app.months) {
      final year = row.$1 == 'unknown' ? 'unknown' : row.$1.substring(0, 4);
      totals[year] = (totals[year] ?? 0) + row.$2;
    }
    return [
      for (final entry in totals.entries)
        (
          entry.key == 'unknown'
              ? Scope.month('unknown')
              : Scope.year(entry.key),
          entry.key == 'unknown' ? '时间未知' : '${entry.key}年',
          entry.value,
        ),
    ];
  }

  Widget _periodGrid() {
    final periods = _periods();
    if (periods.isEmpty) return const Center(child: Text('还没有可浏览的媒体'));
    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      child: GridView.builder(
        key: ValueKey('library-${libraryTimeMode.name}-grid'),
        padding: EdgeInsets.fromLTRB(20, _appHeaderInset(context) + 4, 20, 116),
        itemCount: periods.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 14,
          childAspectRatio: 0.94,
        ),
        itemBuilder: (context, index) {
          final period = periods[index];
          return _LibraryPeriodCard(
            widget.app,
            period.$1,
            label: period.$2,
            count: period.$3,
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ScopeScreen(widget.app, period.$1),
                ),
              );
              await _refresh();
            },
          );
        },
      ),
    );
  }

  Widget _scopeMediaTile(MediaRecord item, int index) {
    final isSelected = selected.containsKey(item.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        key: ValueKey('scope-media-${item.id}'),
        onTap: queueing
            ? null
            : selecting
            ? () => _toggleSelected(item)
            : () => _open(index),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ..._gridMediaLayers(
              widget.app.media,
              item,
              selecting: selecting || pendingOnly,
              isSelected: isSelected,
            ),
            if (!pendingOnly &&
                focusedIndex == index &&
                widget.scope.key.startsWith('month:') &&
                !selecting)
              const Positioned(
                bottom: 4,
                left: 3,
                right: 3,
                child: IgnorePointer(
                  child: ColoredBox(
                    color: _skyBlue,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '上次看到',
                          style: TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (!pendingOnly && focusedIndex == index)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: Key('focused-scope-item-$index'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: _skyBlue, width: 3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool get _showFilter =>
      !widget.queueOnly &&
      !showingAlbums &&
      libraryTimeMode == _LibraryTimeMode.all &&
      widget.app.downAction == DownSwipeAction.pending;

  Widget _mediaGrid() {
    if (count == 0) {
      return Center(child: Text(pendingOnly ? '暂无待定项目' : '这里还没有可浏览的媒体'));
    }
    final items = selectionItems;
    final itemCount = (selecting || pendingOnly) && items != null
        ? items.length
        : count;
    final padding = EdgeInsets.fromLTRB(
      4,
      _appHeaderInset(context) + (_showFilter ? 50 : 6),
      4,
      widget.scope.key == Scope.all.key && !pendingOnly ? 116 : 82,
    );
    return NotificationListener<ScrollNotification>(
      onNotification: _handleScroll,
      child: _DragSelectableGrid(
        gridKey: const Key('scope-media-grid'),
        days: days,
        controller: gridController,
        padding: padding,
        crossAxisCount: _photoGridColumnCount(MediaQuery.sizeOf(context).width),
        itemCount: itemCount,
        selectionKeyBuilder: (index) =>
            ValueKey('scope-select-${items?[index].id ?? index}'),
        enabled: (selecting || pendingOnly) && items != null,
        longPress: pendingOnly,
        busy: queueing,
        isSelected: (index) =>
            items != null && selected.containsKey(items[index].id),
        onSelectionChanged: _updateSelectedIndexes,
        itemBuilder: (context, index) {
          if ((selecting || pendingOnly) && items != null) {
            return _scopeMediaTile(items[index], index);
          }
          if (monthItems != null) {
            return _scopeMediaTile(monthItems![index], index);
          }
          return FutureBuilder<MediaRecord?>(
            future: widget.app.store.at(
              widget.scope,
              index,
              pendingOnly: pendingOnly,
            ),
            builder: (context, snapshot) {
              final item = snapshot.data;
              return item == null
                  ? const ColoredBox(color: Color(0xFFE7ECEB))
                  : _scopeMediaTile(item, index);
            },
          );
        },
      ),
    );
  }

  Widget _content() {
    if (showingAlbums) {
      return _LibraryAlbumsView(
        widget.app,
        topPadding: _appHeaderInset(context),
      );
    }
    if (libraryTimeMode != _LibraryTimeMode.all) return _periodGrid();
    return _mediaGrid();
  }

  Widget _libraryControls() => SafeArea(
    minimum: const EdgeInsets.fromLTRB(16, 0, 16, 4),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: libraryMenuExpanded || showingAlbums
            ? Align(
                key: const Key('library-view-toggle'),
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: 220,
                  child: _LibraryGlassControl(
                    child: Row(
                      children: [
                        Expanded(
                          child: _LibraryControlItem(
                            icon: Icons.photo_library_outlined,
                            label: '图库',
                            selected: !showingAlbums,
                            onTap: () => setState(() => showingAlbums = false),
                          ),
                        ),
                        Expanded(
                          child: _LibraryControlItem(
                            icon: Icons.photo_album_outlined,
                            label: '相册',
                            selected: showingAlbums,
                            onTap: () => setState(() => showingAlbums = true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : Row(
                key: const Key('library-time-controls'),
                children: [
                  SizedBox.square(
                    dimension: 56,
                    child: _LibraryGlassControl(
                      child: IconButton(
                        key: const Key('library-circle-button'),
                        tooltip: '展开图库与相册',
                        onPressed: () =>
                            setState(() => libraryMenuExpanded = true),
                        icon: Icon(
                          Icons.photo_library_outlined,
                          color: _night(context)
                              ? _accent(context)
                              : _systemBlue,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: 218,
                    child: _LibraryGlassControl(
                      child: Row(
                        children: [
                          for (final mode in _LibraryTimeMode.values)
                            Expanded(
                              child: _LibraryControlItem(
                                key: ValueKey('library-mode-${mode.name}'),
                                label: switch (mode) {
                                  _LibraryTimeMode.year => '年',
                                  _LibraryTimeMode.month => '月',
                                  _LibraryTimeMode.all => '全部',
                                },
                                selected: libraryTimeMode == mode,
                                onTap: () =>
                                    setState(() => libraryTimeMode = mode),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: true,
    extendBodyBehindAppBar: true,
    appBar: _UnifiedAppBar(
      title: showingAlbums
          ? '相册'
          : pendingOnly
          ? '待定'
          : _scopeName(widget.scope),
      subtitle: showingAlbums
          ? '按相册浏览'
          : pendingOnly
          ? '共 $count 项 · 已选 ${selected.length} 项'
          : selecting
          ? '已选择 ${selected.length} 项'
          : '$count 个项目',
      actions: [
        if (!showingAlbums && libraryTimeMode == _LibraryTimeMode.all)
          if (!selecting)
            _HeaderBrowseButton(
              key: const Key('media-browse-button'),
              onPressed: count == 0 || queueing ? null : () => _open(null),
            ),
        if (!showingAlbums && libraryTimeMode == _LibraryTimeMode.all)
          if (pendingOnly)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: TextButton(
                key: const Key('pending-select-all'),
                onPressed: queueing || count == 0 ? null : _toggleAllPending,
                child: Text(
                  count > 0 && selected.length == count ? '取消全选' : '全选',
                ),
              ),
            )
          else
            _HeaderSelectButton(
              selecting: selecting,
              onPressed: count == 0 || queueing || selectionLoading
                  ? null
                  : _toggleSelecting,
            ),
      ],
    ),
    body: Stack(
      children: [
        Positioned.fill(child: _content()),
        if (!selecting && _showFilter)
          Positioned(
            top: _appHeaderInset(context) + 4,
            right: 12,
            child: _GlassSurface(
              radius: 16,
              child: TextButton.icon(
                key: const Key('pending-filter-entry'),
                onPressed: queueing || selectionLoading
                    ? null
                    : () {
                        setState(() {
                          pendingOnly = !pendingOnly;
                          _leaveSelection();
                          count = 0;
                          monthItems = null;
                          days = const [];
                          focusedIndex = null;
                        });
                        _refresh();
                      },
                style: TextButton.styleFrom(
                  foregroundColor: _night(context)
                      ? _accent(context)
                      : _appleGlassForeground,
                ),
                icon: Icon(
                  pendingOnly
                      ? Icons.photo_library_outlined
                      : Icons.schedule_outlined,
                  size: 18,
                ),
                label: Text(pendingOnly ? '返回全部' : '待定 $pendingCount'),
              ),
            ),
          ),
        if (widget.scope.key.startsWith('month:') && !pendingOnly && !selecting)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: count == 0 ? null : () => _open(null),
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: Text(
                            focusedIndex == null
                                ? '逐张整理'
                                : '从第 ${focusedIndex! + 1} 项继续',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          foregroundColor: _accent(context),
                          backgroundColor: _night(context)
                              ? const Color(0xff223759)
                              : const Color(0xffe4efff),
                        ),
                        tooltip: '本月回顾',
                        icon: Icon(
                          Icons.insights_outlined,
                          color: _accent(context),
                        ),
                        onPressed: () async {
                          await _monthSummary(
                            context,
                            widget.app,
                            widget.scope,
                          );
                          if (mounted) await _refresh();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (widget.scope.key == Scope.all.key && !pendingOnly && !selecting)
          _libraryControls(),
        if (selecting || pendingOnly && count > 0)
          _BatchQueueBar(
            selectedCount: selected.length,
            busy: queueing,
            onQueue: _queueSelected,
            onKeep: pendingOnly ? _keepPending : null,
          ),
      ],
    ),
  );
}

class _LibraryGlassControl extends StatelessWidget {
  const _LibraryGlassControl({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => _GlassSurface(
    color: _appleGlass,
    radius: 16,
    child: SizedBox(height: 52, child: child),
  );
}

class _LibraryControlItem extends StatelessWidget {
  const _LibraryControlItem({
    super.key,
    this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: Material(
      color: selected
          ? (_night(context) ? _skyBlue : Colors.white)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 21,
                color: selected
                    ? (_night(context) ? Colors.white : _systemBlue)
                    : _muted(context),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? (_night(context) ? Colors.white : _ink(context))
                    : _muted(context),
                fontSize: 15,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LibraryPeriodCard extends StatelessWidget {
  const _LibraryPeriodCard(
    this.app,
    this.scope, {
    required this.label,
    required this.count,
    required this.onTap,
  });

  final CleanerState app;
  final Scope scope;
  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FutureBuilder<MediaRecord?>(
    future: app.store.at(scope, 0),
    builder: (context, snapshot) => InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (snapshot.data case final media?)
              MediaThumb(app.media, media.id)
            else
              const ColoredBox(color: Color(0xFFE7ECEB)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC000000)],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 15,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$count 项',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LibraryAlbumsView extends StatefulWidget {
  const _LibraryAlbumsView(this.app, {this.topPadding = 0});

  final CleanerState app;
  final double topPadding;

  @override
  State<_LibraryAlbumsView> createState() => _LibraryAlbumsViewState();
}

class _LibraryAlbumsViewState extends State<_LibraryAlbumsView> {
  late Future<List<SystemAlbumSummary>> albums;

  @override
  void initState() {
    super.initState();
    albums = _loadVisibleSystemAlbums(widget.app);
  }

  Future<void> _openAlbum(SystemAlbumSummary album) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SystemAlbumScreen(widget.app, album)),
    );
    if (mounted) setState(() => albums = _loadVisibleSystemAlbums(widget.app));
  }

  Widget _section(String title, List<SystemAlbumSummary> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 12),
          child: Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
        ),
        GridView.builder(
          key: ValueKey('library-album-grid-$title'),
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _albumGridColumnCount(
              MediaQuery.sizeOf(context).width,
            ),
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
            childAspectRatio: 0.78,
          ),
          itemBuilder: (context, index) {
            final album = items[index];
            return InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => _openAlbum(album),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      key: ValueKey('library-album-cover-${album.path.id}'),
                      borderRadius: BorderRadius.circular(12),
                      child: album.coverId == null
                          ? const ColoredBox(
                              color: Color(0xFFEAF0FF),
                              child: Center(
                                child: Icon(Icons.photo_library_outlined),
                              ),
                            )
                          : MediaThumb(widget.app.media, album.coverId!),
                    ),
                  ),
                  ..._albumCaption(context, album),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SystemAlbumSummary>>(
    future: albums,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      final items = snapshot.data ?? const <SystemAlbumSummary>[];
      if (items.isEmpty) return const Center(child: Text('还没有可浏览的相册'));
      return ListView(
        key: const Key('library-albums-view'),
        padding: EdgeInsets.fromLTRB(20, widget.topPadding + 4, 20, 116),
        children: [
          _section(
            '手机相册',
            items
                .where((album) => album.group == SystemAlbumGroup.album)
                .toList(),
          ),
          _section(
            '人物',
            items
                .where((album) => album.group == SystemAlbumGroup.people)
                .toList(),
          ),
          _section(
            '系统分类',
            items
                .where((album) => album.group == SystemAlbumGroup.smart)
                .toList(),
          ),
        ],
      );
    },
  );
}

class MediaThumb extends StatefulWidget {
  const MediaThumb(
    this.media,
    this.id, {
    super.key,
    this.width = 320,
    this.height = 320,
    this.fit = BoxFit.cover,
    this.initialBytes,
    this.placeholderColor = const Color(0xFFE7ECEB),
    this.showPlaceholderIcon = true,
  });
  final MediaRepository media;
  final String id;
  final int width;
  final int height;
  final BoxFit fit;
  final Uint8List? initialBytes;
  final Color placeholderColor;
  final bool showPlaceholderIcon;

  @override
  State<MediaThumb> createState() => _MediaThumbState();
}

class _MediaThumbState extends State<MediaThumb> {
  late Future<Uint8List?> bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MediaThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) _load();
  }

  void _load() =>
      bytes = widget.media.thumbnail(widget.id, widget.width, widget.height);

  @override
  Widget build(BuildContext context) {
    if (widget.initialBytes != null) {
      return Image.memory(
        widget.initialBytes!,
        fit: widget.fit,
        gaplessPlayback: true,
      );
    }
    return FutureBuilder<Uint8List?>(
      future: bytes,
      builder: (context, snapshot) => snapshot.data == null
          ? ColoredBox(
              color:
                  _night(context) &&
                      widget.placeholderColor == const Color(0xFFE7ECEB)
                  ? const Color(0xff263346)
                  : widget.placeholderColor,
              child: widget.showPlaceholderIcon
                  ? Center(
                      child: Icon(Icons.image_outlined, color: _muted(context)),
                    )
                  : null,
            )
          : Image.memory(
              snapshot.data!,
              fit: widget.fit,
              gaplessPlayback: true,
            ),
    );
  }
}

class _ReviewUndoEntry {
  const _ReviewUndoEntry({
    required this.snapshot,
    required this.item,
    required this.preview,
    required this.originalIndex,
  });

  final ActionSnapshot snapshot;
  final MediaRecord item;
  final Uint8List? preview;
  final int originalIndex;
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen(
    this.app,
    this.scope, {
    super.key,
    this.initialIndex,
    this.pendingOnly = false,
    this.source,
    this.includeReviewedSource = false,
    this.similarGroup = false,
    this.lockedKeeper,
    this.onRemoved,
  });
  final CleanerState app;
  final Scope scope;
  final int? initialIndex;
  final bool pendingOnly;
  final List<MediaRecord>? source;
  final bool includeReviewedSource;
  final bool similarGroup;
  final String? lockedKeeper;
  final ValueChanged<Set<String>>? onRemoved;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen>
    with TickerProviderStateMixin {
  bool immersive = false;
  Color get reviewBackground =>
      immersive ? Colors.black : Theme.of(context).scaffoldBackgroundColor;
  EdgeInsets _mediaInsets(BuildContext context) {
    if (immersive) return EdgeInsets.zero;
    final safe = MediaQuery.paddingOf(context);
    return EdgeInsets.fromLTRB(
      16,
      safe.top + 72,
      16,
      safe.bottom + (MediaQuery.sizeOf(context).height > 570 ? 181 : 114),
    );
  }

  static const _horizontalFlingVelocity = 700.0;
  static const _verticalFlingVelocity = 900.0;
  static const _undoFlingVelocity = 1200.0;
  static const _horizontalFlingDistance = 24.0;
  static const _verticalFlingDistance = 32.0;
  static const _undoFlingDistance = 64.0;
  static const _verticalActionDistance = 76.0;
  static const _undoActionDistance = 128.0;
  static const _filmstripItemWidth = 44.0;
  static const _filmstripSelectedWidth = 66.0;
  static const _filmstripSelectedTileWidth = 56.0;

  int index = 0;
  int total = 0;
  MediaRecord? current;
  Uint8List? currentPreview;
  MediaRecord? incoming;
  Uint8List? incomingPreview;
  MediaRecord? previousItem;
  Uint8List? previousPreview;
  MediaRecord? nextItem;
  Uint8List? nextPreview;
  final Map<String, Future<Uint8List?>> previewCache = {};
  final Map<int, Future<MediaRecord?>> filmstripItemCache = {};
  final ScrollController filmstripController = ScrollController();
  bool filmstripUserScrolling = false;
  bool filmstripSelecting = false;
  int filmstripSelectionRequest = 0;
  int queueCount = 0;
  bool get _lastSimilar => widget.similarGroup && total <= 1 && current != null;
  bool get _lockedSimilar =>
      widget.lockedKeeper != null && current?.id == widget.lockedKeeper;
  bool get _canMarkPending =>
      !widget.pendingOnly && widget.app.downAction == DownSwipeAction.pending;
  int pendingCount = 0;
  Future<void> _readCounts() async {
    queueCount = (await widget.app.store.queue()).length;
    if (_canMarkPending) {
      pendingCount = await widget.app.store.count(Scope.all, pendingOnly: true);
    }
  }

  Future<void> _visitQueue({required bool pending}) async {
    if (busy) return;
    if (pending) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ScopeScreen(
            widget.app,
            Scope.all,
            initialPendingOnly: true,
            queueOnly: true,
          ),
        ),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => QueueScreen(widget.app, onRemoved: _confirmedRemoval),
        ),
      );
    }
    if (!mounted) return;
    final latest = await widget.app.store.queue();
    final marks = {for (final row in latest) row['media_id']: row};
    final pendingNow = _canMarkPending
        ? await widget.app.store.count(Scope.all, pendingOnly: true)
        : 0;
    if (!mounted) return;
    final oldHistory = undoHistory.length;
    // Decisions made from either inbox supersede earlier swipe actions.
    final livePending =
        pending && undoHistory.any((item) => item.snapshot.pendingAt != null)
        ? (await widget.app.store.list(
            Scope.all,
            pendingOnly: true,
          )).map((item) => item.id).toSet()
        : null;
    if (!mounted) return;
    final changed = queueCount != latest.length || pendingCount != pendingNow;
    setState(() {
      queueCount = latest.length;
      pendingCount = pendingNow;
      undoHistory.removeWhere((entry) {
        final stamp = entry.snapshot.queuedAt;
        if (stamp == null) {
          return entry.snapshot.pendingAt != null &&
              livePending != null &&
              !livePending.contains(entry.item.id);
        }
        final row = marks[entry.item.id];
        return row == null ||
            row['marked_at'] != stamp ||
            row['status'] != 'queued';
      });
    });
    if (pending || changed || oldHistory != undoHistory.length) {
      await _realignAfterQueue();
    }
  }

  Widget _inboxButton({required bool pending}) {
    final count = pending ? pendingCount : queueCount;
    final button = _glassIcon(
      key: Key(pending ? 'review-pending-inbox' : 'review-delete-inbox'),
      tooltip: pending ? '待定队列' : '待删除队列',
      icon: pending ? Icons.schedule_rounded : Icons.delete_outline_rounded,
      tint: pending ? _pendingIconColor(context) : null,
      onPressed: busy ? null : () => _visitQueue(pending: pending),
      diameter: 44,
      iconSize: 22,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (pending)
          button
        else
          ValueListenableBuilder<int>(
            valueListenable: gestureFrame,
            builder: (_, value, child) {
              final progress =
                  dragOffset.dy < 0 && dragOffset.dy.abs() > dragOffset.dx.abs()
                  ? (dragOffset.dy.abs() / _verticalActionDistance).clamp(
                      0.0,
                      1.0,
                    )
                  : 0.0;
              return Transform.scale(
                key: const Key('delete-control-scale'),
                scale: 1 + progress * .2,
                child: child,
              );
            },
            child: button,
          ),
        if (count > 0)
          Positioned(
            top: -7,
            right: -5,
            child: IgnorePointer(
              child: Container(
                key: Key(pending ? 'pending-count-badge' : 'queue-count-badge'),
                padding: const EdgeInsets.symmetric(horizontal: 3),
                constraints: const BoxConstraints(minWidth: 18, maxWidth: 34),
                height: 18,
                decoration: BoxDecoration(
                  color: pending ? const Color(0xff7045c4) : _skyBlue,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.white, width: 1.1),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    count > 99 ? '99+' : '$count',
                    semanticsLabel: '$count 项',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Color _pendingIconColor(BuildContext context) => immersive || _night(context)
      ? const Color(0xffc4a9ff)
      : const Color(0xff7041bb);

  final List<_ReviewUndoEntry> undoHistory = [];
  bool currentFavorite = false;
  bool busy = false;
  Offset dragOffset = Offset.zero;
  Offset panOffset = Offset.zero;
  Axis? dragAxis;
  double actionScale = 1;
  int browseDirection = 1;
  double zoom = 1;
  final ValueNotifier<int> gestureFrame = ValueNotifier(0);
  List<MediaRecord>? sourceItems;
  late final List<MediaRecord>? sourceOrder;
  late final AnimationController motion;
  late final AnimationController undoMotion;
  late Animation<Offset> motionAnimation;
  late Animation<double> scaleAnimation;
  late Animation<double> undoProgressAnimation;
  _ReviewUndoEntry? undoCandidate;
  double undoPullProgress = 0;
  bool undoThresholdHaptic = false;
  bool videoControlInteracting = false;
  bool exitPromptOpen = false;
  bool exitPromptBypassed = false;
  bool exitRequestedWhileBusy = false;
  OverlayEntry? edgeNotice;
  String? edgeNoticeMessage;
  Timer? edgeNoticeTimer;

  @override
  void initState() {
    super.initState();
    sourceOrder = widget.source == null
        ? null
        : List<MediaRecord>.of(widget.source!);
    motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 170),
        )..addListener(() {
          if (mounted) {
            dragOffset = motionAnimation.value;
            actionScale = scaleAnimation.value;
            gestureFrame.value++;
          }
        });
    motionAnimation = const AlwaysStoppedAnimation(Offset.zero);
    scaleAnimation = const AlwaysStoppedAnimation(1);
    undoMotion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 360),
        )..addListener(() {
          if (!mounted) return;
          undoPullProgress = undoProgressAnimation.value;
          gestureFrame.value++;
        });
    undoProgressAnimation = const AlwaysStoppedAnimation(0);
    _initialize();
  }

  @override
  void dispose() {
    edgeNotice?.remove();
    edgeNotice = null;
    edgeNoticeTimer?.cancel();
    motion.dispose();
    undoMotion.dispose();
    filmstripController.dispose();
    gestureFrame.dispose();
    super.dispose();
  }

  void _showEdgeNotice(String message) {
    if (edgeNotice != null && edgeNoticeMessage == message) return;
    edgeNotice?.remove();
    edgeNoticeTimer?.cancel();
    late final OverlayEntry notice;
    notice = OverlayEntry(
      builder: (context) => Positioned.fill(
        child: IgnorePointer(
          child: Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  key: const Key('edge-notice'),
                  decoration: BoxDecoration(
                    color: const Color(0xE6FFFFFF),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 12,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 13,
                    ),
                    child: Text(
                      message,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    edgeNotice = notice;
    edgeNoticeMessage = message;
    Overlay.of(context).insert(notice);
    edgeNoticeTimer = Timer(const Duration(milliseconds: 1200), () {
      if (edgeNotice != notice) return;
      notice.remove();
      edgeNotice = null;
      edgeNoticeMessage = null;
      edgeNoticeTimer = null;
    });
  }

  Future<void> _initialize() async {
    if (sourceOrder != null) await _refreshSource();
    total =
        sourceItems?.length ??
        await widget.app.store.count(
          widget.scope,
          pendingOnly: widget.pendingOnly,
          unreviewedOnly: !widget.pendingOnly,
        );
    await _readCounts();
    if (widget.initialIndex != null) {
      if (sourceOrder != null) {
        index = _sourcePositionAt(widget.initialIndex!);
      } else if (widget.pendingOnly) {
        index = widget.initialIndex!;
      } else {
        final selected = await widget.app.store.at(
          widget.scope,
          widget.initialIndex!,
        );
        index = selected == null
            ? 0
            : await widget.app.store.positionOf(
                widget.scope,
                selected.id,
                unreviewedOnly: true,
              );
      }
    } else if (!widget.pendingOnly) {
      final anchor = await widget.app.store.anchor(widget.scope);
      if (anchor != null) {
        index = sourceOrder == null
            ? await widget.app.store.positionOf(
                widget.scope,
                anchor,
                unreviewedOnly: true,
              )
            : _sourcePositionOf(anchor);
        if (index < 0) index = 0;
      }
    }
    if (index >= total && total > 0) index = total - 1;
    await _load();
  }

  void _confirmedRemoval(Set<String> ids) {
    if (!mounted) return;
    widget.onRemoved?.call(ids);
    undoHistory.removeWhere((entry) => ids.contains(entry.item.id));
    sourceOrder?.removeWhere((item) => ids.contains(item.id));
    previewCache.removeWhere((id, _) => ids.contains(id));
    filmstripItemCache.clear();
    _clearUndoPull();
  }

  Future<void> _realignAfterQueue() async {
    if (busy || !mounted) return;
    setState(() => busy = true);
    final anchor = current?.id;
    try {
      filmstripItemCache.clear();
      if (sourceOrder != null) {
        await _refreshSource();
        total = sourceItems!.length;
        if (anchor != null) index = _sourcePositionOf(anchor);
      } else {
        total = await widget.app.store.count(
          widget.scope,
          pendingOnly: widget.pendingOnly,
          unreviewedOnly: !widget.pendingOnly,
        );
        if (anchor != null) {
          index = await widget.app.store.positionOf(
            widget.scope,
            anchor,
            pendingOnly: widget.pendingOnly,
            unreviewedOnly: !widget.pendingOnly,
          );
        }
      }
      index = total == 0 ? 0 : index.clamp(0, total - 1);
      if (mounted) await _load();
    } finally {
      _finishBusy();
    }
  }

  Future<void> _refreshSource() async {
    final original = sourceOrder;
    if (original == null) return;
    if (widget.pendingOnly || widget.includeReviewedSource) {
      final queued = (await widget.app.store.queue())
          .map((r) => r['media_id'])
          .toSet();
      sourceItems = original
          .where((item) => !queued.contains(item.id))
          .toList();
      return;
    }
    final reviewed = await widget.app.store.reviewedIds(widget.scope);
    sourceItems = original
        .where((item) => !reviewed.contains(item.id))
        .toList();
  }

  int _sourcePositionAt(int originalIndex) {
    final original = sourceOrder!;
    if (original.isEmpty) return 0;
    final capped = originalIndex.clamp(0, original.length - 1);
    return _sourcePositionOf(original[capped].id);
  }

  int _sourcePositionOf(String id) {
    final active = sourceItems!;
    final exact = active.indexWhere((item) => item.id == id);
    if (exact >= 0) return exact;
    final originalIndex = sourceOrder!.indexWhere((item) => item.id == id);
    if (originalIndex < 0) return 0;
    final activeIds = active.map((item) => item.id).toSet();
    return sourceOrder!
        .take(originalIndex)
        .where((item) => activeIds.contains(item.id))
        .length;
  }

  void _setCurrentMedia(MediaRecord? item, Uint8List? preview, bool favorite) {
    current = item;
    currentPreview = preview;
    currentFavorite = favorite;
    incoming = null;
    incomingPreview = null;
    previousItem = null;
    previousPreview = null;
    nextItem = null;
    nextPreview = null;
    actionScale = 1;
    dragOffset = Offset.zero;
    dragAxis = null;
    panOffset = Offset.zero;
  }

  Future<void> _load() async {
    final (item, preview) = await _loadAt(index);
    final favorite = item != null && await widget.app.store.isFavorite(item.id);
    if (!mounted) return;
    setState(() {
      _setCurrentMedia(item, preview, favorite);
      zoom = 1;
    });
    if (!widget.pendingOnly && item != null) {
      await widget.app.store.saveAnchor(widget.scope, item);
    }
    _prefetchAround(index);
    _centerFilmstrip();
  }

  Future<MediaRecord?> _itemAt(int target) async {
    if (target < 0 || target >= total) return null;
    return sourceItems == null
        ? widget.app.store.at(
            widget.scope,
            target,
            pendingOnly: widget.pendingOnly,
            unreviewedOnly: !widget.pendingOnly,
          )
        : sourceItems![target];
  }

  Future<MediaRecord?> _filmstripItemAt(int target) =>
      filmstripItemCache.putIfAbsent(target, () => _itemAt(target));

  void _centerFilmstrip() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !filmstripController.hasClients) return;
      final position = filmstripController.position;
      final target = (index * _filmstripItemWidth).clamp(
        0.0,
        position.maxScrollExtent,
      );
      filmstripController.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  int _filmstripIndexAt(double offset) => total == 0
      ? 0
      : (offset / _filmstripItemWidth).round().clamp(0, total - 1);

  bool _handleFilmstripScroll(ScrollNotification notification) {
    if (notification is ScrollStartNotification) {
      filmstripUserScrolling = notification.dragDetails != null;
    }
    if (filmstripUserScrolling && notification is ScrollUpdateNotification) {
      unawaited(
        _selectFromFilmstrip(_filmstripIndexAt(notification.metrics.pixels)),
      );
    }
    if (filmstripUserScrolling && notification is ScrollEndNotification) {
      filmstripUserScrolling = false;
      final target = _filmstripIndexAt(notification.metrics.pixels);
      filmstripController.animateTo(
        target * _filmstripItemWidth,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
    return false;
  }

  Future<void> _selectFromFilmstrip(int target) async {
    if (target < 0 || target >= total || (busy && !filmstripSelecting)) return;
    final request = ++filmstripSelectionRequest;
    if (target == index) {
      if (filmstripSelecting) {
        filmstripSelecting = false;
        _finishBusy();
      }
      return;
    }
    if (!filmstripSelecting) {
      setState(() {
        filmstripSelecting = true;
        busy = true;
      });
    }
    try {
      final (loadedItem, loadedPreview) = await _loadAt(target);
      if (loadedItem == null) return;
      final loadedFavorite = await widget.app.store.isFavorite(loadedItem.id);
      if (!mounted || request != filmstripSelectionRequest) return;
      browseDirection = target > index ? 1 : -1;
      setState(() {
        index = target;
        _setCurrentMedia(loadedItem, loadedPreview, loadedFavorite);
        zoom = 1;
      });
      if (!widget.pendingOnly) {
        await widget.app.store.saveAnchor(widget.scope, loadedItem);
      }
      _prefetchAround(target);
    } finally {
      if (mounted && request == filmstripSelectionRequest) {
        filmstripSelecting = false;
        _finishBusy();
      }
    }
  }

  void _finishBusy() {
    if (!mounted) return;
    setState(() => busy = false);
    if (exitRequestedWhileBusy) {
      exitRequestedWhileBusy = false;
      unawaited(_requestExit());
    }
  }

  Future<Uint8List?> _previewFor(MediaRecord item) {
    final cached = previewCache[item.id];
    if (cached != null) return cached;
    final future = widget.app.media
        .thumbnail(item.id, 1080, 1080)
        .catchError((Object _) => null);
    previewCache[item.id] = future;
    unawaited(
      future.then((bytes) {
        if (bytes == null && identical(previewCache[item.id], future)) {
          previewCache.remove(item.id);
        }
      }),
    );
    if (previewCache.length > 6) {
      final protected = {current?.id, incoming?.id, item.id};
      for (final id in previewCache.keys.toList()) {
        if (previewCache.length <= 6) break;
        if (!protected.contains(id)) previewCache.remove(id);
      }
    }
    return future;
  }

  Future<(MediaRecord?, Uint8List?)> _loadAt(int target) async {
    final item = await _itemAt(target);
    return (item, item == null ? null : await _previewFor(item));
  }

  Future<void> _prefetchAround(int target) async {
    final expectedId = current?.id;
    final neighbors = await Future.wait([
      _loadAt(target - 1),
      _loadAt(target + 1),
    ]);
    if (!mounted || index != target || current?.id != expectedId) return;
    previousItem = neighbors[0].$1;
    previousPreview = neighbors[0].$2;
    nextItem = neighbors[1].$1;
    nextPreview = neighbors[1].$2;
    if (dragOffset.dx.abs() > dragOffset.dy.abs()) {
      browseDirection = dragOffset.dx < 0 ? 1 : -1;
      incoming = browseDirection > 0 ? nextItem : previousItem;
      incomingPreview = browseDirection > 0 ? nextPreview : previousPreview;
    }
    gestureFrame.value++;
  }

  Future<void> _animateTo(
    Offset target, {
    double targetScale = 1,
    double velocity = 0,
    Duration? duration,
  }) async {
    final distance = (target - dragOffset).distance;
    motion.duration =
        duration ??
        (velocity <= 0
            ? const Duration(milliseconds: 220)
            : Duration(
                milliseconds: (distance / velocity * 1000).round().clamp(
                  140,
                  240,
                ),
              ));
    motionAnimation = Tween<Offset>(
      begin: dragOffset,
      end: target,
    ).animate(CurvedAnimation(parent: motion, curve: Curves.easeOutCubic));
    scaleAnimation = Tween<double>(
      begin: actionScale,
      end: targetScale,
    ).animate(CurvedAnimation(parent: motion, curve: Curves.easeInCubic));
    motion.reset();
    await motion.forward();
  }

  Future<void> _animateUndoTo(double target, {Duration? duration}) async {
    undoMotion.duration = duration ?? const Duration(milliseconds: 360);
    undoProgressAnimation = Tween<double>(
      begin: undoPullProgress,
      end: target,
    ).animate(CurvedAnimation(parent: undoMotion, curve: Curves.easeOutCubic));
    await undoMotion.forward(from: 0);
  }

  void _clearUndoPull() {
    undoCandidate = null;
    undoPullProgress = 0;
    undoThresholdHaptic = false;
    undoProgressAnimation = const AlwaysStoppedAnimation(0);
    gestureFrame.value++;
  }

  Future<void> _returnToCenter({double velocity = 0}) async {
    final animations = <Future<void>>[
      _animateTo(Offset.zero, velocity: velocity),
    ];
    if (undoCandidate != null || undoPullProgress > 0) {
      animations.add(
        _animateUndoTo(0, duration: const Duration(milliseconds: 240)),
      );
    }
    await Future.wait(animations);
    if (mounted) {
      setState(() {
        incoming = null;
        incomingPreview = null;
        dragAxis = null;
        panOffset = Offset.zero;
        actionScale = 1;
        _clearUndoPull();
      });
    }
  }

  Future<void> _move(int amount, {double velocity = 0}) async {
    if (busy || current == null) return;
    final next = index + amount;
    if (next < 0 || next >= total) {
      await _returnToCenter(velocity: velocity);
      if (!mounted) return;
      _showEdgeNotice(next < 0 ? '已经是第一张' : '已经是最后一张');
      return;
    }
    setState(() => busy = true);
    try {
      browseDirection = amount;
      final cachedItem = amount == 1
          ? nextItem
          : amount == -1
          ? previousItem
          : null;
      final cachedPreview = amount == 1
          ? nextPreview
          : amount == -1
          ? previousPreview
          : null;
      final loadedItem = cachedItem ?? await _itemAt(next);
      if (loadedItem == null) return;
      if (!mounted) return;
      setState(() {
        incoming = loadedItem;
        incomingPreview = cachedPreview;
      });
      final width = MediaQuery.sizeOf(context).width;
      final animation = _animateTo(
        Offset(amount > 0 ? -width : width, 0),
        velocity: velocity,
      );
      final preview = cachedPreview == null
          ? _previewFor(loadedItem)
          : Future<Uint8List?>.value(cachedPreview);
      final favorite = widget.app.store.isFavorite(loadedItem.id);
      final loadedPreview = await preview;
      final loadedFavorite = await favorite;
      await animation;
      index = next;
      if (mounted) {
        setState(() {
          _setCurrentMedia(loadedItem, loadedPreview, loadedFavorite);
          zoom = 1;
        });
      }
      if (!widget.pendingOnly) {
        await widget.app.store.saveAnchor(widget.scope, loadedItem);
      }
      _prefetchAround(index);
      _centerFilmstrip();
    } finally {
      _finishBusy();
    }
  }

  Future<void> _act(ReviewAction action, {double velocity = 0}) async {
    if (busy || current == null) return;
    if (action == ReviewAction.delete && _lockedSimilar) {
      final lockedId = current!.id;
      setState(() => busy = true);
      try {
        await _returnToCenter();
        if (!mounted) return;
        final confirmed = await showAdaptiveDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog.adaptive(
            title: const Text('将锁定保留的照片加入待删除？'),
            content: const Text('照片会进入待删除队列，稍后可以移出。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('加入待删除'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true || current?.id != lockedId) return;
      } finally {
        _finishBusy();
      }
    }
    final previous = index;
    final actedItem = current!;
    final predictedItem =
        (browseDirection < 0 ? previousItem : nextItem) ?? actedItem;
    final predictedPreview =
        (browseDirection < 0 ? previousPreview : nextPreview) ?? currentPreview;
    setState(() {
      busy = true;
      incoming = predictedItem;
      incomingPreview = predictedPreview;
    });
    HapticFeedback.mediumImpact();
    final size = MediaQuery.sizeOf(context);
    final animation = action == ReviewAction.delete
        ? _animateTo(
            Offset(size.width * 0.4, -size.height * 0.44),
            targetScale: 0.1,
            velocity: velocity,
            duration: const Duration(milliseconds: 170),
          )
        : _animateTo(Offset(0, size.height * 1.08), velocity: velocity);
    try {
      if (action == ReviewAction.delete &&
          await widget.app.media.readable(actedItem.id) == null) {
        await animation;
        if (!mounted) return;
        await _returnToCenter();
        if (mounted) _showEdgeNotice('此项已移除或暂不可访问，未加入待删除');
        return;
      }
      if (widget.pendingOnly && action == ReviewAction.delete) {
        // A pending decision only transfers the mark. Keep normal browsing progress.
        await widget.app.store.markBatch([actedItem]);
      } else {
        final snapshot = await widget.app.store.act(
          widget.scope,
          actedItem,
          action,
        );
        if (snapshot != null && !widget.pendingOnly) {
          undoHistory.add(
            _ReviewUndoEntry(
              snapshot: snapshot,
              item: actedItem,
              preview: currentPreview,
              originalIndex: previous,
            ),
          );
        }
      }
      await _readCounts();
      final removedFromView =
          action != ReviewAction.skip &&
          (!widget.pendingOnly || action != ReviewAction.pending);
      if (removedFromView && sourceItems != null) {
        sourceItems!.removeWhere((item) => item.id == actedItem.id);
      }
      filmstripItemCache.clear();
      total =
          sourceItems?.length ??
          await widget.app.store.count(
            widget.scope,
            pendingOnly: widget.pendingOnly,
            unreviewedOnly: !widget.pendingOnly,
          );
      final next = removedFromView
          ? previous + (browseDirection < 0 ? -1 : 0)
          : previous + browseDirection;
      if (total == 0 || next < 0) {
        index = 0;
      } else if (next >= total) {
        index = total - 1;
      } else {
        index = next;
      }
      final (loadedItem, loadedPreview) = await _loadAt(index);
      final loadedFavorite =
          loadedItem != null &&
          await widget.app.store.isFavorite(loadedItem.id);
      if (!mounted) return;
      setState(() {
        incoming = loadedItem;
        incomingPreview = loadedPreview;
      });
      await animation;
      if (mounted) {
        setState(() {
          _setCurrentMedia(loadedItem, loadedPreview, loadedFavorite);
          zoom = 1;
        });
      }
      if (loadedItem != null && !widget.pendingOnly) {
        await widget.app.store.saveAnchor(widget.scope, loadedItem);
      }
      if ((widget.pendingOnly ||
              widget.similarGroup && action == ReviewAction.delete) &&
          total == 0 &&
          mounted &&
          Navigator.canPop(context)) {
        await _exitReview();
        return;
      }
      _prefetchAround(index);
      _centerFilmstrip();
    } on ExpiredReviewAction {
      await animation;
      if (mounted) await _returnToCenter();
      if (mounted) _showEdgeNotice('此项已在待删除中');
    } finally {
      _finishBusy();
    }
  }

  void _onPanUpdate(Offset delta) {
    if (busy || current == null) return;
    panOffset += delta;
    if (dragAxis == null && panOffset.distance < 8) return;
    if (dragAxis == null) {
      final horizontal = panOffset.dx.abs();
      final vertical = panOffset.dy.abs();
      final larger = horizontal >= vertical ? horizontal : vertical;
      final smaller = horizontal >= vertical ? vertical : horizontal;
      if (larger < smaller * 1.25 && panOffset.distance < 24) return;
      dragAxis = panOffset.dx.abs() >= panOffset.dy.abs()
          ? Axis.horizontal
          : Axis.vertical;
    }
    final undoPull =
        dragAxis == Axis.vertical &&
        panOffset.dy > 0 &&
        !widget.pendingOnly &&
        widget.app.downAction == DownSwipeAction.undo;
    if (undoPull) {
      dragOffset = Offset.zero;
      actionScale = 1;
      undoCandidate = undoHistory.isEmpty ? null : undoHistory.last;
      undoPullProgress = (panOffset.dy / _undoActionDistance).clamp(0.0, 1.0);
      if (undoPullProgress >= 1 &&
          !undoThresholdHaptic &&
          undoCandidate != null) {
        undoThresholdHaptic = true;
        HapticFeedback.lightImpact();
      } else if (undoPullProgress < 1) {
        undoThresholdHaptic = false;
      }
      gestureFrame.value++;
      return;
    }
    if (undoCandidate != null || undoPullProgress > 0) _clearUndoPull();
    final next = dragAxis == Axis.horizontal
        ? Offset(panOffset.dx, 0)
        : Offset(0, panOffset.dy);
    dragOffset = next;
    if (dragAxis == Axis.vertical) {
      incoming = null;
      incomingPreview = null;
    } else {
      browseDirection = next.dx < 0 ? 1 : -1;
      incoming = browseDirection > 0 ? nextItem : previousItem;
      incomingPreview = browseDirection > 0 ? nextPreview : previousPreview;
    }
    gestureFrame.value++;
  }

  bool _commitsSwipe({
    required double distance,
    required double velocity,
    required double crossVelocity,
    required double distanceThreshold,
    required double flingDistance,
    required double flingVelocity,
  }) =>
      distance.abs() >= distanceThreshold ||
      (distance.abs() >= flingDistance &&
          velocity.abs() >= flingVelocity &&
          velocity.abs() >= crossVelocity.abs() * 1.2 &&
          (velocity == 0 || distance.sign == velocity.sign));

  Future<void> _onPanEnd(Velocity velocity) async {
    if (busy || current == null) return;
    final speed = velocity.pixelsPerSecond;
    final undoPull =
        dragAxis == Axis.vertical &&
        panOffset.dy > 0 &&
        !widget.pendingOnly &&
        widget.app.downAction == DownSwipeAction.undo;
    final verticalDistance = undoPull ? panOffset.dy : dragOffset.dy;
    final verticalCommit = _commitsSwipe(
      distance: verticalDistance,
      velocity: speed.dy,
      crossVelocity: speed.dx,
      distanceThreshold: undoPull
          ? _undoActionDistance
          : _verticalActionDistance,
      flingDistance: undoPull ? _undoFlingDistance : _verticalFlingDistance,
      flingVelocity: undoPull ? _undoFlingVelocity : _verticalFlingVelocity,
    );
    if (dragAxis == Axis.vertical && verticalCommit) {
      if (verticalDistance > 0 &&
          (widget.pendingOnly ||
              widget.app.downAction == DownSwipeAction.returnToAlbum)) {
        setState(() => busy = true);
        await _animateTo(
          Offset(0, MediaQuery.sizeOf(context).height * 1.08),
          velocity: speed.dy.abs(),
        );
        if (!mounted) return;
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          await _exitReview();
        } else {
          _finishBusy();
          await _returnToCenter(velocity: speed.dy.abs());
        }
        return;
      }
      if (verticalDistance > 0 &&
          widget.app.downAction == DownSwipeAction.undo) {
        await _undo(fromSwipe: true, velocity: speed.dy.abs());
        return;
      }
      final action = dragOffset.dy < 0
          ? ReviewAction.delete
          : widget.app.downAction.reviewAction;
      if (action == null) {
        await _returnToCenter(velocity: speed.dy.abs());
      } else {
        await _act(action, velocity: speed.dy.abs());
      }
      return;
    }
    final horizontalDistance = (MediaQuery.sizeOf(context).width * 0.16).clamp(
      52.0,
      68.0,
    );
    final horizontalCommit = _commitsSwipe(
      distance: dragOffset.dx,
      velocity: speed.dx,
      crossVelocity: speed.dy,
      distanceThreshold: horizontalDistance,
      flingDistance: _horizontalFlingDistance,
      flingVelocity: _horizontalFlingVelocity,
    );
    if (dragAxis == Axis.horizontal && horizontalCommit) {
      await _move(dragOffset.dx < 0 ? 1 : -1, velocity: speed.dx.abs());
      return;
    }
    await _returnToCenter(velocity: speed.distance);
  }

  Future<void> _undo({bool fromSwipe = false, double velocity = 0}) async {
    if (busy) return;
    if (undoHistory.isEmpty) {
      if (fromSwipe) {
        await _returnToCenter(velocity: velocity);
        if (mounted) _showEdgeNotice('暂无可撤回的操作');
      }
      return;
    }
    final entry = undoHistory.removeLast();
    setState(() {
      busy = true;
      undoCandidate = entry;
      if (!fromSwipe) undoPullProgress = 0;
    });
    try {
      if (await widget.app.media.readable(entry.item.id) == null) {
        if (mounted) {
          await _returnToCenter();
          if (mounted) _showEdgeNotice('此项已移除或无法读取，不能撤回');
        }
        return;
      }
      await Future.wait([
        _animateUndoTo(1, duration: const Duration(milliseconds: 360)),
        widget.app.store.undo(entry.snapshot),
      ]);
      await _readCounts();
      if (sourceItems != null) {
        sourceItems!.removeWhere((item) => item.id == entry.item.id);
        final restoredIndex = entry.originalIndex.clamp(0, sourceItems!.length);
        sourceItems!.insert(restoredIndex, entry.item);
        index = restoredIndex;
      }
      filmstripItemCache.clear();
      total =
          sourceItems?.length ??
          await widget.app.store.count(
            widget.scope,
            pendingOnly: widget.pendingOnly,
            unreviewedOnly: !widget.pendingOnly,
          );
      if (sourceItems == null) {
        index = await widget.app.store.positionOf(
          widget.scope,
          entry.item.id,
          pendingOnly: widget.pendingOnly,
          unreviewedOnly: !widget.pendingOnly,
        );
      }
      if (index < 0) index = 0;
      final favorite = await widget.app.store.isFavorite(entry.item.id);
      if (!mounted) return;
      setState(() {
        _setCurrentMedia(entry.item, entry.preview, favorite);
        _clearUndoPull();
      });
      await widget.app.store.saveAnchor(widget.scope, entry.item);
      _prefetchAround(index);
      _centerFilmstrip();
      _showEdgeNotice('已撤回 1 张');
    } on ExpiredReviewAction {
      if (mounted) {
        await _returnToCenter();
        if (mounted) _showEdgeNotice('此项已处理，不能再撤回');
      }
    } catch (_) {
      undoHistory.add(entry);
      if (mounted) {
        await _animateUndoTo(0, duration: const Duration(milliseconds: 240));
        if (mounted) {
          setState(_clearUndoPull);
          _showEdgeNotice('撤回失败，请重试');
        }
      }
    } finally {
      _finishBusy();
    }
  }

  Future<void> _toggleFavorite() async {
    if (busy || current == null) return;
    final id = current!.id;
    final next = !currentFavorite;
    await widget.app.store.setFavorite(id, next);
    if (!mounted || current?.id != id) return;
    HapticFeedback.selectionClick();
    setState(() => currentFavorite = next);
  }

  Future<void> _requestExit() async {
    if (exitPromptOpen) return;
    if (busy) {
      exitRequestedWhileBusy = true;
      return;
    }
    exitPromptOpen = true;
    try {
      final latestQueueCount = (await widget.app.store.queue()).length;
      if (!mounted) return;
      if (latestQueueCount != queueCount) {
        setState(() => queueCount = latestQueueCount);
      }
      if (widget.pendingOnly ||
          current != null ||
          latestQueueCount == 0 ||
          exitPromptBypassed) {
        await _exitReview();
        return;
      }
      final openQueue = await showAdaptiveDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog.adaptive(
          title: const Text('别忘了删除照片'),
          content: Text(
            '本次整理已完成，待删除队列中还有 $latestQueueCount 项照片或视频尚未最终删除。是否现在进入队列复核并删除？',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('稍后再说'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('进入待删除队列删除'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (openQueue == true) {
        setState(() => exitPromptBypassed = true);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) =>
                QueueScreen(widget.app, onRemoved: widget.onRemoved),
          ),
        );
      } else {
        await _exitReview();
      }
    } finally {
      exitPromptOpen = false;
    }
  }

  Future<void> _exitReview() async {
    if (!mounted) return;
    setState(() => exitPromptBypassed = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.pop(context, current?.id);
  }

  Widget _mediaStage(MediaRecord item) => _AppleZoomableMedia(
    key: ValueKey('review-media-${item.id}'),
    surfaceKey: const Key('review-gesture'),
    viewerKey: const Key('review-zoom'),
    onSwipeUpdate: _onPanUpdate,
    onSwipeEnd: _onPanEnd,
    onSwipeCancel: () => unawaited(_returnToCenter()),
    swipeEnabled: !videoControlInteracting,
    isSwipeBlocked: () => busy || videoControlInteracting,
    onZoomChanged: (isZoomed) {
      zoom = isZoomed ? 2 : 1;
      gestureFrame.value++;
    },
    child: ValueListenableBuilder<int>(
      valueListenable: gestureFrame,
      builder: (context, _, _) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final horizontalTransition =
            dragOffset.dx.abs() > dragOffset.dy.abs() && dragOffset.dx != 0;
        final incomingOffset = horizontalTransition
            ? Offset(
                dragOffset.dx +
                    (browseDirection > 0 ? screenWidth : -screenWidth),
                0,
              )
            : Offset.zero;
        final returning = undoCandidate;
        final returnProgress = undoPullProgress.clamp(0.0, 1.0);
        final returnOpacity = Curves.easeOut.transform(returnProgress);
        final returnStart = Offset(
          screenWidth * 0.4,
          -MediaQuery.sizeOf(context).height * 0.44,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (incoming != null)
              Transform.translate(
                key: const Key('incoming-media-translation'),
                offset: incomingOffset,
                child: MediaView(
                  widget.app.media,
                  incoming!,
                  key: ValueKey('incoming-${incoming!.id}'),
                  autoplay: false,
                  previewBytes: incomingPreview,
                  controlsVisible: false,
                  contentPadding: _mediaInsets(context),
                ),
              ),
            Transform.translate(
              key: const Key('media-drag-translation'),
              offset: dragOffset,
              child: Transform.scale(
                key: const Key('action-media-scale'),
                scale: actionScale,
                child: MediaView(
                  widget.app.media,
                  item,
                  key: ValueKey(item.id),
                  previewBytes: currentPreview,
                  controlsVisible: zoom <= 1.001,
                  videoProgressBottom: immersive ? 80 : 183,
                  contentPadding: _mediaInsets(context),
                  onControlInteractionChanged: (active) {
                    if (!mounted || videoControlInteracting == active) return;
                    setState(() => videoControlInteracting = active);
                  },
                ),
              ),
            ),
            if (returning != null && undoPullProgress > 0)
              Opacity(
                key: const Key('undo-return-opacity'),
                opacity: returnOpacity,
                child: Transform.translate(
                  key: const Key('undo-return-translation'),
                  offset: Offset.lerp(
                    returnStart,
                    Offset.zero,
                    returnProgress,
                  )!,
                  child: Transform.scale(
                    key: const Key('undo-return-scale'),
                    scale: ui.lerpDouble(0.1, 1, returnProgress)!,
                    child: MediaView(
                      widget.app.media,
                      returning.item,
                      key: ValueKey('undo-return-media-${returning.item.id}'),
                      autoplay: false,
                      previewBytes: returning.preview,
                      controlsVisible: false,
                      contentPadding: _mediaInsets(context),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _filmstrip() => SizedBox(
    key: const Key('review-filmstrip'),
    height: 46,
    child: LayoutBuilder(
      builder: (context, constraints) =>
          NotificationListener<ScrollNotification>(
            onNotification: _handleFilmstripScroll,
            child: ListView.builder(
              controller: filmstripController,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(
                horizontal:
                    (constraints.maxWidth - _filmstripSelectedWidth) / 2,
              ),
              itemCount: total,
              itemBuilder: (context, target) => FutureBuilder<MediaRecord?>(
                future: _filmstripItemAt(target),
                builder: (context, snapshot) {
                  final media = snapshot.data;
                  final selected = target == index;
                  return GestureDetector(
                    key: media == null
                        ? ValueKey('review-filmstrip-$target')
                        : ValueKey('review-filmstrip-${media.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: media == null || selected || busy
                        ? null
                        : () {
                            filmstripController.animateTo(
                              target * _filmstripItemWidth,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                            );
                            unawaited(_selectFromFilmstrip(target));
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      width: selected
                          ? _filmstripSelectedWidth
                          : _filmstripItemWidth,
                      alignment: Alignment.center,
                      child: AnimatedContainer(
                        key: media == null
                            ? ValueKey('review-filmstrip-tile-$target')
                            : ValueKey('review-filmstrip-tile-${media.id}'),
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        width: selected
                            ? _filmstripSelectedTileWidth
                            : _filmstripItemWidth - 4,
                        height: selected ? 46 : 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2A3342),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: selected
                                ? _systemBlue
                                : const Color(0x6699A7BC),
                            width: selected ? 3 : 0.8,
                          ),
                          boxShadow: selected
                              ? const [
                                  BoxShadow(
                                    color: Color(0x55000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ]
                              : null,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: media == null
                            ? const Icon(
                                Icons.image_outlined,
                                color: Colors.white70,
                              )
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  MediaThumb(
                                    widget.app.media,
                                    media.id,
                                    width: 96,
                                    height: 96,
                                  ),
                                  if (media.type == 2)
                                    const Center(
                                      child: Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 18,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black,
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
    ),
  );

  Future<void> _showMediaDetails(MediaRecord item) =>
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: _card(context),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.type == 2 ? '视频详情' : '照片详情',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              _detailRow('拍摄时间', _formatMediaDateTime(item.takenAt)),
              _detailRow(
                '尺寸',
                item.width > 0 && item.height > 0
                    ? '${item.width} × ${item.height}'
                    : '尺寸未知',
              ),
              _detailRow(
                '类型',
                item.type == 2
                    ? '视频'
                    : item.live
                    ? '实况照片'
                    : '照片',
              ),
              if (item.type == 2)
                _detailRow('时长', _formatMediaDuration(item.duration)),
            ],
          ),
        ),
      );

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: TextStyle(color: _muted(context), fontSize: 15),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final item = current;
    final content = AnnotatedRegion<SystemUiOverlayStyle>(
      value: (immersive ? SystemUiOverlayStyle.light : _skyOverlay(context))
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: reviewBackground,
            systemNavigationBarIconBrightness: immersive || _night(context)
                ? Brightness.light
                : Brightness.dark,
          ),
      child: Scaffold(
        backgroundColor: reviewBackground,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (item == null)
              Center(
                child: _glass(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 18,
                  ),
                  child: const Text(
                    '本范围已整理完成',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
              )
            else
              _mediaStage(item),
            if (immersive && zoom <= 1.001)
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x9C000000),
                          Colors.transparent,
                          Colors.transparent,
                          Color(0xAA000000),
                        ],
                        stops: [0, .19, .78, 1],
                      ),
                    ),
                  ),
                ),
              ),
            ValueListenableBuilder<int>(
              valueListenable: gestureFrame,
              builder: (context, _, _) => Visibility(
                visible: zoom <= 1.001,
                child: SafeArea(
                  minimum: _immersiveHeaderPadding,
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topLeft,
                        child: _glassIcon(
                          tooltip: '返回',
                          icon: Icons.arrow_back_ios_new_rounded,
                          onPressed: busy ? null : _requestExit,
                          diameter: 44,
                          iconSize: 19,
                          color: _appleGlass,
                        ),
                      ),
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            50,
                            0,
                            _canMarkPending ? 104 : 50,
                            0,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (item != null) ...[
                                  Text(
                                    _formatMediaDate(item.takenAt),
                                    style: TextStyle(
                                      color: immersive
                                          ? Colors.white
                                          : _ink(context),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (item.takenAt > 0)
                                    Text(
                                      _formatMediaDateTime(item.takenAt)
                                          .split(' ')
                                          .last,
                                      style: TextStyle(
                                        color: immersive
                                            ? Colors.white
                                            : _muted(context),
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                                if (item == null ||
                                    immersive ||
                                    MediaQuery.sizeOf(context).height <= 570)
                                  Text(
                                    item == null
                                        ? '$total / $total'
                                        : '${index + 1} / $total',
                                    style: TextStyle(
                                      color: immersive
                                          ? Colors.white
                                          : _ink(context),
                                      fontSize: 13,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (!widget.pendingOnly)
                        Align(
                          alignment: Alignment.topRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_canMarkPending) ...[
                                _inboxButton(pending: true),
                                const SizedBox(width: 7),
                              ],
                              _inboxButton(pending: false),
                            ],
                          ),
                        ),
                      if (!immersive &&
                          item != null &&
                          MediaQuery.sizeOf(context).height > 570)
                        Positioned(
                          left: 6,
                          right: 4,
                          bottom: 144,
                          child: Row(
                            children: [
                              Text(
                                '${index + 1} / $total',
                                style: TextStyle(
                                  color: _ink(context),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Spacer(),
                              SizedBox(
                                width: 44,
                                height: 36,
                                child: IconButton(
                                  tooltip: '返回网格',
                                  padding: EdgeInsets.zero,
                                  onPressed: busy ? null : _requestExit,
                                  icon: Icon(
                                    Icons.grid_view_rounded,
                                    color: _muted(context),
                                    size: 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (!immersive)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: MediaQuery.sizeOf(context).height > 570
                              ? 97
                              : 56,
                          child: _filmstrip(),
                        ),
                      if (item != null)
                        Positioned(
                          left: 2,
                          right: 2,
                          bottom: MediaQuery.sizeOf(context).height > 570
                              ? (immersive ? 68 : (item.type == 2 ? 218 : 190))
                              : null,
                          top: MediaQuery.sizeOf(context).height > 570
                              ? null
                              : 58,
                          child: Row(
                            children: [
                              _glassIcon(
                                key: const Key('toggle-immersive'),
                                tooltip: immersive ? '退出全屏' : '全屏查看',
                                icon: immersive
                                    ? Icons.fullscreen_exit
                                    : Icons.fullscreen,
                                diameter: 38,
                                onPressed: () =>
                                    setState(() => immersive = !immersive),
                              ),
                              const Spacer(),
                              _glassIcon(
                                key: const Key('media-details-control'),
                                tooltip: item.type == 2 ? '视频详情' : '照片详情',
                                icon: Icons.info_outline_rounded,
                                diameter: 38,
                                onPressed: busy
                                    ? null
                                    : () => _showMediaDetails(item),
                              ),
                            ],
                          ),
                        ),
                      if (!immersive && MediaQuery.sizeOf(context).height > 570)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 62,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _lockedSimilar
                                    ? '已锁定保留 · 上滑可重新选择'
                                    : _lastSimilar
                                    ? '本组最后一张 · 上滑也可加入待删除'
                                    : '左右浏览   ·   上滑待删除   ·   下滑${widget.pendingOnly ? "返回" : widget.app.downAction.label}',
                                style: TextStyle(
                                  color: _muted(context),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (undoCandidate != null && undoPullProgress >= 1)
                        Positioned(
                          key: const Key('undo-release-hint'),
                          left: 0,
                          right: 0,
                          top: 64,
                          child: Center(
                            child: _glass(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 9,
                              ),
                              child: const Text(
                                '松开撤回上一张',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: widget.pendingOnly
                            ? _PendingActions(
                                onKeep: busy || item == null
                                    ? null
                                    : () => _act(ReviewAction.restore),
                                onQueue: busy || item == null
                                    ? null
                                    : () => _act(ReviewAction.delete),
                              )
                            : Row(
                                children: [
                                  _glassIcon(
                                    key: const Key('undo-control'),
                                    tooltip: '撤销上一步',
                                    icon: Icons.undo_rounded,
                                    onPressed: busy || undoHistory.isEmpty
                                        ? null
                                        : _undo,
                                  ),
                                  const SizedBox(width: 8),
                                  if (_canMarkPending) ...[
                                    _glassIcon(
                                      key: const Key('review-mark-pending'),
                                      tooltip: '标为待定',
                                      icon: Icons.schedule_rounded,
                                      tint: _pendingIconColor(context),
                                      onPressed: busy || item == null
                                          ? null
                                          : () => _act(ReviewAction.pending),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: const Key('sky-mark-delete'),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(50),
                                        shape: const StadiumBorder(),
                                        backgroundColor: _skyBlue,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      onPressed: busy || item == null
                                          ? null
                                          : () => _act(ReviewAction.delete),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 20,
                                      ),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _lockedSimilar ? '解锁并加入待删' : '加入待删除',
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _glassIcon(
                                    key: const Key('favorite-control'),
                                    tooltip: currentFavorite ? '取消收藏' : '收藏',
                                    icon: currentFavorite
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    onPressed: busy || item == null
                                        ? null
                                        : _toggleFavorite,
                                    color: currentFavorite
                                        ? const Color(0xD9E9A23B)
                                        : _appleGlass,
                                  ),
                                ],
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
    return PopScope<Object?>(
      canPop: exitPromptBypassed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestExit());
      },
      child: content,
    );
  }

  Widget _glass({
    required Widget child,
    required EdgeInsets padding,
    Color color = _appleGlass,
  }) => _GlassSurface(color: color, radius: 22, padding: padding, child: child);

  Widget _glassIcon({
    Key? key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    double diameter = 48,
    double iconSize = 22,
    Color color = _appleGlass,
    Color? tint,
  }) => _GlassIconButton(
    buttonKey: key,
    tooltip: tooltip,
    icon: icon,
    onPressed: onPressed,
    diameter: diameter,
    iconSize: iconSize,
    color: immersive
        ? Colors.black45
        : color == _appleGlass
        ? _card(context)
        : color,
    foregroundColor: tint ?? (immersive ? Colors.white : _ink(context)),
  );
}

class MediaView extends StatefulWidget {
  const MediaView(
    this.media,
    this.item, {
    super.key,
    this.previewBytes,
    this.autoplay = true,
    this.videoProgressBottom = 10,
    this.controlsVisible = true,
    this.volumeButtonEvents,
    this.contentPadding = const EdgeInsets.all(16),
    this.onControlInteractionChanged,
  });
  final MediaRepository media;
  final MediaRecord item;
  final Uint8List? previewBytes;
  final bool autoplay;
  final double videoProgressBottom;
  final bool controlsVisible;
  final Stream<void>? volumeButtonEvents;
  final EdgeInsets contentPadding;
  final ValueChanged<bool>? onControlInteractionChanged;

  @override
  State<MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<MediaView> with WidgetsBindingObserver {
  VideoPlayerController? player;
  bool loading = false;
  bool muted = true;
  bool livePhotoPressed = false;
  bool livePhotoPlaying = false;
  bool videoCompleted = false;
  StreamSubscription<void>? volumeButtonSubscription;

  bool get canPlayLivePhoto =>
      widget.item.live && widget.media.supportsLivePhotoPlayback;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listenForHardwareVolume();
    if (widget.item.type == 2 && widget.autoplay) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    livePhotoPressed = false;
    livePhotoPlaying = false;
    unawaited(player?.pause());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(volumeButtonSubscription?.cancel());
    player?.removeListener(_handlePlayback);
    player?.dispose();
    super.dispose();
  }

  void _listenForHardwareVolume() {
    if (widget.item.type != 2 || !widget.autoplay) return;
    final events = widget.volumeButtonEvents;
    if (events == null && !Platform.isAndroid && !Platform.isIOS) return;
    volumeButtonSubscription = (events ?? _hardwareVolumeButtonEvents).listen(
      (_) => unawaited(_enableSoundFromHardwareVolume()),
    );
  }

  Future<void> _enableSoundFromHardwareVolume() async {
    if (!muted) return;
    muted = false;
    if (mounted) setState(() {});
    final controller = player;
    if (controller?.value.isInitialized == true) await controller!.setVolume(1);
  }

  void _handlePlayback() {
    final controller = player;
    if (controller == null || widget.item.type != 2 || videoCompleted) return;
    final value = controller.value;
    if (!value.isInitialized || value.duration <= Duration.zero) return;
    if (value.position < value.duration) return;
    videoCompleted = true;
    unawaited(controller.pause());
    unawaited(controller.seekTo(Duration.zero));
    if (mounted) setState(() {});
  }

  Future<void> _play() async {
    if (!mounted || loading) return;
    if (player != null) {
      if (videoCompleted) {
        videoCompleted = false;
        await player!.seekTo(Duration.zero);
        await player!.play();
      } else {
        player!.value.isPlaying ? await player!.pause() : await player!.play();
      }
      setState(() {});
      return;
    }
    setState(() => loading = true);
    try {
      final file = await widget.media.videoFile(widget.item.id);
      if (file == null) throw StateError('视频不可访问');
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      await controller.setVolume(0);
      if (!mounted || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        await controller.dispose();
        return;
      }
      player = controller;
      controller.addListener(_handlePlayback);
      videoCompleted = false;
      await controller.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('视频暂时无法播放，可继续整理')));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _startLivePhoto() async {
    if (!canPlayLivePhoto || loading) return;
    livePhotoPressed = true;
    final existing = player;
    if (existing != null) {
      await existing.seekTo(Duration.zero);
      if (!livePhotoPressed) return;
      await existing.play();
      if (mounted) setState(() => livePhotoPlaying = true);
      return;
    }
    setState(() => loading = true);
    try {
      final file = await widget.media.livePhotoVideoFile(widget.item.id);
      if (file == null || !livePhotoPressed) return;
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      if (!mounted || !livePhotoPressed) {
        await controller.dispose();
        return;
      }
      player = controller;
      await controller.play();
      if (mounted) setState(() => livePhotoPlaying = true);
    } catch (_) {
      // Keep the still image visible when the paired motion resource is unavailable.
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _stopLivePhoto() async {
    if (!canPlayLivePhoto) return;
    livePhotoPressed = false;
    final controller = player;
    if (controller != null) {
      await controller.pause();
      await controller.seekTo(Duration.zero);
    }
    if (mounted) setState(() => livePhotoPlaying = false);
  }

  String _formatDuration(Duration value) {
    final minutes = value.inMinutes;
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _toggleMuted() async {
    final controller = player;
    if (controller?.value.isInitialized != true) return;
    final nextMuted = !muted;
    await controller!.setVolume(nextMuted ? 0 : 1);
    if (mounted) setState(() => muted = nextMuted);
  }

  Widget _soundButton({required bool enabled}) => IconButton(
    key: const Key('video-sound-toggle'),
    tooltip: muted ? '开启声音' : '关闭声音',
    onPressed: enabled ? _toggleMuted : null,
    color: Colors.white,
    disabledColor: Colors.white54,
    icon: Icon(
      muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
      size: 22,
    ),
  );

  Widget _playPauseButton({VideoPlayerValue? value}) => IconButton(
    key: const Key('video-play-pause'),
    tooltip: value?.isPlaying == true ? '暂停视频' : '播放视频',
    onPressed: loading ? null : _play,
    color: Colors.white,
    disabledColor: Colors.white54,
    icon: loading
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Colors.white,
            ),
          )
        : Icon(
            value?.isPlaying == true
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            size: 26,
          ),
  );

  Widget _videoScrubber({
    required double value,
    required double max,
    required ValueChanged<double>? onChanged,
  }) => SliderTheme(
    data: SliderTheme.of(context).copyWith(
      trackHeight: 3.5,
      activeTrackColor: Colors.white,
      inactiveTrackColor: Colors.white38,
      thumbColor: Colors.white,
      disabledThumbColor: Colors.white70,
      overlayColor: const Color(0x33FFFFFF),
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 6,
        disabledThumbRadius: 5,
        elevation: 0,
        pressedElevation: 1,
      ),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
    ),
    child: Slider(
      key: const Key('video-scrubber'),
      value: value.clamp(0, max),
      min: 0,
      max: max,
      onChanged: onChanged,
    ),
  );

  Widget _videoProgress() {
    final controller = player;
    if (controller?.value.isInitialized != true) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('0:00'),
              Text(_formatDuration(Duration(seconds: widget.item.duration))),
            ],
          ),
          Row(
            children: [
              _playPauseButton(),
              Expanded(
                child: _videoScrubber(
                  value: 0,
                  max: widget.item.duration > 0
                      ? widget.item.duration.toDouble()
                      : 1,
                  onChanged: null,
                ),
              ),
              _soundButton(enabled: false),
            ],
          ),
        ],
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller!,
      builder: (context, value, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_formatDuration(value.position)),
              Text(_formatDuration(value.duration)),
            ],
          ),
          Row(
            children: [
              _playPauseButton(value: value),
              Expanded(
                child: _videoScrubber(
                  value: value.position.inMilliseconds / 1000,
                  max: value.duration > Duration.zero
                      ? value.duration.inMilliseconds / 1000
                      : 1,
                  onChanged: (seconds) => unawaited(
                    controller.seekTo(
                      Duration(milliseconds: (seconds * 1000).round()),
                    ),
                  ),
                ),
              ),
              _soundButton(enabled: true),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showVideo =
        player?.value.isInitialized == true &&
        !videoCompleted &&
        (widget.item.type == 2 || livePhotoPlaying);
    final media = showVideo
        ? AspectRatio(
            aspectRatio: player!.value.aspectRatio,
            child: VideoPlayer(player!),
          )
        : MediaThumb(
            widget.media,
            widget.item.id,
            width: 1080,
            height: 1080,
            fit: BoxFit.contain,
            initialBytes: widget.previewBytes,
            placeholderColor: const Color(0xFF62666D),
            showPlaceholderIcon: false,
          );

    return GestureDetector(
      key: canPlayLivePhoto ? const Key('live-photo-hold-target') : null,
      behavior: HitTestBehavior.opaque,
      onLongPressStart: canPlayLivePhoto ? (_) => _startLivePhoto() : null,
      onLongPressEnd: canPlayLivePhoto ? (_) => _stopLivePhoto() : null,
      onLongPressCancel: canPlayLivePhoto ? _stopLivePhoto : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: widget.contentPadding,
            child: Center(
              child: DecoratedBox(
                key: const Key('media-surface-shadow'),
                decoration: const BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x3D000000),
                      blurRadius: 24,
                      spreadRadius: 1,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(19),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      media,
                      if (widget.item.live && widget.controlsVisible)
                        const Positioned(
                          key: Key('live-photo-badge'),
                          left: 12,
                          top: 12,
                          child: _LivePhotoBadge(showLabel: true),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.item.type == 2 && widget.controlsVisible)
            Positioned(
              key: const Key('video-progress'),
              left: 30,
              right: 30,
              bottom: widget.videoProgressBottom,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) =>
                    widget.onControlInteractionChanged?.call(true),
                onPointerUp: (_) =>
                    widget.onControlInteractionChanged?.call(false),
                onPointerCancel: (_) =>
                    widget.onControlInteractionChanged?.call(false),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xA6000000),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0x88FFFFFF)),
                    boxShadow: const [
                      BoxShadow(color: Color(0x33000000), blurRadius: 12),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 7, 8, 2),
                    child: DefaultTextStyle(
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      child: _videoProgress(),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class QueueScreen extends StatefulWidget {
  const QueueScreen(this.app, {super.key, this.onRemoved});
  final void Function(Set<String>)? onRemoved;
  final CleanerState app;

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  List<Map<String, Object?>> rows = [];
  int loadRevision = 0;
  bool checking = true;
  final unavailable = <String>{};
  final selected = <String>{};
  bool large = false;
  String? focused;
  final Map<String, int> sizes = {};
  int sizeRevision = 0;
  Future<void> _loadSizes() async {
    final rev = ++sizeRevision;
    final ids = rows
        .map((r) => r['media_id'] as String)
        .where((id) => !sizes.containsKey(id))
        .toList();
    for (var start = 0; start < ids.length; start += 48) {
      if (!mounted || rev != sizeRevision) return;
      final result = await widget.app.media.mediaSizes(
        ids.skip(start).take(48),
      );
      if (!mounted || rev != sizeRevision) return;
      setState(() => sizes.addAll(result));
    }
  }

  void _pick(String id) {
    if (busy) return;
    setState(() {
      if (!selected.remove(id)) selected.add(id);
    });
  }

  final queueGridKey = GlobalKey();
  final queueScroll = ScrollController();
  bool busy = false;
  int? selectionPointer;
  int? selectionStartIndex;
  Offset? selectionStartPosition;
  Set<String> selectionBase = {};
  bool selectionDragActive = false;
  bool selectionDragValue = true;
  String? suppressCheckboxId;
  Timer? selectionAutoScrollTimer;
  Offset? selectionDragPosition;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    selectionAutoScrollTimer?.cancel();
    queueScroll.dispose();
    super.dispose();
  }

  void _selectionPointerDown(int index, PointerDownEvent event) {
    if (busy) return;
    setState(() {
      selectionPointer = event.pointer;
      selectionStartIndex = index;
      selectionStartPosition = event.position;
      selectionBase = Set.of(selected);
      selectionDragActive = false;
      selectionDragPosition = null;
      suppressCheckboxId = null;
    });
  }

  int? _queueIndexAt(Offset globalPosition) {
    final box = queueGridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final local = box.globalToLocal(globalPosition);
    if (local.dx < 8 || local.dx > box.size.width - 8 || local.dy < 0) {
      return null;
    }
    final columns = _queueColumns(box.size.width);
    const spacing = 4.0;
    final extent = (box.size.width - 16 - spacing * (columns - 1)) / columns;
    final stride = extent + spacing;
    final columnPosition = local.dx - 8;
    final column = (columnPosition / stride).floor();
    if (column < 0 || column >= columns) return null;
    final contentY =
        local.dy +
        (queueScroll.hasClients ? queueScroll.offset : 0) -
        (_appHeaderInset(context) + 52);
    if (contentY < 0) return null;
    final row = (contentY / stride).floor();
    final index = row * columns + column;
    return index >= 0 && index < rows.length ? index : null;
  }

  void _applySelectionAt(Offset position) {
    final start = selectionStartIndex;
    if (start == null) return;
    final target = _queueIndexAt(position);
    if (target == null) return;
    final next = Set<String>.of(selectionBase);
    final first = start < target ? start : target;
    final last = start > target ? start : target;
    for (var index = first; index <= last; index++) {
      final id = rows[index]['media_id'] as String;
      selectionDragValue ? next.add(id) : next.remove(id);
    }
    if (next.length == selected.length && next.containsAll(selected)) return;
    setState(() {
      selected
        ..clear()
        ..addAll(next);
    });
  }

  void _startSelectionAutoScroll() {
    selectionAutoScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) {
        final position = selectionDragPosition;
        final box =
            queueGridKey.currentContext?.findRenderObject() as RenderBox?;
        if (!selectionDragActive ||
            position == null ||
            box == null ||
            !box.hasSize ||
            !queueScroll.hasClients) {
          return;
        }
        if (_scrollSelectionAtEdge(queueScroll, box, position)) {
          _applySelectionAt(position);
        }
      },
    );
  }

  void _selectionPointerMove(PointerMoveEvent event) {
    final start = selectionStartIndex;
    final origin = selectionStartPosition;
    if (event.pointer != selectionPointer || start == null || origin == null) {
      return;
    }
    if (!selectionDragActive && (event.position - origin).distance < 6) return;
    if (!selectionDragActive) {
      selectionDragActive = true;
      final startId = rows[start]['media_id'] as String;
      selectionDragValue = !selectionBase.contains(startId);
      suppressCheckboxId = startId;
      _startSelectionAutoScroll();
    }
    selectionDragPosition = event.position;
    _applySelectionAt(event.position);
  }

  void _selectionPointerEnd(PointerEvent event) {
    if (event.pointer != selectionPointer) return;
    setState(() {
      selectionPointer = null;
      selectionStartIndex = null;
      selectionStartPosition = null;
      selectionDragActive = false;
      selectionDragPosition = null;
    });
    selectionAutoScrollTimer?.cancel();
    selectionAutoScrollTimer = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      suppressCheckboxId = null;
    });
  }

  Future<void> _load() async {
    final revision = ++loadRevision;
    final latest = await widget.app.store.queue();
    final hidden = <String>{};
    for (var start = 0; start < latest.length; start += 12) {
      if (!mounted || revision != loadRevision) return;
      await Future.wait(
        latest.skip(start).take(12).map((row) async {
          final id = row['media_id'] as String;
          if (await widget.app.media.readable(id) == null) hidden.add(id);
        }),
      );
    }
    if (!mounted || revision != loadRevision) return;
    setState(() {
      checking = false;
      unavailable
        ..clear()
        ..addAll(hidden);
      rows = latest.where((r) => !hidden.contains(r['media_id'])).toList();
      final ids = rows.map((r) => r['media_id'] as String).toSet();
      selected.retainAll(ids);
      if (!ids.contains(focused)) focused = ids.firstOrNull;
    });
    unawaited(_loadSizes());
  }

  Widget _unavailableNotice() => Material(
    color: _card(context),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${unavailable.length} 项暂不可读，已跳过',
              style: TextStyle(color: _muted(context), fontSize: 12),
            ),
          ),
          TextButton(onPressed: busy ? null : _load, child: const Text('重试')),
          TextButton(
            onPressed: busy ? null : () => _restore(unavailable.toList()),
            child: const Text('移出队列'),
          ),
        ],
      ),
    ),
  );

  Future<bool> _restore(Iterable<String> ids) async {
    if (busy) return false;
    final restored = ids.toSet();
    if (restored.isEmpty) return false;
    setState(() => busy = true);
    try {
      for (final id in restored) {
        await widget.app.store.removeFromQueue(id);
      }
      selected.removeAll(restored);
      await _load();
      return true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openPreview(String id) async {
    final asset = await widget.app.media.readable(id);
    if (!mounted) return;
    if (asset == null) {
      await _load();
      return;
    }
    final media = _mediaRecordFromAsset(id, asset);
    final itemIds = rows.map((row) => row['media_id'] as String).toList();
    final initialIndex = itemIds.indexOf(id);
    await Navigator.push(
      context,
      _PreviewRoute(
        builder: (_) => QueuePreviewScreen(
          widget.app.media,
          media,
          onKeep: () => _restore([id]),
          onDelete: () => _process([id]),
          itemIds: itemIds,
          initialIndex: initialIndex < 0 ? 0 : initialIndex,
          onKeepItem: (target) => _restore([target]),
          onDeleteItem: (target) => _process([target]),
        ),
      ),
    );
  }

  Future<bool> _process(Iterable<String> targets) async {
    if (busy) return false;
    final ids = targets.toSet().toList();
    if (ids.isEmpty) return false;
    setState(() => busy = true);
    try {
      final marked = (await widget.app.store.queue())
          .map((r) => r['media_id'])
          .toSet();
      final missing = <String>{};
      final favorites = <String>{};
      final guard = ids.length > 1 && widget.app.protectFavorites;
      final local = guard ? await widget.app.store.favoriteIds() : <String>{};
      for (var start = 0; start < ids.length; start += 12) {
        await Future.wait(
          ids.skip(start).take(12).map((id) async {
            final asset = await widget.app.media.readable(id);
            if (!marked.contains(id) || asset == null) {
              missing.add(id);
            } else if (guard && (asset.isFavorite || local.contains(id))) {
              favorites.add(id);
            }
          }),
        );
      }
      if (!mounted) return false;
      if (missing.isNotEmpty || favorites.isNotEmpty) {
        selected
          ..removeAll(missing)
          ..removeAll(favorites);
        if (missing.isNotEmpty) await _load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                [
                  if (favorites.isNotEmpty) '已跳过 ${favorites.length} 项收藏',
                  if (missing.isNotEmpty) '${missing.length} 项已移除或暂不可读',
                  '请核对后继续',
                ].join('，'),
              ),
            ),
          );
        }
        return false;
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    final usesTrash = await widget.app.media.usesRecoverableTrash();
    if (!mounted) return false;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: _card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '删除 ${ids.length} 项？',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: _ink(ctx),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(ctx, false),
                    icon: Icon(Icons.close_rounded, color: _muted(ctx)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ids.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => SizedBox(
                    width: 76,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: MediaThumb(widget.app.media, ids[i]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '已选 ${ids.length} 项${_sizeSuffix(ids, sizes)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: _ink(ctx),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                Platform.isIOS
                    ? '下一步由系统确认。开启 iCloud 照片后，删除也可能同步到同一账户的其他设备。'
                    : usesTrash
                    ? '下一步由系统确认。所选项目将移入设备回收站，移入后不一定立即释放空间。'
                    : '系统可能逐项请求确认。所选媒体将从设备永久删除，无法在本应用内撤回。',
                style: TextStyle(
                  color: usesTrash ? _muted(ctx) : _systemRed,
                  fontSize: 14,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _systemRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('继续删除'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('返回复核', style: TextStyle(color: _ink(ctx))),
              ),
            ],
          ),
        ),
      ),
    );
    if (accepted != true || !mounted) return false;
    setState(() => busy = true);
    try {
      final sizes = await widget.app.media.mediaSizes(ids);
      if (!mounted) return false;
      final result = await widget.app.submitReviewed(ids);
      final removed = result.entries
          .where((e) => e.value == 'confirmedRemoved')
          .map((e) => e.key)
          .toSet();
      if (!mounted) return false;
      if (removed.isNotEmpty) widget.onRemoved?.call(removed);
      await widget.app.refresh();
      if (!mounted) return false;
      await _load();
      if (!mounted) return false;
      final counts = <String, int>{};
      for (final status in result.values) {
        counts[status] = (counts[status] ?? 0) + 1;
      }
      final removedIds = removed;
      final removedBytes = removedIds.fold<int>(
        0,
        (sum, id) => sum + (sizes[id] ?? 0),
      );
      final unknownSizes = removedIds
          .where((id) => (sizes[id] ?? 0) <= 0)
          .length;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (ctx) => Scaffold(
            appBar: const _UnifiedAppBar(title: '处理结果'),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 22),
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    color: _card(ctx),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor: _accent(ctx)
                                .withValues(alpha: .10),
                            child: Icon(
                              removedIds.isEmpty
                                  ? Icons.info_outline
                                  : Icons.check_rounded,
                              color: _accent(ctx),
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            removedIds.length == ids.length
                                ? '清理完成'
                                : removedIds.isNotEmpty
                                ? '部分项目已清理'
                                : counts['cancelled'] == ids.length
                                ? '已取消删除'
                                : '未确认删除成功',
                            style: TextStyle(
                              color: _ink(ctx),
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                            ),
                          ),
                          const SizedBox(height: 20),
                          const Divider(height: 1),
                          const SizedBox(height: 16),
                          Text(
                            '本次清理 ${removedIds.length} 项',
                            style: TextStyle(
                              color: _ink(ctx),
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (removedIds.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              '预计涉及空间 ${_formatResultBytes(removedBytes)}',
                              style: TextStyle(
                                color: _accent(ctx),
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (unknownSizes > 0)
                              Text('$unknownSizes 项未能取得文件大小'),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            '待删除剩余 ${rows.length + unavailable.length} 项',
                            style: TextStyle(color: _muted(ctx)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (removedIds.isNotEmpty)
                    Text(
                      usesTrash
                          ? '媒体已移入系统最近删除或回收站。设备可用空间以系统统计为准。'
                          : '媒体已从设备删除，系统存储统计可能需要片刻刷新。',
                      style: TextStyle(color: _muted(ctx), height: 1.55),
                    ),
                  if (removedIds.length < ids.length)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        [
                          if (counts['cancelled'] case final n?) '已取消 $n 项',
                          if (counts['failed'] case final n?) '删除失败 $n 项，请返回队列核对',
                          if (counts['missing'] case final n?) '暂不可访问 $n 项',
                          if (counts['unknown'] case final n?) '结果未确认 $n 项，请返回队列核对',
                        ].join('\n'),
                      ),
                    ),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('知道了'),
                ),
              ),
            ),
          ),
        ),
      );
      return removedIds.isNotEmpty;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('系统处理未完成，请检查权限并在队列中核对状态。')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: _UnifiedAppBar(
      title: '待删除队列',
      actions: [
        if (rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              child: _GlassSurface(
                radius: 18,
                child: TextButton(
                  onPressed: rows.isEmpty || busy
                      ? null
                      : () => setState(() {
                          if (selected.length == rows.length) {
                            selected.clear();
                          } else {
                            selected.addAll(
                              rows.map((row) => row['media_id'] as String),
                            );
                          }
                        }),
                  style: TextButton.styleFrom(
                    foregroundColor: _accent(context),
                  ),
                  child: Text(
                    rows.isNotEmpty && selected.length == rows.length
                        ? '取消全选'
                        : '全选',
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
    body: Column(
      children: [
        if (unavailable.isNotEmpty && rows.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: _appHeaderInset(context)),
            child: _unavailableNotice(),
          ),
        Expanded(
          child: checking
              ? const Center(child: CircularProgressIndicator())
              : rows.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(top: _appHeaderInset(context)),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.inbox_outlined,
                          size: 56,
                          color: _tertiaryLabel,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          unavailable.isNotEmpty ? '暂无可复核的项目' : '还没有待删除的照片',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          unavailable.isNotEmpty
                              ? '移出队列只取消标记，不会删除原件。'
                              : '上滑只会先加入队列，不会直接删除。',
                          style: TextStyle(color: _muted(context)),
                        ),
                        const SizedBox(height: 22),
                        if (Navigator.canPop(context))
                          FilledButton(
                            onPressed: () => Navigator.maybePop(context),
                            child: const Text('继续整理'),
                          ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  children: [
                    if (large)
                      Positioned.fill(
                        top: _appHeaderInset(context) + 52,
                        child: _QueueFocus(
                          app: widget.app,
                          rows: rows,
                          focus: focused!,
                          selected: selected,
                          busy: busy,
                          onFocus: (id) => setState(() => focused = id),
                          onPick: _pick,
                          onOpen: _openPreview,
                          onGroup: (ids) => setState(() {
                            if (ids.every(selected.contains)) {
                              selected.removeAll(ids);
                            } else {
                              selected.addAll(ids);
                            }
                          }),
                        ),
                      )
                    else
                      GridView.builder(
                        key: queueGridKey,
                        controller: queueScroll,
                        physics: selectionPointer == null
                            ? null
                            : const NeverScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(
                          8,
                          _appHeaderInset(context) + 52,
                          8,
                          0,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: _queueColumns(
                            MediaQuery.sizeOf(context).width,
                          ),
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final row = rows[index];
                          final id = row['media_id'] as String;
                          return ClipRRect(
                            key: ValueKey('queue-item-$id'),
                            borderRadius: BorderRadius.circular(12),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                GestureDetector(
                                  onTap: () => _openPreview(id),
                                  child: MediaThumb(
                                    widget.app.media,
                                    id,
                                    width: 360,
                                    height: 360,
                                  ),
                                ),
                                if (row['type'] == 2)
                                  Positioned(
                                    right: 5,
                                    bottom: 5,
                                    child: _VideoDurationBadge(
                                      (row['duration'] as int?) ?? 0,
                                    ),
                                  ),
                                Positioned(
                                  right: 0,
                                  top: 2,
                                  child: Listener(
                                    key: ValueKey('queue-select-$id'),
                                    onPointerDown: (event) =>
                                        _selectionPointerDown(index, event),
                                    onPointerMove: _selectionPointerMove,
                                    onPointerUp: _selectionPointerEnd,
                                    onPointerCancel: _selectionPointerEnd,
                                    child: SizedBox.square(
                                      dimension: 44,
                                      child: Transform.scale(
                                        scale: 0.95,
                                        child: Checkbox(
                                          value: selected.contains(id),
                                          visualDensity: VisualDensity.compact,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          fillColor:
                                              WidgetStateProperty.resolveWith(
                                                (states) =>
                                                    states.contains(
                                                      WidgetState.selected,
                                                    )
                                                    ? Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                    : Colors.black45,
                                              ),
                                          side: const BorderSide(
                                            color: Colors.white,
                                          ),
                                          onChanged: (value) {
                                            if (suppressCheckboxId == id) {
                                              return;
                                            }
                                            setState(() {
                                              if (value == true) {
                                                selected.add(id);
                                              } else {
                                                selected.remove(id);
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (row['status'] == 'unknown' ||
                                    row['status'] == 'missing')
                                  Positioned(
                                    left: 5,
                                    top: 5,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        child: Text(
                                          row['status'] == 'missing'
                                              ? '不可访问'
                                              : '待核对',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                if (selected.contains(id))
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            width: 2.5,
                                            color: _skyBlue,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    Positioned(
                      left: 16,
                      right: 16,
                      top: _appHeaderInset(context) + 4,
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '共 ${rows.length} 项  ·  已选 ${selected.length} 项${_sizeSuffix(selected, sizes)}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _ink(context),
                                ),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('queue-mode'),
                            onPressed: busy || selectionPointer != null
                                ? null
                                : () => setState(() => large = !large),
                            icon: Icon(
                              large
                                  ? Icons.grid_view_rounded
                                  : Icons.image_outlined,
                              size: 18,
                            ),
                            label: Text(large ? '网格' : '大图'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        if (rows.isNotEmpty && unavailable.isNotEmpty) _unavailableNotice(),
        if (rows.isNotEmpty)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (rows.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        '仅删除勾选的项目，系统会再次确认',
                        style: TextStyle(fontSize: 12, color: _muted(context)),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: _GlassActionButton(
                          buttonKey: const Key('queue-restore-selected'),
                          icon: Icons.restore_rounded,
                          label: '移出待删 ${selected.length} 项',
                          onPressed: busy || selected.isEmpty
                              ? null
                              : () => _restore(selected.toList()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _GlassActionButton(
                          buttonKey: const Key('queue-delete-selected'),
                          icon: Icons.delete_outline_rounded,
                          label: busy ? '等待系统处理…' : '删除 ${selected.length} 项',
                          foregroundColor: _systemRed,
                          onPressed: busy || selected.isEmpty
                              ? null
                              : () => _process(selected),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class QueuePreviewScreen extends StatefulWidget {
  const QueuePreviewScreen(
    this.media,
    this.item, {
    super.key,
    required this.onKeep,
    required this.onDelete,
    this.itemIds,
    this.initialIndex = 0,
    this.onKeepItem,
    this.onDeleteItem,
  });

  final MediaRepository media;
  final MediaRecord item;
  final Future<bool> Function() onKeep;
  final Future<bool> Function() onDelete;
  final List<String>? itemIds;
  final int initialIndex;
  final Future<bool> Function(String id)? onKeepItem;
  final Future<bool> Function(String id)? onDeleteItem;

  @override
  State<QueuePreviewScreen> createState() => _QueuePreviewScreenState();
}

class _QueuePreviewScreenState extends State<QueuePreviewScreen>
    with SingleTickerProviderStateMixin {
  late final List<String> ids;
  late int index;
  late final AnimationController motion;
  late Animation<Offset> motionAnimation;
  final records = <String, Future<MediaRecord?>>{};
  Offset dragOffset = Offset.zero;
  Offset panOffset = Offset.zero;
  Axis? dragAxis;
  int browseDirection = 1;
  bool zoomed = false;
  bool busy = false;
  final invalidIds = <String>{};
  bool videoControlInteracting = false;

  @override
  void initState() {
    super.initState();
    ids = List<String>.of(widget.itemIds ?? [widget.item.id]);
    if (ids.isEmpty) ids.add(widget.item.id);
    index = widget.initialIndex.clamp(0, ids.length - 1);
    records[widget.item.id] = Future.value(widget.item);
    motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addListener(() {
          if (mounted) setState(() => dragOffset = motionAnimation.value);
        });
    motionAnimation = const AlwaysStoppedAnimation(Offset.zero);
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  Future<MediaRecord?> _record(String id) => records.putIfAbsent(id, () async {
    final asset = await widget.media.readable(id);
    return asset == null ? null : _mediaRecordFromAsset(id, asset);
  });

  void _onSwipeUpdate(Offset delta) {
    if (busy || zoomed) return;
    panOffset += delta;
    if (dragAxis == null && panOffset.distance < 8) return;
    if (dragAxis == null) {
      final horizontal = panOffset.dx.abs();
      final vertical = panOffset.dy.abs();
      final larger = horizontal >= vertical ? horizontal : vertical;
      final smaller = horizontal >= vertical ? vertical : horizontal;
      if (larger < smaller * 1.25 && panOffset.distance < 24) return;
      dragAxis = horizontal >= vertical ? Axis.horizontal : Axis.vertical;
    }
    setState(() {
      dragOffset = dragAxis == Axis.horizontal
          ? Offset(panOffset.dx, 0)
          : Offset(0, panOffset.dy);
      if (dragAxis == Axis.horizontal) {
        browseDirection = dragOffset.dx < 0 ? 1 : -1;
      }
    });
  }

  Future<void> _animateTo(Offset target, {double velocity = 0}) async {
    final distance = (target - dragOffset).distance;
    motion.duration = velocity <= 0
        ? const Duration(milliseconds: 220)
        : Duration(
            milliseconds: (distance / velocity * 1000).round().clamp(140, 240),
          );
    motionAnimation = Tween<Offset>(
      begin: dragOffset,
      end: target,
    ).animate(CurvedAnimation(parent: motion, curve: Curves.easeOutCubic));
    await motion.forward(from: 0);
  }

  Future<void> _returnToCenter({double velocity = 0}) async {
    if (dragOffset != Offset.zero) {
      await _animateTo(Offset.zero, velocity: velocity);
    }
    if (!mounted) return;
    setState(() {
      dragOffset = Offset.zero;
      panOffset = Offset.zero;
      dragAxis = null;
    });
  }

  Future<void> _move(int amount, {double velocity = 0}) async {
    final next = index + amount;
    if (next < 0 || next >= ids.length) {
      await _returnToCenter(velocity: velocity);
      return;
    }
    browseDirection = amount;
    unawaited(_record(ids[next]));
    final width = MediaQuery.sizeOf(context).width;
    await _animateTo(
      Offset(amount > 0 ? -width : width, 0),
      velocity: velocity,
    );
    if (!mounted) return;
    setState(() {
      index = next;
      dragOffset = Offset.zero;
      panOffset = Offset.zero;
      dragAxis = null;
      zoomed = false;
    });
  }

  Future<void> _onSwipeEnd(Velocity velocity) async {
    if (busy || zoomed) return;
    final speed = velocity.pixelsPerSecond;
    if (dragAxis == Axis.vertical) {
      final shouldClose =
          dragOffset.dy >= 80 ||
          (dragOffset.dy >= 24 &&
              speed.dy >= 900 &&
              speed.dy.abs() >= speed.dx.abs() * 1.2);
      if (shouldClose) {
        Navigator.maybePop(context);
      } else {
        await _returnToCenter(velocity: speed.distance);
      }
      return;
    }
    final threshold = (MediaQuery.sizeOf(context).width * 0.16).clamp(
      52.0,
      68.0,
    );
    final shouldMove =
        dragOffset.dx.abs() >= threshold ||
        (dragOffset.dx.abs() >= 24 &&
            speed.dx.abs() >= 700 &&
            speed.dx.abs() >= speed.dy.abs() * 1.2);
    if (dragAxis == Axis.horizontal && shouldMove) {
      await _move(dragOffset.dx < 0 ? 1 : -1, velocity: speed.dx.abs());
    } else {
      await _returnToCenter(velocity: speed.distance);
    }
  }

  Future<void> _act({required bool keep}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final id = ids[index];
      if (!keep && await widget.media.readable(id) == null) {
        if (mounted) {
          setState(() => invalidIds.add(id));
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('媒体已移除或暂不可读，请返回复核')));
        }
        return;
      }
      final changed = await (keep
          ? widget.onKeepItem?.call(id) ?? widget.onKeep()
          : widget.onDeleteItem?.call(id) ?? widget.onDelete());
      if (!changed || !mounted) return;
      if (ids.length == 1) {
        Navigator.pop(context);
        return;
      }
      setState(() {
        ids.removeAt(index);
        if (index >= ids.length) index = ids.length - 1;
        dragOffset = Offset.zero;
        panOffset = Offset.zero;
        dragAxis = null;
        zoomed = false;
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _media(String id, {bool autoplay = true}) =>
      FutureBuilder<MediaRecord?>(
        future: invalidIds.contains(id)
            ? Future<MediaRecord?>.value()
            : _record(id),
        builder: (context, snapshot) {
          final item = snapshot.data;
          if (item == null) {
            return Center(
              child: snapshot.connectionState == ConnectionState.waiting
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      '无法读取此媒体',
                      style: TextStyle(color: Colors.white70),
                    ),
            );
          }
          return MediaView(
            widget.media,
            item,
            key: ValueKey('queue-preview-media-$id'),
            autoplay: autoplay,
            controlsVisible: autoplay && !zoomed,
            videoProgressBottom: 142,
            contentPadding: _immersiveMediaPadding(context),
            onControlInteractionChanged: autoplay
                ? (active) {
                    if (!mounted || videoControlInteracting == active) return;
                    setState(() => videoControlInteracting = active);
                  }
                : null,
          );
        },
      );

  Widget _mediaStage() {
    final width = MediaQuery.sizeOf(context).width;
    final currentId = ids[index];
    final horizontal = dragAxis == Axis.horizontal && dragOffset.dx != 0;
    final incomingIndex = index + browseDirection;
    final incomingId =
        horizontal && incomingIndex >= 0 && incomingIndex < ids.length
        ? ids[incomingIndex]
        : null;
    return _AppleZoomableMedia(
      key: ValueKey('queue-zoom-$currentId'),
      surfaceKey: const Key('queue-preview-surface'),
      viewerKey: const Key('queue-preview-zoom'),
      onSwipeUpdate: _onSwipeUpdate,
      onSwipeEnd: _onSwipeEnd,
      onSwipeCancel: () => unawaited(_returnToCenter()),
      swipeEnabled: !videoControlInteracting,
      isSwipeBlocked: () => busy || videoControlInteracting,
      onZoomChanged: (value) {
        if (mounted && zoomed != value) setState(() => zoomed = value);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (incomingId != null)
            Transform.translate(
              offset: Offset(
                dragOffset.dx + (browseDirection > 0 ? width : -width),
                0,
              ),
              child: _media(incomingId, autoplay: false),
            ),
          Transform.translate(
            key: const Key('queue-preview-drag-translation'),
            offset: dragOffset,
            child: _media(currentId),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.black,
    ),
    child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _mediaStage(),
          Visibility(
            visible: !zoomed,
            child: SafeArea(
              minimum: _immersiveHeaderPadding,
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: _GlassIconButton(
                      buttonKey: const Key('queue-preview-back'),
                      color: Colors.black45,
                      foregroundColor: Colors.white,
                      tooltip: '返回待删除列表',
                      icon: Icons.arrow_back_ios_new_rounded,
                      onPressed: busy
                          ? null
                          : () => Navigator.maybePop(context),
                      diameter: 44,
                      iconSize: 19,
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: _GlassSurface(
                      color: Colors.black45,
                      radius: 18,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      child: Text(
                        '${index + 1} / ${ids.length}',
                        key: const Key('queue-preview-counter'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _GlassSurface(
                            color: Colors.black45,
                            radius: 20,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  '左右滑动浏览 · 下滑返回',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _GlassActionButton(
                                  buttonKey: const Key('queue-preview-keep'),
                                  icon: Icons.restore_rounded,
                                  label: '移出待删',
                                  onPressed: busy
                                      ? null
                                      : () => _act(keep: true),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _GlassActionButton(
                                  buttonKey: const Key('queue-preview-delete'),
                                  icon: Icons.delete_outline_rounded,
                                  label: '删除此项',
                                  foregroundColor: _systemRed,
                                  onPressed:
                                      busy || invalidIds.contains(ids[index])
                                      ? null
                                      : () => _act(keep: false),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen(this.app, {super.key});
  final CleanerState app;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: false,
    appBar: const _UnifiedAppBar(title: '设置'),
    body: AnimatedBuilder(
      animation: app,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _SkySettings(app),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '下滑动作',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '修改后只影响之后的操作，已有标记会保留。',
                    style: TextStyle(color: _muted(context)),
                  ),
                  const SizedBox(height: 8),
                  for (final action in [
                    DownSwipeAction.undo,
                    DownSwipeAction.none,
                    DownSwipeAction.pending,
                    DownSwipeAction.returnToAlbum,
                  ])
                    ListTile(
                      key: ValueKey('down-action-${action.name}'),
                      contentPadding: EdgeInsets.zero,
                      selected: app.downAction == action,
                      title: Text(switch (action) {
                        DownSwipeAction.undo => '撤回上一步',
                        DownSwipeAction.none => '不执行操作',
                        DownSwipeAction.pending => '标为待定',
                        DownSwipeAction.returnToAlbum => '返回相册',
                      }, style: TextStyle(fontSize: 15, color: _ink(context))),
                      trailing: app.downAction == action
                          ? Icon(Icons.check_rounded, color: _accent(context))
                          : null,
                      onTap: () => app.setDownAction(action),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 26),
          Text(
            '权限与帮助',
            style: TextStyle(
              color: _muted(context),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('管理照片权限'),
                  subtitle: Text(
                    app.permissionState == PermissionState.limited
                        ? '目前仅访问选中的媒体'
                        : '查看或调整系统授权',
                  ),
                  onTap: app.managePermission,
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.help_outline),
                  title: const Text('重看教程'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => _tutorialTips(context, app),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('隐私说明'),
                  onTap: () => showAdaptiveDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog.adaptive(
                      title: const Text('隐私说明'),
                      content: const Text(
                        '照片和视频仅在本机读取与显示；整理标记保存在本机。删除必须经过队列复核和系统确认。',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('好'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            '本地数据',
            style: TextStyle(
              color: _muted(context),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.restart_alt, color: _systemRed),
              title: const Text(
                '清除本地整理记录',
                style: TextStyle(color: _systemRed),
              ),
              subtitle: const Text('包含应用内收藏和已忽略的相似分组'),
              onTap: () async {
                final accepted = await showAdaptiveDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog.adaptive(
                    title: const Text('清除本地记录？'),
                    content: const Text(
                      '将清除整理进度、待定、保留和待删除标记，以及应用内收藏和已忽略的相似分组。此操作无法撤回，不会删除系统照片或视频，也不会更改系统收藏。',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('取消'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _systemRed,
                        ),
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('清除记录'),
                      ),
                    ],
                  ),
                );
                if (accepted == true) await app.store.clearRecords();
              },
            ),
          ),
        ],
      ),
    ),
  );
}
