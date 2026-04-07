import 'dart:io';

import 'package:flutter/foundation.dart';

abstract final class AdConfig {
  // Use Google's test IDs until the production AdMob IDs are supplied.
  static bool get supportsMobileAds =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static bool get supportsAppOpenAds => supportsMobileAds && Platform.isAndroid;

  static bool get supportsBannerAds => supportsMobileAds;

  static bool get supportsNativeAds => supportsMobileAds;

  static bool get supportsInterstitialAds => supportsMobileAds;

  static String? get defaultAppOpenAdUnitId {
    if (!supportsAppOpenAds) {
      return null;
    }
    return Platform.isAndroid
        ? 'ca-app-pub-3940256099942544/9257395921'
        : 'ca-app-pub-3940256099942544/5575463023';
  }

  static String? get defaultBannerAdUnitId {
    if (!supportsBannerAds) {
      return null;
    }
    return Platform.isAndroid
        ? 'ca-app-pub-3940256099942544/6300978111'
        : 'ca-app-pub-3940256099942544/2934735716';
  }

  static String? get defaultInterstitialAdUnitId {
    if (!supportsInterstitialAds) {
      return null;
    }
    return Platform.isAndroid
        ? 'ca-app-pub-3940256099942544/1033173712'
        : 'ca-app-pub-3940256099942544/4411468910';
  }

  static String? get defaultNativeAdUnitId {
    if (!supportsNativeAds) {
      return null;
    }
    return Platform.isAndroid
        ? 'ca-app-pub-3940256099942544/2247696110'
        : 'ca-app-pub-3940256099942544/3986624511';
  }
}
