import 'package:flutter_test/flutter_test.dart';
import 'package:android_tv_remote/android_tv_remote.dart';
import 'package:android_tv_remote/android_tv_remote_platform_interface.dart';
import 'package:android_tv_remote/android_tv_remote_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockAndroidTvRemotePlatform
    with MockPlatformInterfaceMixin
    implements AndroidTvRemotePlatform {

  @override
  Future<String?> getPlatformVersion() => Future.value('42');
}

void main() {
  final AndroidTvRemotePlatform initialPlatform = AndroidTvRemotePlatform.instance;

  test('$MethodChannelAndroidTvRemote is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelAndroidTvRemote>());
  });

  test('getPlatformVersion', () async {
    AndroidTvRemote androidTvRemotePlugin = AndroidTvRemote();
    MockAndroidTvRemotePlatform fakePlatform = MockAndroidTvRemotePlatform();
    AndroidTvRemotePlatform.instance = fakePlatform;

    expect(await androidTvRemotePlugin.getPlatformVersion(), '42');
  });
}
