
import 'android_tv_remote_platform_interface.dart';

class AndroidTvRemote {
  Future<String?> getPlatformVersion() {
    return AndroidTvRemotePlatform.instance.getPlatformVersion();
  }
}
