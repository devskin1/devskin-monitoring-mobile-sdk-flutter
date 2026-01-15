part of '../../devskin_mobile_sdk.dart';

/// Base widget for automatic tracking
class TrackedWidget extends StatefulWidget {
  final Widget child;
  final String screenName;
  final bool trackScreenView;
  final bool trackRenderTime;

  const TrackedWidget({
    super.key,
    required this.child,
    required this.screenName,
    this.trackScreenView = true,
    this.trackRenderTime = true,
  });

  @override
  State<TrackedWidget> createState() => _TrackedWidgetState();
}

class _TrackedWidgetState extends State<TrackedWidget> {
  late Stopwatch _renderStopwatch;

  @override
  void initState() {
    super.initState();
    _renderStopwatch = Stopwatch()..start();

    if (widget.trackRenderTime) {
      PerformanceCollector.instance.trackScreenRenderStart(widget.screenName);
    }

    TouchCollector.instance.setCurrentScreen(widget.screenName);

    // Track screen view and render end after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _renderStopwatch.stop();

      if (widget.trackScreenView) {
        DevSkin.instance.screen(widget.screenName);
      }

      if (widget.trackRenderTime) {
        PerformanceCollector.instance.trackScreenRenderEnd(widget.screenName);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

/// Route observer for automatic screen tracking
class DevSkinRouteObserver extends RouteObserver<PageRoute<dynamic>> {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _trackRoute(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute != null) {
      _trackRoute(previousRoute);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute != null) {
      _trackRoute(newRoute);
    }
  }

  void _trackRoute(Route<dynamic> route) {
    final name = route.settings.name ?? route.runtimeType.toString();
    TouchCollector.instance.setCurrentScreen(name);
    DevSkin.instance.screen(name);
  }
}

/// Scaffold wrapper with automatic tracking
class TrackedScaffold extends StatefulWidget {
  final PreferredSizeWidget? appBar;
  final Widget? body;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final Widget? drawer;
  final Widget? endDrawer;
  final Widget? bottomNavigationBar;
  final Widget? bottomSheet;
  final Color? backgroundColor;
  final bool? resizeToAvoidBottomInset;
  final String screenName;

  const TrackedScaffold({
    super.key,
    this.appBar,
    this.body,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.drawer,
    this.endDrawer,
    this.bottomNavigationBar,
    this.bottomSheet,
    this.backgroundColor,
    this.resizeToAvoidBottomInset,
    required this.screenName,
  });

  @override
  State<TrackedScaffold> createState() => _TrackedScaffoldState();
}

class _TrackedScaffoldState extends State<TrackedScaffold> {
  @override
  void initState() {
    super.initState();

    PerformanceCollector.instance.trackScreenRenderStart(widget.screenName);
    TouchCollector.instance.setCurrentScreen(widget.screenName);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      DevSkin.instance.screen(widget.screenName);
      PerformanceCollector.instance.trackScreenRenderEnd(widget.screenName);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.appBar,
      body: widget.body,
      floatingActionButton: widget.floatingActionButton,
      floatingActionButtonLocation: widget.floatingActionButtonLocation,
      drawer: widget.drawer,
      endDrawer: widget.endDrawer,
      bottomNavigationBar: widget.bottomNavigationBar,
      bottomSheet: widget.bottomSheet,
      backgroundColor: widget.backgroundColor,
      resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
    );
  }
}

/// Mixin for easy tracking in StatefulWidgets
mixin DevSkinTrackingMixin<T extends StatefulWidget> on State<T> {
  /// Override this to provide the screen name
  String get trackingScreenName => widget.runtimeType.toString();

  @override
  void initState() {
    super.initState();
    _startTracking();
  }

  void _startTracking() {
    PerformanceCollector.instance.trackScreenRenderStart(trackingScreenName);
    TouchCollector.instance.setCurrentScreen(trackingScreenName);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      DevSkin.instance.screen(trackingScreenName);
      PerformanceCollector.instance.trackScreenRenderEnd(trackingScreenName);
    });
  }

  /// Call this when navigating away
  void trackNavigationAway() {
    DevSkin.instance.track('navigation_away', properties: {
      'from_screen': trackingScreenName,
    });
  }
}

/// Widget for tracking specific elements
class TrackedElement extends StatelessWidget {
  final Widget child;
  final String elementId;
  final String? elementClass;

  const TrackedElement({
    super.key,
    required this.child,
    required this.elementId,
    this.elementClass,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: (details) {
        TouchCollector.instance.trackTap(
          details.globalPosition,
          elementId: elementId,
          elementClass: elementClass ?? child.runtimeType.toString(),
        );
      },
      child: child,
    );
  }
}

/// ListView wrapper with scroll tracking
class TrackedListView extends StatefulWidget {
  final ScrollController? controller;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  const TrackedListView({
    super.key,
    this.controller,
    required this.children,
    this.padding,
    this.shrinkWrap = false,
    this.physics,
  });

  @override
  State<TrackedListView> createState() => _TrackedListViewState();
}

class _TrackedListViewState extends State<TrackedListView> {
  late ScrollController _controller;
  double _lastOffset = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? ScrollController();
    _controller.addListener(_onScroll);
  }

  void _onScroll() {
    // Debounce scroll tracking
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted) return;

      final currentOffset = _controller.offset;
      if ((currentOffset - _lastOffset).abs() > 50) {
        final direction = currentOffset > _lastOffset ? 'down' : 'up';

        TouchCollector.instance.trackScroll(
          direction: direction,
          offset: currentOffset,
        );

        _lastOffset = currentOffset;
      }
    });
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: _controller,
      padding: widget.padding,
      shrinkWrap: widget.shrinkWrap,
      physics: widget.physics,
      children: widget.children,
    );
  }
}

/// PageView wrapper with swipe tracking
class TrackedPageView extends StatefulWidget {
  final PageController? controller;
  final List<Widget> children;
  final ValueChanged<int>? onPageChanged;
  final ScrollPhysics? physics;

  const TrackedPageView({
    super.key,
    this.controller,
    required this.children,
    this.onPageChanged,
    this.physics,
  });

  @override
  State<TrackedPageView> createState() => _TrackedPageViewState();
}

class _TrackedPageViewState extends State<TrackedPageView> {
  late PageController _controller;
  int _previousPage = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? PageController();
    _previousPage = _controller.initialPage;
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _controller,
      physics: widget.physics,
      onPageChanged: (index) {
        final direction = index > _previousPage ? 'right' : 'left';

        TouchCollector.instance.trackSwipe(
          direction: direction,
          velocity: 1.0,
        );

        _previousPage = index;
        widget.onPageChanged?.call(index);
      },
      children: widget.children,
    );
  }
}
