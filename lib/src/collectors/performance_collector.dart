part of '../../devskin_mobile_sdk.dart';

/// Performance Collector for Flutter
class PerformanceCollector {
  static final PerformanceCollector _instance = PerformanceCollector._internal();
  static PerformanceCollector get instance => _instance;

  PerformanceCollector._internal();

  bool _isEnabled = false;
  DateTime? _appLaunchStartTime;
  final Map<String, DateTime> _screenRenderTimes = {};

  // FPS monitoring
  Timer? _fpsTimer;
  final List<double> _fpsValues = [];
  int _frameCount = 0;
  DateTime? _lastFrameTime;

  /// Enable performance collection
  void enable() {
    _isEnabled = true;
  }

  /// Disable performance collection
  void disable() {
    _isEnabled = false;
    stopFPSMonitoring();
  }

  // MARK: - App Launch Tracking

  /// Track app launch start
  void trackAppLaunchStart() {
    if (!_isEnabled) return;
    _appLaunchStartTime = DateTime.now();
  }

  /// Track app launch end
  void trackAppLaunchEnd() {
    if (!_isEnabled || _appLaunchStartTime == null) return;

    final launchDuration = DateTime.now().difference(_appLaunchStartTime!).inMilliseconds;

    DevSkin.instance.trackPerformance(
      metric: 'app_launch_time',
      value: launchDuration.toDouble(),
      unit: 'ms',
      context: {'cold_start': true},
    );

    _appLaunchStartTime = null;
  }

  // MARK: - Screen Render Tracking

  /// Track screen render start
  void trackScreenRenderStart(String screenName) {
    if (!_isEnabled) return;
    _screenRenderTimes[screenName] = DateTime.now();
  }

  /// Track screen render end
  void trackScreenRenderEnd(String screenName) {
    if (!_isEnabled) return;

    final startTime = _screenRenderTimes.remove(screenName);
    if (startTime == null) return;

    final renderDuration = DateTime.now().difference(startTime).inMilliseconds;

    DevSkin.instance.trackPerformance(
      metric: 'screen_render_time',
      value: renderDuration.toDouble(),
      unit: 'ms',
      context: {'screen_name': screenName},
    );
  }

  // MARK: - FPS Monitoring

  /// Start FPS monitoring
  void startFPSMonitoring() {
    if (!_isEnabled) return;

    _frameCount = 0;
    _fpsValues.clear();
    _lastFrameTime = DateTime.now();

    // Use a callback to count frames
    WidgetsBinding.instance.addPostFrameCallback(_onFrame);

    // Calculate FPS every second
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _calculateFPS();
    });
  }

  void _onFrame(Duration timestamp) {
    if (!_isEnabled) return;

    _frameCount++;
    WidgetsBinding.instance.addPostFrameCallback(_onFrame);
  }

  void _calculateFPS() {
    if (_lastFrameTime == null) return;

    final now = DateTime.now();
    final elapsed = now.difference(_lastFrameTime!).inMilliseconds / 1000.0;

    if (elapsed >= 0.9) {
      final fps = _frameCount / elapsed;
      _fpsValues.add(fps);

      // Track slow frames (below 30 FPS)
      if (fps < 30) {
        DevSkin.instance.trackPerformance(
          metric: 'slow_frame',
          value: fps,
          unit: 'fps',
        );
      }

      _frameCount = 0;
      _lastFrameTime = now;
    }
  }

  /// Stop FPS monitoring
  void stopFPSMonitoring() {
    _fpsTimer?.cancel();
    _fpsTimer = null;

    // Send average FPS
    if (_fpsValues.isNotEmpty) {
      final avgFPS = _fpsValues.reduce((a, b) => a + b) / _fpsValues.length;

      DevSkin.instance.trackPerformance(
        metric: 'average_fps',
        value: avgFPS,
        unit: 'fps',
      );
    }

    _fpsValues.clear();
    _frameCount = 0;
    _lastFrameTime = null;
  }

  // MARK: - Widget Build Time

  /// Measure widget build time
  T measureBuildTime<T>(String widgetName, T Function() buildFunction) {
    if (!_isEnabled) return buildFunction();

    final stopwatch = Stopwatch()..start();
    final result = buildFunction();
    stopwatch.stop();

    DevSkin.instance.trackPerformance(
      metric: 'widget_build_time',
      value: stopwatch.elapsedMicroseconds / 1000.0,
      unit: 'ms',
      context: {'widget_name': widgetName},
    );

    return result;
  }

  // MARK: - Navigation Performance

  /// Track navigation timing
  void trackNavigationTiming(String fromScreen, String toScreen, int durationMs) {
    if (!_isEnabled) return;

    DevSkin.instance.trackPerformance(
      metric: 'navigation_time',
      value: durationMs.toDouble(),
      unit: 'ms',
      context: {
        'from_screen': fromScreen,
        'to_screen': toScreen,
      },
    );
  }

  // MARK: - Memory Tracking (Limited in Flutter)

  /// Track memory warning
  void trackMemoryWarning() {
    if (!_isEnabled) return;

    DevSkin.instance.trackPerformance(
      metric: 'memory_warning',
      value: 1,
      unit: 'count',
    );
  }

  // MARK: - Custom Performance Metric

  /// Start a performance measurement
  Stopwatch startMeasurement(String metricName) {
    final stopwatch = Stopwatch()..start();
    return stopwatch;
  }

  /// End a performance measurement
  void endMeasurement(String metricName, Stopwatch stopwatch, {Map<String, dynamic>? context}) {
    if (!_isEnabled) return;

    stopwatch.stop();

    DevSkin.instance.trackPerformance(
      metric: metricName,
      value: stopwatch.elapsedMicroseconds / 1000.0,
      unit: 'ms',
      context: context,
    );
  }
}

/// Navigator observer for automatic screen performance tracking
class DevSkinNavigatorObserver extends NavigatorObserver {
  String? _previousRoute;
  DateTime? _navigationStartTime;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackNavigation(route, previousRoute);
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _trackNavigation(previousRoute, route);
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _trackNavigation(newRoute, oldRoute);
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  void _trackNavigation(Route<dynamic>? toRoute, Route<dynamic>? fromRoute) {
    final toName = toRoute?.settings.name ?? 'unknown';
    final fromName = fromRoute?.settings.name ?? _previousRoute ?? 'unknown';

    // Track screen render start
    PerformanceCollector.instance.trackScreenRenderStart(toName);

    // Track navigation timing
    if (_navigationStartTime != null && fromName != 'unknown') {
      final duration = DateTime.now().difference(_navigationStartTime!).inMilliseconds;
      PerformanceCollector.instance.trackNavigationTiming(
        fromName,
        toName,
        duration,
      );
    }

    // Track screen view
    DevSkin.instance.screen(toName);

    _previousRoute = toName;
    _navigationStartTime = DateTime.now();

    // Schedule screen render end tracking
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PerformanceCollector.instance.trackScreenRenderEnd(toName);
    });
  }
}

/// Mixin for performance tracking in StatefulWidgets
mixin PerformanceTrackingMixin<T extends StatefulWidget> on State<T> {
  late Stopwatch _buildStopwatch;
  String get performanceScreenName => widget.runtimeType.toString();

  @override
  void initState() {
    super.initState();
    PerformanceCollector.instance.trackScreenRenderStart(performanceScreenName);
    _buildStopwatch = Stopwatch()..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // End render tracking after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_buildStopwatch.isRunning) {
        _buildStopwatch.stop();
        PerformanceCollector.instance.trackScreenRenderEnd(performanceScreenName);
      }
    });
  }
}
