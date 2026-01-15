part of '../../devskin_mobile_sdk.dart';

/// Scroll Collector for Scroll Depth Tracking in Flutter
class ScrollCollector {
  static final ScrollCollector _instance = ScrollCollector._internal();
  static ScrollCollector get instance => _instance;

  ScrollCollector._internal();

  bool _isEnabled = false;
  String _currentScreen = '';
  final Map<String, int> _maxScrollDepth = {};
  double _scrollStartY = 0;

  /// Enable scroll collection
  void enable() {
    _isEnabled = true;
  }

  /// Disable scroll collection
  void disable() {
    _isEnabled = false;
  }

  /// Set current screen name
  void setCurrentScreen(String name) {
    _currentScreen = name;
    // Reset max scroll depth for new screen
    _maxScrollDepth[name] = 0;
  }

  /// Track scroll
  void trackScroll({
    required double scrollY,
    required double contentHeight,
    required double viewportHeight,
  }) {
    if (!_isEnabled || _currentScreen.isEmpty) return;

    // Calculate scroll depth percentage
    final maxScrollY = contentHeight - viewportHeight;
    if (maxScrollY <= 0) return;

    final scrollDepth = (scrollY / maxScrollY * 100).clamp(0, 100).toInt();

    // Only record if scrolled further
    final previousMax = _maxScrollDepth[_currentScreen] ?? 0;
    if (scrollDepth <= previousMax) {
      _scrollStartY = scrollY;
      return;
    }

    _maxScrollDepth[_currentScreen] = scrollDepth;

    final direction = scrollY > _scrollStartY ? 'down' : 'up';

    final scrollData = ScrollDataModel(
      screenName: _currentScreen,
      scrollDepth: scrollDepth,
      maxScrollDepth: scrollDepth,
      contentHeight: contentHeight,
      viewportHeight: viewportHeight,
      direction: direction,
      timestamp: DateTime.now(),
    );

    MobileTransport.instance.sendScrollData(scrollData);
    _scrollStartY = scrollY;
  }

  /// Get max scroll depth for screen
  int getMaxScrollDepth(String screenName) {
    return _maxScrollDepth[screenName] ?? 0;
  }

  /// Reset all scroll depths
  void reset() {
    _maxScrollDepth.clear();
  }
}

/// ScrollView wrapper with automatic scroll tracking
class TrackedScrollView extends StatefulWidget {
  final Widget child;
  final ScrollController? controller;
  final String? screenName;
  final Axis scrollDirection;
  final bool reverse;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;

  const TrackedScrollView({
    super.key,
    required this.child,
    this.controller,
    this.screenName,
    this.scrollDirection = Axis.vertical,
    this.reverse = false,
    this.padding,
    this.physics,
  });

  @override
  State<TrackedScrollView> createState() => _TrackedScrollViewState();
}

class _TrackedScrollViewState extends State<TrackedScrollView> {
  late ScrollController _controller;
  double _lastScrollPosition = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? ScrollController();
    _controller.addListener(_onScroll);

    if (widget.screenName != null) {
      ScrollCollector.instance.setCurrentScreen(widget.screenName!);
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;

    final position = _controller.position;
    final scrollY = position.pixels;
    final contentHeight = position.maxScrollExtent + position.viewportDimension;
    final viewportHeight = position.viewportDimension;

    // Debounce
    if ((scrollY - _lastScrollPosition).abs() < 50) return;
    _lastScrollPosition = scrollY;

    ScrollCollector.instance.trackScroll(
      scrollY: scrollY,
      contentHeight: contentHeight,
      viewportHeight: viewportHeight,
    );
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
    return SingleChildScrollView(
      controller: _controller,
      scrollDirection: widget.scrollDirection,
      reverse: widget.reverse,
      padding: widget.padding,
      physics: widget.physics,
      child: widget.child,
    );
  }
}

/// ListView wrapper with automatic scroll tracking
class TrackedListViewBuilder extends StatefulWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ScrollController? controller;
  final String? screenName;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  final bool shrinkWrap;

  const TrackedListViewBuilder({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.controller,
    this.screenName,
    this.padding,
    this.physics,
    this.shrinkWrap = false,
  });

  @override
  State<TrackedListViewBuilder> createState() => _TrackedListViewBuilderState();
}

class _TrackedListViewBuilderState extends State<TrackedListViewBuilder> {
  late ScrollController _controller;
  double _lastScrollPosition = 0;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? ScrollController();
    _controller.addListener(_onScroll);

    if (widget.screenName != null) {
      ScrollCollector.instance.setCurrentScreen(widget.screenName!);
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;

    final position = _controller.position;
    final scrollY = position.pixels;
    final contentHeight = position.maxScrollExtent + position.viewportDimension;
    final viewportHeight = position.viewportDimension;

    // Debounce
    if ((scrollY - _lastScrollPosition).abs() < 50) return;
    _lastScrollPosition = scrollY;

    ScrollCollector.instance.trackScroll(
      scrollY: scrollY,
      contentHeight: contentHeight,
      viewportHeight: viewportHeight,
    );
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
    return ListView.builder(
      controller: _controller,
      itemCount: widget.itemCount,
      itemBuilder: widget.itemBuilder,
      padding: widget.padding,
      physics: widget.physics,
      shrinkWrap: widget.shrinkWrap,
    );
  }
}

/// Extension for ScrollController
extension ScrollControllerTracking on ScrollController {
  /// Add scroll tracking to this controller
  void trackScrollDepth(String screenName) {
    ScrollCollector.instance.setCurrentScreen(screenName);

    addListener(() {
      if (!hasClients) return;

      final scrollY = position.pixels;
      final contentHeight = position.maxScrollExtent + position.viewportDimension;
      final viewportHeight = position.viewportDimension;

      ScrollCollector.instance.trackScroll(
        scrollY: scrollY,
        contentHeight: contentHeight,
        viewportHeight: viewportHeight,
      );
    });
  }
}
