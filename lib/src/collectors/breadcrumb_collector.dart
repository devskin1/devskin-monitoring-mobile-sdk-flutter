part of '../../devskin_mobile_sdk.dart';

/// Breadcrumb Collector for Flutter
class BreadcrumbCollector {
  static final BreadcrumbCollector _instance = BreadcrumbCollector._internal();
  static BreadcrumbCollector get instance => _instance;

  BreadcrumbCollector._internal();

  final List<BreadcrumbModel> _breadcrumbs = [];
  int _maxBreadcrumbs = 50;

  /// Configure max breadcrumbs
  void configure({int maxBreadcrumbs = 50}) {
    _maxBreadcrumbs = maxBreadcrumbs;
  }

  /// Add a breadcrumb
  void add({
    required String category,
    required String message,
    BreadcrumbLevelEnum level = BreadcrumbLevelEnum.info,
    Map<String, dynamic>? data,
  }) {
    final breadcrumb = BreadcrumbModel(
      category: category,
      message: message,
      level: level,
      timestamp: DateTime.now(),
      data: data,
    );

    _breadcrumbs.add(breadcrumb);

    // Trim if exceeds max
    while (_breadcrumbs.length > _maxBreadcrumbs) {
      _breadcrumbs.removeAt(0);
    }
  }

  /// Get all breadcrumbs
  List<BreadcrumbModel> getAll() => List.unmodifiable(_breadcrumbs);

  /// Clear all breadcrumbs
  void clear() {
    _breadcrumbs.clear();
  }

  // MARK: - Convenience Methods

  /// Track navigation
  void navigation(String from, String to) {
    add(
      category: 'navigation',
      message: 'Navigated from $from to $to',
      level: BreadcrumbLevelEnum.info,
      data: {'from': from, 'to': to},
    );
  }

  /// Track user action
  void userAction(String action, {String? element, String? screen}) {
    add(
      category: 'user.action',
      message: 'User $action',
      level: BreadcrumbLevelEnum.info,
      data: {
        'action': action,
        if (element != null) 'element': element,
        if (screen != null) 'screen': screen,
      },
    );
  }

  /// Track network request
  void networkRequest({
    required String url,
    required String method,
    int? statusCode,
    required Duration duration,
  }) {
    final status = statusCode?.toString() ?? 'failed';
    add(
      category: 'http',
      message: '$method $url - $status',
      level: statusCode != null && statusCode < 400
          ? BreadcrumbLevelEnum.info
          : BreadcrumbLevelEnum.error,
      data: {
        'url': url,
        'method': method,
        'statusCode': statusCode ?? 0,
        'duration': duration.inMilliseconds,
      },
    );
  }

  /// Track app lifecycle
  void appLifecycle(String event) {
    add(category: 'app.lifecycle', message: event, level: BreadcrumbLevelEnum.info);
  }

  /// Track log message
  void log(String message, {BreadcrumbLevelEnum level = BreadcrumbLevelEnum.debug}) {
    add(category: 'console', message: message, level: level);
  }

  /// Track error
  void error(dynamic error, {String? context}) {
    add(
      category: 'error',
      message: error.toString(),
      level: BreadcrumbLevelEnum.error,
      data: {
        'type': error.runtimeType.toString(),
        if (context != null) 'context': context,
      },
    );
  }
}

/// Auto breadcrumb tracking for Flutter
class AutoBreadcrumbTracker with WidgetsBindingObserver {
  static final AutoBreadcrumbTracker _instance = AutoBreadcrumbTracker._internal();
  static AutoBreadcrumbTracker get instance => _instance;

  AutoBreadcrumbTracker._internal();

  bool _isTracking = false;

  /// Start tracking
  void startTracking() {
    if (_isTracking) return;
    _isTracking = true;
    WidgetsBinding.instance.addObserver(this);
  }

  /// Stop tracking
  void stopTracking() {
    if (!_isTracking) return;
    _isTracking = false;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        BreadcrumbCollector.instance.appLifecycle('App resumed');
        break;
      case AppLifecycleState.inactive:
        BreadcrumbCollector.instance.appLifecycle('App inactive');
        break;
      case AppLifecycleState.paused:
        BreadcrumbCollector.instance.appLifecycle('App paused');
        break;
      case AppLifecycleState.detached:
        BreadcrumbCollector.instance.appLifecycle('App detached');
        break;
      case AppLifecycleState.hidden:
        BreadcrumbCollector.instance.appLifecycle('App hidden');
        break;
    }
  }

  @override
  void didHaveMemoryPressure() {
    BreadcrumbCollector.instance.add(
      category: 'device',
      message: 'Memory pressure warning',
      level: BreadcrumbLevelEnum.warning,
    );
  }

  @override
  void didChangeMetrics() {
    final window = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = window.physicalSize;
    final orientation = size.width > size.height ? 'landscape' : 'portrait';

    BreadcrumbCollector.instance.add(
      category: 'device',
      message: 'Screen metrics changed',
      level: BreadcrumbLevelEnum.info,
      data: {
        'orientation': orientation,
        'width': size.width,
        'height': size.height,
      },
    );
  }
}
