import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ad_status_service.dart';
import 'mobile_ads_service.dart';

class AdaptiveBannerAdPanel extends StatefulWidget {
  final double maxWidth;
  final EdgeInsetsGeometry margin;
  final String label;

  const AdaptiveBannerAdPanel({
    super.key,
    required this.maxWidth,
    this.margin = EdgeInsets.zero,
    this.label = 'Sponsored',
  });

  @override
  State<AdaptiveBannerAdPanel> createState() => _AdaptiveBannerAdPanelState();
}

class _AdaptiveBannerAdPanelState extends State<AdaptiveBannerAdPanel> {
  BannerAd? _bannerAd;
  AnchoredAdaptiveBannerAdSize? _adSize;
  bool _isLoaded = false;
  bool _isLoading = false;
  int? _loadedWidth;
  String? _loadedAdUnitId;

  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant AdaptiveBannerAdPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.maxWidth.floor() != oldWidget.maxWidth.floor()) {
      _scheduleLoad(forceReload: true);
    }
  }

  @override
  void dispose() {
    _disposeBanner();
    super.dispose();
  }

  void _scheduleLoad({bool forceReload = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(_loadBanner(forceReload: forceReload));
    });
  }

  Future<void> _loadBanner({bool forceReload = false}) async {
    if (_isLoading || !AdConfig.supportsBannerAds) {
      return;
    }

    final width = widget.maxWidth.floor();
    if (width < 200) {
      return;
    }

    final adsEnabled = await AdStatusService.instance.refresh();
    if (!mounted) {
      return;
    }

    final adUnitId = AdStatusService.instance.bannerAdUnitId;
    final canReuse =
        !forceReload &&
        _isLoaded &&
        _bannerAd != null &&
        _loadedWidth == width &&
        _loadedAdUnitId == adUnitId;
    if (canReuse || !adsEnabled || adUnitId == null) {
      if (!adsEnabled || adUnitId == null) {
        _clearState();
      }
      return;
    }

    _isLoading = true;
    await MobileAdsService.ensureInitialized();
    final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
      width,
    );
    if (!mounted) {
      _isLoading = false;
      return;
    }
    if (size == null) {
      _isLoading = false;
      return;
    }

    _disposeBanner();
    final banner = BannerAd(
      size: size,
      adUnitId: adUnitId,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _bannerAd = ad as BannerAd;
            _adSize = size;
            _loadedWidth = width;
            _loadedAdUnitId = adUnitId;
            _isLoaded = true;
          });
          _isLoading = false;
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          debugPrint('AdaptiveBannerAdPanel: failed to load banner: $error');
          _clearState();
          _isLoading = false;
        },
      ),
    );

    await banner.load();
  }

  void _disposeBanner() {
    _bannerAd?.dispose();
    _bannerAd = null;
    _adSize = null;
    _isLoaded = false;
  }

  void _clearState() {
    if (!mounted) {
      _disposeBanner();
      return;
    }
    setState(() {
      _disposeBanner();
      _loadedWidth = null;
      _loadedAdUnitId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bannerAd = _bannerAd;
    final adSize = _adSize;
    if (!_isLoaded || bannerAd == null || adSize == null) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF171B22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2F3744)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: const TextStyle(
              color: Color(0xFF94A0B4),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.25,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: adSize.width.toDouble(),
              height: adSize.height.toDouble(),
              child: AdWidget(ad: bannerAd),
            ),
          ),
        ],
      ),
    );
  }
}

class NativeTemplateAdCard extends StatefulWidget {
  final EdgeInsetsGeometry margin;
  final String label;
  final bool showPlaceholder;
  final double placeholderHeight;

  const NativeTemplateAdCard({
    super.key,
    this.margin = EdgeInsets.zero,
    this.label = 'Sponsored',
    this.showPlaceholder = false,
    this.placeholderHeight = 132,
  });

  @override
  State<NativeTemplateAdCard> createState() => _NativeTemplateAdCardState();
}

class _NativeTemplateAdCardState extends State<NativeTemplateAdCard> {
  NativeAd? _nativeAd;
  bool _isLoaded = false;
  bool _isLoading = false;
  String? _loadedAdUnitId;

  @override
  void initState() {
    super.initState();
    _scheduleLoad();
  }

  @override
  void dispose() {
    _nativeAd?.dispose();
    super.dispose();
  }

  void _scheduleLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(_loadNativeAd());
    });
  }

  Future<void> _loadNativeAd() async {
    if (_isLoading || !AdConfig.supportsNativeAds) {
      return;
    }

    final adsEnabled = await AdStatusService.instance.refresh();
    if (!mounted) {
      return;
    }

    final adUnitId = AdStatusService.instance.nativeAdUnitId;
    if (!adsEnabled || adUnitId == null) {
      _clearState();
      return;
    }
    if (_isLoaded && _nativeAd != null && _loadedAdUnitId == adUnitId) {
      return;
    }

    _isLoading = true;
    await MobileAdsService.ensureInitialized();
    if (!mounted) {
      _isLoading = false;
      return;
    }

    _nativeAd?.dispose();
    final nativeAd = NativeAd(
      adUnitId: adUnitId,
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
        cornerRadius: 16,
        mainBackgroundColor: const Color(0xFF171B22),
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: const Color(0xFF4E8DFF),
          style: NativeTemplateFontStyle.bold,
          size: 14,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          style: NativeTemplateFontStyle.bold,
          size: 16,
        ),
        secondaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFFADB5C4),
          size: 13,
        ),
        tertiaryTextStyle: NativeTemplateTextStyle(
          textColor: const Color(0xFF727B8C),
          size: 12,
        ),
      ),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() {
            _nativeAd = ad as NativeAd;
            _loadedAdUnitId = adUnitId;
            _isLoaded = true;
          });
          _isLoading = false;
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          debugPrint('NativeTemplateAdCard: failed to load native ad: $error');
          _clearState();
          _isLoading = false;
        },
      ),
    );

    await nativeAd.load();
  }

  void _clearState() {
    if (!mounted) {
      _nativeAd?.dispose();
      _nativeAd = null;
      _isLoaded = false;
      _loadedAdUnitId = null;
      return;
    }
    setState(() {
      _nativeAd?.dispose();
      _nativeAd = null;
      _isLoaded = false;
      _loadedAdUnitId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final nativeAd = _nativeAd;
    if (!_isLoaded || nativeAd == null) {
      if (!widget.showPlaceholder) {
        return const SizedBox.shrink();
      }

      return Container(
        margin: widget.margin,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: const Color(0xFF171B22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF2F3744)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: const TextStyle(
                color: Color(0xFF94A0B4),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.25,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: widget.placeholderHeight,
              child: const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF171B22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2F3744)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: const TextStyle(
              color: Color(0xFF94A0B4),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.25,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(height: 132, child: AdWidget(ad: nativeAd)),
          ),
        ],
      ),
    );
  }
}
