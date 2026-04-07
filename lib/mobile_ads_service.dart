import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';

abstract final class MobileAdsService {
  static Future<void>? _initializeFuture;

  static Future<void> ensureInitialized() {
    if (!AdConfig.supportsMobileAds) {
      return Future<void>.value();
    }

    return _initializeFuture ??= MobileAds.instance.initialize().then(
      (_) => Future<void>.value(),
    );
  }
}
