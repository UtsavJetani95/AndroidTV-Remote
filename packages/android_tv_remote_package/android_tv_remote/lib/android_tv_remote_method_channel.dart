import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'android_tv_remote_platform_interface.dart';

/// An implementation of [AndroidTvRemotePlatform] that uses method channels.
class MethodChannelAndroidTvRemote extends AndroidTvRemotePlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('android_tv_remote');

  @override
  Future<String?> getPlatformVersion() async {
    final version = await methodChannel.invokeMethod<String>('getPlatformVersion');
    return version;
  }
}
