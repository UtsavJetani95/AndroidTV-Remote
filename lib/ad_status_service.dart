import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'ad_config.dart';

class AdStatusService {
  AdStatusService._();

  static final AdStatusService instance = AdStatusService._();
  static const String _adsCollection = 'ads';
  static const String _adStatusKey = 'ad_status';
  static const String _appOpenKey = 'app_open';
  static const String _bannerKey = 'banner_id';
  static const String _interstitialKey = 'interstitial';
  static const String _nativeKey = 'native';

  Future<bool>? _initializeFuture;
  Future<bool>? _refreshFuture;
  bool _adStatus = false;
  String? _appOpenAdUnitId = AdConfig.defaultAppOpenAdUnitId;
  String? _bannerAdUnitId = AdConfig.defaultBannerAdUnitId;
  String? _interstitialAdUnitId = AdConfig.defaultInterstitialAdUnitId;
  String? _nativeAdUnitId = AdConfig.defaultNativeAdUnitId;

  bool get adStatus => _adStatus;
  String? get appOpenAdUnitId => _appOpenAdUnitId;
  String? get bannerAdUnitId => _bannerAdUnitId;
  String? get interstitialAdUnitId => _interstitialAdUnitId;
  String? get nativeAdUnitId => _nativeAdUnitId;

  Future<bool> initialize() {
    if (!AdConfig.supportsMobileAds) {
      return Future<bool>.value(false);
    }
    return _initializeFuture ??= _initializeInternal();
  }

  Future<bool> refresh() async {
    if (!AdConfig.supportsMobileAds) {
      return false;
    }

    await initialize();
    if (_refreshFuture != null) {
      return _refreshFuture!;
    }

    _refreshFuture = _fetchAdSettings();
    try {
      return await _refreshFuture!;
    } finally {
      _refreshFuture = null;
    }
  }

  Future<bool> _initializeInternal() async {
    try {
      await Firebase.initializeApp();
      return _fetchAdSettings();
    } catch (error, stackTrace) {
      debugPrint('AdStatusService initialize failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _resetToDefaults();
      return false;
    }
  }

  Future<bool> _fetchAdSettings() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection(_adsCollection)
          .limit(1)
          .get();

      if (snapshot.docs.isEmpty) {
        _resetToDefaults();
        debugPrint(
          'AdStatusService: no ads document found in "$_adsCollection".',
        );
        return false;
      }

      final data = snapshot.docs.first.data();
      _adStatus = data[_adStatusKey] == true;
      _appOpenAdUnitId = _readAdUnitId(
        data[_appOpenKey],
        AdConfig.defaultAppOpenAdUnitId,
      );
      _bannerAdUnitId = _readAdUnitId(
        data[_bannerKey],
        AdConfig.defaultBannerAdUnitId,
      );
      _interstitialAdUnitId = _readAdUnitId(
        data[_interstitialKey],
        AdConfig.defaultInterstitialAdUnitId,
      );
      _nativeAdUnitId = _readAdUnitId(
        data[_nativeKey],
        AdConfig.defaultNativeAdUnitId,
      );

      debugPrint(
        'AdStatusService: ad_status=$_adStatus, '
        'app_open=${_appOpenAdUnitId ?? 'null'}, '
        'banner=${_bannerAdUnitId ?? 'null'}, '
        'interstitial=${_interstitialAdUnitId ?? 'null'}, '
        'native=${_nativeAdUnitId ?? 'null'}',
      );
      return _adStatus;
    } catch (error, stackTrace) {
      debugPrint('AdStatusService fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _resetToDefaults();
      return false;
    }
  }

  String? _readAdUnitId(dynamic rawValue, String? fallback) {
    final trimmed = rawValue is String ? rawValue.trim() : '';
    return trimmed.isEmpty ? fallback : trimmed;
  }

  void _resetToDefaults() {
    _adStatus = false;
    _appOpenAdUnitId = AdConfig.defaultAppOpenAdUnitId;
    _bannerAdUnitId = AdConfig.defaultBannerAdUnitId;
    _interstitialAdUnitId = AdConfig.defaultInterstitialAdUnitId;
    _nativeAdUnitId = AdConfig.defaultNativeAdUnitId;
  }
}
