part of '../../devskin_mobile_sdk.dart';

/// Session Recorder for Flutter
/// Captures DOM-like snapshots of the widget tree for session replay
class SessionRecorder {
  static final SessionRecorder _instance = SessionRecorder._internal();
  static SessionRecorder get instance => _instance;

  SessionRecorder._internal();

  bool _isRecording = false;
  double _sampleRate = 1.0;
  bool _maskAllTextInputs = true;
  final Set<int> _maskedWidgets = {};
  Timer? _captureTimer;
  String _sessionId = '';
  int _frameIndex = 0;
  BuildContext? _rootContext;

  static const int _captureIntervalMs = 100; // 10 FPS

  // MARK: - Configuration

  /// Configure session recording
  void configure({
    double sampleRate = 1.0,
    bool maskAllTextInputs = true,
  }) {
    _sampleRate = sampleRate;
    _maskAllTextInputs = maskAllTextInputs;
  }

  /// Set the session ID
  void setSessionId(String sessionId) {
    _sessionId = sessionId;
  }

  /// Set the root context for capturing
  void setRootContext(BuildContext context) {
    _rootContext = context;
  }

  // MARK: - Start/Stop Recording

  /// Start recording
  void startRecording() {
    if (_isRecording) return;

    // Apply sampling
    if (_sampleRate < 1.0 && _sampleRate < (DateTime.now().millisecondsSinceEpoch % 100) / 100) {
      return;
    }

    _isRecording = true;
    _frameIndex = 0;

    _captureTimer = Timer.periodic(
      const Duration(milliseconds: _captureIntervalMs),
      (_) => _captureFrame(),
    );
  }

  /// Stop recording
  void stopRecording() {
    if (!_isRecording) return;

    _isRecording = false;
    _captureTimer?.cancel();
    _captureTimer = null;
  }

  // MARK: - Mask Widgets

  /// Mark a widget as masked (sensitive data)
  void maskWidget(Key key) {
    _maskedWidgets.add(key.hashCode);
  }

  /// Unmask a widget
  void unmaskWidget(Key key) {
    _maskedWidgets.remove(key.hashCode);
  }

  // MARK: - Private Methods

  void _captureFrame() {
    if (!_isRecording || _rootContext == null) return;

    try {
      final snapshot = _createSnapshot(_rootContext!);
      _sendSnapshot(snapshot);
      _frameIndex++;
    } catch (e) {
      debugPrint('SessionRecorder: Error capturing frame: $e');
    }
  }

  SnapshotNodeModel _createSnapshot(BuildContext context) {
    final renderObject = context.findRenderObject();
    final box = renderObject is RenderBox ? renderObject : null;

    final size = box?.size ?? Size.zero;
    final position = box?.localToGlobal(Offset.zero) ?? Offset.zero;

    final widget = context.widget;
    final type = _getNodeType(widget);
    final shouldMask = _shouldMaskWidget(widget, context);

    final node = SnapshotNodeModel(
      type: type,
      frame: FrameDataModel(
        x: position.dx,
        y: position.dy,
        width: size.width,
        height: size.height,
      ),
      attributes: _getAttributes(widget, shouldMask),
      children: [],
      text: shouldMask ? '[MASKED]' : _getWidgetText(widget),
    );

    // Recursively capture children
    context.visitChildElements((element) {
      node.children.add(_createSnapshot(element));
    });

    return node;
  }

  String _getNodeType(Widget widget) {
    if (widget is Text) return 'text';
    if (widget is ElevatedButton || widget is TextButton || widget is OutlinedButton) return 'button';
    if (widget is TextField || widget is TextFormField) return 'text_field';
    if (widget is Image) return 'image';
    if (widget is ListView) return 'list';
    if (widget is SingleChildScrollView || widget is CustomScrollView) return 'scroll';
    if (widget is Row) return 'row';
    if (widget is Column) return 'column';
    if (widget is Stack) return 'stack';
    if (widget is Container) return 'container';
    if (widget is Switch) return 'switch';
    if (widget is Slider) return 'slider';
    if (widget is CircularProgressIndicator || widget is LinearProgressIndicator) return 'progress';
    if (widget is Checkbox) return 'checkbox';
    if (widget is Radio) return 'radio';
    if (widget is DropdownButton) return 'dropdown';
    if (widget is Card) return 'card';
    if (widget is AppBar) return 'app_bar';
    if (widget is BottomNavigationBar) return 'bottom_nav';
    if (widget is Scaffold) return 'scaffold';
    return 'view';
  }

  bool _shouldMaskWidget(Widget widget, BuildContext context) {
    // Check if explicitly masked
    if (widget.key != null && _maskedWidgets.contains(widget.key.hashCode)) {
      return true;
    }

    // Auto-mask text inputs if enabled
    if (_maskAllTextInputs) {
      if (widget is TextField || widget is TextFormField) {
        return true;
      }
    }

    return false;
  }

  String? _getWidgetText(Widget widget) {
    if (widget is Text) {
      return widget.data ?? widget.textSpan?.toPlainText();
    }
    return null;
  }

  Map<String, dynamic> _getAttributes(Widget widget, bool isMasked) {
    final attrs = <String, dynamic>{
      'masked': isMasked,
    };

    if (widget.key != null) {
      attrs['key'] = widget.key.toString();
    }

    // Type-specific attributes
    if (widget is Text) {
      final style = widget.style;
      if (style != null) {
        if (style.fontSize != null) attrs['fontSize'] = style.fontSize;
        if (style.color != null) attrs['textColor'] = style.color!.toARGB32().toRadixString(16);
      }
    } else if (widget is Container) {
      final decoration = widget.decoration;
      if (decoration is BoxDecoration) {
        if (decoration.color != null) {
          attrs['backgroundColor'] = decoration.color!.toARGB32().toRadixString(16);
        }
      }
    } else if (widget is Opacity) {
      attrs['alpha'] = widget.opacity;
    } else if (widget is Switch) {
      // Can't access value directly without controller
    } else if (widget is Slider) {
      // Can't access value directly without controller
    }

    return attrs;
  }

  void _sendSnapshot(SnapshotNodeModel snapshot) {
    final data = {
      'sessionId': _sessionId,
      'frameIndex': _frameIndex,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'snapshot': snapshot.toJson(),
    };

    MobileTransport.instance.sendSessionRecordingFrame(data);
  }
}

/// Snapshot node model
class SnapshotNodeModel {
  final String type;
  final FrameDataModel frame;
  final Map<String, dynamic> attributes;
  final List<SnapshotNodeModel> children;
  final String? text;

  SnapshotNodeModel({
    required this.type,
    required this.frame,
    required this.attributes,
    required this.children,
    this.text,
  });

  Map<String, dynamic> toJson() => {
    'type': type,
    'frame': frame.toJson(),
    'attributes': attributes,
    'children': children.map((c) => c.toJson()).toList(),
    if (text != null) 'text': text,
  };
}

/// Frame data model
class FrameDataModel {
  final double x;
  final double y;
  final double width;
  final double height;

  FrameDataModel({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };
}

/// Widget wrapper for session recording
class RecordedWidget extends StatefulWidget {
  final Widget child;

  const RecordedWidget({
    super.key,
    required this.child,
  });

  @override
  State<RecordedWidget> createState() => _RecordedWidgetState();
}

class _RecordedWidgetState extends State<RecordedWidget> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      SessionRecorder.instance.setRootContext(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

/// Extension for masking widgets
extension WidgetMaskingExtension on Widget {
  /// Mark this widget as masked for session recording
  Widget masked() {
    if (key != null) {
      SessionRecorder.instance.maskWidget(key!);
    }
    return this;
  }
}

/// Sensitive field detector for Flutter
class SensitiveFieldDetector {
  static final List<String> _sensitivePatterns = [
    'password', 'senha', 'pwd', 'pass',
    'credit', 'card', 'cartao', 'cvv', 'cvc',
    'ssn', 'cpf', 'rg', 'social',
    'secret', 'token', 'key',
    'pin', 'otp', 'code',
  ];

  /// Check if a field should be considered sensitive
  static bool isSensitive(String? identifier) {
    if (identifier == null) return false;

    final lowerIdentifier = identifier.toLowerCase();
    for (final pattern in _sensitivePatterns) {
      if (lowerIdentifier.contains(pattern)) {
        return true;
      }
    }
    return false;
  }
}

/// Auto-masking TextField wrapper
class MaskedTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String? hintText;
  final bool obscureText;
  final InputDecoration? decoration;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const MaskedTextField({
    super.key,
    this.controller,
    this.hintText,
    this.obscureText = false,
    this.decoration,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    // Auto-mask this field for session recording
    if (key != null) {
      SessionRecorder.instance.maskWidget(key!);
    }

    return TextField(
      controller: controller,
      obscureText: obscureText,
      decoration: decoration ?? InputDecoration(hintText: hintText),
      keyboardType: keyboardType,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    );
  }
}
