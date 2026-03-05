part of '../devskin_mobile_sdk.dart';

/// Callback type for beforeSend hook
/// Return the modified data to send, or null to skip sending
typedef BeforeSendCallback = Map<String, dynamic>? Function(Map<String, dynamic> data);

/// Callback type for onError hook
typedef OnErrorCallback = void Function(dynamic error);

/// Main configuration for DevSkin SDK
class DevSkinConfig {
  final String apiKey;
  final String appId;
  final String apiUrl;
  final bool debug;
  final SessionRecordingConfig sessionRecording;
  final PerformanceConfig performance;
  final NetworkConfig network;
  final HeatmapConfig heatmap;
  final PrivacyConfig privacy;
  final BeforeSendCallback? beforeSend;
  final OnErrorCallback? onError;

  const DevSkinConfig({
    required this.apiKey,
    required this.appId,
    this.apiUrl = 'https://api-monitoring.devskin.com',
    this.debug = false,
    this.sessionRecording = const SessionRecordingConfig(),
    this.performance = const PerformanceConfig(),
    this.network = const NetworkConfig(),
    this.heatmap = const HeatmapConfig(),
    this.privacy = const PrivacyConfig(),
    this.beforeSend,
    this.onError,
  });
}

/// Session recording configuration
class SessionRecordingConfig {
  final bool enabled;
  final double sampleRate;
  final bool maskAllTextInputs;

  const SessionRecordingConfig({
    this.enabled = true,
    this.sampleRate = 1.0,
    this.maskAllTextInputs = true,
  });
}

/// Performance monitoring configuration
class PerformanceConfig {
  final bool enabled;
  final bool trackAppLaunch;
  final bool trackScreenRender;
  final bool trackNetworkLatency;
  final bool trackFrameRate;

  const PerformanceConfig({
    this.enabled = true,
    this.trackAppLaunch = true,
    this.trackScreenRender = true,
    this.trackNetworkLatency = true,
    this.trackFrameRate = true,
  });
}

/// Network monitoring configuration
class NetworkConfig {
  final bool enabled;
  final bool captureRequestBody;
  final bool captureResponseBody;
  final List<String> ignoredUrls;

  const NetworkConfig({
    this.enabled = true,
    this.captureRequestBody = false,
    this.captureResponseBody = false,
    this.ignoredUrls = const [],
  });
}

/// Heatmap configuration
class HeatmapConfig {
  final bool enabled;
  final bool trackTouches;
  final bool trackScrolls;
  final bool trackGestures;

  const HeatmapConfig({
    this.enabled = true,
    this.trackTouches = true,
    this.trackScrolls = true,
    this.trackGestures = true,
  });
}

/// Privacy configuration
class PrivacyConfig {
  final bool maskSensitiveData;
  final bool respectDoNotTrack;
  final List<String> maskedFields;

  const PrivacyConfig({
    this.maskSensitiveData = true,
    this.respectDoNotTrack = true,
    this.maskedFields = const ['password', 'credit_card', 'cvv', 'ssn'],
  });
}
