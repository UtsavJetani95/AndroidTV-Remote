import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'android_tv_remote_method_channel.dart';

abstract class AndroidTvRemotePlatform extends PlatformInterface {
  /// Constructs a AndroidTvRemotePlatform.
  AndroidTvRemotePlatform() : super(token: _token);

  static final Object _token = Object();

  static AndroidTvRemotePlatform _instance = MethodChannelAndroidTvRemote();

  /// The default instance of [AndroidTvRemotePlatform] to use.
  ///
  /// Defaults to [MethodChannelAndroidTvRemote].
  static AndroidTvRemotePlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [AndroidTvRemotePlatform] when
  /// they register themselves.
  static set instance(AndroidTvRemotePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }
}
