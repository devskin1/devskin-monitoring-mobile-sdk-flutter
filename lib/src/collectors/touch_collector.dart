part of '../../devskin_mobile_sdk.dart';

/// Touch Collector for Heatmap Data in Flutter
class TouchCollector {
  static final TouchCollector _instance = TouchCollector._internal();
  static TouchCollector get instance => _instance;

  TouchCollector._internal();

  bool _isEnabled = false;
  String _currentScreen = '';

  /// Enable touch collection
  void enable() {
    _isEnabled = true;
  }

  /// Disable touch collection
  void disable() {
    _isEnabled = false;
  }

  /// Set current screen name
  void setCurrentScreen(String name) {
    _currentScreen = name;
  }

  /// Get current screen name
  String get currentScreen => _currentScreen;

  /// Track a tap event
  void trackTap(Offset position, {String? elementId, String? elementClass}) {
    if (!_isEnabled) return;

    DevSkin.instance.trackTouch(
      type: 'tap',
      x: position.dx,
      y: position.dy,
      screenName: _currentScreen,
      elementId: elementId,
      elementClass: elementClass,
    );
  }

  /// Track a long press event
  void trackLongPress(Offset position, {String? elementId, String? elementClass}) {
    if (!_isEnabled) return;

    DevSkin.instance.trackTouch(
      type: 'long_press',
      x: position.dx,
      y: position.dy,
      screenName: _currentScreen,
      elementId: elementId,
      elementClass: elementClass,
    );
  }

  /// Track a double tap event
  void trackDoubleTap(Offset position, {String? elementId, String? elementClass}) {
    if (!_isEnabled) return;

    DevSkin.instance.trackTouch(
      type: 'double_tap',
      x: position.dx,
      y: position.dy,
      screenName: _currentScreen,
      elementId: elementId,
      elementClass: elementClass,
    );
  }

  /// Track a swipe gesture
  void trackSwipe({
    required String direction,
    required double velocity,
    Offset? startPosition,
    Offset? endPosition,
  }) {
    if (!_isEnabled) return;

    final context = <String, dynamic>{};
    if (startPosition != null) {
      context['start_x'] = startPosition.dx;
      context['start_y'] = startPosition.dy;
    }
    if (endPosition != null) {
      context['end_x'] = endPosition.dx;
      context['end_y'] = endPosition.dy;
    }

    DevSkin.instance.trackGesture(
      type: 'swipe',
      direction: direction,
      velocity: velocity,
      screenName: _currentScreen,
    );
  }

  /// Track a pinch gesture
  void trackPinch({
    required String direction, // 'zoom_in' or 'zoom_out'
    required double scale,
  }) {
    if (!_isEnabled) return;

    DevSkin.instance.trackGesture(
      type: 'pinch',
      direction: direction,
      velocity: scale,
      screenName: _currentScreen,
    );
  }

  /// Track a scroll event
  void trackScroll({
    required String direction, // 'up', 'down', 'left', 'right'
    required double offset,
  }) {
    if (!_isEnabled) return;

    DevSkin.instance.trackGesture(
      type: 'scroll',
      direction: direction,
      velocity: offset,
      screenName: _currentScreen,
    );
  }

  /// Track a pan gesture
  void trackPan({
    required double velocityX,
    required double velocityY,
  }) {
    if (!_isEnabled) return;

    final velocity = (velocityX * velocityX + velocityY * velocityY);

    DevSkin.instance.trackGesture(
      type: 'pan',
      velocity: velocity,
      screenName: _currentScreen,
    );
  }
}

/// Gesture detector wrapper for automatic touch tracking
class DevSkinGestureDetector extends StatelessWidget {
  final Widget child;
  final String? elementId;
  final String? elementClass;
  final GestureTapCallback? onTap;
  final GestureTapCallback? onDoubleTap;
  final GestureLongPressCallback? onLongPress;
  final GestureDragEndCallback? onHorizontalDragEnd;
  final GestureDragEndCallback? onVerticalDragEnd;
  final GestureScaleEndCallback? onScaleEnd;

  const DevSkinGestureDetector({
    super.key,
    required this.child,
    this.elementId,
    this.elementClass,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onHorizontalDragEnd,
    this.onVerticalDragEnd,
    this.onScaleEnd,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (details) {
        TouchCollector.instance.trackTap(
          details.globalPosition,
          elementId: elementId,
          elementClass: elementClass ?? runtimeType.toString(),
        );
      },
      onTap: onTap,
      onDoubleTap: onDoubleTap != null
          ? () {
              onDoubleTap?.call();
            }
          : null,
      onDoubleTapDown: onDoubleTap != null
          ? (details) {
              TouchCollector.instance.trackDoubleTap(
                details.globalPosition,
                elementId: elementId,
                elementClass: elementClass,
              );
            }
          : null,
      onLongPress: onLongPress,
      onLongPressStart: onLongPress != null
          ? (details) {
              TouchCollector.instance.trackLongPress(
                details.globalPosition,
                elementId: elementId,
                elementClass: elementClass,
              );
            }
          : null,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final direction = velocity > 0 ? 'right' : 'left';

        TouchCollector.instance.trackSwipe(
          direction: direction,
          velocity: velocity.abs(),
        );

        onHorizontalDragEnd?.call(details);
      },
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final direction = velocity > 0 ? 'down' : 'up';

        TouchCollector.instance.trackSwipe(
          direction: direction,
          velocity: velocity.abs(),
        );

        onVerticalDragEnd?.call(details);
      },
      onScaleEnd: (details) {
        final velocity = details.scaleVelocity;
        final direction = velocity > 0 ? 'zoom_in' : 'zoom_out';

        TouchCollector.instance.trackPinch(
          direction: direction,
          scale: velocity.abs(),
        );

        onScaleEnd?.call(details);
      },
      child: child,
    );
  }
}

/// Listener widget for scroll tracking
class DevSkinScrollListener extends StatelessWidget {
  final Widget child;
  final ScrollController controller;
  final String? elementId;

  const DevSkinScrollListener({
    super.key,
    required this.child,
    required this.controller,
    this.elementId,
  });

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollEndNotification) {
          final metrics = notification.metrics;
          String direction;

          if (metrics.axisDirection == AxisDirection.down ||
              metrics.axisDirection == AxisDirection.up) {
            direction = notification.metrics.pixels >
                    (notification.metrics.maxScrollExtent / 2)
                ? 'down'
                : 'up';
          } else {
            direction = notification.metrics.pixels >
                    (notification.metrics.maxScrollExtent / 2)
                ? 'right'
                : 'left';
          }

          TouchCollector.instance.trackScroll(
            direction: direction,
            offset: metrics.pixels,
          );
        }
        return false;
      },
      child: child,
    );
  }
}

/// InkWell wrapper with automatic touch tracking
class DevSkinInkWell extends StatelessWidget {
  final Widget child;
  final String? elementId;
  final String? elementClass;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final Color? splashColor;
  final Color? highlightColor;

  const DevSkinInkWell({
    super.key,
    required this.child,
    this.elementId,
    this.elementClass,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.borderRadius,
    this.splashColor,
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap != null
          ? () {
              onTap?.call();
            }
          : null,
      onTapDown: (details) {
        TouchCollector.instance.trackTap(
          details.globalPosition,
          elementId: elementId,
          elementClass: elementClass ?? 'InkWell',
        );
      },
      onDoubleTap: onDoubleTap != null
          ? () {
              onDoubleTap?.call();
            }
          : null,
      onLongPress: onLongPress != null
          ? () {
              onLongPress?.call();
            }
          : null,
      borderRadius: borderRadius,
      splashColor: splashColor,
      highlightColor: highlightColor,
      child: child,
    );
  }
}

/// Button wrapper with automatic touch tracking
class DevSkinButton extends StatelessWidget {
  final Widget child;
  final String? elementId;
  final VoidCallback? onPressed;
  final ButtonStyle? style;

  const DevSkinButton({
    super.key,
    required this.child,
    this.elementId,
    this.onPressed,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed != null
          ? () {
              // Track will happen via GestureDetector
              onPressed?.call();
            }
          : null,
      style: style,
      child: DevSkinGestureDetector(
        elementId: elementId,
        elementClass: 'Button',
        child: child,
      ),
    );
  }
}
