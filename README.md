# DevSkin Mobile SDK for Flutter

A comprehensive mobile analytics SDK for Flutter applications. Track sessions, events, performance, network requests, user interactions, and more.

## Features

- **Session Tracking**: Automatic session management with user identification
- **Event Tracking**: Track custom events with properties
- **Performance Monitoring**: Monitor app performance, screen render times, and network latency
- **Network Monitoring**: Automatic tracking of HTTP requests
- **Touch Heatmaps**: Track user interactions for heatmap visualization
- **Scroll Tracking**: Monitor scroll behavior and depth
- **Crash Reporting**: Automatic error capture with breadcrumbs
- **Session Recording**: Record user sessions for replay

## Installation

Add to your `pubspec.yaml`:

```yaml
dependencies:
  devskin_mobile_sdk: ^1.0.0
```

Then run:

```bash
flutter pub get
```

## Quick Start

```dart
import 'package:devskin_mobile_sdk/devskin_mobile_sdk.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize the SDK
  await DevSkin.instance.initialize(DevSkinConfig(
    apiKey: 'your-api-key',
    appId: 'your-app-id',
    apiUrl: 'https://api-monitoring.devskin.com',
  ));

  runApp(MyApp());
}
```

## Usage

### Track Custom Events

```dart
DevSkin.instance.track('button_clicked', properties: {
  'button_id': 'submit_form',
  'screen': 'checkout',
});
```

### Track Screen Views

```dart
DevSkin.instance.screen('HomeScreen', properties: {
  'tab': 'featured',
});
```

### Identify Users

```dart
DevSkin.instance.identify(DevSkinUser(
  id: 'user-123',
  email: 'user@example.com',
  name: 'John Doe',
  traits: {
    'plan': 'premium',
  },
));
```

### Track Errors

```dart
try {
  // Your code
} catch (e, stackTrace) {
  DevSkin.instance.trackError(e, stackTrace: stackTrace, context: {
    'action': 'submit_form',
  });
}
```

### Network Tracking with HTTP Client

```dart
final client = DevSkinHttpClient();
final response = await client.get(Uri.parse('https://api.example.com/data'));
```

### Network Tracking with Dio

```dart
final dio = Dio();
dio.interceptors.add(InterceptorsWrapper(
  onRequest: DevSkinDioInterceptor.onRequest,
  onResponse: DevSkinDioInterceptor.onResponse,
  onError: DevSkinDioInterceptor.onError,
));
```

## Configuration Options

```dart
DevSkinConfig(
  apiKey: 'your-api-key',
  appId: 'your-app-id',
  apiUrl: 'https://api-monitoring.devskin.com',
  debug: false, // Enable debug logging
  performance: PerformanceConfig(
    enabled: true,
    trackNetworkRequests: true,
  ),
  network: NetworkConfig(
    enabled: true,
    ignoredUrls: ['/health', '/ping'],
  ),
  heatmap: HeatmapConfig(
    trackTouches: true,
    trackScrolls: true,
    trackGestures: true,
  ),
)
```

## License

MIT License - see LICENSE file for details.
