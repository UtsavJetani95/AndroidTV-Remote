import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ad_status_service.dart';
import 'mobile_ads_service.dart';

class AppOpenAdController {
  AppOpenAdController._();

  static final AppOpenAdController instance = AppOpenAdController._();
  static const Duration _maxCacheDuration = Duration(hours: 4);
  static const Duration _retryDelay = Duration(minutes: 1);

  AppOpenAd? _appOpenAd;
  DateTime? _loadedAt;
  Timer? _retryTimer;
  bool _isLoadingAd = false;
  bool _isShowingAd = false;
  bool _showOnNextLoad = false;
  bool _hasShownThisSession = false;
  bool _startupSequenceComplete = false;
  String? _loadedAdUnitId;

  Future<void> initialize() async {
    if (!AdConfig.supportsAppOpenAds) {
      return;
    }

    final adsEnabled = await AdStatusService.instance.initialize();
    debugPrint('AppOpenAdController.initialize: adsEnabled=$adsEnabled');
    if (!adsEnabled) {
      _disableAds();
      return;
    }

    await _ensureMobileAdsInitialized();
    loadAd();
  }

  Future<void> onStartupCompleted() async {
    _startupSequenceComplete = true;
    await _refreshAndMaybeShowAd();
  }

  Future<void> onAppForegrounded() async {
    if (!AdConfig.supportsAppOpenAds ||
        _isShowingAd ||
        !_startupSequenceComplete ||
        _hasShownThisSession) {
      return;
    }

    final adsEnabled = await AdStatusService.instance.refresh();
    debugPrint(
      'AppOpenAdController.onAppForegrounded: '
      'adsEnabled=$adsEnabled, hasShownThisSession=$_hasShownThisSession',
    );
    if (!adsEnabled) {
      _disableAds();
      return;
    }

    await _ensureMobileAdsInitialized();
    _resetIfAdUnitChanged();
    loadAd();
  }

  bool get _isAdFresh {
    final loadedAt = _loadedAt;
    if (_appOpenAd == null || loadedAt == null) {
      return false;
    }
    return DateTime.now().difference(loadedAt) < _maxCacheDuration;
  }

  void loadAd({bool showOnLoad = false}) {
    final adUnitId = AdStatusService.instance.appOpenAdUnitId;
    _showOnNextLoad = _showOnNextLoad || showOnLoad;
    if (!AdStatusService.instance.adStatus ||
        adUnitId == null ||
        _isLoadingAd ||
        _appOpenAd != null) {
      return;
    }

    debugPrint('AppOpenAdController: loading ad with unit $adUnitId');
    _retryTimer?.cancel();
    _isLoadingAd = true;
    _loadedAdUnitId = adUnitId;
    AppOpenAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoadingAd = false;
          if (!AdStatusService.instance.adStatus) {
            ad.dispose();
            return;
          }
          debugPrint('AppOpenAdController: ad loaded successfully');
          _loadedAt = DateTime.now();
          _appOpenAd = ad;
          if (_showOnNextLoad) {
            showAdIfAvailable();
          }
        },
        onAdFailedToLoad: (error) {
          _isLoadingAd = false;
          _showOnNextLoad = false;
          debugPrint('AppOpenAdController: ad failed to load: $error');
          _retryTimer = Timer(_retryDelay, loadAd);
        },
      ),
    );
  }

  void showAdIfAvailable() {
    if (_isShowingAd || _hasShownThisSession) {
      return;
    }

    if (!AdStatusService.instance.adStatus) {
      _disableAds();
      return;
    }

    if (!_isAdFresh) {
      _disposeCachedAd();
      loadAd(showOnLoad: true);
      return;
    }

    final ad = _appOpenAd;
    if (ad == null) {
      loadAd(showOnLoad: true);
      return;
    }

    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdShowedFullScreenContent: (ad) {
        debugPrint('AppOpenAdController: ad showed');
      },
      onAdDismissedFullScreenContent: (ad) {
        _isShowingAd = false;
        debugPrint('AppOpenAdController: ad dismissed');
        ad.dispose();
        loadAd();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        _isShowingAd = false;
        debugPrint('AppOpenAdController: ad failed to show: $error');
        ad.dispose();
        loadAd();
      },
    );

    debugPrint('AppOpenAdController: showing ad');
    _hasShownThisSession = true;
    _isShowingAd = true;
    _showOnNextLoad = false;
    _appOpenAd = null;
    _loadedAt = null;
    unawaited(ad.show());
  }

  void dispose() {
    _retryTimer?.cancel();
    _disposeCachedAd();
  }

  Future<void> _ensureMobileAdsInitialized() async {
    await MobileAdsService.ensureInitialized();
  }

  void _disableAds() {
    _retryTimer?.cancel();
    _isLoadingAd = false;
    _loadedAdUnitId = null;
    _showOnNextLoad = false;
    _disposeCachedAd();
  }

  void _disposeCachedAd() {
    _appOpenAd?.dispose();
    _appOpenAd = null;
    _loadedAt = null;
  }

  void _resetIfAdUnitChanged() {
    final currentAdUnitId = AdStatusService.instance.appOpenAdUnitId;
    if (_loadedAdUnitId == null || currentAdUnitId == _loadedAdUnitId) {
      return;
    }
    _isLoadingAd = false;
    _disposeCachedAd();
  }

  Future<void> _refreshAndMaybeShowAd() async {
    final adsEnabled = await AdStatusService.instance.refresh();
    debugPrint(
      'AppOpenAdController._refreshAndMaybeShowAd: adsEnabled=$adsEnabled',
    );
    if (!adsEnabled) {
      _disableAds();
      return;
    }

    await _ensureMobileAdsInitialized();
    _resetIfAdUnitChanged();
    showAdIfAvailable();
  }
}
