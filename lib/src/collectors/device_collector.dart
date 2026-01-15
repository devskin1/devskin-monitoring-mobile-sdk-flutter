part of '../../devskin_mobile_sdk.dart';

/// Enhanced Device Collector for Flutter
class DeviceCollector {
  static final DeviceCollector _instance = DeviceCollector._internal();
  static DeviceCollector get instance => _instance;

  DeviceCollector._internal();

  DeviceInfoModel? _cachedInfo;

  /// Collect comprehensive device information
  Future<DeviceInfoModel> collect() async {
    if (_cachedInfo != null) return _cachedInfo!;

    final deviceInfoPlugin = DeviceInfoPlugin();
    final connectivityResult = await Connectivity().checkConnectivity();

    String model = 'Unknown';
    String manufacturer = 'Unknown';
    String osName = 'Unknown';
    String osVersion = 'Unknown';
    bool isPhysicalDevice = true;
    String deviceType = 'phone';
    String? deviceId;
    bool isJailbroken = false;
    int? totalMemory;
    int? freeMemory;
    int? totalStorage;
    int? freeStorage;

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfoPlugin.androidInfo;
      model = androidInfo.model;
      manufacturer = androidInfo.manufacturer;
      osName = 'Android';
      osVersion = androidInfo.version.release;
      isPhysicalDevice = androidInfo.isPhysicalDevice;
      deviceId = androidInfo.id;

      // Detect tablet vs phone (rough heuristic)
      deviceType = _detectDeviceType();

      // Check for root (basic detection)
      isJailbroken = await _checkAndroidRoot();
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfoPlugin.iosInfo;
      model = iosInfo.model;
      manufacturer = 'Apple';
      osName = 'iOS';
      osVersion = iosInfo.systemVersion;
      isPhysicalDevice = iosInfo.isPhysicalDevice;
      deviceId = iosInfo.identifierForVendor;

      // Detect device type from model
      deviceType = model.toLowerCase().contains('ipad') ? 'tablet' : 'phone';

      // Check for jailbreak (basic detection)
      isJailbroken = await _checkIOSJailbreak();
    }

    String networkType = 'unknown';
    if (connectivityResult == ConnectivityResult.wifi) {
      networkType = 'wifi';
    } else if (connectivityResult == ConnectivityResult.mobile) {
      networkType = 'cellular';
    } else if (connectivityResult == ConnectivityResult.ethernet) {
      networkType = 'ethernet';
    } else if (connectivityResult == ConnectivityResult.none) {
      networkType = 'none';
    }

    final window = WidgetsBinding.instance.platformDispatcher.views.first;
    final screenSize = window.physicalSize;
    final pixelRatio = window.devicePixelRatio;

    _cachedInfo = DeviceInfoModel(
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
      deviceType: deviceType,
      deviceId: deviceId,
      isJailbroken: isJailbroken,
      totalMemory: totalMemory,
      freeMemory: freeMemory,
      totalStorage: totalStorage,
      freeStorage: freeStorage,
    );

    return _cachedInfo!;
  }

  /// Detect device type (phone vs tablet)
  String _detectDeviceType() {
    final window = WidgetsBinding.instance.platformDispatcher.views.first;
    final size = window.physicalSize;
    final pixelRatio = window.devicePixelRatio;

    // Calculate screen diagonal in inches
    final widthInches = (size.width / pixelRatio) / 160; // 160 dpi base
    final heightInches = (size.height / pixelRatio) / 160;
    final diagonalInches =
        (widthInches * widthInches + heightInches * heightInches);

    // Tablets typically have diagonal > 7 inches
    // This is a rough estimate since actual diagonal needs sqrt
    return diagonalInches > 49 ? 'tablet' : 'phone'; // 7^2 = 49
  }

  /// Check for Android root (basic detection)
  Future<bool> _checkAndroidRoot() async {
    if (!Platform.isAndroid) return false;

    try {
      // Check for common root indicators
      final paths = [
        '/system/app/Superuser.apk',
        '/sbin/su',
        '/system/bin/su',
        '/system/xbin/su',
        '/data/local/xbin/su',
        '/data/local/bin/su',
        '/system/sd/xbin/su',
        '/system/bin/failsafe/su',
        '/data/local/su',
        '/su/bin/su',
      ];

      for (final path in paths) {
        if (await File(path).exists()) {
          return true;
        }
      }

      // Check for Magisk
      final magiskPaths = [
        '/sbin/.magisk',
        '/data/adb/magisk',
      ];

      for (final path in magiskPaths) {
        if (await Directory(path).exists()) {
          return true;
        }
      }
    } catch (e) {
      // Ignore errors, assume not rooted
    }

    return false;
  }

  /// Check for iOS jailbreak (basic detection)
  Future<bool> _checkIOSJailbreak() async {
    if (!Platform.isIOS) return false;

    try {
      // Check for common jailbreak files
      final paths = [
        '/Applications/Cydia.app',
        '/Applications/blackra1n.app',
        '/Applications/FakeCarrier.app',
        '/Applications/Icy.app',
        '/Applications/IntelliScreen.app',
        '/Applications/MxTube.app',
        '/Applications/RockApp.app',
        '/Applications/SBSettings.app',
        '/Applications/WinterBoard.app',
        '/Library/MobileSubstrate/MobileSubstrate.dylib',
        '/Library/MobileSubstrate/DynamicLibraries/Veency.plist',
        '/private/var/lib/apt',
        '/private/var/lib/cydia',
        '/private/var/stash',
        '/usr/sbin/sshd',
        '/usr/bin/sshd',
        '/usr/libexec/sftp-server',
        '/etc/apt',
        '/bin/bash',
        '/Library/MobileSubstrate',
      ];

      for (final path in paths) {
        if (await File(path).exists() || await Directory(path).exists()) {
          return true;
        }
      }
    } catch (e) {
      // Ignore errors, assume not jailbroken
    }

    return false;
  }

  /// Clear cached device info
  void clearCache() {
    _cachedInfo = null;
  }
}

/// Enhanced device info model
class DeviceInfoModel {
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
  final String networkType;
  final String deviceType;
  final String? deviceId;
  final bool isJailbroken;
  final int? totalMemory;
  final int? freeMemory;
  final int? totalStorage;
  final int? freeStorage;

  DeviceInfoModel({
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
    required this.networkType,
    required this.deviceType,
    this.deviceId,
    this.isJailbroken = false,
    this.totalMemory,
    this.freeMemory,
    this.totalStorage,
    this.freeStorage,
  });

  Map<String, dynamic> toJson() => {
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
    'network_type': networkType,
    'device_type': deviceType,
    if (deviceId != null) 'device_id': deviceId,
    'is_jailbroken': isJailbroken,
    if (totalMemory != null) 'total_memory': totalMemory,
    if (freeMemory != null) 'free_memory': freeMemory,
    if (totalStorage != null) 'total_storage': totalStorage,
    if (freeStorage != null) 'free_storage': freeStorage,
  };
}
