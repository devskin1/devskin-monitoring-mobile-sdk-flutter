library devskin_mobile_sdk;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

part 'src/config.dart';
part 'src/models.dart';
part 'src/collectors/performance_collector.dart';
part 'src/collectors/network_collector.dart';
part 'src/collectors/touch_collector.dart';
part 'src/collectors/breadcrumb_collector.dart';
part 'src/collectors/scroll_collector.dart';
part 'src/collectors/device_collector.dart';
part 'src/transport/mobile_transport.dart';
part 'src/session_recording/session_recorder.dart';
part 'src/widgets/tracked_widget.dart';

/// Main DevSkin SDK class for Flutter
class DevSkin {
  static final DevSkin _instance = DevSkin._internal();
  static DevSkin get instance => _instance;

  DevSkin._internal();

  DevSkinConfig? _config;
  String _sessionId = const Uuid().v4();
  DevSkinUser? _currentUser;
  bool _isInitialized = false;
  DeviceInfo? _deviceInfo;
  AppInfo? _appInfo;
  String _currentScreen = '';

  final Queue<DevSkinEvent> _eventQueue = Queue<DevSkinEvent>();
  Timer? _flushTimer;
  static const int _flushInterval = 30; // seconds
  static const int _maxBatchSize = 100;

  // MARK: - Initialization
  Future<void> initialize(DevSkinConfig config) async {
    if (_isInitialized) {
      _log('SDK already initialized');
      return;
    }

    _config = config;
    _sessionId = const Uuid().v4();
    _isInitialized = true;

    // Collect device and app info
    await _collectDeviceInfo();
    await _collectAppInfo();

    // Setup flush timer
    _setupFlushTimer();

    // Setup crash handler
    _setupCrashHandler();

    // Track session start
    _trackSessionStart();

    _log('DevSkin SDK initialized with appId: ${config.appId}');
  }

  // MARK: - Public Methods

  /// Track a custom event
  void track(String eventName, {Map<String, dynamic>? properties}) {
    if (!_isInitialized) {
      _log('SDK not initialized. Call initialize() first.');
      return;
    }

    final event = _createEvent(
      type: EventType.track,
      name: eventName,
      properties: properties,
    );

    _enqueueEvent(event);
  }

  /// Track a screen view
  void screen(String screenName, {Map<String, dynamic>? properties}) {
    if (!_isInitialized) return;

    final previousScreen = _currentScreen;
    _currentScreen = screenName;

    // Update scroll collector with current screen
    ScrollCollector.instance.setCurrentScreen(screenName);

    final props = Map<String, dynamic>.from(properties ?? {});
    props['screen_name'] = screenName;
    if (previousScreen.isNotEmpty) {
      props['previous_screen'] = previousScreen;
    }

    // Add navigation breadcrumb
    if (previousScreen.isNotEmpty) {
      BreadcrumbCollector.instance.navigation(previousScreen, screenName);
    }

    final event = _createEvent(
      type: EventType.screen,
      name: 'screen_view',
      properties: props,
      screenInfo: ScreenInfo(name: screenName),
    );

    _enqueueEvent(event);
  }

  /// Identify a user
  void identify(DevSkinUser user) {
    if (!_isInitialized) return;

    _currentUser = user;

    final props = <String, dynamic>{
      'user_id': user.id,
    };
    if (user.email != null) props['email'] = user.email;
    if (user.name != null) props['name'] = user.name;
    user.traits?.forEach((key, value) => props[key] = value);

    track('identify', properties: props);
    _log('User identified: ${user.id}');
  }

  /// Clear current user
  void clearUser() {
    _currentUser = null;
    _sessionId = const Uuid().v4();
    _log('User cleared, new session started');
  }

  /// Track an error
  void trackError(
    dynamic error, {
    StackTrace? stackTrace,
    Map<String, dynamic>? context,
  }) {
    if (!_isInitialized) return;

    final props = <String, dynamic>{
      'error_message': error.toString(),
      'error_type': error.runtimeType.toString(),
    };

    if (stackTrace != null) {
      props['stack_trace'] = stackTrace.toString();
    }

    context?.forEach((key, value) => props[key] = value);

    final event = _createEvent(
      type: EventType.error,
      name: 'error',
      properties: props,
    );

    _enqueueEvent(event);
  }

  /// Track a performance metric
  void trackPerformance({
    required String metric,
    required double value,
    String unit = 'ms',
    Map<String, dynamic>? context,
  }) {
    if (!_isInitialized) return;
    if (_config?.performance.enabled != true) return;

    final props = <String, dynamic>{
      'metric': metric,
      'value': value,
      'unit': unit,
    };

    context?.forEach((key, value) => props[key] = value);

    final event = _createEvent(
      type: EventType.performance,
      name: 'performance_metric',
      properties: props,
    );

    _enqueueEvent(event);
  }

  /// Track a network request
  void trackNetworkRequest({
    required String url,
    required String method,
    int? statusCode,
    required int duration,
    int? requestSize,
    int? responseSize,
    String? error,
  }) {
    if (!_isInitialized) return;
    if (_config?.network.enabled != true) return;

    // Check if URL should be ignored
    for (final pattern in _config!.network.ignoredUrls) {
      if (url.contains(pattern)) return;
    }

    final props = <String, dynamic>{
      'url': url,
      'method': method,
      'duration_ms': duration,
    };

    if (statusCode != null) props['status_code'] = statusCode;
    if (requestSize != null) props['request_size'] = requestSize;
    if (responseSize != null) props['response_size'] = responseSize;
    if (error != null) props['error'] = error;

    final event = _createEvent(
      type: EventType.network,
      name: 'network_request',
      properties: props,
    );

    _enqueueEvent(event);
  }

  /// Track a touch event for heatmaps
  void trackTouch({
    required String type,
    required double x,
    required double y,
    required String screenName,
    String? elementId,
    String? elementClass,
    double? force,
    int? duration,
    String? direction,
    double? velocity,
  }) {
    if (!_isInitialized) return;
    if (_config?.heatmap.trackTouches != true) return;

    final window = WidgetsBinding.instance.platformDispatcher.views.first;
    final screenWidth = window.physicalSize.width / window.devicePixelRatio;
    final screenHeight = window.physicalSize.height / window.devicePixelRatio;

    final props = <String, dynamic>{
      'touch_type': type,
      'x': x,
      'y': y,
      'relativeX': screenWidth > 0 ? x / screenWidth : 0,
      'relativeY': screenHeight > 0 ? y / screenHeight : 0,
      'screen_name': screenName,
      'screenWidth': screenWidth,
      'screenHeight': screenHeight,
    };

    if (elementId != null) props['element_id'] = elementId;
    if (elementClass != null) props['element_class'] = elementClass;
    if (force != null) props['force'] = force;
    if (duration != null) props['duration'] = duration;
    if (direction != null) props['direction'] = direction;
    if (velocity != null) props['velocity'] = velocity;

    final event = _createEvent(
      type: EventType.touch,
      name: 'touch',
      properties: props,
      screenInfo: ScreenInfo(name: screenName),
    );

    _enqueueEvent(event);
  }

  /// Track a gesture
  void trackGesture({
    required String type,
    String? direction,
    double? velocity,
    required String screenName,
  }) {
    if (!_isInitialized) return;
    if (_config?.heatmap.trackGestures != true) return;

    final props = <String, dynamic>{
      'gesture_type': type,
      'screen_name': screenName,
    };

    if (direction != null) props['direction'] = direction;
    if (velocity != null) props['velocity'] = velocity;

    final event = _createEvent(
      type: EventType.gesture,
      name: 'gesture',
      properties: props,
      screenInfo: ScreenInfo(name: screenName),
    );

    _enqueueEvent(event);
  }

  /// Manually flush events
  Future<void> flush() async {
    await _sendEvents();
  }

  // MARK: - Private Methods
  DevSkinEvent _createEvent({
    required EventType type,
    required String name,
    Map<String, dynamic>? properties,
    ScreenInfo? screenInfo,
  }) {
    final context = EventContext(
      device: _deviceInfo!,
      app: _appInfo!,
      screen: screenInfo,
    );

    return DevSkinEvent(
      id: const Uuid().v4(),
      type: type,
      name: name,
      timestamp: DateTime.now(),
      sessionId: _sessionId,
      properties: properties,
      context: context,
      applicationId: _config?.appId,
    );
  }

  void _enqueueEvent(DevSkinEvent event) {
    _eventQueue.add(event);

    if (_eventQueue.length >= _maxBatchSize) {
      _sendEvents();
    }
  }

  Future<void> _sendEvents() async {
    if (_eventQueue.isEmpty || _config == null) return;

    final eventsToSend = <DevSkinEvent>[];

    while (_eventQueue.isNotEmpty && eventsToSend.length < _maxBatchSize) {
      eventsToSend.add(_eventQueue.removeFirst());
    }

    try {
      final payload = {
        'events': eventsToSend.map((e) => e.toJson()).toList(),
        'apiKey': _config!.apiKey,
        'applicationId': _config!.appId,
      };

      final response = await http.post(
        Uri.parse('${_config!.apiUrl}/v1/rum/events/batch'),
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': _config!.apiKey,
          'X-App-Id': _config!.appId,
          'X-Platform': 'mobile',
        },
        body: jsonEncode(payload),
      );

      _log('Events sent: ${eventsToSend.length}, status: ${response.statusCode}');
    } catch (e) {
      _log('Failed to send events: $e');
      // Re-queue events on failure
      for (final event in eventsToSend.reversed) {
        _eventQueue.addFirst(event);
      }
    }
  }

  void _setupFlushTimer() {
    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(
      const Duration(seconds: _flushInterval),
      (_) => _sendEvents(),
    );
  }

  void _setupCrashHandler() {
    FlutterError.onError = (FlutterErrorDetails details) {
      trackError(
        details.exception,
        stackTrace: details.stack,
        context: {
          'library': details.library ?? 'unknown',
          'context': details.context?.toString() ?? 'unknown',
        },
      );

      // Call original handler
      FlutterError.presentError(details);
    };

    // Handle errors outside Flutter
    Isolate.current.addErrorListener(RawReceivePort((dynamic pair) {
      final List<dynamic> errorAndStacktrace = pair;
      trackError(
        errorAndStacktrace[0],
        stackTrace: StackTrace.fromString(errorAndStacktrace[1].toString()),
      );
    }).sendPort);
  }

  Future<void> _collectDeviceInfo() async {
    final deviceInfoPlugin = DeviceInfoPlugin();
    final connectivityResult = await Connectivity().checkConnectivity();

    String model = 'Unknown';
    String manufacturer = 'Unknown';
    String osName = 'Unknown';
    String osVersion = 'Unknown';
    bool isPhysicalDevice = true;

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfoPlugin.androidInfo;
      model = androidInfo.model;
      manufacturer = androidInfo.manufacturer;
      osName = 'Android';
      osVersion = androidInfo.version.release;
      isPhysicalDevice = androidInfo.isPhysicalDevice;
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfoPlugin.iosInfo;
      model = iosInfo.model;
      manufacturer = 'Apple';
      osName = 'iOS';
      osVersion = iosInfo.systemVersion;
      isPhysicalDevice = iosInfo.isPhysicalDevice;
    }

    String networkType = 'unknown';
    if (connectivityResult == ConnectivityResult.wifi) {
      networkType = 'wifi';
    } else if (connectivityResult == ConnectivityResult.mobile) {
      networkType = 'cellular';
    }

    final window = WidgetsBinding.instance.platformDispatcher.views.first;
    final screenSize = window.physicalSize;
    final pixelRatio = window.devicePixelRatio;

    _deviceInfo = DeviceInfo(
      model: model,
      manufacturer: manufacturer,
      osName: osName,
      osVersion: osVersion,
      screenWidth: (screenSize.width / pixelRatio).round(),
      screenHeight: (screenSize.height / pixelRatio).round(),
      screenDensity: pixelRatio,
      locale: Platform.localeName,
      timezone: DateTime.now().timeZoneName,
      isEmulator: !isPhysicalDevice,
      networkType: networkType,
    );
  }

  Future<void> _collectAppInfo() async {
    final packageInfo = await PackageInfo.fromPlatform();

    _appInfo = AppInfo(
      name: packageInfo.appName,
      version: packageInfo.version,
      build: packageInfo.buildNumber,
      packageName: packageInfo.packageName,
    );
  }

  void _trackSessionStart() {
    _createSession();
    track('session_start', properties: {'session_id': _sessionId});
  }

  Future<void> _createSession() async {
    if (_config == null || _deviceInfo == null) return;

    try {
      final platform = Platform.isIOS ? 'mobile-ios' : 'mobile-android';
      final payload = {
        'sessionId': _sessionId,
        'applicationId': _config!.appId,
        'platform': platform,
        'anonymousId': const Uuid().v4(),
        'startedAt': DateTime.now().toUtc().toIso8601String(),
        'deviceType': _deviceInfo!.model.toLowerCase().contains('pad') || _deviceInfo!.model.toLowerCase().contains('tablet') ? 'tablet' : 'phone',
        'deviceModel': '${_deviceInfo!.manufacturer} ${_deviceInfo!.model}',
        'osName': _deviceInfo!.osName,
        'osVersion': _deviceInfo!.osVersion,
        'screenWidth': _deviceInfo!.screenWidth,
        'screenHeight': _deviceInfo!.screenHeight,
        'apiKey': _config!.apiKey,
        if (_currentUser != null) 'userId': _currentUser!.id,
      };

      final response = await http.post(
        Uri.parse('${_config!.apiUrl}/v1/rum/sessions'),
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': _config!.apiKey,
          'X-App-Id': _config!.appId,
          'X-Platform': 'mobile',
        },
        body: jsonEncode(payload),
      );

      _log('Session created: $_sessionId, status: ${response.statusCode}');
    } catch (e) {
      _log('Failed to create session: $e');
    }
  }

  void _log(String message) {
    if (_config?.debug == true) {
      debugPrint('DevSkin: $message');
    }
  }
}
