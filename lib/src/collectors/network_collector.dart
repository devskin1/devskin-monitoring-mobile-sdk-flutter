part of '../../devskin_mobile_sdk.dart';

/// Network Collector for Flutter
class NetworkCollector {
  static final NetworkCollector _instance = NetworkCollector._internal();
  static NetworkCollector get instance => _instance;

  NetworkCollector._internal();

  bool _isEnabled = false;
  List<String> _ignoredUrls = [];

  /// Configure network collector
  void configure({
    List<String> ignoredUrls = const [],
  }) {
    _ignoredUrls = ignoredUrls;
  }

  /// Enable network collection
  void enable() {
    _isEnabled = true;
  }

  /// Disable network collection
  void disable() {
    _isEnabled = false;
  }

  /// Check if URL should be tracked
  bool shouldTrack(String url) {
    if (!_isEnabled) return false;

    // Check if URL should be ignored
    for (final pattern in _ignoredUrls) {
      if (url.contains(pattern)) {
        return false;
      }
    }

    // Ignore DevSkin API calls
    if (url.contains('devskin.com') || url.contains('/v1/rum/') || url.contains('/v1/sdk/') || url.contains('/v1/errors/')) {
      return false;
    }

    return true;
  }

  /// Track a network request
  void trackRequest({
    required String url,
    required String method,
    int? statusCode,
    required int duration,
    int? requestSize,
    int? responseSize,
    String? error,
  }) {
    if (!shouldTrack(url)) return;

    DevSkin.instance.trackNetworkRequest(
      url: url,
      method: method,
      statusCode: statusCode,
      duration: duration,
      requestSize: requestSize,
      responseSize: responseSize,
      error: error,
    );
  }
}

/// HTTP Client wrapper for automatic tracking
class DevSkinHttpClient extends http.BaseClient {
  final http.Client _inner;

  DevSkinHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url.toString();
    final method = request.method;
    final stopwatch = Stopwatch()..start();

    int? requestSize;
    if (request is http.Request) {
      requestSize = request.bodyBytes.length;
    }

    try {
      final response = await _inner.send(request);
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url,
        method: method,
        statusCode: response.statusCode,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: requestSize,
        responseSize: response.contentLength,
      );

      return response;
    } catch (e) {
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url,
        method: method,
        statusCode: null,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: requestSize,
        responseSize: null,
        error: e.toString(),
      );

      rethrow;
    }
  }

  @override
  void close() {
    _inner.close();
  }
}

/// Dio interceptor for automatic tracking
class DevSkinDioInterceptor {
  /// Create interceptor data for Dio
  /// Usage with Dio:
  /// ```dart
  /// final dio = Dio();
  /// dio.interceptors.add(InterceptorsWrapper(
  ///   onRequest: DevSkinDioInterceptor.onRequest,
  ///   onResponse: DevSkinDioInterceptor.onResponse,
  ///   onError: DevSkinDioInterceptor.onError,
  /// ));
  /// ```

  static final Map<String, _RequestData> _requestData = {};

  static void onRequest(dynamic options, dynamic handler) {
    final requestId = options.hashCode.toString();
    _requestData[requestId] = _RequestData(
      startTime: DateTime.now(),
      requestSize: _getRequestSize(options),
    );
    handler.next(options);
  }

  static void onResponse(dynamic response, dynamic handler) {
    final requestId = response.requestOptions.hashCode.toString();
    final data = _requestData.remove(requestId);

    if (data != null) {
      final duration = DateTime.now().difference(data.startTime).inMilliseconds;

      NetworkCollector.instance.trackRequest(
        url: response.requestOptions.uri.toString(),
        method: response.requestOptions.method,
        statusCode: response.statusCode,
        duration: duration,
        requestSize: data.requestSize,
        responseSize: _getResponseSize(response),
      );
    }

    handler.next(response);
  }

  static void onError(dynamic error, dynamic handler) {
    final requestId = error.requestOptions.hashCode.toString();
    final data = _requestData.remove(requestId);

    if (data != null) {
      final duration = DateTime.now().difference(data.startTime).inMilliseconds;

      NetworkCollector.instance.trackRequest(
        url: error.requestOptions.uri.toString(),
        method: error.requestOptions.method,
        statusCode: error.response?.statusCode,
        duration: duration,
        requestSize: data.requestSize,
        responseSize: null,
        error: error.message,
      );
    }

    handler.next(error);
  }

  static int? _getRequestSize(dynamic options) {
    try {
      final data = options.data;
      if (data is String) return data.length;
      if (data is List<int>) return data.length;
      if (data != null) return jsonEncode(data).length;
    } catch (_) {}
    return null;
  }

  static int? _getResponseSize(dynamic response) {
    try {
      final data = response.data;
      if (data is String) return data.length;
      if (data is List<int>) return data.length;
      if (data != null) return jsonEncode(data).length;
    } catch (_) {}
    return null;
  }
}

class _RequestData {
  final DateTime startTime;
  final int? requestSize;

  _RequestData({
    required this.startTime,
    this.requestSize,
  });
}

/// Extension for easier tracking with http package
extension TrackedHttpExtension on http.Client {
  /// Make a tracked GET request
  Future<http.Response> trackedGet(
    Uri url, {
    Map<String, String>? headers,
  }) async {
    final stopwatch = Stopwatch()..start();

    try {
      final response = await get(url, headers: headers);
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'GET',
        statusCode: response.statusCode,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: null,
        responseSize: response.bodyBytes.length,
      );

      return response;
    } catch (e) {
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'GET',
        statusCode: null,
        duration: stopwatch.elapsedMilliseconds,
        error: e.toString(),
      );

      rethrow;
    }
  }

  /// Make a tracked POST request
  Future<http.Response> trackedPost(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) async {
    final stopwatch = Stopwatch()..start();
    final requestSize = body != null ? utf8.encode(body.toString()).length : null;

    try {
      final response = await post(
        url,
        headers: headers,
        body: body,
        encoding: encoding,
      );
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'POST',
        statusCode: response.statusCode,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: requestSize,
        responseSize: response.bodyBytes.length,
      );

      return response;
    } catch (e) {
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'POST',
        statusCode: null,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: requestSize,
        error: e.toString(),
      );

      rethrow;
    }
  }

  /// Make a tracked PUT request
  Future<http.Response> trackedPut(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) async {
    final stopwatch = Stopwatch()..start();
    final requestSize = body != null ? utf8.encode(body.toString()).length : null;

    try {
      final response = await put(
        url,
        headers: headers,
        body: body,
        encoding: encoding,
      );
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'PUT',
        statusCode: response.statusCode,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: requestSize,
        responseSize: response.bodyBytes.length,
      );

      return response;
    } catch (e) {
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'PUT',
        statusCode: null,
        duration: stopwatch.elapsedMilliseconds,
        requestSize: requestSize,
        error: e.toString(),
      );

      rethrow;
    }
  }

  /// Make a tracked DELETE request
  Future<http.Response> trackedDelete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  }) async {
    final stopwatch = Stopwatch()..start();

    try {
      final response = await delete(
        url,
        headers: headers,
        body: body,
        encoding: encoding,
      );
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'DELETE',
        statusCode: response.statusCode,
        duration: stopwatch.elapsedMilliseconds,
        responseSize: response.bodyBytes.length,
      );

      return response;
    } catch (e) {
      stopwatch.stop();

      NetworkCollector.instance.trackRequest(
        url: url.toString(),
        method: 'DELETE',
        statusCode: null,
        duration: stopwatch.elapsedMilliseconds,
        error: e.toString(),
      );

      rethrow;
    }
  }
}
