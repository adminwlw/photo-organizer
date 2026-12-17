part of 'main.dart';

enum _Lesson {
  welcome,
  browse,
  mark,
  down,
  review,
  permission,
  tips,
  compare,
  resume,
}

// Practice uses bundled samples. Only an explicit save may update the gesture preference.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.downAction,
    this.onSaveDownAction,
    required this.onDone,
    this.onDefer,
    this.startInTips = false,
  });
  final DownSwipeAction downAction;
  final Future<void> Function(DownSwipeAction)? onSaveDownAction;
  final Future<void> Function() onDone;
  final Future<void> Function()? onDefer;
  final bool startInTips;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const _film = [4, 7, 0, 1, 5];
  static const _examples = [2, 4, 3, 7, 11, 8, 6, 10, 9];
  late final _path = [widget.startInTips ? _Lesson.tips : _Lesson.welcome];
  _Lesson get _page => _path.last;
  late final _gestureProgress = AnimationController.unbounded(vsync: this);
  late DownSwipeAction _savedDown = widget.downAction;
  late DownSwipeAction _downChoice = _savedDown;
  List<int> _deck = List.generate(12, (i) => i);
  final _history = <int>[];
  List<int> _undoSeed = const [0];
  int _position = 0, _undoPosition = 0;
  bool _returned = false;
  Axis? _axis;
  Offset _intent = Offset.zero;
  bool get _turning => _browse || _axis == Axis.horizontal;
  bool get _canTurn => _browse || (_down ? !_returned : _canPractice);
  List<int> get _available =>
      _deck.where((id) => !_history.contains(id)).toList();
  bool _dragging = false;
  int _settlingStep = 0;
  bool _busy = false, _practiced = false, _zoom = false, _other = false;
  int _current = 2;
  bool _wholeGroup = false;
  int? _keeper;
  final _items = [..._examples];
  final _checked = {2, 8};
  bool _saveFailed = false;
  String? _result;
  double _drag = 0;
  bool get _fromTips => _path.contains(_Lesson.tips);
  bool get _reduce => MediaQuery.disableAnimationsOf(context);
  Duration get _speed => Duration(milliseconds: _reduce ? 0 : 220);
  Color get _blue => _accent(context);
  Color get _text => _ink(context);
  Color get _detail => _muted(context);
  Color get _green =>
      _night(context) ? const Color(0xff74ded1) : const Color(0xff00766d);
  Color get _surface => _card(context);
  static const _shadow = [
    BoxShadow(color: Color(0x26143260), blurRadius: 22, offset: Offset(0, 10)),
  ];

  @override
  void dispose() {
    _gestureProgress.dispose();
    super.dispose();
  }

  void _reset() {
    _downChoice = _savedDown;
    _restartPractice();
    _wholeGroup = _other = false;
    _result = null;
    _keeper = null;
    _items
      ..clear()
      ..addAll(_examples);
    _checked
      ..clear()
      ..addAll([2, 8]);
  }

  void _go(_Lesson next) {
    // A quick tap on Next should carry the last accepted swipe into the lesson.
    if ((_browse || _page == _Lesson.mark) && _gestureProgress.isAnimating) {
      _gestureProgress.stop();
      _finishStep(_settlingStep);
    }
    setState(() {
      if (next == _Lesson.mark) {
        _deck = {
          ..._film.skip(_current),
          ..._film.take(_current),
          ..._examples,
        }.toList();
      }
      if (next == _Lesson.down) {
        _undoSeed = _history.isEmpty ? [_deck.first] : List.of(_history);
        _undoPosition = _history.isEmpty ? 0 : _position;
      }
      _path.add(next);
      _reset();
    });
  }

  void _back() {
    if (_busy) return;
    if (_path.length == 1) {
      if (widget.startInTips) _finish();
      return;
    }
    setState(() {
      _path.removeLast();
      _reset();
    });
  }

  void _tips() => setState(() {
    while (_path.length > 1 && _page != _Lesson.tips) {
      _path.removeLast();
    }
    if (_page != _Lesson.tips) _path.add(_Lesson.tips);
    _reset();
  });
  Future<void> _finish({bool defer = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await (defer ? widget.onDefer ?? widget.onDone : widget.onDone)();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _advance() {
    if (_directDown || _page == _Lesson.review && _fromTips) {
      _tips();
      return;
    }
    _go(_Lesson.values[_page.index + 1]);
  }

  @override
  Widget build(BuildContext context) {
    final dark = _night(context);
    return PopScope(
      canPop: _path.length == 1 && !_busy,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _skyOverlay(context),
        child: Scaffold(
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: dark
                    ? const [
                        Color(0xff1a385c),
                        Color(0xff101b2c),
                        Color(0xff0e1828),
                      ]
                    : const [
                        Color(0xffd5ecff),
                        Color(0xfff4f9ff),
                        Colors.white,
                      ],
                stops: const [0, .49, 1],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Column(
                    key: ValueKey('onboarding-page-${_page.index + 1}'),
                    children: [
                      _bar(),
                      Expanded(
                        child: switch (_page) {
                          _Lesson.tips => _topics(),
                          _Lesson.welcome => _frame(_welcome),
                          _Lesson.permission => _frame(_permission),
                          _ => _frame(_lesson),
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Keep the entire interaction reachable on small screens and with large type.
  Widget _frame(Widget Function() content) => LayoutBuilder(
    builder: (context, b) {
      final zoom = MediaQuery.textScalerOf(context).scale(16) / 16;
      final minHeight =
          (_page == _Lesson.welcome
              ? 470.0
              : _down
              ? 626.0
              : 590.0) +
          ((zoom - 1).clamp(0, 3) * 340);
      final height = b.maxHeight < minHeight ? minHeight : b.maxHeight;
      final body = SizedBox(
        height: height,
        width: b.maxWidth,
        child: content(),
      );
      return b.maxHeight < height ? SingleChildScrollView(child: body) : body;
    },
  );
  Widget _bar() {
    final first = _page == _Lesson.welcome, tips = _page == _Lesson.tips;
    if (first || tips) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(21, 8, 16, 2),
        child: Row(
          children: [
            if (first) ...[const _SkyMark(), const SizedBox(width: 9)],
            Expanded(
              child: Text(
                first ? '留影有序' : '使用技巧',
                style: TextStyle(
                  fontSize: first ? 20 : 26,
                  color: _text,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: first ? () => _go(_Lesson.permission) : _back,
              child: Text(
                first ? '跳过' : '完成',
                style: TextStyle(color: first ? _detail : _blue, fontSize: 15),
              ),
            ),
          ],
        ),
      );
    }
    final title = switch (_page) {
      _Lesson.permission => '照片访问权限',
      _Lesson.resume => '继续整理',
      _Lesson.compare => '相似照片',
      _Lesson.down when _directDown => '下滑动作',
      _Lesson.review
          when _fromTips && _path[_path.length - 2] == _Lesson.tips =>
        '复核待删除',
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      child: Row(
        children: [
          SizedBox(
            width: 61,
            child: Align(
              alignment: Alignment.centerLeft,
              child: IconButton.filled(
                onPressed: _busy ? null : _back,
                tooltip: '返回',
                style: IconButton.styleFrom(
                  backgroundColor: _surface,
                  foregroundColor: _text,
                ),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: title != null
                  ? Text(
                      title,
                      style: TextStyle(
                        color: _text,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    )
                  : Semantics(
                      label: '第 ${_page.index} 步，共 4 步',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 1; i <= 4; i++)
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: i == _page.index ? 23 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                color: _blue.withValues(
                                  alpha: i == _page.index
                                      ? 1
                                      : i < _page.index
                                      ? .5
                                      : .2,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
          ),
          SizedBox(
            width: 61,
            child: title != null
                ? null
                : TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: _busy
                        ? null
                        : _fromTips
                        ? _tips
                        : () => _go(_Lesson.permission),
                    child: Text(
                      _fromTips ? '完成' : '跳过',
                      style: TextStyle(color: _detail, fontSize: 15),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _heading(
    String a,
    String b,
    String description, {
    bool emphasisFirst = false,
    bool intro = false,
  }) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: intro ? 8 : 12),
    child: Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: a,
                  style: TextStyle(color: emphasisFirst ? _blue : _text),
                ),
                TextSpan(
                  text: b,
                  style: TextStyle(
                    color: emphasisFirst ? _text : _blue,
                    decoration: intro ? TextDecoration.underline : null,
                    decorationColor: _blue,
                    decorationThickness: 1.6,
                  ),
                ),
              ],
            ),
            style: TextStyle(
              fontSize: intro ? 33 : 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -.8,
            ),
          ),
        ),
        SizedBox(height: intro ? 16 : 9),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: intro ? 16 : 15,
            height: 1.55,
            color: _detail,
          ),
        ),
      ],
    ),
  );
  Widget _foot(
    String primary,
    VoidCallback onTap,
    String? secondary,
    VoidCallback? secondaryTap, {
    IconData? icon,
  }) {
    final practice = _browse || _page == _Lesson.mark || _down;
    final next = FilledButton(
      key: const Key('onboarding-next'),
      onPressed: _busy ? null : onTap,
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size.fromHeight(53),
        backgroundColor: _skyBlue,
        foregroundColor: Colors.white,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              primary,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
            ),
            if (_page == _Lesson.welcome) ...[
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 21),
            ],
          ],
        ),
      ),
    );
    final retry = secondary == null
        ? null
        : TextButton(
            key: const Key('tutorial-secondary'),
            onPressed: _busy ? null : secondaryTap,
            style: TextButton.styleFrom(
              foregroundColor: _page == _Lesson.permission ? _detail : _blue,
              minimumSize: const Size.fromHeight(46),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      secondary,
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          );
    final alternative = _unsaved
        ? TextButton(
            key: const Key('tutorial-discard-setting'),
            onPressed: _busy ? null : _advance,
            style: TextButton.styleFrom(foregroundColor: _detail),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_directDown ? '不保存，返回' : '不保存，继续'),
            ),
          )
        : retry;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 7, 24, 16),
      child: practice
          ? Row(
              children: [
                if (alternative != null) ...[
                  Expanded(flex: 2, child: alternative),
                  const SizedBox(width: 8),
                ],
                Expanded(flex: 3, child: next),
              ],
            )
          : Column(
              children: [
                next,
                if (retry != null)
                  SizedBox(width: double.infinity, child: retry),
              ],
            ),
    );
  }

  Widget _art(Widget child, {double height = 404, double width = 390}) =>
      Expanded(
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: width, height: height, child: child),
          ),
        ),
      );

  Widget _welcome() => Column(
    children: [
      _art(
        Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: 26,
              top: 15,
              child: CustomPaint(
                size: const Size(128, 96),
                painter: _FlightPath(_blue),
              ),
            ),
            _print(1, 44, 106, 166, 235, -.25),
            _print(3, 180, 102, 166, 235, .25),
            _print(0, 91, 63, 210, 282, -.065),
            Positioned(
              left: 250,
              top: 294,
              child: Transform.rotate(
                angle: .18,
                child: _seal(Icons.favorite_rounded, 64),
              ),
            ),
            Positioned(
              left: 140,
              top: 16,
              child: Transform.rotate(
                angle: -.36,
                child: Icon(Icons.send_rounded, color: _blue, size: 41),
              ),
            ),
            for (final p in [(326.0, 56.0), (38.0, 348.0), (60.0, 83.0)])
              Positioned(
                left: p.$1,
                top: p.$2,
                child: Icon(
                  Icons.auto_awesome,
                  color: _blue.withValues(alpha: .62),
                  size: 22,
                ),
              ),
          ],
        ),
      ),
      _heading('喜欢的，', '留下来', '用示例照片练习三个手势。\n你的相册不会被改动。', intro: true),
      const SizedBox(height: 24),
      _foot('开始练习', () => _go(_Lesson.browse), '查看使用技巧', _tips),
    ],
  );

  Widget _seal(IconData icon, double size) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: _shadow,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff7ddaff), Color(0xff237fff), Color(0xff0956d9)],
      ),
    ),
    child: Icon(icon, color: Colors.white, size: size * .54),
  );
  Widget _print(
    int photo,
    double x,
    double y,
    double w,
    double h,
    double angle, {
    double border = 4,
  }) => Positioned(
    left: x,
    top: y,
    width: w,
    height: h,
    child: Transform.rotate(
      angle: angle,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(w < 100 ? 14 : 23),
          boxShadow: _shadow,
        ),
        child: Padding(
          padding: EdgeInsets.all(border),
          child: _TravelPhoto(photo, radius: w < 100 ? 11 : 19),
        ),
      ),
    ),
  );
  Widget _permission() => Column(
    children: [
      _art(
        Stack(
          alignment: Alignment.center,
          children: [
            _print(7, 53, 52, 144, 177, -.25),
            _print(4, 193, 52, 144, 177, .25),
            const Icon(
              Icons.shield_rounded,
              color: Colors.white,
              size: 200,
              shadows: _shadow,
            ),
            const Icon(Icons.shield_rounded, color: _skyBlue, size: 188),
            const Icon(Icons.lock_rounded, color: Colors.white, size: 74),
            Positioned(
              left: 62,
              top: 24,
              child: Icon(Icons.auto_awesome, color: _blue, size: 25),
            ),
          ],
        ),
        height: 276,
      ),
      _heading('由你选择', '访问范围', '想整理整个相册，可以允许完整访问。\n也可以只选择部分照片。'),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
        child: Column(
          children: [
            _row(Icons.phone_iphone_rounded, _blue, '只在本机整理', '照片和视频不会上传。'),
            _row(Icons.tune_rounded, _green, '随时调整权限', '在「我的」里点「管理照片权限」。'),
          ],
        ),
      ),
      _foot('继续授权', () => _finish(), '暂不授权', () => _finish(defer: true)),
    ],
  );

  Widget _lesson() {
    final down = _page == _Lesson.down;
    final (first, second, body) = switch (_page) {
      _Lesson.browse => ('左右滑', '，翻看照片', '左滑看下一张，右滑看上一张。\n双击放大，仔细看看细节。'),
      _Lesson.mark => ('上滑', '，加入待删除', '左右滑动挑照片，向上滑动做标记。\n可以连续练习，不会删除你的照片。'),
      _Lesson.down => ('下滑', '，由你设置', '左右滑动换照片，下滑试用所选动作。\n以后也可以在「我的」里修改。'),
      _Lesson.review => ('选好后，', '再确认', '在「待删除」里勾选要删除的照片。\n系统确认后只删选中的，其余留在这里。'),
      _Lesson.compare => (
        '相似照片，',
        '由你取舍',
        '想留一张，点「选择其余」。想整组待删，点「全选」。\n全部留下，点「忽略此组」。',
      ),
      _ => ('下次，', '从这里继续', '首页封面会显示当前进度对应的照片。\n点「继续整理」，就从这里接着看。'),
    };
    final isReview = _page == _Lesson.review,
        pair = _page == _Lesson.compare,
        resume = _page == _Lesson.resume;
    final hint = switch (_page) {
      _Lesson.browse => _zoom ? '再双击一次，回到原图' : '试着把照片向左或向右滑',
      _Lesson.mark => '试着把照片向上滑',
      _Lesson.down => switch (_downChoice) {
        DownSwipeAction.undo => '下滑一次，撤回上一张待删标记',
        DownSwipeAction.pending => '下滑放入待定，以后再决定去留',
        DownSwipeAction.returnToAlbum => '下滑回到相册，保留当前照片',
        DownSwipeAction.none => '下滑不执行操作，照片会回到原位',
      },
      _Lesson.review => '这里只是练习，不会删除真实照片',
      _Lesson.compare => '全选后仍需点「加入待删除」并复核',
      _ => '不用从第一张重新开始',
    };
    final reset = isReview || pair || _practiced;
    return Column(
      children: [
        _heading(first, second, body, emphasisFirst: _page.index <= 3),
        if (down) _downOptions(),
        if (isReview)
          _review()
        else if (pair)
          _compare()
        else if (resume)
          _resume()
        else
          _gesture(),
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 9, 15, 7),
          child: Semantics(
            liveRegion: true,
            child: _saveFailed
                ? Text(
                    '设置未保存，请重试',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_result != null || isReview || pair || resume) ...[
                        Icon(
                          _result != null
                              ? Icons.check_circle_outline_rounded
                              : isReview
                              ? Icons.lock_outline
                              : resume
                              ? Icons.history
                              : Icons.verified_user_outlined,
                          color: _result != null ? _green : _detail,
                          size: 17,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          _result ?? hint,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: _result != null ? _green : _detail,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        _foot(
          _unsaved
              ? (_directDown ? '保存设置' : '保存设置并继续')
              : _directDown
              ? '返回使用技巧'
              : pair && _other
              ? '模拟加入待删除'
              : pair || resume || isReview && _fromTips
              ? '返回使用技巧'
              : down
              ? '练习复核'
              : '下一步',
          _unsaved
              ? _saveChoice
              : pair && _other
              ? _addOther
              : pair || resume
              ? _tips
              : _advance,
          isReview || pair
              ? '重置示例'
              : _page == _Lesson.mark && _practiced
              ? '再练一轮'
              : _practiced
              ? '再试一次'
              : resume
              ? '试试继续整理'
              : null,
          reset
              ? () => setState(_page.index <= 3 ? _restartPractice : _reset)
              : resume
              ? _continueHere
              : null,
          icon: reset
              ? Icons.replay_rounded
              : resume
              ? Icons.arrow_forward_rounded
              : null,
        ),
      ],
    );
  }

  bool get _directDown =>
      _page == _Lesson.down &&
      _path.length > 1 &&
      _path[_path.length - 2] == _Lesson.tips;
  bool get _unsaved =>
      _page == _Lesson.down &&
      _downChoice != _savedDown &&
      widget.onSaveDownAction != null;
  bool get _browse => _page == _Lesson.browse;
  bool get _down => _page == _Lesson.down;
  bool get _canPractice =>
      _browse ||
      (!_down
          ? _history.length < _examples.length
          : switch (_downChoice) {
              DownSwipeAction.undo => _history.isNotEmpty,
              DownSwipeAction.pending => _history.length < _examples.length,
              DownSwipeAction.returnToAlbum => !_returned,
              DownSwipeAction.none => true,
            });

  void _restartPractice() {
    _gestureProgress.value = 0;
    _settlingStep = 0;
    _drag = 0;
    _dragging = _zoom = _practiced = false;
    _axis = null;
    _intent = Offset.zero;
    _history.clear();
    _position = 0;
    _returned = false;
    if (_down && _downChoice == DownSwipeAction.undo) {
      _history.addAll(_undoSeed);
      _position = _undoPosition;
    }
    _result = null;
    _saveFailed = false;
    _current = 2;
  }

  Future<void> _saveChoice() async {
    if (_busy || !_unsaved) return;
    setState(() {
      _busy = true;
      _saveFailed = false;
    });
    try {
      await widget.onSaveDownAction!(_downChoice);
      if (!mounted) return;
      _savedDown = _downChoice;
      _advance();
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _downOptions() => Padding(
    padding: const EdgeInsets.fromLTRB(17, 0, 17, 8),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(21),
      ),
      child: Row(
        children: [
          for (final (action, icon, label) in const [
            (DownSwipeAction.undo, Icons.undo_rounded, '撤回'),
            (DownSwipeAction.pending, Icons.schedule_rounded, '待定'),
            (DownSwipeAction.returnToAlbum, Icons.grid_view_rounded, '返回相册'),
            (DownSwipeAction.none, Icons.remove_circle_outline_rounded, '无操作'),
          ])
            Expanded(
              child: Semantics(
                selected: _downChoice == action,
                button: true,
                child: GestureDetector(
                  key: ValueKey('tutorial-down-${action.name}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _busy
                      ? null
                      : () => setState(() {
                          _downChoice = action;
                          _restartPractice();
                        }),
                  child: AnimatedContainer(
                    duration: _speed,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _downChoice == action
                          ? _skyBlue
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          icon,
                          size: 20,
                          color: _downChoice == action ? Colors.white : _detail,
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _downChoice == action
                                  ? Colors.white
                                  : _text,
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
    ),
  );

  // The same fractional position drives the filmstrip and all cards
  // during a user gesture and the final settling animation.
  Future<void> _settle(int steps) async {
    if (_busy || !(_turning ? _canTurn : _canPractice)) return;
    _dragging = false;
    _settlingStep = steps;
    _drag = 0;
    final idle = !_turning && _down && _downChoice == DownSwipeAction.none;
    if (!_reduce) {
      try {
        final remaining = (steps - _gestureProgress.value).abs().clamp(
          0.0,
          2.0,
        );
        await _gestureProgress
            .animateTo(
              steps.toDouble(),
              duration: Duration(milliseconds: (140 + remaining * 128).round()),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
        if (idle && steps != 0) {
          await _gestureProgress
              .animateTo(
                0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
              )
              .orCancel;
        }
      } on TickerCanceled {
        return;
      }
    }
    if (mounted) _finishStep(steps);
  }

  void _finishStep(int steps) {
    setState(() {
      _settlingStep = 0;
      _gestureProgress.value = 0;
      final horizontal = _turning;
      _axis = null;
      if (steps == 0) return;
      if (horizontal && !_browse) {
        _position = (_position + steps) % _available.length;
        return;
      }
      _zoom = false;
      _practiced = true;
      if (_browse) {
        _current = (_current + steps) % _film.length;
        _result = '已切换照片，试试双击放大';
        return;
      }
      final photos = _available;
      if (!_down || _downChoice == DownSwipeAction.pending) {
        _history.add(photos[_position]);
        _position %= photos.length - 1;
        _result = _down
            ? '已加入待定，稍后可以继续整理'
            : _canPractice
            ? '已标记 ${_history.length} 张，继续上滑试试'
            : '已练习 ${_history.length} 张，还可以再来一轮';
      } else if (_downChoice == DownSwipeAction.undo) {
        final restored = _history.removeLast();
        _position = _available.indexOf(restored);
        _result = _history.isEmpty
            ? '已全部撤回，原图仍在相册中'
            : '已撤回 1 张，还能撤回 ${_history.length} 张';
      } else if (_downChoice == DownSwipeAction.returnToAlbum) {
        _returned = true;
        _result = '已回到示例相册，没有更改照片';
      } else {
        _result = '照片保持原位，没有添加标记';
      }
    });
  }

  void _jump(int index) {
    if (_dragging || !_browse) return;
    final delta = (index - _current + 2) % _film.length - 2;
    if (delta == 0 && !_gestureProgress.isAnimating) return;
    unawaited(_settle(delta));
  }

  void _beginDrag(DragStartDetails details) {
    if (_busy || !_canTurn) return;
    // Finish an accepted vertical action before the next gesture can pick
    // a photo. A horizontal drag never inherits vertical displacement.
    final finishPrevious = !_browse && _gestureProgress.isAnimating;
    _gestureProgress.stop();
    if (finishPrevious) {
      _finishStep(_settlingStep);
      if (!_canTurn) return;
    }
    _intent = Offset.zero;
    _axis = _browse ? Axis.horizontal : null;
    _drag = _gestureProgress.value;
    _dragging = true;
    if (_zoom) setState(() => _zoom = false);
  }

  void _move(DragUpdateDetails details) {
    if (!_dragging) return;
    var delta = details.delta;
    if (_axis == null) {
      _intent += delta;
      final x = _intent.dx.abs(), y = _intent.dy.abs();
      if (_intent.distance < 8) return;
      if (x > y * 1.2) {
        _axis = Axis.horizontal;
      } else if (y > x * 1.2) {
        _axis = Axis.vertical;
      } else {
        return;
      }
      delta = _intent;
    }
    if (!_turning && !_canPractice) return;
    _drag =
        (_drag + (_turning ? -delta.dx / 226 : delta.dy / (_down ? 202 : -202)))
            .clamp(_turning ? -1.0 : 0.0, 1.0);
    if (!_reduce) _gestureProgress.value = _drag;
  }

  void _endDrag(DragEndDetails details) {
    if (!_dragging) return;
    if (_axis == null || (!_turning && !_canPractice)) {
      _dragging = false;
      return;
    }
    final speed = details.velocity.pixelsPerSecond;
    final v = _turning
        ? -speed.dx
        : _down
        ? speed.dy
        : -speed.dy;
    final fling = v.abs() > 480 && _drag.abs() > .055 && v.sign == _drag.sign;
    final commit = fling || (_drag.abs() >= .20 && v * _drag.sign > -500);
    unawaited(_settle(commit ? _drag.sign.toInt() : 0));
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    if (_axis != null) unawaited(_settle(0));
  }

  Widget _gesture() {
    final horizontal = _browse;
    final practice = !horizontal && _canTurn;
    final region = Listener(
      onPointerCancel: (_) => _cancelDrag(),
      child: GestureDetector(
        key: const Key('tutorial-practice'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: horizontal ? _beginDrag : null,
        onHorizontalDragUpdate: horizontal ? _move : null,
        onHorizontalDragEnd: horizontal ? _endDrag : null,
        onHorizontalDragCancel: horizontal ? _cancelDrag : null,
        onPanStart: practice ? _beginDrag : null,
        onPanUpdate: practice ? _move : null,
        onPanEnd: practice ? _endDrag : null,
        onPanCancel: practice ? _cancelDrag : null,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _gestureProgress,
            builder: (_, _) => horizontal ? _carousel() : _stackPractice(),
          ),
        ),
      ),
    );
    if (horizontal) return _art(region);
    // Pan normally needs twice the distance of a one-axis drag. Match the
    // enclosing scroll view's threshold on compact screens.
    final media = MediaQuery.of(context);
    final slop = media.gestureSettings.touchSlop ?? kTouchSlop;
    return _art(
      MediaQuery(
        data: media.copyWith(
          gestureSettings: DeviceGestureSettings(touchSlop: slop / 2),
        ),
        child: region,
      ),
    );
  }

  Widget _carousel() {
    final center = _current + _gestureProgress.value;
    double slot(int i) => (i - center + 2.5) % _film.length - 2.5;
    double focus(int i) =>
        Curves.easeInOut.transform((1 - slot(i).abs()).clamp(0.0, 1.0));
    return Stack(
      clipBehavior: Clip.hardEdge,
      alignment: Alignment.center,
      children: [
        for (int i = 0; i < _film.length; i++)
          if (slot(i).abs() < 1.55)
            Positioned(
              key: ValueKey('tutorial-card-$i'),
              left: 195 + 226 * slot(i) - (169 + 73 * focus(i)) / 2,
              top: 46 - 37 * focus(i),
              width: 169 + 73 * focus(i),
              height: 258 + 60 * focus(i),
              child: Transform.rotate(
                angle: slot(i).clamp(-1.0, 1.0) * .09,
                child: Container(
                  padding: EdgeInsets.all(4 * (1 - focus(i))),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: _shadow,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20 + 4 * focus(i)),
                    child: AnimatedScale(
                      scale: i == _current && _zoom ? 1.88 : 1,
                      duration: _speed,
                      child: _TravelPhoto(_film[i], radius: 0),
                    ),
                  ),
                ),
              ),
            ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 334,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () {
              if (_gestureProgress.isAnimating || _dragging) return;
              setState(() {
                _zoom = !_zoom;
                _result = _zoom ? '再双击一次，回到原图' : null;
              });
            },
          ),
        ),
        if (!_practiced && !_zoom && _gestureProgress.value == 0)
          Positioned(
            top: 211,
            child: IgnorePointer(child: _guide(true, false)),
          ),
        Positioned(
          bottom: 3,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < _film.length; i++)
                Semantics(
                  selected: center.round() % _film.length == i,
                  label: '第 ${i + 1} 张',
                  button: true,
                  child: GestureDetector(
                    key: ValueKey('tutorial-thumb-$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _jump(i),
                    child: SizedBox(
                      width: 55,
                      height: 60,
                      child: Center(
                        child: Container(
                          width: 45 + 8 * focus(i),
                          height: 49 + 10 * focus(i),
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _blue.withValues(alpha: focus(i)),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: _TravelPhoto(_film[i], radius: 8),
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
  }

  // Cards on both sides travel the same distance as the central photo.
  // Keep the counter, the undo affordance and the saved preference stationary.
  List<Widget> _practiceStrip(
    List<int> available,
    int index,
    double shift, {
    double fade = 1,
    bool sidesOnly = false,
    double lift = 0,
    double scale = 1,
    double opacity = 1,
    String layer = 'current',
  }) {
    final cards = <Widget>[];
    for (final offset in [-2, 2, -1, 1, 0]) {
      if (offset == 0 && sidesOnly) continue;
      final slot = offset - shift;
      if (slot.abs() > 1.5) continue;
      final photo = available[(index + offset) % available.length];
      final side = Curves.easeInOut.transform(slot.abs().clamp(0.0, 1.0));
      final front = offset == 0;
      cards.add(
        Positioned(
          key: ValueKey('practice-$layer-$offset'),
          left: 81 + 226 * slot,
          top: 80 + (front ? lift : 0),
          width: 228,
          height: 292,
          child: Transform.scale(
            scale: (1 - .215 * side) * (front ? scale : 1),
            child: Transform.rotate(
              angle: .085 * slot.clamp(-1.0, 1.0),
              child: Opacity(
                opacity: front ? opacity : fade,
                child: RepaintBoundary(
                  key: ValueKey('practice-$layer-$offset-photo-$photo'),
                  child: _sampleCard(photo),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return cards;
  }

  Widget _stackPractice() {
    final progress = _turning ? 0.0 : _gestureProgress.value.clamp(0.0, 1.0);
    final shift = _turning ? _gestureProgress.value : 0.0;
    final undo = _down && _downChoice == DownSwipeAction.undo;
    final pending = _down && _downChoice == DownSwipeAction.pending;
    final back = _down && _downChoice == DownSwipeAction.returnToAlbum;
    final passive = _down && _downChoice == DownSwipeAction.none;
    final count = _history.length;
    final done = !_down && !_canPractice;
    final album = back && _returned;
    final waiting = !_down && count == _examples.length - 1;
    final available = _available;
    final leaving = progress > 0 && !_turning && (!_down || pending);
    final restoring = undo && count > 0;
    final badge = pending
        ? '待定'
        : back
        ? '返回相册'
        : passive
        ? '无操作'
        : '待删除';
    final icon = pending
        ? Icons.schedule_rounded
        : back
        ? Icons.grid_view_rounded
        : passive
        ? Icons.remove_circle_outline_rounded
        : Icons.delete_outline_rounded;
    final restored = restoring && progress > 0
        ? _deck
              .where((id) => id == _history.last || available.contains(id))
              .toList()
        : const <int>[];
    final following = leaving
        ? (List<int>.of(available)..removeAt(_position))
        : const <int>[];
    final fading = passive ? 1.0 : 1 - progress;
    return Stack(
      clipBehavior: Clip.hardEdge,
      alignment: Alignment.center,
      children: [
        if (back || done || waiting)
          Positioned(
            top: 78,
            width: 260,
            height: 292,
            child: Opacity(
              opacity: done || album ? 1 : progress,
              child: Transform.scale(
                scale: done || album ? 1 : .92 + .08 * progress,
                child: DecoratedBox(
                  decoration: _panel,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Text(
                          back ? '示例相册' : '本轮标记完成',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _text,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: GridView.count(
                            primary: false,
                            padding: EdgeInsets.zero,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: 3,
                            mainAxisSpacing: 4,
                            crossAxisSpacing: 4,
                            children: [
                              for (final id
                                  in (back
                                          ? [
                                              ..._deck.skip(_position),
                                              ..._deck.take(_position),
                                            ]
                                          : _history)
                                      .take(9))
                                _TravelPhoto(id, radius: 9),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (following.isNotEmpty && !waiting)
          ..._practiceStrip(
            following,
            _position % following.length,
            0,
            layer: 'following',
            fade: progress,
            opacity: progress,
            scale: .94 + .06 * progress,
          ),
        if (restored.isNotEmpty)
          ..._practiceStrip(
            restored,
            restored.indexOf(_history.last),
            0,
            layer: 'restored',
            sidesOnly: true,
            fade: progress,
          ),
        if (!done && !album)
          ..._practiceStrip(
            available,
            _position,
            shift,
            fade: fading,
            lift: passive
                ? 32 * progress
                : back || pending
                ? 265 * progress
                : undo
                ? 0
                : -202 * progress,
            scale: passive
                ? 1
                : undo
                ? 1 - .06 * progress
                : back || pending
                ? 1 - .32 * progress
                : 1 - .87 * progress * progress,
            opacity: undo
                ? fading
                : passive
                ? 1
                : ((1 - progress) * 4).clamp(0.0, 1.0),
          ),
        if (restoring)
          Positioned(
            key: ValueKey('practice-undo-${_history.last}'),
            left: 81 - 105 * (1 - progress),
            top: 80 - 186 * (1 - progress),
            width: 228,
            height: 292,
            child: IgnorePointer(
              child: Transform.scale(
                scale: .22 + .78 * progress,
                child: Transform.rotate(
                  angle: -.135 * (1 - progress),
                  child: _sampleCard(_history.last),
                ),
              ),
            ),
          ),
        Positioned(
          top: 4,
          child: Transform.scale(
            scale: 1 + .07 * (1 - (progress * 2 - 1).abs()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: _shadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    color: pending
                        ? const Color(0xff9967ea)
                        : back || passive
                        ? _blue
                        : const Color(0xffdf7425),
                    size: 21,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    badge,
                    style: TextStyle(
                      color: _text,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  if (!back && !passive) ...[
                    const SizedBox(width: 10),
                    Text(
                      '$count',
                      key: const Key('tutorial-count'),
                      style: TextStyle(
                        color: _blue,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (!_practiced && _gestureProgress.value == 0 && _canPractice)
          Positioned(
            top: _down ? 178 : 138,
            child: IgnorePointer(child: _guide(false, _down)),
          ),
        if (undo && count > 0)
          Positioned(
            left: 44,
            top: 314,
            child: IconButton.filled(
              key: const Key('tutorial-undo'),
              tooltip: '撤回上一步',
              onPressed: () {
                if (!_dragging && !_gestureProgress.isAnimating) _settle(1);
              },
              style: IconButton.styleFrom(
                backgroundColor: _surface,
                foregroundColor: _blue,
                minimumSize: const Size.square(56),
              ),
              icon: const Icon(Icons.undo_rounded, size: 30),
            ),
          ),
      ],
    );
  }

  Widget _sampleCard(int id) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(25),
      boxShadow: _shadow,
    ),
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: _TravelPhoto(id, radius: 20),
    ),
  );

  Widget _guide(bool horizontal, bool down) {
    const glow = [Shadow(color: Colors.black38, blurRadius: 6)];
    return RotatedBox(
      quarterTurns: horizontal
          ? 0
          : down
          ? 1
          : 3,
      child: SizedBox(
        width: 172,
        height: 64,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: horizontal ? 14 : 32,
              right: 15,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 5)],
                ),
                child: SizedBox(height: 4),
              ),
            ),
            if (horizontal)
              const Positioned(
                left: -6,
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 45,
                  color: Colors.white,
                  shadows: glow,
                ),
              ),
            const Positioned(
              right: -6,
              child: Icon(
                Icons.chevron_right_rounded,
                size: 45,
                color: Colors.white,
                shadows: glow,
              ),
            ),
            Positioned(
              left: horizontal ? 56 : 3,
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white38,
                  border: Border.all(color: Colors.white, width: 1.6),
                ),
                child: const Icon(
                  Icons.circle,
                  color: Colors.white,
                  size: 34,
                  shadows: glow,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  BoxDecoration get _panel => BoxDecoration(
    color: _surface,
    borderRadius: BorderRadius.circular(24),
    boxShadow: const [
      BoxShadow(color: Color(0x12134785), blurRadius: 22, offset: Offset(0, 7)),
    ],
  );
  void _removeExamples(bool keep) {
    final n = _checked.length;
    setState(() {
      _items.removeWhere(_checked.contains);
      _checked.clear();
      _result = keep ? '$n 项已移出待删，原图还在' : '已模拟删除 $n 项，还剩 ${_items.length} 项';
    });
  }

  Future<void> _confirmExamples() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: _surface,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final n in _checked.take(4))
                    SizedBox(width: 63, height: 76, child: _TravelPhoto(n)),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                '模拟删除 ${_checked.length} 项？',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: _text,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '实际删除时，还需要在系统弹窗里确认。\n确认删除后，下滑无法恢复照片。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: _detail, height: 1.6),
              ),
              const SizedBox(height: 23),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                  backgroundColor: const Color(0xffc72d3d),
                  foregroundColor: Colors.white,
                ),
                child: const Text('确认模拟删除'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) _removeExamples(false);
  }

  Widget _review() => _art(
    Container(
      decoration: _panel,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      text: '待删除  ',
                      style: TextStyle(
                        fontSize: 16,
                        color: _text,
                        fontWeight: FontWeight.bold,
                      ),
                      children: [
                        TextSpan(
                          text: '已选 ${_checked.length} / ${_items.length} 项',
                          style: TextStyle(fontSize: 14, color: _blue),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: _items.isEmpty
                    ? null
                    : () => setState(() {
                        _result = null;
                        if (_checked.length == _items.length) {
                          _checked.clear();
                        } else {
                          _checked.addAll(_items);
                        }
                      }),
                child: Text(
                  _checked.length == _items.length && _items.isNotEmpty
                      ? '取消全选'
                      : '全选',
                ),
              ),
            ],
          ),
          Expanded(
            child: _items.isEmpty
                ? const Center(child: Text('所有示例都处理好了'))
                : GridView.count(
                    key: const Key('onboarding-queue-grid'),
                    primary: false,
                    padding: EdgeInsets.zero,
                    crossAxisCount: 3,
                    mainAxisSpacing: 5,
                    crossAxisSpacing: 5,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final i in _items)
                        Semantics(
                          label: '示例照片 ${_items.indexOf(i) + 1}',
                          selected: _checked.contains(i),
                          button: true,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _result = null;
                              if (!_checked.remove(i)) _checked.add(i);
                            }),
                            child: _checkTile(i, _checked.contains(i)),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _sampleButton(
                  '移出待删',
                  Icons.restore_rounded,
                  _checked.isEmpty ? null : () => _removeExamples(true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _sampleButton(
                  '模拟删除 ${_checked.length} 项',
                  Icons.delete_outline_rounded,
                  _checked.isEmpty ? null : _confirmExamples,
                  red: true,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
    width: 336,
    height: 428,
  );
  Widget _sampleButton(
    String text,
    IconData? icon,
    VoidCallback? onTap, {
    bool red = false,
    bool locked = false,
  }) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      shape: const StadiumBorder(),
      minimumSize: const Size.fromHeight(45),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      foregroundColor: red
          ? Colors.white
          : locked
          ? _green
          : _night(context)
          ? _blue
          : const Color(0xff0957c5),
      backgroundColor: red
          ? const Color(0xffc72d3d)
          : (locked ? _green : _blue).withValues(alpha: .11),
      disabledBackgroundColor: _detail.withValues(alpha: .1),
      disabledForegroundColor: _detail,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 17), const SizedBox(width: 5)],
          Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ],
      ),
    ),
  );
  Widget _checkTile(int i, bool checked, {String? badge, double zoom = 1}) =>
      Stack(
        fit: StackFit.expand,
        children: [
          _TravelPhoto(i, zoom: zoom),
          if (checked)
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: _skyBlue, width: 3),
              ),
            ),
          if (badge != null)
            Positioned(
              left: 7,
              bottom: 9,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .73),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                ),
              ),
            )
          else
            Positioned(
              right: 7,
              top: 7,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                  color: checked ? _skyBlue : Colors.black26,
                ),
                child: checked
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 17,
                      )
                    : null,
              ),
            ),
        ],
      );

  Widget _row(
    IconData icon,
    Color color,
    String title,
    String desc, [
    VoidCallback? onTap,
  ]) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(15),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: _text,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: TextStyle(color: _detail, fontSize: 13, height: 1.45),
                ),
              ],
            ),
          ),
          if (onTap != null)
            Icon(Icons.chevron_right_rounded, color: _detail, size: 20),
        ],
      ),
    ),
  );
  Widget _banner({bool resume = false}) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: resume ? _continueHere : () => _go(_Lesson.browse),
      borderRadius: BorderRadius.circular(24),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xff0752d5), Color(0xff1166e5), Color(0xff86d2ff)],
            stops: [0, .54, 1],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(17, 14, 10, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resume ? '继续整理  →' : '再练一次',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 21,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      resume ? '第 36 / 108 项' : '用示例照片熟悉三个手势',
                      style: const TextStyle(fontSize: 13, color: Colors.white),
                    ),
                    const SizedBox(height: 15),
                    if (resume)
                      const LinearProgressIndicator(
                        value: 1 / 3,
                        color: Colors.white,
                        backgroundColor: Colors.white30,
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 6,
                        ),
                        child: const Text(
                          '开始练习',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xff0a57cc),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 112,
                height: 110,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _print(resume ? 1 : 7, 5, 8, 79, 95, -.2, border: 3),
                    _print(resume ? 2 : 0, 26, 6, 79, 95, .15, border: 3),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _topics() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
    children: [
      _banner(),
      _section('整理照片', [
        _row(
          Icons.filter_none_rounded,
          _blue,
          '相似照片怎么选',
          '留一张、全选或忽略整组',
          () => _go(_Lesson.compare),
        ),
        _row(
          Icons.history_rounded,
          _green,
          '从上次的位置继续',
          '认准首页的进度和封面',
          () => _go(_Lesson.resume),
        ),
        _row(
          Icons.delete_outline_rounded,
          const Color(0xffde731a),
          '待删除怎么复核',
          '试试移出待删和确认删除',
          () => _go(_Lesson.review),
        ),
      ]),
      _section('设置与保护', [
        _row(
          Icons.undo_rounded,
          const Color(0xff9871eb),
          '下滑可以做什么',
          '当前为${_savedDown == DownSwipeAction.none ? "无操作" : _savedDown.label} · 点此试用和设置',
          () => _go(_Lesson.down),
        ),
        _row(
          Icons.favorite_border_rounded,
          const Color(0xfff1527a),
          '批量操作时跳过收藏',
          '保护想留下的照片和视频',
          () => _help(
            '给收藏多一层保护',
            '打开「我的」里的「整理设置」，开启「批量操作时跳过收藏」。批量处理时会跳过应用内收藏和能识别的系统收藏。单独删除时仍要自己核对。',
          ),
        ),
        _row(
          Icons.lock_outline_rounded,
          _blue,
          '管理照片权限',
          '查看和调整可访问的照片',
          () => _help(
            '调整访问范围',
            '在「我的」里点「管理照片权限」，到系统设置里调整授权。只选部分照片时，留影有序只能整理你允许访问的内容。',
          ),
        ),
      ]),
    ],
  );
  Widget _section(String name, List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 0, 10),
        child: Text(
          name,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: _text,
          ),
        ),
      ),
      Material(
        color: _surface,
        borderRadius: BorderRadius.circular(21),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 56,
                    color: _detail.withValues(alpha: .14),
                  ),
                rows[i],
              ],
            ],
          ),
        ),
      ),
    ],
  );
  Future<void> _help(String title, String message) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surface,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _seal(Icons.lightbulb_outline_rounded, 57),
              const SizedBox(height: 15),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _text,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: TextStyle(color: _detail, fontSize: 15, height: 1.65),
              ),
              const SizedBox(height: 25),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                style: FilledButton.styleFrom(
                  backgroundColor: _skyBlue,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  minimumSize: const Size.fromHeight(50),
                ),
                child: const Text('知道了'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _addOther() => setState(() {
    _result = _wholeGroup ? '已模拟将 2 张照片全部加入待删除' : '已模拟加入 1 张，保留的照片仍在相册里';
    _wholeGroup = _other = false;
  });
  void _toggleOther() => setState(() {
    _other = !_other || _wholeGroup;
    _wholeGroup = false;
    _result = _other ? '已选 1 张，保留项不会加入待删除' : null;
  });
  Widget _compare() => _art(
    Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          decoration: _panel,
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '第 1 组 · 2 张',
                        style: TextStyle(
                          color: _text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _toggleOther,
                    child: Text(_other && !_wholeGroup ? '清空' : '选择其余 1 张'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _wholeGroup = !_wholeGroup;
                      _other = _wholeGroup;
                      _keeper = null;
                      _result = _wholeGroup ? '已选 2 张，可以整组加入待删除' : null;
                    }),
                    child: Text(_wholeGroup ? '取消全选' : '全选'),
                  ),
                ],
              ),
              Row(children: [_choice(0), const SizedBox(width: 9), _choice(1)]),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '试试留下一张，或选中整组',
            style: TextStyle(color: _detail, fontSize: 14),
          ),
        ),
      ],
    ),
    width: 344,
    height: 396,
  );
  Widget _choice(int i) {
    final keep = !_wholeGroup && (_keeper ?? 0) == i, locked = _keeper == i;
    return Expanded(
      child: Column(
        children: [
          SizedBox(
            height: 205,
            child: GestureDetector(
              onTap: keep
                  ? () => _help('保留项', '选择其余照片时会跳过这张。想换一张，点另一张下方的「保留这张」。')
                  : _toggleOther,
              child: _checkTile(
                0,
                !keep && _other,
                badge: keep
                    ? locked
                          ? '锁定保留'
                          : '推荐保留'
                    : null,
                zoom: i == 0 ? 1 : 1.38,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _sampleButton(
            locked ? '已保留' : '保留这张',
            locked ? Icons.check_rounded : null,
            () {
              setState(() {
                _keeper = i;
                _other = _wholeGroup = false;
                _result = '已锁定第 ${i + 1} 张，其余照片未勾选';
              });
            },
            locked: locked,
          ),
        ],
      ),
    );
  }

  void _continueHere() => setState(() {
    _practiced = true;
    _result = '封面和当前照片一致，可以接着整理了';
  });
  Widget _resume() => _art(
    Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _banner(resume: true),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 17),
          child: Text(
            _practiced ? '已定位到第 36 项' : '↓  轻点上方卡片',
            style: TextStyle(color: _blue),
          ),
        ),
        AnimatedContainer(
          duration: _speed,
          padding: const EdgeInsets.all(14),
          decoration: _panel.copyWith(
            border: Border.all(
              width: 2,
              color: _practiced ? _blue : Colors.transparent,
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '26年12月',
                      style: TextStyle(
                        color: _text,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text('第 36 / 108 项', style: TextStyle(color: _detail)),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 102,
                child: Row(
                  children: [
                    for (final i in [4, 5, 2, 7, 3])
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: i == 2 ? _blue : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: _TravelPhoto(i, radius: 9),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
    width: 344,
    height: 395,
  );
}

class _FlightPath extends CustomPainter {
  const _FlightPath(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final route = Path()
      ..moveTo(3, size.height)
      ..cubicTo(5, 35, 65, 21, 65, 44)
      ..cubicTo(65, 67, 13, 48, 47, 24)
      ..quadraticBezierTo(75, 4, size.width, 18);
    final line = Paint()
      ..color = color.withValues(alpha: .58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final section in route.computeMetrics()) {
      for (double i = 0; i < section.length; i += 10) {
        canvas.drawPath(section.extractPath(i, i + 4), line);
      }
    }
  }

  @override
  bool shouldRepaint(_FlightPath oldDelegate) => oldDelegate.color != color;
}

// One bundled contact sheet, cropped to the same twelve frames used by the design.
class _TravelPhoto extends StatelessWidget {
  const _TravelPhoto(this.index, {this.radius = 13, this.zoom = 1});
  final int index;
  final double radius, zoom;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Transform.scale(
      scale: zoom,
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: 276,
          height: 462,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: 1122,
              maxWidth: 1122,
              minHeight: 1402,
              maxHeight: 1402,
              child: Transform.translate(
                offset: Offset(
                  -280.5 * (index % 4) - 2,
                  -1402 / 3 * (index ~/ 4) - 2,
                ),
                child: Image.asset(
                  'assets/tutorial/travel.webp',
                  width: 1122,
                  height: 1402,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
