import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:tapped_bottom_sheet/gesture_listener.dart';
import 'package:tapped_bottom_sheet/scrollable_bottom_sheet_data.dart';

typedef ScrollableBottomSheetBuilder = Widget Function(
  BuildContext context,
  ScrollController scrollController,
);

const double _kMinFlingVelocity = 600.0;
const double _kCompleteFlingVelocity = 4000.0;

class ScrollableBottomSheet extends StatefulWidget {
  final double maxHeight;
  final double minHeight;
  final List<double> snapPositions;
  final void Function(double animation, double height)? onSizeChanged;
  final ScrollableBottomSheetBuilder builder;
  final Duration animationDuration;
  final double? initialPosition;

  /// If set to [true] the sheet tries to maintain the position in pixels
  /// when [maxHeight] or [minHeight] changes.
  /// This avoids jumping since changes in any of the two values has an
  /// direct impact on the sheets position.
  /// Defaults to [false].
  final bool maintainPositionOnConstraintChange;

  final double borderRadiusTop;

  final Color borderColor;

  final bool canDrag;

  final Color backgroundColor;
  final List<BoxShadow>? shadows;

  final double minFlingVelocity;

  final double completeFlingVelocity;

  const ScrollableBottomSheet({
    super.key,
    required this.maxHeight,
    required this.minHeight,
    required this.builder,
    this.snapPositions = const <double>[],
    this.canDrag = true,
    this.animationDuration = const Duration(milliseconds: 350),
    this.onSizeChanged,
    this.initialPosition,
    required this.borderRadiusTop,
    required this.borderColor,
    required this.backgroundColor,
    this.shadows,
    this.minFlingVelocity = _kMinFlingVelocity,
    this.completeFlingVelocity = _kCompleteFlingVelocity,
    this.maintainPositionOnConstraintChange = false,
  });

  @override
  State<ScrollableBottomSheet> createState() => ScrollableBottomSheetState();

  static ScrollableBottomSheetState? of(BuildContext context) {
    return context.findAncestorStateOfType<ScrollableBottomSheetState>();
  }
}

class ScrollableBottomSheetState extends State<ScrollableBottomSheet>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  late final AnimationController _animationController;
  var _isScrollingEnabled = false;
  var _isScrollingBlocked = false;
  var _didStartScrolling = false;

  /// Sheet position at the moment the pointer went down, used to restore the
  /// position when the system cancels the pointer.
  double? _dragStartValue;

  Drag? _drag;

  ScrollHoldController? _hold;

  Tween<double> get sizeTween =>
      Tween(begin: widget.minHeight, end: widget.maxHeight);

  double get animationValue => _animationController.value;

  bool get _isPanelOpen => _animationController.value == 1.0;

  bool _isHorizontalScrolling = false;

  double _pixelToValue(double pixels) {
    return (pixels - widget.minHeight) / (widget.maxHeight - widget.minHeight);
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _animationController = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
      value: widget.initialPosition == null
          ? 0.0
          : _pixelToValue(widget.initialPosition!),
    )..addListener(_notifyScrollListeners);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ScrollableBottomSheet oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!widget.maintainPositionOnConstraintChange) return;
    if (oldWidget.maxHeight == widget.maxHeight &&
        oldWidget.minHeight == widget.minHeight) {
      return;
    }

    final previousPositionPixels = Tween(
      begin: oldWidget.minHeight,
      end: oldWidget.maxHeight,
    ).transform(_animationController.value);
    final newValue = _pixelToValue(previousPositionPixels);
    _animationController.value = newValue.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius =
        BorderRadius.vertical(top: Radius.circular(widget.borderRadiusTop));

    return NotificationListener(
      // Disable vertical scrolling when the user is scrolling in a nested
      // horizontal scroll view. Otherwise we should slightly move the bottom
      // sheet vertically up and down which feels buggy.
      onNotification: (scrollNotification) {
        if (scrollNotification is ScrollStartNotification &&
            scrollNotification.metrics.axis == Axis.horizontal) {
          _isHorizontalScrolling = true;
        }

        if (scrollNotification is ScrollUpdateNotification &&
            scrollNotification.metrics.axis == Axis.horizontal) {
          if (scrollNotification.dragDetails == null) {
            _isHorizontalScrolling = false;
          }
        }

        // Drag details are null if the user started a scroll and the
        // scrollview is continue to scroll without the user touching the view.
        if (scrollNotification is ScrollEndNotification &&
            scrollNotification.metrics.axis == Axis.horizontal) {
          _isHorizontalScrolling = false;
        }

        return false;
      },
      child: GestureListener(
        canDrag: widget.canDrag,
        onVerticalDragStart: _onDragStart,
        onVerticalDragUpdate: (details) => _onDragUpdate(details),
        onVerticalDragEnd: (details) => _onDragEnd(details),
        onVerticalDragCancel: _onDragCancel,
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: Container(
            decoration: BoxDecoration(
              boxShadow: widget.shadows,
              borderRadius: borderRadius,
              color: widget.backgroundColor,
            ),
            // Use a foreground decoration to make sure we don't allocate more height.
            foregroundDecoration: BoxDecoration(
              border: Border(
                top: BorderSide(width: 2, color: widget.borderColor),
                left: BorderSide(color: widget.borderColor),
                right: BorderSide(color: widget.borderColor),
                bottom: BorderSide(color: widget.borderColor),
              ),
              borderRadius: borderRadius,
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: AnimatedBuilder(
                animation: _animationController,
                builder: (context, child) {
                  final height =
                      sizeTween.transform(_animationController.value);

                  return SizedBox(
                    height: height,
                    child: ScrollableBottomSheetData(
                      currentHeight: height,
                      animationValue: _animationController.value,
                      child: child!,
                    ),
                  );
                },
                child: Builder(
                  builder: (context) {
                    return widget.builder(context, _scrollController);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // region drag updates

  void _onDragStart() {
    _dragStartValue ??= _animationController.value;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.delta;
    final primaryDelta = delta.dy;
    _didStartScrolling = true;

    if (_isHorizontalScrolling) return;

    if (_isScrollingEnabled && _isPanelOpen) {
      // _drag might be null if the drag activity ended and called _disposeDrag.
      assert(_hold == null || _drag == null);
      _drag?.update(details);
      if (_scrollController.hasClients &&
          _scrollController.position.pixels <= 0 &&
          details.primaryDelta! > 0) {
        setState(() => _isScrollingEnabled = false);
        _handleDragCancel();
        if (_scrollController.position.pixels != 0.0) {
          _scrollController.position.setPixels(0.0);
        }
      }
      return;
    }

    // only slide the panel if scrolling is not enabled
    if (!_isScrollingEnabled && !_isScrollingBlocked) {
      _animationController.value -=
          primaryDelta / (widget.maxHeight - widget.minHeight);
    }

    // if the panel is open and the user hasn't scrolled, we need to determine
    // whether to enable scrolling if the user swipes up, or disable closing and
    // begin to close the panel if the user swipes down
    if (_isPanelOpen &&
        _scrollController.hasClients &&
        _scrollController.offset <= 0) {
      final scrollingEnabled = primaryDelta < 0;

      setState(() => _isScrollingEnabled = scrollingEnabled);

      if (scrollingEnabled) {
        final startDetails = DragStartDetails(
          sourceTimeStamp: details.sourceTimeStamp,
          globalPosition: details.globalPosition,
        );
        _hold = _scrollController.position.hold(_disposeHold);
        _drag = _scrollController.position.drag(startDetails, _disposeDrag);
      }
    }
  }

  // endregion

  // region animation and scroll

  void _onScroll() {
    // No need to do anything when [canDrag] is disabled, since the list scrolls
    // by default without any calls from our implementation.
    if (!widget.canDrag) return;

    final isScrollingAllowed = _isPanelOpen ? true : _isScrollingEnabled;

    if (!isScrollingAllowed || _isScrollingBlocked) {
      _scrollController.jumpTo(0);
    }
  }

  void _onDragEnd(DragEndDetails details) {
    _dragStartValue = null;

    if (!_didStartScrolling) return;
    if (_isScrollingBlocked) return;

    _didStartScrolling = false;

    // let the current animation finish before starting a new one
    if (_animationController.isAnimating) return;

    // if scrolling is allowed and the panel is open, we don't want to close
    // the panel if they swipe up on the scrollable
    if (_isPanelOpen && _isScrollingEnabled) {
      assert(_hold == null || _drag == null);
      _drag?.end(details);
      assert(_drag == null);

      return;
    }

    final scrollPixelPerSeconds = details.velocity.pixelsPerSecond.dy;
    final flingVelocity =
        -scrollPixelPerSeconds / (widget.maxHeight - widget.minHeight);

    final nearestSnapPoint =
        _findNearestRelativeSnapPoint(target: _animationController.value);

    if (scrollPixelPerSeconds > widget.completeFlingVelocity) {
      if (flingVelocity.isNegative) {
        _flingPanelToPosition(0.0, flingVelocity);
      } else {
        _flingPanelToPosition(1.0, flingVelocity);
      }
    } else {
      if (scrollPixelPerSeconds > widget.minFlingVelocity) {
        _flingPanelToPosition(nearestSnapPoint, flingVelocity);
      } else {
        final pixels = sizeTween.transform(nearestSnapPoint);

        animateTo(pixels: pixels, duration: widget.animationDuration);
      }
    }
  }

  void _flingPanelToPosition(double targetPos, double velocity) {
    final simulation = SpringSimulation(
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 600,
        ratio: 1.2,
      ),
      _animationController.value,
      targetPos,
      velocity,
    );

    _animationController.animateWith(simulation);
  }

  double _findNearestRelativeSnapPoint({required double target}) {
    final snapValues = widget.snapPositions.map(_pixelToValue).toList();
    return _findClosestPosition(
      positions: [0, ...snapValues, 1],
      target: target,
    );
  }

  // region panel options

  Future<void> close() async {
    setState(() => _isScrollingEnabled = false);

    await _scrollController.animateTo(
      0.0,
      duration: widget.animationDuration,
      curve: Curves.linear,
    );

    return _animationController.fling(velocity: -1.0);
  }

  Future<void> open() async {
    if (_isPanelOpen) return;

    setState(() => _isScrollingEnabled = true);
    return _animationController.fling(velocity: 1.0);
  }

  Future<void> animateToNearestSnapPoint() {
    final newPosition =
        _findNearestRelativeSnapPoint(target: _animationController.value);
    return animateTo(
      pixels: sizeTween.transform(newPosition),
      duration: widget.animationDuration,
    );
  }

  Future<void> animateTo({
    required double pixels,
    Duration? duration,
    Curve curve = Curves.easeOutCirc,
  }) async {
    final animationValue = _pixelToValue(pixels);
    await _animationController.animateTo(
      animationValue,
      curve: curve,
      duration: duration,
    );

    await Future<void>.delayed(Duration.zero);

    // Reset the initial state, since we had some issues in the full state of the booking summary
    setState(() {
      _isScrollingEnabled = _isPanelOpen;
      _isScrollingBlocked = false;
    });
  }

  void disableScroll() {
    _isScrollingBlocked = true;
  }

  void enableScroll() {
    _isScrollingBlocked = false;
  }

  // endregion

  void _notifyScrollListeners() {
    if (widget.onSizeChanged == null) return;

    final size = sizeTween.transform(_animationController.value);
    widget.onSizeChanged!.call(_animationController.value, size);
  }

  // A pointer cancel happens e.g. when iOS takes over the touch for the
  // home indicator swipe. The first pointer moves of that system gesture are
  // still delivered to the app and already moved the sheet, so we have to
  // undo them instead of leaving the sheet at the partially dragged position.
  void _onDragCancel() {
    _handleDragCancel();

    final startValue = _dragStartValue;
    final didMoveSheet = _didStartScrolling;
    _dragStartValue = null;
    _didStartScrolling = false;

    if (!didMoveSheet || startValue == null) return;
    if (_isScrollingBlocked) return;
    if (_animationController.value == startValue) return;

    animateTo(
      pixels: sizeTween.transform(startValue),
      duration: widget.animationDuration,
    );
  }

  void _handleDragCancel() {
    // _hold might be null if the drag started.
    // _drag might be null if the drag activity ended and called _disposeDrag.
    assert(_hold == null || _drag == null);
    _hold?.cancel();
    _drag?.cancel();
    assert(_hold == null);
    assert(_drag == null);
  }

  void _disposeHold() {
    _hold = null;
  }

  void _disposeDrag() {
    _drag = null;
  }
}

double _findClosestPosition({
  required List<double> positions,
  required double target,
}) {
  if (positions.isEmpty) {
    throw ArgumentError("The list of positions cannot be empty");
  }

  var closestPosition = positions[0];
  var minDifference = (positions[0] - target).abs();

  for (int i = 1; i < positions.length; i++) {
    final difference = (positions[i] - target).abs();
    if (difference < minDifference) {
      closestPosition = positions[i];
      minDifference = difference;
    }
  }

  return closestPosition;
}
