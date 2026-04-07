import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/dart_remote_client.dart';

class TVDevice {
  final String name;
  final String hostname;
  final String ipAddress;
  final int pairingPort;
  final int controlPort;
  final String source;

  TVDevice({
    required this.name,
    required this.hostname,
    required this.ipAddress,
    required this.pairingPort,
    this.controlPort = 6466,
    this.source = 'android_tv_remote',
  });

  int get port => pairingPort;

  factory TVDevice.fromMap(Map<dynamic, dynamic> map) => TVDevice(
    name: map['name'] as String,
    hostname: map['hostname'] as String,
    ipAddress: map['ipAddress'] as String,
    pairingPort:
        (map['pairingPort'] as num?)?.toInt() ??
        (map['port'] as num?)?.toInt() ??
        6467,
    controlPort: (map['controlPort'] as num?)?.toInt() ?? 6466,
    source: map['source'] as String? ?? 'android_tv_remote',
  );
}

@immutable
class RemoteVolumeState {
  final int level;
  final int max;
  final bool muted;

  const RemoteVolumeState({
    required this.level,
    required this.max,
    required this.muted,
  });

  double get fraction {
    if (max <= 0) {
      return 0;
    }
    return (level / max).clamp(0, 1).toDouble();
  }

  int get percent => (fraction * 100).round();

  RemoteVolumeState copyWith({
    int? level,
    int? max,
    bool? muted,
  }) {
    return RemoteVolumeState(
      level: level ?? this.level,
      max: max ?? this.max,
      muted: muted ?? this.muted,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RemoteVolumeState &&
        other.level == level &&
        other.max == max &&
        other.muted == muted;
  }

  @override
  int get hashCode => Object.hash(level, max, muted);
}

class AndroidTVRemote {
  // ✅ CORRECTED CHANNEL NAME - MUST MATCH KOTLIN
  static const channel = MethodChannel(
    'com.waysol.android_tv_remote_package/method',
  );
  static const eventChannel = EventChannel(
    'com.waysol.android_tv_remote_package/event',
  );
  static final DartRemoteClient _dartClient = DartRemoteClient();
  static bool _handlerSet = false;
  static void Function(List<TVDevice>)? _onDevices;
  static void Function(String)? _onPin;
  static void Function(String)? _onStatus;
  static Stream<Uint8List>? _audioStream;

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get isSupported => isAndroid || isIOS;

  static void _ensureHandler() {
    if (_handlerSet) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'devicesDiscovered') {
        final list = (call.arguments as List)
            .map((e) => TVDevice.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        _onDevices?.call(list);
      } else if (call.method == 'pinReceived') {
        _onPin?.call(call.arguments as String);
      } else if (call.method == 'pairingStatusChanged') {
        _onStatus?.call(call.arguments as String);
      }
    });
    _handlerSet = true;
  }

  static Future<Map> generateCertificates() async {
    if (isSupported) {
      return _dartClient.generateCertificates();
    }
    return {'success': false, 'error': 'Unsupported platform'};
  }

  static Future<bool> startDiscovery({
    required Function(List<TVDevice>) onDevices,
  }) async {
    if (isAndroid) {
      _ensureHandler();
      _onDevices = onDevices;
      final res = await channel.invokeMethod('startDiscovery');
      return (res as Map)['success'] == true;
    }
    if (isIOS) {
      return _dartClient.startDiscovery(onDevices: onDevices);
    }
    return false;
  }

  static Future<bool> connect({
    required String host,
    required int port,
    int controlPort = 6466,
    required String pkcs12Path,
    String password = '',
  }) async {
    if (isSupported) {
      return _dartClient.connect(
        host: host,
        port: port,
        controlPort: controlPort,
      );
    }
    return false;
  }

  static Future<bool> startPairing({
    required Function(String) onPin,
    required Function(String) onStatus,
  }) async {
    if (isSupported) {
      return _dartClient.startPairing(onPin: onPin, onStatus: onStatus);
    }
    return false;
  }

  static Future<bool> sendPin(String pin) async {
    if (isSupported) {
      return _dartClient.sendPin(pin);
    }
    return false;
  }

  static Future<bool> sendCommand(String command) async {
    if (isSupported) {
      return _dartClient.sendCommand(command);
    }
    return false;
  }

  static Future<bool> launchApp(String appLinkOrPackage) async {
    if (isSupported) {
      return _dartClient.launchApp(appLinkOrPackage);
    }
    return false;
  }

  static Future<bool> openSearch() async {
    if (isSupported) {
      return _dartClient.prepareSearch();
    }
    return false;
  }

  static Future<bool> sendText(String text) async {
    if (isSupported) {
      return _dartClient.sendText(text);
    }
    return false;
  }

  static Future<bool> syncText(String text) async {
    if (isSupported) {
      return _dartClient.syncText(text);
    }
    return false;
  }

  static Future<bool> startVoiceSession() async {
    if (isSupported) {
      return _dartClient.startVoiceSession();
    }
    return false;
  }

  static Future<bool> sendVoiceAudio(Uint8List audioChunk) async {
    if (isSupported) {
      return _dartClient.sendVoiceAudio(audioChunk);
    }
    return false;
  }

  static Future<void> stopVoiceSession() async {
    if (isSupported) {
      await _dartClient.stopVoiceSession();
    }
  }

  static Stream<Uint8List> get audioStream {
    _audioStream ??= eventChannel.receiveBroadcastStream().map((dynamic event) {
      if (event is Uint8List) {
        return event;
      }
      if (event is List<int>) {
        return Uint8List.fromList(event);
      }
      throw StateError('Unexpected audio stream event: $event');
    });
    return _audioStream!;
  }

  static Future<bool> startAudioStream() async {
    if (!isAndroid) {
      return false;
    }
    final res = await channel.invokeMethod('startAudioStream');
    return (res as Map)['success'] == true;
  }

  static Future<bool> stopAudioStream() async {
    if (!isAndroid) {
      return false;
    }
    final res = await channel.invokeMethod('stopAudioStream');
    return (res as Map)['success'] == true;
  }

  static void setOnVolumeChanged(void Function(RemoteVolumeState)? onChanged) {
    _dartClient.setOnVolumeChanged(onChanged);
  }

  static Future<void> disconnect() async {
    _onDevices = null;
    _onPin = null;
    _onStatus = null;
    if (isSupported) {
      await _dartClient.disconnect();
    }
  }
}
