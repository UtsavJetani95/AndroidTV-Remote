import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ad_status_service.dart';
import 'mobile_ads_service.dart';

class InterstitialAdController {
  InterstitialAdController._();

  static final InterstitialAdController instance = InterstitialAdController._();
  static const Duration _maxCacheDuration = Duration(hours: 4);
  static const Duration _retryDelay = Duration(minutes: 2);
  static const Duration _startupGracePeriod = Duration(seconds: 45);
  static const int _maxShowsPerSession = 1;

  final DateTime _sessionStartedAt = DateTime.now();

  InterstitialAd? _interstitialAd;
  DateTime? _loadedAt;
  Timer? _retryTimer;
  bool _isLoadingAd = false;
  bool _isShowingAd = false;
  int _showsThisSession = 0;
  String? _loadedAdUnitId;

  Future<void> initialize() async {
    if (!AdConfig.supportsInterstitialAds) {
      return;
    }

    final adsEnabled = await AdStatusService.instance.initialize();
    debugPrint('InterstitialAdController.initialize: adsEnabled=$adsEnabled');
    if (!adsEnabled) {
      _disableAds();
      return;
    }

    await MobileAdsService.ensureInitialized();
    loadAd();
  }

  Future<void> showOnSecondaryNavigation({
    required VoidCallback onContinue,
  }) async {
    if (!AdConfig.supportsInterstitialAds || _isShowingAd) {
      onContinue();
      return;
    }

    final adsEnabled = await AdStatusService.instance.refresh();
    debugPrint(
      'InterstitialAdController.showOnSecondaryNavigation: '
      'adsEnabled=$adsEnabled, showsThisSession=$_showsThisSession',
    );
    if (!adsEnabled) {
      _disableAds();
      onContinue();
      return;
    }

    await MobileAdsService.ensureInitialized();
    _resetIfAdUnitChanged();

    if (!_isEligibleToShow) {
      loadAd();
      onContinue();
      return;
    }

    if (!_isAdFresh) {
      _disposeCachedAd();
      loadAd();
      onContinue();
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      loadAd();
      onContinue();
      return;
    }

    _presentInterstitial(ad, onContinue: onContinue, countSessionShow: true);
  }

  Future<void> showBeforeAction({required VoidCallback onContinue}) async {
    if (!AdConfig.supportsInterstitialAds || _isShowingAd) {
      onContinue();
      return;
    }

    final adsEnabled = await AdStatusService.instance.refresh();
    debugPrint(
      'InterstitialAdController.showBeforeAction: adsEnabled=$adsEnabled',
    );
    if (!adsEnabled) {
      _disableAds();
      onContinue();
      return;
    }

    await MobileAdsService.ensureInitialized();
    _resetIfAdUnitChanged();

    if (!_isAdFresh) {
      _disposeCachedAd();
      loadAd();
      onContinue();
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      loadAd();
      onContinue();
      return;
    }

    _presentInterstitial(ad, onContinue: onContinue);
  }

  void loadAd() {
    final adUnitId = AdStatusService.instance.interstitialAdUnitId;
    if (!AdStatusService.instance.adStatus ||
        adUnitId == null ||
        _isLoadingAd ||
        _interstitialAd != null) {
      return;
    }

    debugPrint('InterstitialAdController: loading ad with unit $adUnitId');
    _retryTimer?.cancel();
    _isLoadingAd = true;
    _loadedAdUnitId = adUnitId;
    InterstitialAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoadingAd = false;
          if (!AdStatusService.instance.adStatus) {
            ad.dispose();
            return;
          }
          debugPrint('InterstitialAdController: ad loaded successfully');
          _loadedAt = DateTime.now();
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (error) {
          _isLoadingAd = false;
          debugPrint('InterstitialAdController: ad failed to load: $error');
          _retryTimer = Timer(_retryDelay, loadAd);
        },
      ),
    );
  }

  void dispose() {
    _retryTimer?.cancel();
    _disposeCachedAd();
  }

  bool get _isEligibleToShow {
    if (_showsThisSession >= _maxShowsPerSession) {
      return false;
    }

    return DateTime.now().difference(_sessionStartedAt) >= _startupGracePeriod;
  }

  bool get _isAdFresh {
    final loadedAt = _loadedAt;
    if (_interstitialAd == null || loadedAt == null) {
      return false;
    }

    return DateTime.now().difference(loadedAt) < _maxCacheDuration;
  }

  void _disableAds() {
    _retryTimer?.cancel();
    _isLoadingAd = false;
    _loadedAdUnitId = null;
    _disposeCachedAd();
  }

  void _disposeCachedAd() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
    _loadedAt = null;
  }

  void _resetIfAdUnitChanged() {
    final currentAdUnitId = AdStatusService.instance.interstitialAdUnitId;
    if (_loadedAdUnitId == null || currentAdUnitId == _loadedAdUnitId) {
      return;
    }

    _isLoadingAd = false;
    _disposeCachedAd();
  }

  void _presentInterstitial(
    InterstitialAd ad, {
    required VoidCallback onContinue,
    bool countSessionShow = false,
  }) {
    var continued = false;

    void continueOnce() {
      if (continued) {
        return;
      }
      continued = true;
      onContinue();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdShowedFullScreenContent: (ad) {
        debugPrint('InterstitialAdController: ad showed');
      },
      onAdDismissedFullScreenContent: (ad) {
        _isShowingAd = false;
        debugPrint('InterstitialAdController: ad dismissed');
        ad.dispose();
        loadAd();
        continueOnce();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        _isShowingAd = false;
        debugPrint('InterstitialAdController: ad failed to show: $error');
        ad.dispose();
        loadAd();
        continueOnce();
      },
    );

    debugPrint('InterstitialAdController: showing interstitial');
    _isShowingAd = true;
    if (countSessionShow) {
      _showsThisSession += 1;
    }
    _interstitialAd = null;
    _loadedAt = null;
    unawaited(ad.show());
  }
}
