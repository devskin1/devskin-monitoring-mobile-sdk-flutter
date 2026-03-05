part of '../devskin_mobile_sdk.dart';

/// Event types
enum EventType {
  track,
  screen,
  crash,
  error,
  performance,
  network,
  touch,
  gesture,
  session,
}

extension EventTypeExtension on EventType {
  String get value {
    switch (this) {
      case EventType.track:
        return 'track';
      case EventType.screen:
        return 'screen';
      case EventType.crash:
        return 'crash';
      case EventType.error:
        return 'error';
      case EventType.performance:
        return 'performance';
      case EventType.network:
        return 'network';
      case EventType.touch:
        return 'touch';
      case EventType.gesture:
        return 'gesture';
      case EventType.session:
        return 'session';
    }
  }
}

/// Event model
class DevSkinEvent {
  final String id;
  final EventType type;
  final String name;
  final DateTime timestamp;
  final String sessionId;
  final Map<String, dynamic>? properties;
  final EventContext context;
  String? applicationId;

  DevSkinEvent({
    required this.id,
    required this.type,
    required this.name,
    required this.timestamp,
    required this.sessionId,
    this.properties,
    required this.context,
    this.applicationId,
  });

  Map<String, dynamic> toJson() {
    return {
      'applicationId': applicationId,
      'eventName': name,
      'eventType': type.value,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'sessionId': sessionId,
      if (properties != null) 'properties': properties,
      if (context.screen != null) 'pageUrl': 'mobile://${context.screen!.name}',
      if (context.screen != null) 'pageTitle': context.screen!.name,
    };
  }
}

/// Event context
class EventContext {
  final DeviceInfo device;
  final AppInfo app;
  final ScreenInfo? screen;
  final LocationInfo? location;

  EventContext({
    required this.device,
    required this.app,
    this.screen,
    this.location,
  });

  Map<String, dynamic> toJson() {
    return {
      'device': device.toJson(),
      'app': app.toJson(),
      if (screen != null) 'screen': screen!.toJson(),
      if (location != null) 'location': location!.toJson(),
    };
  }
}

/// Device information
class DeviceInfo {
  final String model;
  final String manufacturer;
  final String osName;
  final String osVersion;
  final int screenWidth;
  final int screenHeight;
  final double screenDensity;
  final String locale;
  final String timezone;
  final bool isEmulator;
  final double? batteryLevel;
  final bool? isCharging;
  final String? networkType;
  final String? carrier;

  DeviceInfo({
    required this.model,
    required this.manufacturer,
    required this.osName,
    required this.osVersion,
    required this.screenWidth,
    required this.screenHeight,
    required this.screenDensity,
    required this.locale,
    required this.timezone,
    required this.isEmulator,
    this.batteryLevel,
    this.isCharging,
    this.networkType,
    this.carrier,
  });

  Map<String, dynamic> toJson() {
    return {
      'model': model,
      'manufacturer': manufacturer,
      'os_name': osName,
      'os_version': osVersion,
      'screen_width': screenWidth,
      'screen_height': screenHeight,
      'screen_density': screenDensity,
      'locale': locale,
      'timezone': timezone,
      'is_emulator': isEmulator,
      if (batteryLevel != null) 'battery_level': batteryLevel,
      if (isCharging != null) 'is_charging': isCharging,
      if (networkType != null) 'network_type': networkType,
      if (carrier != null) 'carrier': carrier,
    };
  }
}

/// App information
class AppInfo {
  final String name;
  final String version;
  final String build;
  final String packageName;

  AppInfo({
    required this.name,
    required this.version,
    required this.build,
    required this.packageName,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'version': version,
      'build': build,
      'package_name': packageName,
    };
  }
}

/// Screen information
class ScreenInfo {
  final String name;
  final String? className;

  ScreenInfo({
    required this.name,
    this.className,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      if (className != null) 'class_name': className,
    };
  }
}

/// Location information
class LocationInfo {
  final String? country;
  final String? region;
  final String? city;
  final double? latitude;
  final double? longitude;

  LocationInfo({
    this.country,
    this.region,
    this.city,
    this.latitude,
    this.longitude,
  });

  Map<String, dynamic> toJson() {
    return {
      if (country != null) 'country': country,
      if (region != null) 'region': region,
      if (city != null) 'city': city,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
    };
  }
}

/// User model
class DevSkinUser {
  final String id;
  String? email;
  String? name;
  Map<String, dynamic>? traits;

  DevSkinUser({
    required this.id,
    this.email,
    this.name,
    this.traits,
  });
}
