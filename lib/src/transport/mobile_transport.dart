part of '../../devskin_mobile_sdk.dart';

/// Queue item types
enum QueueType {
  event,
  error,
  network,
  performance,
  heatmap,
  screen,
}

/// Queued item for batch sending
class _QueuedItem {
  final QueueType type;
  final Map<String, dynamic> data;
  final DateTime timestamp;
  int retryCount = 0;

  _QueuedItem({
    required this.type,
    required this.data,
    required this.timestamp,
  });
}

/// Mobile Transport Layer with offline support and retry logic
class MobileTransport {
  static final MobileTransport _instance = MobileTransport._internal();
  static MobileTransport get instance => _instance;

  MobileTransport._internal();

  DevSkinConfig? _config;
  String? _sessionId;
  final Queue<_QueuedItem> _queue = Queue<_QueuedItem>();
  final Queue<_QueuedItem> _offlineQueue = Queue<_QueuedItem>();
  Timer? _flushTimer;
  bool _isOnline = true;

  static const int _maxQueueSize = 30;
  static const int _flushIntervalSeconds = 5;
  static const int _maxRetries = 3;

  /// Configure the transport
  void configure(DevSkinConfig config) {
    _config = config;
    _startPeriodicFlush();
    _setupConnectivityMonitor();
  }

  /// Set session ID
  void setSessionId(String sessionId) {
    _sessionId = sessionId;
  }

  // MARK: - Session Endpoints
  Future<void> startSession(SessionData session) async {
    await _sendToBackend('/v1/rum/sessions', session.toJson());
  }

  Future<void> updateSession(String sessionId, Map<String, dynamic> data) async {
    await _sendToBackend('/v1/rum/sessions/$sessionId', data, method: 'PUT');
  }

  // MARK: - Event Endpoints
  void sendEvent(EventData event) {
    _enqueue(QueueType.event, event.toJson());
  }

  // MARK: - Error Endpoints
  Future<void> sendError(CrashData error) async {
    final success = await _sendToBackend('/v1/errors/errors', error.toJson());
    if (!success) {
      _enqueue(QueueType.error, error.toJson());
    }
  }

  // MARK: - Network Request
  void sendNetworkRequest(NetworkRequestData request) {
    _enqueue(QueueType.network, request.toJson());
  }

  // MARK: - Performance Metric
  void sendPerformanceMetric(PerformanceMetricData metric) {
    _enqueue(QueueType.performance, metric.toJson());
  }

  // MARK: - Heatmap/Touch Data
  void sendTouchData(TouchDataModel touch) {
    final data = touch.toJson();
    data['type'] = touch.type.value;
    _enqueue(QueueType.heatmap, data);
  }

  void sendScrollData(ScrollDataModel scroll) {
    final data = scroll.toJson();
    data['type'] = 'scroll';
    _enqueue(QueueType.heatmap, data);
  }

  // MARK: - Screen View
  void sendScreenView(ScreenViewData screenView) {
    _enqueue(QueueType.screen, screenView.toJson());
  }

  // MARK: - Session Recording
  void sendSessionRecordingFrame(Map<String, dynamic> frame) {
    final enrichedFrame = Map<String, dynamic>.from(frame);
    enrichedFrame['applicationId'] = _config?.appId;
    enrichedFrame['apiKey'] = _config?.apiKey;

    // Session recording frames are sent immediately (not queued)
    _sendToBackend('/v1/rum/recordings', enrichedFrame);
  }

  // MARK: - Manual Flush
  Future<void> flush() async {
    await _performFlush();
  }

  void destroy() {
    _flushTimer?.cancel();
    _flushTimer = null;
    flush();
  }

  // MARK: - Private Methods
  void _enqueue(QueueType type, Map<String, dynamic> data) {
    final enrichedData = Map<String, dynamic>.from(data);
    enrichedData['applicationId'] = _config?.appId;
    enrichedData['sessionId'] = _sessionId ?? data['sessionId'];
    enrichedData['platform'] = 'mobile';

    final item = _QueuedItem(
      type: type,
      data: enrichedData,
      timestamp: DateTime.now(),
    );

    if (_isOnline) {
      _queue.add(item);
      if (_queue.length >= _maxQueueSize) {
        _performFlush();
      }
    } else {
      _offlineQueue.add(item);
    }
  }

  Future<void> _performFlush() async {
    if (_queue.isEmpty || _config == null) return;

    final items = <_QueuedItem>[];
    while (_queue.isNotEmpty && items.length < _maxQueueSize) {
      items.add(_queue.removeFirst());
    }

    // Group by type
    final grouped = <QueueType, List<Map<String, dynamic>>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.type, () => []);
      grouped[item.type]!.add(item.data);
    }

    // Send each type
    for (final entry in grouped.entries) {
      final type = entry.key;
      final dataArray = entry.value;
      final endpoint = _getEndpoint(type);

      try {
        if (type == QueueType.event && dataArray.length > 1) {
          await _sendToBackend('/v1/rum/events/batch', {'events': dataArray});
        } else if (type == QueueType.heatmap) {
          await _sendToBackend(endpoint, {
            'heatmaps': dataArray,
            'apiKey': _config!.apiKey,
            'appId': _config!.appId,
          });
        } else {
          for (final data in dataArray) {
            await _sendToBackend(endpoint, data);
          }
        }
      } catch (e) {
        // Re-queue failed items
        for (final item in items.where((i) => i.type == type && i.retryCount < _maxRetries)) {
          item.retryCount++;
          _queue.add(item);
        }
      }
    }

    _log('Flushed ${items.length} items');
  }

  void _startPeriodicFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(
      const Duration(seconds: _flushIntervalSeconds),
      (_) => _performFlush(),
    );
  }

  void _setupConnectivityMonitor() {
    Connectivity().onConnectivityChanged.listen((result) {
      final wasOffline = !_isOnline;
      _isOnline = result != ConnectivityResult.none;

      if (wasOffline && _isOnline) {
        _flushOfflineQueue();
      }
    });
  }

  void _flushOfflineQueue() {
    while (_offlineQueue.isNotEmpty) {
      _queue.add(_offlineQueue.removeFirst());
    }
    _performFlush();
  }

  String _getEndpoint(QueueType type) {
    switch (type) {
      case QueueType.event:
        return '/v1/rum/events';
      case QueueType.error:
        return '/v1/errors/errors';
      case QueueType.network:
        return '/v1/rum/network-requests';
      case QueueType.performance:
        return '/v1/rum/web-vitals';
      case QueueType.heatmap:
        return '/v1/sdk/heatmap';
      case QueueType.screen:
        return '/v1/rum/page-views';
    }
  }

  Future<bool> _sendToBackend(
    String endpoint,
    Map<String, dynamic> data, {
    String method = 'POST',
  }) async {
    if (_config == null) return false;

    try {
      final url = Uri.parse('${_config!.apiUrl}$endpoint');
      final payload = Map<String, dynamic>.from(data);
      payload['apiKey'] = _config!.apiKey;
      payload['applicationId'] = _config!.appId;

      // Apply beforeSend hook
      if (_config!.beforeSend != null) {
        final processed = _config!.beforeSend!(payload);
        if (processed == null) return true; // Skip sending
      }

      final response = method == 'PUT'
          ? await http.put(
              url,
              headers: _getHeaders(),
              body: jsonEncode(payload),
            )
          : await http.post(
              url,
              headers: _getHeaders(),
              body: jsonEncode(payload),
            );

      _log('Sent to $endpoint: ${response.statusCode}');
      return response.statusCode >= 200 && response.statusCode < 400;
    } catch (e) {
      _log('Failed to send to $endpoint: $e');
      // Call onError callback
      _config?.onError?.call(e);
      return false;
    }
  }

  Map<String, String> _getHeaders() {
    return {
      'Content-Type': 'application/json',
      'X-API-Key': _config!.apiKey,
      'X-App-Id': _config!.appId,
      'X-Platform': 'mobile',
    };
  }

  void _log(String message) {
    if (_config?.debug == true) {
      debugPrint('[DevSkin Transport] $message');
    }
  }
}

// MARK: - Data Models for Transport
class SessionData {
  final String sessionId;
  final String? userId;
  final String anonymousId;
  final DateTime startedAt;
  final String platform;
  final DeviceDataModel? device;
  final AppDataModel? app;

  SessionData({
    required this.sessionId,
    this.userId,
    required this.anonymousId,
    required this.startedAt,
    required this.platform,
    this.device,
    this.app,
  });

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'anonymousId': anonymousId,
    'startedAt': startedAt.toIso8601String(),
    'platform': platform,
    if (userId != null) 'userId': userId,
    if (device != null) 'device': device!.toJson(),
    if (app != null) 'app': app!.toJson(),
  };
}

class DeviceDataModel {
  final DeviceTypeEnum type;
  final String? manufacturer;
  final String? model;
  final OsInfoModel os;
  final ScreenInfoModel screen;
  final MemoryInfoModel? memory;
  final StorageInfoModel? storage;
  final BatteryInfoModel? battery;
  final NetworkInfoModel? network;
  final bool isEmulator;

  DeviceDataModel({
    required this.type,
    this.manufacturer,
    this.model,
    required this.os,
    required this.screen,
    this.memory,
    this.storage,
    this.battery,
    this.network,
    required this.isEmulator,
  });

  Map<String, dynamic> toJson() => {
    'type': type.value,
    'os': os.toJson(),
    'screen': screen.toJson(),
    'isEmulator': isEmulator,
    if (manufacturer != null) 'manufacturer': manufacturer,
    if (model != null) 'model': model,
    if (memory != null) 'memory': memory!.toJson(),
    if (storage != null) 'storage': storage!.toJson(),
    if (battery != null) 'battery': battery!.toJson(),
    if (network != null) 'network': network!.toJson(),
  };
}

enum DeviceTypeEnum {
  phone,
  tablet;

  String get value => name;
}

class OsInfoModel {
  final String name;
  final String version;

  OsInfoModel({required this.name, required this.version});

  Map<String, dynamic> toJson() => {'name': name, 'version': version};
}

class ScreenInfoModel {
  final int width;
  final int height;
  final double density;
  String orientation;

  ScreenInfoModel({
    required this.width,
    required this.height,
    required this.density,
    required this.orientation,
  });

  Map<String, dynamic> toJson() => {
    'width': width,
    'height': height,
    'density': density,
    'orientation': orientation,
  };
}

class MemoryInfoModel {
  final int total;
  final int available;

  MemoryInfoModel({required this.total, required this.available});

  Map<String, dynamic> toJson() => {'total': total, 'available': available};
}

class StorageInfoModel {
  final int total;
  final int available;

  StorageInfoModel({required this.total, required this.available});

  Map<String, dynamic> toJson() => {'total': total, 'available': available};
}

class BatteryInfoModel {
  final double level;
  final bool charging;

  BatteryInfoModel({required this.level, required this.charging});

  Map<String, dynamic> toJson() => {'level': level, 'charging': charging};
}

class NetworkInfoModel {
  final String type;
  final String? effectiveType;
  final String? carrier;

  NetworkInfoModel({required this.type, this.effectiveType, this.carrier});

  Map<String, dynamic> toJson() => {
    'type': type,
    if (effectiveType != null) 'effectiveType': effectiveType,
    if (carrier != null) 'carrier': carrier,
  };
}

class AppDataModel {
  final String name;
  final String version;
  final String build;
  final String packageName;
  final String? installSource;

  AppDataModel({
    required this.name,
    required this.version,
    required this.build,
    required this.packageName,
    this.installSource,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'version': version,
    'build': build,
    'packageName': packageName,
    if (installSource != null) 'installSource': installSource,
  };
}

class EventData {
  final String eventName;
  final String eventType;
  final DateTime timestamp;
  final String sessionId;
  final String? userId;
  final String? anonymousId;
  final Map<String, dynamic>? properties;
  final String? screenName;

  EventData({
    required this.eventName,
    required this.eventType,
    required this.timestamp,
    required this.sessionId,
    this.userId,
    this.anonymousId,
    this.properties,
    this.screenName,
  });

  Map<String, dynamic> toJson() => {
    'eventName': eventName,
    'eventType': eventType,
    'timestamp': timestamp.toIso8601String(),
    'sessionId': sessionId,
    if (userId != null) 'userId': userId,
    if (anonymousId != null) 'anonymousId': anonymousId,
    if (properties != null) 'properties': properties,
    if (screenName != null) 'screenName': screenName,
  };
}

class CrashData {
  final String message;
  final String? stack;
  final CrashTypeEnum type;
  final DateTime timestamp;
  final String sessionId;
  final String? userId;
  final String? screenName;
  final List<BreadcrumbModel>? breadcrumbs;
  final Map<String, dynamic>? context;
  final DeviceDataModel? device;
  final AppDataModel? app;
  final bool isFatal;

  CrashData({
    required this.message,
    this.stack,
    required this.type,
    required this.timestamp,
    required this.sessionId,
    this.userId,
    this.screenName,
    this.breadcrumbs,
    this.context,
    this.device,
    this.app,
    required this.isFatal,
  });

  Map<String, dynamic> toJson() => {
    'message': message,
    'type': type.value,
    'timestamp': timestamp.toIso8601String(),
    'sessionId': sessionId,
    'isFatal': isFatal,
    if (stack != null) 'stack': stack,
    if (userId != null) 'userId': userId,
    if (screenName != null) 'screenName': screenName,
    if (breadcrumbs != null) 'breadcrumbs': breadcrumbs!.map((b) => b.toJson()).toList(),
    if (context != null) 'context': context,
    if (device != null) 'device': device!.toJson(),
    if (app != null) 'app': app!.toJson(),
  };
}

enum CrashTypeEnum {
  javascript,
  native,
  anr,
  oom;

  String get value => name;
}

class BreadcrumbModel {
  final String category;
  final String message;
  final BreadcrumbLevelEnum level;
  final DateTime timestamp;
  final Map<String, dynamic>? data;

  BreadcrumbModel({
    required this.category,
    required this.message,
    required this.level,
    required this.timestamp,
    this.data,
  });

  Map<String, dynamic> toJson() => {
    'category': category,
    'message': message,
    'level': level.value,
    'timestamp': timestamp.toIso8601String(),
    if (data != null) 'data': data,
  };
}

enum BreadcrumbLevelEnum {
  debug,
  info,
  warning,
  error,
  fatal;

  String get value => name;
}

class NetworkRequestData {
  final String sessionId;
  final String url;
  final String method;
  final int? statusCode;
  final int durationMs;
  final int? requestSize;
  final int? responseSize;
  final String? errorMessage;
  final DateTime timestamp;

  NetworkRequestData({
    required this.sessionId,
    required this.url,
    required this.method,
    this.statusCode,
    required this.durationMs,
    this.requestSize,
    this.responseSize,
    this.errorMessage,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'url': url,
    'method': method,
    'durationMs': durationMs,
    'timestamp': timestamp.toIso8601String(),
    if (statusCode != null) 'statusCode': statusCode,
    if (requestSize != null) 'requestSize': requestSize,
    if (responseSize != null) 'responseSize': responseSize,
    if (errorMessage != null) 'errorMessage': errorMessage,
  };
}

class PerformanceMetricData {
  final String sessionId;
  final String metricName;
  final double value;
  final String? screenName;
  final DateTime timestamp;
  final Map<String, dynamic>? context;

  PerformanceMetricData({
    required this.sessionId,
    required this.metricName,
    required this.value,
    this.screenName,
    required this.timestamp,
    this.context,
  });

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'metricName': metricName,
    'value': value,
    'timestamp': timestamp.toIso8601String(),
    if (screenName != null) 'screenName': screenName,
    if (context != null) 'context': context,
  };
}

class TouchDataModel {
  final TouchTypeEnum type;
  final double x;
  final double y;
  final double relativeX;
  final double relativeY;
  final String screenName;
  final double screenWidth;
  final double screenHeight;
  final DateTime timestamp;
  final String? direction;
  final double? velocity;
  final int? duration;
  final double? force;
  final String? elementType;
  final String? elementId;
  final String? elementLabel;

  TouchDataModel({
    required this.type,
    required this.x,
    required this.y,
    required this.relativeX,
    required this.relativeY,
    required this.screenName,
    required this.screenWidth,
    required this.screenHeight,
    required this.timestamp,
    this.direction,
    this.velocity,
    this.duration,
    this.force,
    this.elementType,
    this.elementId,
    this.elementLabel,
  });

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'relativeX': relativeX,
    'relativeY': relativeY,
    'screenName': screenName,
    'screenWidth': screenWidth,
    'screenHeight': screenHeight,
    'timestamp': timestamp.toIso8601String(),
    if (direction != null) 'direction': direction,
    if (velocity != null) 'velocity': velocity,
    if (duration != null) 'duration': duration,
    if (force != null) 'force': force,
    if (elementType != null) 'elementType': elementType,
    if (elementId != null) 'elementId': elementId,
    if (elementLabel != null) 'elementLabel': elementLabel,
  };
}

enum TouchTypeEnum {
  tap,
  longPress,
  swipe,
  pinch,
  scroll;

  String get value => name;
}

class ScrollDataModel {
  final String screenName;
  final int scrollDepth;
  final int maxScrollDepth;
  final double contentHeight;
  final double viewportHeight;
  final String direction;
  final DateTime timestamp;

  ScrollDataModel({
    required this.screenName,
    required this.scrollDepth,
    required this.maxScrollDepth,
    required this.contentHeight,
    required this.viewportHeight,
    required this.direction,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'screenName': screenName,
    'scrollDepth': scrollDepth,
    'maxScrollDepth': maxScrollDepth,
    'contentHeight': contentHeight,
    'viewportHeight': viewportHeight,
    'direction': direction,
    'timestamp': timestamp.toIso8601String(),
  };
}

class ScreenViewData {
  final String sessionId;
  final String screenName;
  final String? screenClass;
  final DateTime timestamp;
  final String? previousScreen;
  final int? renderTime;
  final Map<String, dynamic>? properties;

  ScreenViewData({
    required this.sessionId,
    required this.screenName,
    this.screenClass,
    required this.timestamp,
    this.previousScreen,
    this.renderTime,
    this.properties,
  });

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'screenName': screenName,
    'timestamp': timestamp.toIso8601String(),
    if (screenClass != null) 'screenClass': screenClass,
    if (previousScreen != null) 'previousScreen': previousScreen,
    if (renderTime != null) 'renderTime': renderTime,
    if (properties != null) 'properties': properties,
  };
}
