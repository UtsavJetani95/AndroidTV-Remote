import 'dart:async';
import 'dart:math' as math;
import 'package:android_tv_remote_package/models/tv_device.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:record/record.dart';

import 'app_open_ad_controller.dart';
import 'app_settings.dart';
import 'ad_widgets.dart';
import 'interstitial_ad_controller.dart';

final AppSettingsController appSettings = AppSettingsController();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appSettings.load();
  runApp(const RemoteApp());
}

class RemoteApp extends StatefulWidget {
  const RemoteApp({super.key});

  @override
  State<RemoteApp> createState() => _RemoteAppState();
}

class _RemoteAppState extends State<RemoteApp> with WidgetsBindingObserver {
  static const Duration _splashDuration = Duration(seconds: 10);
  static const int _splashSeconds = 10;

  Timer? _splashTimer;
  bool _showSplash = true;
  bool _startupAdPending = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(AppOpenAdController.instance.initialize());
    unawaited(InterstitialAdController.instance.initialize());
    _splashTimer = Timer(_splashDuration, _completeSplash);
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    AppOpenAdController.instance.dispose();
    InterstitialAdController.instance.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_showSplash) {
      if (_startupAdPending) {
        _triggerStartupAd();
      } else {
        unawaited(AppOpenAdController.instance.onAppForegrounded());
      }
    }
  }

  void _completeSplash() {
    if (!mounted || !_showSplash) {
      return;
    }

    setState(() {
      _showSplash = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _triggerStartupAd();
    });
  }

  void _triggerStartupAd() {
    if (!_startupAdPending ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _startupAdPending = false;
    unawaited(AppOpenAdController.instance.onStartupCompleted());
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
    );
    final textTheme = GoogleFonts.soraTextTheme(baseTheme.textTheme);
    final titleStyle = GoogleFonts.spaceGrotesk(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      color: _AppPalette.ink,
      height: 1.02,
    );

    return MaterialApp(
      title: 'Android TV Remote',
      debugShowCheckedModeBanner: false,
      theme: baseTheme.copyWith(
        colorScheme: const ColorScheme.dark(
          primary: _AppPalette.mint,
          onPrimary: _AppPalette.background,
          secondary: _AppPalette.violet,
          onSecondary: _AppPalette.background,
          surface: _AppPalette.surface,
          onSurface: _AppPalette.ink,
        ),
        scaffoldBackgroundColor: _AppPalette.background,
        textTheme: textTheme.copyWith(
          displayLarge: titleStyle,
          displayMedium: titleStyle.copyWith(fontSize: 30),
          headlineLarge: titleStyle.copyWith(fontSize: 27),
          headlineMedium: titleStyle.copyWith(fontSize: 24),
          titleLarge: textTheme.titleLarge?.copyWith(
            color: _AppPalette.ink,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
          titleMedium: textTheme.titleMedium?.copyWith(
            color: _AppPalette.ink,
            fontWeight: FontWeight.w700,
          ),
          bodyLarge: textTheme.bodyLarge?.copyWith(
            color: _AppPalette.ink,
            height: 1.45,
          ),
          bodyMedium: textTheme.bodyMedium?.copyWith(
            color: _AppPalette.mutedInk,
            height: 1.45,
          ),
          labelLarge: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: _AppPalette.ink,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: textTheme.titleLarge?.copyWith(
            color: _AppPalette.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _showSplash
            ? const _StartupSplashScreen(key: ValueKey<String>('splash'))
            : const HomeScreen(key: ValueKey<String>('home')),
      ),
    );
  }
}

abstract final class _AppPalette {
  static const Color background = Color(0xFF0F1115);
  static const Color surface = Color(0xFF191D24);
  static const Color ink = Color(0xFFFFFFFF);
  static const Color mutedInk = Color(0xFFADB5C4);
  static const Color softInk = Color(0xFF727B8C);
  static const Color mint = Color(0xFF56D0B3);
  static const Color cherry = Color(0xFFFF765E);
  static const Color sky = Color(0xFF4E8DFF);
  static const Color violet = Color(0xFFE39C4F);
  static const Color border = Color(0xFF343C49);
}

class _StartupSplashScreen extends StatelessWidget {
  const _StartupSplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: _AppPalette.background,
      body: Stack(
        children: [
          const _BackdropDecor(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact =
                    constraints.maxWidth < 380 || constraints.maxHeight < 760;
                final heroSize = compact ? 120.0 : 148.0;
                final innerIconSize = compact ? 88.0 : 108.0;
                final iconSize = compact ? 50.0 : 60.0;

                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    compact ? 20 : 28,
                    24,
                    compact ? 24 : 32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                            child: const Text(
                              'SMART REMOTE',
                              style: TextStyle(
                                color: _AppPalette.mutedInk,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.9,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: _AppPalette.sky.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _AppPalette.sky.withValues(alpha: 0.24),
                              ),
                            ),
                            child: const Text(
                              'Android TV',
                              style: TextStyle(
                                color: _AppPalette.ink,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Align(
                        child: Container(
                          width: heroSize,
                          height: heroSize,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              compact ? 34 : 40,
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                _AppPalette.sky.withValues(alpha: 0.96),
                                _AppPalette.mint.withValues(alpha: 0.9),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: _AppPalette.sky.withValues(alpha: 0.25),
                                blurRadius: 42,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: innerIconSize,
                                height: innerIconSize,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(
                                    compact ? 26 : 30,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.settings_remote_rounded,
                                color: Colors.white,
                                size: iconSize,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 28 : 36),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            children: [
                              Text(
                                'A cleaner way to control your TV.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: _AppPalette.ink,
                                  fontSize: compact ? 28 : 34,
                                  fontWeight: FontWeight.w800,
                                  height: 1.04,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Loading saved devices, pairing tools, and startup services so everything is ready when the app opens.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: _AppPalette.mutedInk,
                                  fontSize: compact ? 14 : 15,
                                ),
                              ),
                              SizedBox(height: compact ? 22 : 28),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 10,
                                runSpacing: 10,
                                children: const [
                                  _SplashHighlightChip(
                                    icon: Icons.wifi_tethering_rounded,
                                    label: 'Device discovery',
                                  ),
                                  _SplashHighlightChip(
                                    icon: Icons.lock_outline_rounded,
                                    label: 'Secure pairing',
                                  ),
                                  _SplashHighlightChip(
                                    icon: Icons.apps_rounded,
                                    label: 'Quick controls',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 24 : 30),
                      Container(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 16 : 18,
                          compact ? 16 : 18,
                          compact ? 16 : 18,
                          compact ? 14 : 16,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: 1),
                          duration: _RemoteAppState._splashDuration,
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) {
                            final secondsRemaining = math.max(
                              0,
                              _RemoteAppState._splashSeconds -
                                  (value * _RemoteAppState._splashSeconds)
                                      .floor(),
                            );

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Preparing startup experience',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              color: _AppPalette.ink,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    Text(
                                      secondsRemaining == 0
                                          ? 'Opening'
                                          : '${secondsRemaining}s',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: _AppPalette.mint,
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'The splash stays on screen for 10 seconds, then the app continues automatically.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: _AppPalette.softInk,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: value,
                                    minHeight: 8,
                                    backgroundColor: Colors.white.withValues(
                                      alpha: 0.08,
                                    ),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Color.lerp(
                                            _AppPalette.sky,
                                            _AppPalette.mint,
                                            value,
                                          ) ??
                                          _AppPalette.sky,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SplashHighlightChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SplashHighlightChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _AppPalette.mint, size: 16),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: _AppPalette.ink,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _pinController = TextEditingController();
  List<TVDevice> _devices = [];
  bool _discovering = false;
  bool _connecting = false;
  String _status = 'Ready';
  String? _pkcs12Path;
  String _pkcs12Password = '';
  TVDevice? _connectedDevice;
  bool _paired = false;
  bool _pairingStarted = false;
  late final bool _isSupported;

  @override
  void initState() {
    super.initState();
    _isSupported = AndroidTVRemote.isSupported;
    if (_isSupported) {
      _initCertificates();
    } else {
      _status = 'Unsupported platform: run this app on Android or iOS.';
    }
  }

  Future<void> _initCertificates() async {
    setState(() {
      _status = 'Generating certificates...';
    });
    try {
      final result = await AndroidTVRemote.generateCertificates();
      final success = result['success'] == true;
      if (!success) {
        setState(() {
          _status =
              result['error'] as String? ?? 'Certificate generation failed.';
        });
        return;
      }
      final path = result['pkcs12Path'] as String?;
      if (AndroidTVRemote.isAndroid && (path == null || path.isEmpty)) {
        setState(() {
          _status = 'Certificate generation failed.';
        });
        return;
      }
      setState(() {
        _pkcs12Path = path;
        _pkcs12Password = result['password'] as String? ?? '';
        _status = 'Certificates ready.';
      });
    } catch (e) {
      setState(() {
        _status = 'Certificate error: $e';
      });
    }
  }

  Future<void> _discoverDevices() async {
    if (!_isSupported) {
      _showSnack('Discovery only works on Android or iOS devices.');
      return;
    }
    setState(() {
      _discovering = true;
      _status = 'Discovering devices...';
      _devices = [];
    });

    try {
      final success = await AndroidTVRemote.startDiscovery(
        onDevices: (devices) {
          setState(() {
            _devices = devices;
            _discovering = false;
            _status = devices.isEmpty
                ? 'No devices found on the network.'
                : 'Found ${devices.length} device(s).';
          });
        },
      );

      if (!success) {
        setState(() {
          _discovering = false;
          _status = 'Discovery failed to start.';
        });
      }
    } catch (e) {
      setState(() {
        _discovering = false;
        _status = 'Discovery error: $e';
      });
    }
  }

  Future<void> _connectToDevice(TVDevice device) async {
    if (!_isSupported) {
      _showSnack('Connect only works on Android or iOS devices.');
      return;
    }
    if (AndroidTVRemote.isAndroid && _pkcs12Path == null) {
      setState(() {
        _status = 'Certificates not ready. Try again.';
      });
      return;
    }

    setState(() {
      _connecting = true;
      _status = 'Connecting to ${device.name}...';
    });

    try {
      final connected = await AndroidTVRemote.connect(
        host: device.ipAddress,
        port: device.port,
        controlPort: device.controlPort,
        pkcs12Path: _pkcs12Path ?? '',
        password: _pkcs12Password,
      );

      if (!connected) {
        setState(() {
          _connecting = false;
          _status = 'Failed to connect to ${device.name}.';
        });
        return;
      }

      setState(() {
        _connectedDevice = device;
        _connecting = false;
        _status = 'Connected to ${device.name}.';
      });
      unawaited(appSettings.upsertConnectedDevice(device));

      await _startPairing();
    } catch (e) {
      setState(() {
        _connecting = false;
        _status = 'Connection error: $e';
      });
    }
  }

  Future<void> _startPairing() async {
    if (!_isSupported) {
      _showSnack('Pairing only works on Android or iOS devices.');
      return;
    }
    if (_pairingStarted) return;
    _pairingStarted = true;

    try {
      final success = await AndroidTVRemote.startPairing(
        onPin: (pin) {
          if (pin.isNotEmpty) {
            _pinController.text = pin;
          }
        },
        onStatus: (status) {
          if (!mounted) return;
          setState(() {
            if (status == 'SUCCESS') {
              _paired = true;
              _status = 'Paired successfully.';
              Navigator.of(context).popUntil((route) => route.isFirst);

              _openRemote();
            } else if (status == 'FAILED') {
              _status = 'Pairing failed. Try again.';
            } else {
              _status = 'Pairing status: $status';
            }
          });
        },
      );

      if (!success) {
        setState(() {
          _status = 'Failed to start pairing.';
        });
      } else {
        if (mounted) {
          _showPairingDialog();
        }
      }
    } catch (e) {
      setState(() {
        _status = 'Pairing error: $e';
      });
    }
  }

  void _showPairingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: _AppPalette.background,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog.fullscreen(
              backgroundColor: _AppPalette.background,
              child: SafeArea(
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: Colors.white,
                            size: 28,
                          ),
                          onPressed: () {
                            _pairingStarted = false;
                            Navigator.of(context).pop();
                          },
                        ),
                      ),
                    ),
                    const Spacer(flex: 2),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24.0),
                      child: Text(
                        'Enter passcode displayed\non your television.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Container(
                      width: 280,
                      height: 64,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Color(0xFFD9D9D9)),
                      child: TextField(
                        controller: _pinController,
                        keyboardType: TextInputType.visiblePassword,
                        textCapitalization: TextCapitalization.characters,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.black87,
                          fontSize: 28,
                          letterSpacing: 4,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Passcode not generated?',
                      style: TextStyle(color: Color(0xFF888888), fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () {
                        _pairingStarted = false;
                        Navigator.of(context).pop();
                        _startPairing();
                      },
                      child: const Text(
                        'Regenerate passcode',
                        style: TextStyle(
                          color: Color(0xFFE53935),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const Spacer(flex: 3),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                      child: SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: const LinearGradient(
                              colors: [Color(0xFFA04DFF), Color(0xFF4E8DFF)],
                            ),
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: _sendPin,
                            child: const Text(
                              'Submit',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _sendPin() async {
    if (!_isSupported) {
      _showSnack('Pairing only works on Android or iOS devices.');
      return;
    }
    final pin = _pinController.text.trim();
    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(pin)) {
      _showSnack('Code must be 6 hex characters (0-9, A-F).');
      return;
    }

    final ok = await AndroidTVRemote.sendPin(pin);
    if (!ok) {
      _showSnack('Failed to send PIN.');
    }
  }

  void _openRemote() {
    final device = _connectedDevice;
    if (device == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RemoteControlScreen(device: device)),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  bool get _hasActiveFinderSession {
    return _connectedDevice != null ||
        _connecting ||
        _paired ||
        _pairingStarted;
  }

  Future<void> _resetFinderSession({String? statusMessage}) async {
    if (_pairingStarted && Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    await AndroidTVRemote.disconnect();

    if (!mounted) {
      return;
    }

    final previousDeviceName = _connectedDevice?.name;
    _pinController.clear();
    setState(() {
      _connectedDevice = null;
      _connecting = false;
      _paired = false;
      _pairingStarted = false;
      _status =
          statusMessage ??
          (previousDeviceName == null
              ? 'Connection cleared.'
              : 'Disconnected from $previousDeviceName.');
    });
  }

  Future<bool> _handleFinderBackPress() async {
    if (!_hasActiveFinderSession) {
      return true;
    }

    await _resetFinderSession(
      statusMessage: 'Connection closed. Select a TV to connect again.',
    );
    return false;
  }

  @override
  void dispose() {
    _pinController.dispose();
    AndroidTVRemote.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: !_hasActiveFinderSession,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          return;
        }
        await _handleFinderBackPress();
      },
      child: Scaffold(
        backgroundColor: _AppPalette.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 16.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Televisions',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () async {
                        if (_hasActiveFinderSession) {
                          await _resetFinderSession(
                            statusMessage:
                                'Connection closed. Select a TV to connect again.',
                          );
                          return;
                        }
                        if (context.mounted) {
                          Navigator.of(context).maybePop();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _AppPalette.mutedInk,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: _devices.isEmpty
                      ? Center(
                          child: Text(
                            _discovering ? 'Scanning...' : 'No TVs found',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _devices.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 16),
                          itemBuilder: (context, index) {
                            final device = _devices[index];
                            final isConnected =
                                _connectedDevice?.ipAddress == device.ipAddress;
                            final isBusy = isConnected && _connecting;
                            return _buildDeviceCard(
                              device,
                              isConnected,
                              isBusy,
                            );
                          },
                        ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF8B3A9B), Color(0xFF3B64D0)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _discovering ? null : _discoverDevices,
                      child: Center(
                        child: Text(
                          _discovering ? 'Searching...' : 'Search Again',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    return AdaptiveBannerAdPanel(
                      maxWidth: constraints.maxWidth,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceCard(TVDevice device, bool isConnected, bool isBusy) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2C2E),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Icon(Icons.tv_rounded, color: Colors.white, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  device.ipAddress,
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: () {
              if (!isConnected) {
                _connectToDevice(device);
              } else if (_paired) {
                _openRemote();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: isBusy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF34C759),
                      ),
                    )
                  : Text(
                      isConnected
                          ? (_paired ? 'Open' : 'Connected')
                          : 'Connect',
                      style: TextStyle(
                        color: isConnected
                            ? Colors.grey
                            : const Color(0xFF34C759),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class RemoteControlScreen extends StatefulWidget {
  final TVDevice device;

  const RemoteControlScreen({super.key, required this.device});

  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen> {
  final TextEditingController _textController = TextEditingController();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final AudioRecorder _audioRecorder = AudioRecorder();
  late final PageController _deckController;
  late RemoteNavigationLayout _selectedNavigationLayout;
  bool _speechReady = false;
  bool _isListening = false;
  bool _usingDirectVoice = false;
  bool _openingSearch = false;
  int _deckIndex = 0;
  Timer? _textSyncDebounce;
  Timer? _theaterIdleTimer;
  StreamSubscription<Uint8List>? _audioStreamSub;
  String _lastSyncedText = '';
  String _voiceStatus = 'Ready for TV voice.';
  bool _showTheaterOverlay = false;
  late final bool _isSupported;
  RemoteVolumeState? _volumeState;
  double _displayedVolumeFraction = 0;
  int _volumeAnimationDirection = 0;
  bool _showVolumeAnimation = false;
  Timer? _volumeAnimationTimer;
  Offset _touchpadThumbOffset = Offset.zero;
  Offset _touchpadAccumulatedDelta = Offset.zero;
  bool _touchpadGestureTriggered = false;
  bool _touchpadPressed = false;
  bool _isRecordingMacro = false;
  bool _isPlayingMacro = false;
  bool _isKeyboardSheetOpen = false;
  String? _playingMacroId;
  final List<String> _recordedMacroActions = <String>[];

  static final Map<String, List<Pattern>> _voiceAppPatterns =
      <String, List<Pattern>>{
        'youtube': <Pattern>[
          RegExp(r'^(open|launch) youtube$'),
          RegExp(r'^youtube$'),
        ],
        'netflix': <Pattern>[
          RegExp(r'^(open|launch) netflix$'),
          RegExp(r'^netflix$'),
        ],
        'prime_video': <Pattern>[
          RegExp(r'^(open|launch) prime( video)?$'),
          RegExp(r'^(open|launch) amazon prime( video)?$'),
          RegExp(r'^prime video$'),
        ],
        'jio_hotstar': <Pattern>[
          RegExp(r'^(open|launch) (jio )?hotstar$'),
          RegExp(r'^(open|launch) jiohotstar$'),
          RegExp(r'^hotstar$'),
        ],
        'sony_liv': <Pattern>[
          RegExp(r'^(open|launch) sony liv$'),
          RegExp(r'^(open|launch) sony live$'),
          RegExp(r'^sony liv$'),
        ],
        'zee5': <Pattern>[
          RegExp(r'^(open|launch) zee ?5$'),
          RegExp(r'^zee ?5$'),
        ],
        'apple_tv': <Pattern>[
          RegExp(r'^(open|launch) apple tv$'),
          RegExp(r'^apple tv$'),
        ],
      };

  @override
  void initState() {
    super.initState();
    _deckController = PageController(initialPage: 0);
    _deckIndex = 0;
    _selectedNavigationLayout = appSettings.navigationLayout;
    _isSupported = AndroidTVRemote.isSupported;
    _textController.addListener(_handleControllerChanged);
    HardwareKeyboard.instance.addHandler(_handleHardwareKeyEvent);
    appSettings.addListener(_handleSettingsChanged);
    if (_isSupported) {
      AndroidTVRemote.setOnVolumeChanged(_handleVolumeChanged);
      _initSpeech();
    }
    _restartTheaterTimer();
  }

  Future<void> _initSpeech() async {
    final available = await _speech.initialize(
      onStatus: (status) {
        if (!mounted) return;
        setState(() {
          if (!_usingDirectVoice) {
            _isListening = status == 'listening';
          }
        });
      },
      onError: (error) {
        _setVoiceStatus('Phone speech hit an error.');
        _showSnack('Speech error: ${error.errorMsg}');
      },
      options: [
        stt.SpeechToText.androidIntentLookup,
        stt.SpeechToText.androidNoBluetooth,
      ],
    );

    if (!mounted) return;
    setState(() {
      _speechReady = available;
      if (!available) {
        _voiceStatus = 'Direct TV voice preferred. Phone fallback unavailable.';
      }
    });
  }

  void _setVoiceStatus(String status) {
    if (!mounted) {
      return;
    }
    setState(() {
      _voiceStatus = status;
    });
  }

  void _handleSettingsChanged() {
    if (!mounted) {
      return;
    }
    final layoutChanged =
        _selectedNavigationLayout != appSettings.navigationLayout;
    _selectedNavigationLayout = appSettings.navigationLayout;
    if (layoutChanged && _deckController.hasClients) {
      _deckController.animateToPage(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      _deckIndex = 0;
    }
    _restartTheaterTimer();
    setState(() {});
  }

  Future<void> _performHapticIfEnabled() async {
    if (!appSettings.hapticFeedback) {
      return;
    }
    await HapticFeedback.lightImpact();
  }

  void _registerInteraction() {
    if (!mounted) {
      return;
    }
    if (_showTheaterOverlay) {
      setState(() {
        _showTheaterOverlay = false;
      });
    }
    _restartTheaterTimer();
  }

  void _restartTheaterTimer() {
    _theaterIdleTimer?.cancel();
    if (!appSettings.theaterMode) {
      if (_showTheaterOverlay && mounted) {
        setState(() {
          _showTheaterOverlay = false;
        });
      }
      return;
    }
    _theaterIdleTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted || !appSettings.theaterMode) {
        return;
      }
      setState(() {
        _showTheaterOverlay = true;
      });
    });
  }

  Future<void> _fallbackToTvVoiceCommand() async {
    _setVoiceStatus('Trying the TV voice assistant...');
    final ok =
        await AndroidTVRemote.sendCommand(RemoteCommand.voiceAssist) ||
        await AndroidTVRemote.sendCommand(RemoteCommand.search);
    if (!ok) {
      _setVoiceStatus('Voice is unavailable right now.');
      _showSnack('Voice input is unavailable on this device.');
    } else {
      _setVoiceStatus('TV voice assistant opened.');
    }
  }

  Future<bool> _sendCommand(String command, {bool haptic = true}) async {
    if (!_isSupported) {
      _showSnack('Remote control only works on Android or iOS devices.');
      return false;
    }
    _registerInteraction();
    if (haptic) {
      await _performHapticIfEnabled();
    }
    final ok = await AndroidTVRemote.sendCommand(command);
    if (!ok) {
      _showSnack('Command failed: $command');
      return false;
    }
    _recordMacroAction('cmd:$command');
    return true;
  }

  void _handleVolumeChanged(RemoteVolumeState state) {
    if (!mounted) {
      return;
    }

    final previous = _volumeState;
    var direction = 0;
    if (previous != null) {
      if (state.level > previous.level) {
        direction = 1;
      } else if (state.level < previous.level) {
        direction = -1;
      } else if (state.muted != previous.muted) {
        direction = state.muted ? -1 : 1;
      }
    }

    setState(() {
      _volumeState = state;
      _displayedVolumeFraction = state.fraction;
    });

    if (direction != 0) {
      _triggerVolumeAnimation(direction);
    }
  }

  void _triggerVolumeAnimation(int direction, {double? optimisticFraction}) {
    if (!mounted) {
      return;
    }

    _volumeAnimationTimer?.cancel();
    setState(() {
      _volumeAnimationDirection = direction == 0 ? 1 : direction.sign;
      _showVolumeAnimation = true;
      if (optimisticFraction != null) {
        _displayedVolumeFraction = optimisticFraction.clamp(0.0, 1.0);
      }
    });

    _volumeAnimationTimer = Timer(const Duration(milliseconds: 460), () {
      if (!mounted) {
        return;
      }
      setState(() {
        _showVolumeAnimation = false;
        _volumeAnimationDirection = 0;
      });
    });
  }

  double _optimisticVolumeFraction(int direction) {
    final volumeState = _volumeState;
    if (volumeState == null) {
      return _displayedVolumeFraction;
    }
    final step = 1 / math.max(volumeState.max, 1);
    return (_displayedVolumeFraction + (step * direction)).clamp(0.0, 1.0);
  }

  Future<void> _handleVolumeStep(int direction, {bool haptic = true}) async {
    if (!_isSupported) {
      _showSnack('Volume control only works on Android or iOS devices.');
      return;
    }
    _triggerVolumeAnimation(
      direction,
      optimisticFraction: _optimisticVolumeFraction(direction),
    );
    await _sendCommand(
      direction > 0 ? RemoteCommand.volumeUp : RemoteCommand.volumeDown,
      haptic: haptic,
    );
  }

  Future<void> _toggleDeckPage() async {
    if (!_deckController.hasClients) {
      return;
    }
    final nextPage = _deckIndex == 0 ? 1 : 0;
    await _deckController.animateToPage(
      nextPage,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _dispatchTouchpadDirection(String command) async {
    _touchpadGestureTriggered = true;
    await _sendCommand(command);
  }

  Future<void> _handleTouchpadSwipe(Offset delta) async {
    if (delta.distance < 28) {
      return;
    }
    if (delta.dx.abs() > delta.dy.abs()) {
      await _dispatchTouchpadDirection(
        delta.dx.isNegative ? RemoteCommand.dpadLeft : RemoteCommand.dpadRight,
      );
    } else {
      await _dispatchTouchpadDirection(
        delta.dy.isNegative ? RemoteCommand.dpadUp : RemoteCommand.dpadDown,
      );
    }
  }

  void _handleTouchpadPanStart(DragStartDetails details) {
    _registerInteraction();
    _touchpadAccumulatedDelta = Offset.zero;
    _touchpadGestureTriggered = false;
    setState(() {
      _touchpadPressed = true;
    });
  }

  void _handleTouchpadPanUpdate(DragUpdateDetails details) {
    const thumbLimit = 38.0;
    const swipeThreshold = 30.0;

    final nextOffset = Offset(
      (_touchpadThumbOffset.dx + details.delta.dx).clamp(
        -thumbLimit,
        thumbLimit,
      ),
      (_touchpadThumbOffset.dy + details.delta.dy).clamp(
        -thumbLimit,
        thumbLimit,
      ),
    );

    setState(() {
      _touchpadThumbOffset = nextOffset;
    });

    _touchpadAccumulatedDelta += details.delta;
    if (_touchpadAccumulatedDelta.distance < swipeThreshold) {
      return;
    }

    final swipeDelta = _touchpadAccumulatedDelta;
    _touchpadAccumulatedDelta = Offset.zero;
    unawaited(_handleTouchpadSwipe(swipeDelta));
  }

  void _resetTouchpadVisuals() {
    if (!mounted) {
      return;
    }
    setState(() {
      _touchpadThumbOffset = Offset.zero;
      _touchpadPressed = false;
    });
  }

  void _handleTouchpadPanEnd(DragEndDetails details) {
    final residualDelta = _touchpadAccumulatedDelta;
    _touchpadAccumulatedDelta = Offset.zero;

    if (!_touchpadGestureTriggered) {
      final velocity = details.velocity.pixelsPerSecond;
      final swipeCandidate = velocity.distance > 280
          ? velocity / 12
          : residualDelta;
      unawaited(_handleTouchpadSwipe(swipeCandidate));
    }

    _touchpadGestureTriggered = false;
    _resetTouchpadVisuals();
  }

  void _handleTouchpadPanCancel() {
    _touchpadAccumulatedDelta = Offset.zero;
    _touchpadGestureTriggered = false;
    _resetTouchpadVisuals();
  }

  String _sanitizeText(String text, {bool trim = true}) {
    final withoutNewlines = text.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final sanitized = withoutNewlines.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
    return trim ? sanitized.trim() : sanitized;
  }

  Future<void> _sendText(String rawText) async {
    if (!_isSupported) {
      _showSnack('Text input only works on Android or iOS devices.');
      return;
    }
    _registerInteraction();
    final text = _sanitizeText(rawText, trim: false);
    if (text.isEmpty && _lastSyncedText.isEmpty) {
      _showSnack('Nothing to send.');
      return;
    }
    final ok = await _syncTextToTv(text, showError: true, force: true);
    if (!ok) {
      _showSnack('Failed to send text.');
    }
  }

  Future<bool> _openSearch({bool focusTextField = true}) async {
    if (!_isSupported) {
      _showSnack('Search only works on Android or iOS devices.');
      return false;
    }
    if (_openingSearch) {
      return true;
    }

    _openingSearch = true;
    try {
      _registerInteraction();
      _setVoiceStatus('Opening TV search...');
      final ok = await AndroidTVRemote.openSearch();
      if (!ok) {
        _showSnack('Failed to open search on the TV.');
        return false;
      }

      if (_textController.text.isNotEmpty) {
        await _syncTextToTv(_textController.text, force: true);
      }
      _setVoiceStatus('TV search is ready for typing.');
      return true;
    } finally {
      _openingSearch = false;
    }
  }

  Future<bool> _syncTextToTv(
    String rawText, {
    bool showError = false,
    bool force = false,
  }) async {
    final text = _sanitizeText(rawText, trim: false);
    if (!force && text == _lastSyncedText) {
      return true;
    }

    final ok = await AndroidTVRemote.syncText(text);
    if (ok) {
      _lastSyncedText = text;
      if (text.isEmpty) {
        _setVoiceStatus('TV text cleared. Voice ready.');
      }
    } else if (showError) {
      _showSnack('Could not sync text to the TV.');
    }
    return ok;
  }

  void _handleTextChanged(String value) {
    if (!_isSupported) {
      return;
    }
    _textSyncDebounce?.cancel();
    _textSyncDebounce = Timer(const Duration(milliseconds: 180), () {
      unawaited(_syncTextToTv(value));
    });
  }

  void _handleControllerChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  Future<void> _clearText() async {
    _textSyncDebounce?.cancel();
    _textController.clear();
    await _syncTextToTv('', force: true, showError: true);
  }

  void _recordMacroAction(String action) {
    if (!_isRecordingMacro || _isPlayingMacro) {
      return;
    }
    setState(() {
      _recordedMacroActions.add(action);
    });
  }

  Future<void> _toggleMacroRecording() async {
    _registerInteraction();
    if (_isPlayingMacro) {
      _showSnack('Wait for the current scene to finish playing.');
      return;
    }

    await _performHapticIfEnabled();
    if (_isRecordingMacro) {
      await _finishMacroRecording();
      return;
    }

    setState(() {
      _isRecordingMacro = true;
      _recordedMacroActions.clear();
    });
    _setVoiceStatus('Recording a scene. Tap remote controls to add steps.');
  }

  Future<void> _finishMacroRecording() async {
    if (!_isRecordingMacro) {
      return;
    }

    final capturedActions = List<String>.from(_recordedMacroActions);
    setState(() {
      _isRecordingMacro = false;
      _recordedMacroActions.clear();
    });

    if (capturedActions.isEmpty) {
      _setVoiceStatus('Scene recording cancelled. No steps were captured.');
      _showSnack('No actions captured for this scene.');
      return;
    }

    final name = await _showMacroNameDialog();
    if (name == null) {
      _setVoiceStatus('Scene recording cancelled.');
      return;
    }

    final macro = RemoteMacro(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      actions: capturedActions,
    );
    await appSettings.saveMacro(macro);
    _setVoiceStatus('Saved scene: ${macro.name}');
    _showSnack('Saved "${macro.name}" to Scene Macros.');
  }

  Future<String?> _showMacroNameDialog() async {
    return showDialog<String>(
      context: context,
      builder: (context) {
        return _SceneNameDialog(
          initialName: 'Scene ${appSettings.macros.length + 1}',
        );
      },
    );
  }

  Future<void> _playMacro(RemoteMacro macro) async {
    if (_isRecordingMacro) {
      _showSnack('Finish recording before playing a scene.');
      return;
    }
    if (_isPlayingMacro) {
      _showSnack('A scene is already playing.');
      return;
    }
    if (macro.actions.isEmpty) {
      _showSnack('This scene does not have any steps yet.');
      return;
    }

    _registerInteraction();
    await _performHapticIfEnabled();
    setState(() {
      _isPlayingMacro = true;
      _playingMacroId = macro.id;
    });
    _setVoiceStatus('Playing scene: ${macro.name}');

    try {
      for (final action in macro.actions) {
        final ok = await _runMacroAction(action);
        if (!ok) {
          _showSnack('Stopped "${macro.name}" because one step failed.');
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 260));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPlayingMacro = false;
          _playingMacroId = null;
        });
      }
    }
  }

  Future<bool> _runMacroAction(String action) async {
    if (action.startsWith('cmd:')) {
      final command = action.substring(4);
      return _sendCommand(command, haptic: false);
    }
    if (action.startsWith('app:')) {
      final appId = action.substring(4);
      return _launchQuickAppById(
        appId,
        showError: false,
        haptic: false,
        status:
            'Scene step: opened ${appSettings.appDefinitionById(appId)?.label ?? 'app'}',
      );
    }
    return false;
  }

  Future<void> _confirmDeleteMacro(RemoteMacro macro) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF171B22),
          title: const Text(
            'Delete Scene?',
            style: TextStyle(color: Colors.white),
          ),
          content: Text(
            'Remove "${macro.name}" from your Scene Macros?',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.82)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: _AppPalette.cherry,
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete == true) {
      await appSettings.removeMacro(macro.id);
      _showSnack('Deleted "${macro.name}".');
    }
  }

  Future<void> _stopDirectVoiceControl() async {
    await _audioStreamSub?.cancel();
    _audioStreamSub = null;
    if (await _audioRecorder.isRecording()) {
      await _audioRecorder.stop();
    }
    await AndroidTVRemote.stopVoiceSession();
    if (!mounted) {
      return;
    }
    setState(() {
      _usingDirectVoice = false;
      _isListening = false;
      _voiceStatus = 'TV voice stopped.';
    });
  }

  Future<bool> _startDirectVoiceControl() async {
    _setVoiceStatus('Starting direct TV voice...');

    if (!await _audioRecorder.hasPermission()) {
      _setVoiceStatus('Microphone permission denied.');
      return false;
    }

    final sessionReady = await AndroidTVRemote.startVoiceSession();
    if (!sessionReady) {
      _setVoiceStatus('TV voice session did not start.');
      return false;
    }

    final stream = await _audioRecorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 8000,
        numChannels: 1,
      ),
    );

    await _audioStreamSub?.cancel();
    _audioStreamSub = stream.listen(
      (chunk) {
        unawaited(AndroidTVRemote.sendVoiceAudio(chunk));
      },
      onError: (error) async {
        await _stopDirectVoiceControl();
        if (mounted) {
          _setVoiceStatus('Direct TV voice failed.');
          _showSnack('Direct TV voice stopped: $error');
        }
      },
      cancelOnError: true,
    );

    if (!mounted) {
      return true;
    }
    setState(() {
      _usingDirectVoice = true;
      _isListening = true;
      _voiceStatus = 'Controlling the TV by voice.';
    });
    return true;
  }

  Future<void> _startPhoneSpeechControl() async {
    if (!_speechReady) {
      if (AndroidTVRemote.isAndroid) {
        final started = await _startDirectVoiceControl();
        if (started) {
          return;
        }
      }
      await _fallbackToTvVoiceCommand();
      return;
    }

    try {
      await _speech.cancel();
      setState(() {
        _usingDirectVoice = false;
        _voiceStatus = 'Listening on your phone...';
        _isListening = true;
      });
      await _speech.listen(
        onResult: (result) async {
          if (!mounted) return;
          if (result.recognizedWords.isNotEmpty) {
            _setVoiceStatus('Heard: ${result.recognizedWords}');
          }
          if (result.finalResult) {
            await _speech.stop();
            final transcript = _sanitizeText(result.recognizedWords);
            if (transcript.isNotEmpty) {
              await _handleRecognizedSpeech(transcript);
            }
            if (mounted) {
              setState(() {
                _isListening = false;
                _voiceStatus = 'Phone speech finished.';
              });
            }
          }
        },
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 5),
        listenOptions: stt.SpeechListenOptions(
          listenMode: stt.ListenMode.confirmation,
          partialResults: false,
          cancelOnError: true,
        ),
      );
    } catch (_) {
      if (AndroidTVRemote.isAndroid) {
        final started = await _startDirectVoiceControl();
        if (started) {
          return;
        }
      }
      _setVoiceStatus('Phone speech failed, trying TV voice assistant.');
      await _fallbackToTvVoiceCommand();
    }
  }

  Future<void> _toggleListening() async {
    if (!_isSupported) {
      _showSnack('Voice input only works on Android or iOS devices.');
      return;
    }

    if (_isListening) {
      if (_usingDirectVoice) {
        await _stopDirectVoiceControl();
      } else {
        await _speech.stop();
        if (mounted) {
          setState(() {
            _isListening = false;
            _voiceStatus = 'Voice stopped.';
          });
        }
      }
      return;
    }

    await _startPhoneSpeechControl();
  }

  Future<void> _startVoiceSearch() async {
    _registerInteraction();
    await _toggleListening();
  }

  Future<bool> _launchQuickAppById(
    String appId, {
    String? status,
    bool showError = true,
    bool haptic = true,
  }) async {
    final app = appSettings.appDefinitionById(appId);
    if (app == null || !app.action.startsWith('launch:')) {
      return false;
    }

    final launchTarget = app.action.substring('launch:'.length);
    _registerInteraction();
    if (haptic) {
      await _performHapticIfEnabled();
    }
    final launched = await AndroidTVRemote.launchApp(launchTarget);
    if (!launched) {
      if (showError) {
        _showSnack('Could not open ${app.label} on the TV.');
      }
      return false;
    }

    _recordMacroAction('app:$appId');
    _setVoiceStatus(status ?? 'Opened ${app.label} on the TV.');
    return true;
  }

  Future<void> _handleQuickAppTap(QuickAccessAppDefinition app) async {
    if (app.action.startsWith('launch:')) {
      await _launchQuickAppById(app.id);
      return;
    }

    switch (app.action) {
      case 'search':
        await _showKeyboardSheet(openSearch: true);
        return;
      case 'keyboard':
        await _showKeyboardSheet();
        return;
      case 'voice':
        await _startVoiceSearch();
        return;
      default:
        await _sendCommand(app.action);
        return;
    }
  }

  Future<void> _handleTextSubmitted(String value) async {
    await _sendText(value);
    await _sendCommand(RemoteCommand.enter);
  }

  Future<void> _handleRecognizedSpeech(String transcript) async {
    final normalized = _normalizeVoiceTranscript(transcript);
    _setVoiceStatus('Heard: $transcript');

    if (await _runVoiceShortcut(normalized)) {
      return;
    }

    final searchText = _extractSearchQuery(transcript);
    final ready = await _openSearch(focusTextField: false);
    if (!ready) {
      return;
    }
    _textController.text = searchText;
    await _sendText(searchText);
    await _sendCommand(RemoteCommand.enter);
  }

  Future<bool> _runVoiceShortcut(String normalizedTranscript) async {
    Future<bool> runCommand(
      String command,
      String status, {
      int repeat = 1,
    }) async {
      var ok = true;
      for (var index = 0; index < repeat; index += 1) {
        ok = ok && await AndroidTVRemote.sendCommand(command);
      }
      if (ok) {
        _setVoiceStatus(status);
      }
      return ok;
    }

    Future<bool> runApp(String appId, String status) {
      return _launchQuickAppById(appId, status: status, showError: true);
    }

    for (final entry in _voiceAppPatterns.entries) {
      if (_matchesAny(normalizedTranscript, entry.value)) {
        final app = appSettings.appDefinitionById(entry.key);
        final label = app?.label ?? 'the app';
        return runApp(entry.key, 'Voice command: Opened $label');
      }
    }

    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^(go )?home$'),
      RegExp(r'^open home$'),
      RegExp(r'^take me home$'),
    ])) {
      return runCommand(RemoteCommand.home, 'Voice command: Home');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^(go )?back$'),
      RegExp(r'^go to previous screen$'),
      RegExp(r'^close this$'),
    ])) {
      return runCommand(RemoteCommand.back, 'Voice command: Back');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^menu$'),
      RegExp(r'^open menu$'),
      RegExp(r'^show menu$'),
    ])) {
      return runCommand(RemoteCommand.menu, 'Voice command: Menu');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^play$'),
      RegExp(r'^resume$'),
      RegExp(r'^continue$'),
    ])) {
      return runCommand(RemoteCommand.play, 'Voice command: Play');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^pause$'),
      RegExp(r'^stop playback$'),
      RegExp(r'^hold on$'),
    ])) {
      return runCommand(RemoteCommand.pause, 'Voice command: Pause');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^next$'),
      RegExp(r'^skip$'),
      RegExp(r'^next video$'),
      RegExp(r'^skip ahead$'),
    ])) {
      return runCommand(RemoteCommand.next, 'Voice command: Next');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^previous$'),
      RegExp(r'^go previous$'),
      RegExp(r'^previous video$'),
      RegExp(r'^go back one$'),
    ])) {
      return runCommand(RemoteCommand.previous, 'Voice command: Previous');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^up$'),
      RegExp(r'^move up$'),
      RegExp(r'^go up$'),
      RegExp(r'^scroll up$'),
    ])) {
      return runCommand(RemoteCommand.dpadUp, 'Voice command: Up');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^down$'),
      RegExp(r'^move down$'),
      RegExp(r'^go down$'),
      RegExp(r'^scroll down$'),
    ])) {
      return runCommand(RemoteCommand.dpadDown, 'Voice command: Down');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^left$'),
      RegExp(r'^move left$'),
      RegExp(r'^go left$'),
    ])) {
      return runCommand(RemoteCommand.dpadLeft, 'Voice command: Left');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^right$'),
      RegExp(r'^move right$'),
      RegExp(r'^go right$'),
    ])) {
      return runCommand(RemoteCommand.dpadRight, 'Voice command: Right');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^ok$'),
      RegExp(r'^select$'),
      RegExp(r'^enter$'),
      RegExp(r'^confirm$'),
    ])) {
      return runCommand(RemoteCommand.dpadCenter, 'Voice command: Select');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^volume up( (two|three|four|five|[2-5]))?$'),
      RegExp(r'^increase volume( (two|three|four|five|[2-5]))?$'),
      RegExp(r'^turn volume up( (two|three|four|five|[2-5]))?$'),
      RegExp(r'^make it louder$'),
      RegExp(r'^louder$'),
    ])) {
      return runCommand(
        RemoteCommand.volumeUp,
        'Voice command: Volume up',
        repeat: _extractRepeatCount(normalizedTranscript),
      );
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^volume down( (two|three|four|five|[2-5]))?$'),
      RegExp(r'^decrease volume( (two|three|four|five|[2-5]))?$'),
      RegExp(r'^turn volume down( (two|three|four|five|[2-5]))?$'),
      RegExp(r'^make it quieter$'),
      RegExp(r'^quieter$'),
    ])) {
      return runCommand(
        RemoteCommand.volumeDown,
        'Voice command: Volume down',
        repeat: _extractRepeatCount(normalizedTranscript),
      );
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^mute$'),
      RegExp(r'^mute volume$'),
      RegExp(r'^unmute$'),
    ])) {
      return runCommand(RemoteCommand.volumeMute, 'Voice command: Mute');
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^search$'),
      RegExp(r'^open search$'),
      RegExp(r'^start search$'),
    ])) {
      final ok = await _openSearch();
      if (ok) {
        _setVoiceStatus('Voice command: Search');
      }
      return ok;
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^clear text$'),
      RegExp(r'^clear search$'),
      RegExp(r'^erase text$'),
      RegExp(r'^delete text$'),
    ])) {
      await _clearText();
      _setVoiceStatus('Voice command: Clear text');
      return true;
    }
    if (_matchesAny(normalizedTranscript, <Pattern>[
      RegExp(r'^power$'),
      RegExp(r'^turn off tv$'),
      RegExp(r'^power off$'),
      RegExp(r'^turn on tv$'),
    ])) {
      return runCommand(RemoteCommand.power, 'Voice command: Power');
    }

    return false;
  }

  String _extractSearchQuery(String transcript) {
    const prefixes = <String>[
      'search for ',
      'search ',
      'find ',
      'look for ',
      'look up ',
      'play ',
      'open ',
      'type ',
    ];

    final trimmed = transcript.trim();
    final lower = trimmed.toLowerCase();
    for (final prefix in prefixes) {
      if (lower.startsWith(prefix)) {
        final query = trimmed.substring(prefix.length).trim();
        if (query.isNotEmpty) {
          return query;
        }
      }
    }
    return trimmed;
  }

  String _normalizeVoiceTranscript(String transcript) {
    final lowered = transcript.toLowerCase();
    final cleaned = lowered.replaceAll(RegExp(r"[^a-z0-9\s]"), ' ');
    final withoutFiller = cleaned.replaceAll(RegExp(r'\bplease\b'), ' ');
    return withoutFiller.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  bool _matchesAny(String input, List<Pattern> patterns) {
    for (final pattern in patterns) {
      if (pattern is RegExp && pattern.hasMatch(input)) {
        return true;
      }
      if (pattern is String && input == pattern) {
        return true;
      }
    }
    return false;
  }

  int _extractRepeatCount(String transcript) {
    final digitMatch = RegExp(r'\b([2-5])\b').firstMatch(transcript);
    if (digitMatch != null) {
      return int.parse(digitMatch.group(1)!);
    }

    const words = <String, int>{'two': 2, 'three': 3, 'four': 4, 'five': 5};

    for (final entry in words.entries) {
      if (transcript.contains(entry.key)) {
        return entry.value;
      }
    }

    return 1;
  }

  bool _handleHardwareKeyEvent(KeyEvent event) {
    if (!_isSupported || event is! KeyDownEvent) {
      return false;
    }

    final key = event.logicalKey;
    if (_isKeyboardSheetOpen) {
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        unawaited(_handleTextSubmitted(_textController.text));
        return true;
      }
      if (key == LogicalKeyboardKey.escape) {
        Navigator.of(context).maybePop();
        unawaited(_sendCommand(RemoteCommand.back));
        return true;
      }
      return false;
    }

    if (key == LogicalKeyboardKey.arrowUp) {
      unawaited(_sendCommand(RemoteCommand.dpadUp));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      unawaited(_sendCommand(RemoteCommand.dpadDown));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(_sendCommand(RemoteCommand.dpadLeft));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(_sendCommand(RemoteCommand.dpadRight));
      return true;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.space) {
      unawaited(_sendCommand(RemoteCommand.dpadCenter));
      return true;
    }
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.backspace) {
      unawaited(_sendCommand(RemoteCommand.back));
      return true;
    }

    return false;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _textSyncDebounce?.cancel();
    _theaterIdleTimer?.cancel();
    _volumeAnimationTimer?.cancel();
    unawaited(_audioStreamSub?.cancel());
    if (_usingDirectVoice) {
      unawaited(_audioRecorder.stop());
      unawaited(AndroidTVRemote.stopVoiceSession());
    }
    _audioRecorder.dispose();
    AndroidTVRemote.setOnVolumeChanged(null);
    appSettings.removeListener(_handleSettingsChanged);
    HardwareKeyboard.instance.removeHandler(_handleHardwareKeyEvent);
    _textController.dispose();
    _deckController.dispose();
    _speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 760;
    return Scaffold(
      backgroundColor: _AppPalette.background,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          const _BackdropDecor(remote: true),
          Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _registerInteraction(),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      compact ? 8 : 10,
                      12,
                      compact ? 12 : 16,
                    ),
                    child: Column(
                      children: [
                        _buildTopBar(),
                        SizedBox(height: compact ? 8 : 12),
                        _buildMacroDock(),
                        SizedBox(height: compact ? 10 : 12),
                        _buildQuickAccessRow(),
                        SizedBox(height: compact ? 10 : 14),
                        Expanded(child: _buildDeckStage()),
                        SizedBox(height: compact ? 4 : 8),
                        _DeckDots(
                          activeIndex: _deckIndex,
                          count: 2,
                          onDotTap: (index) {
                            unawaited(
                              _deckController.animateToPage(
                                index,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                              ),
                            );
                          },
                        ),
                        if (_isListening || _usingDirectVoice) ...[
                          const SizedBox(height: 6),
                          Text(
                            _voiceStatus,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _AppPalette.mutedInk,
                              fontSize: 11,
                            ),
                          ),
                        ],
                        SizedBox(height: compact ? 10 : 14),
                        _buildBottomControls(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_showTheaterOverlay)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _registerInteraction,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: 1,
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.55),
                    alignment: Alignment.center,
                    child: const Text(
                      'Theater mode',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    final deviceName = appSettings.displayNameForDevice(widget.device);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SizedBox(
          width: 40,
          height: 40,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 26,
            icon: const Icon(Icons.settings, color: Colors.white),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(currentDevice: widget.device),
                ),
              );
            },
          ),
        ),
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Color(0xFF34C759),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 156),
              child: Text(
                deviceName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down,
              color: Colors.white,
              size: 18,
            ),
          ],
        ),
        SizedBox(
          width: 40,
          height: 40,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 26,
            icon: const Icon(
              Icons.power_settings_new,
              color: Color(0xFF59C36A),
            ),
            onPressed: () => _sendCommand(RemoteCommand.power),
          ),
        ),
      ],
    );
  }

  Widget _buildMacroDock() {
    final compact = MediaQuery.sizeOf(context).height < 760;
    final macros = appSettings.macros.take(8).toList(growable: false);
    final highlight = _isRecordingMacro ? _AppPalette.cherry : _AppPalette.mint;
    final subtitle = _isRecordingMacro
        ? '${_recordedMacroActions.length} step${_recordedMacroActions.length == 1 ? '' : 's'} captured'
        : macros.isEmpty
        ? 'Record your own one-tap TV scene.'
        : 'Tap a scene to replay it. Long-press to delete.';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 12,
        compact ? 10 : 12,
        compact ? 10 : 12,
        compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF151A21),
            const Color(0xFF161F20),
            const Color(0xFF1B1B24).withValues(alpha: 0.96),
          ],
        ),
        border: Border.all(
          color: highlight.withValues(alpha: _isRecordingMacro ? 0.58 : 0.22),
        ),
        boxShadow: [
          BoxShadow(
            color: highlight.withValues(alpha: _isRecordingMacro ? 0.18 : 0.08),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildMacroRecordButton(),
              SizedBox(width: compact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scene Macros',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 12 : 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.1,
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.56),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 10,
                  vertical: compact ? 5 : 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _isPlayingMacro ? 'Playing' : '${macros.length} saved',
                  style: TextStyle(
                    color: _isPlayingMacro
                        ? _AppPalette.sky
                        : _AppPalette.mutedInk,
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (!compact || macros.isNotEmpty || _isRecordingMacro) ...[
            SizedBox(height: compact ? 8 : 10),
            SizedBox(
              height: compact ? 30 : 34,
              child: macros.isEmpty && !_isRecordingMacro
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Try: open YouTube, volume up, then record it as "Workout".',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.40),
                          fontSize: compact ? 10 : 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    )
                  : ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        if (_isRecordingMacro) _buildRecordingMacroChip(),
                        for (final macro in macros) ...[
                          if (_isRecordingMacro || macro != macros.first)
                            const SizedBox(width: 8),
                          _buildSavedMacroChip(macro),
                        ],
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMacroRecordButton() {
    final compact = MediaQuery.sizeOf(context).height < 760;
    final active = _isRecordingMacro;
    return GestureDetector(
      onTap: () => unawaited(_toggleMacroRecording()),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: compact ? 36 : 40,
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            colors: active
                ? const [Color(0xFFFF6C5F), Color(0xFFFF9C7A)]
                : const [Color(0xFF4E8DFF), Color(0xFF56D0B3)],
          ),
          boxShadow: [
            BoxShadow(
              color: (active ? _AppPalette.cherry : _AppPalette.sky).withValues(
                alpha: 0.22,
              ),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              active ? Icons.stop_rounded : Icons.fiber_manual_record_rounded,
              size: compact ? 16 : 18,
              color: _AppPalette.background,
            ),
            SizedBox(width: compact ? 6 : 8),
            Text(
              active ? 'Save Scene' : 'Record Scene',
              style: TextStyle(
                color: _AppPalette.background,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordingMacroChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _AppPalette.cherry.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _AppPalette.cherry.withValues(alpha: 0.44)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 8,
            height: 8,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _AppPalette.cherry,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_recordedMacroActions.length} step${_recordedMacroActions.length == 1 ? '' : 's'}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSavedMacroChip(RemoteMacro macro) {
    final isPlaying = _playingMacroId == macro.id;
    return GestureDetector(
      onTap: () => unawaited(_playMacro(macro)),
      onLongPress: () => unawaited(_confirmDeleteMacro(macro)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPlaying ? Icons.waves_rounded : Icons.play_arrow_rounded,
              size: 14,
              color: isPlaying ? _AppPalette.sky : _AppPalette.mint,
            ),
            const SizedBox(width: 6),
            Text(
              macro.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showKeyboardSheet({bool openSearch = false}) async {
    if (openSearch) {
      await _openSearch(focusTextField: false);
    }
    if (!mounted) return;

    final focusNode = FocusNode(debugLabel: 'keyboardSheet');
    final sheetController = TextEditingController(text: _textController.text);
    if (mounted) {
      setState(() {
        _isKeyboardSheetOpen = true;
      });
    }

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _AppPalette.background.withValues(alpha: 0.98),
        builder: (context) {
          return SafeArea(
            child: Container(
              height: MediaQuery.of(context).size.height * 0.9,
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      iconSize: 28,
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Expanded(
                    child: TextField(
                      controller: sheetController,
                      focusNode: focusNode,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      onChanged: (value) {
                        _textController.value = sheetController.value;
                        _handleTextChanged(value);
                      },
                      onTap: () => _setVoiceStatus(
                        'Typing targets the active keyboard on the TV.',
                      ),
                      onSubmitted: (value) async {
                        _textController.value = sheetController.value;
                        await _handleTextSubmitted(value);
                      },
                      cursorColor: const Color(0xFF0A84FF),
                      cursorWidth: 3,
                      cursorHeight: 28,
                      maxLines: null,
                      minLines: 1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Search movies, shows, apps\nand more',
                        hintStyle: TextStyle(
                          color: Colors.grey,
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } finally {
      if (mounted) {
        _textController.value = sheetController.value;
      }
      sheetController.dispose();
      focusNode.dispose();
      if (mounted) {
        setState(() {
          _isKeyboardSheetOpen = false;
        });
      }
    }
  }

  Widget _buildDeckStage() {
    final navigationPage =
        appSettings.navigationLayout == RemoteNavigationLayout.touchpad
        ? _buildTouchpad()
        : _buildDpad();

    return SizedBox(
      width: double.infinity,
      child: PageView(
        controller: _deckController,
        physics: const NeverScrollableScrollPhysics(),
        onPageChanged: (index) {
          if (!mounted) return;
          setState(() {
            _deckIndex = index;
          });
        },
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: navigationPage,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _buildNumberPadPage(),
          ),
        ],
      ),
    );
  }

  Widget _buildTouchpad() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final panelWidth = constraints.maxWidth;
        final panelHeight = constraints.maxHeight;
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _sendCommand(RemoteCommand.dpadCenter),
            onPanStart: _handleTouchpadPanStart,
            onPanUpdate: _handleTouchpadPanUpdate,
            onPanEnd: _handleTouchpadPanEnd,
            onPanCancel: _handleTouchpadPanCancel,
            child: Container(
              width: panelWidth,
              height: panelHeight,
              decoration: BoxDecoration(
                color: const Color(0xFF2B2B2E),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 22,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF343437), Color(0xFF232326)],
                        ),
                      ),
                    ),
                  ),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 140),
                    opacity: _touchpadPressed ? 1 : 0,
                    child: Center(
                      child: Transform.translate(
                        offset: _touchpadThumbOffset,
                        child: const _TouchpadCursor(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDpad() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = MediaQuery.sizeOf(context).height < 760;
        final size = constraints.biggest.shortestSide.clamp(
          compact ? 244.0 : 220.0,
          compact ? 360.0 : 340.0,
        );
        return Center(
          child: SizedBox(
            width: size,
            height: size,
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF1E1F22),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Outer gradient ring
                  Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFFA04DFF), Color(0xFF4E8DFF)],
                        begin: Alignment.bottomLeft,
                        end: Alignment.topRight,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(
                        1.5,
                      ), // Gradient border thickness
                      child: Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF1E1F22),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: _RepeatIconButton(
                        icon: Icons.keyboard_arrow_up_rounded,
                        size: 42,
                        onPressed: () => _sendCommand(RemoteCommand.dpadUp),
                        onRepeat: appSettings.smoothPress
                            ? () => _sendCommand(
                                RemoteCommand.dpadUp,
                                haptic: false,
                              )
                            : null,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: _RepeatIconButton(
                        icon: Icons.keyboard_arrow_down_rounded,
                        size: 42,
                        onPressed: () => _sendCommand(RemoteCommand.dpadDown),
                        onRepeat: appSettings.smoothPress
                            ? () => _sendCommand(
                                RemoteCommand.dpadDown,
                                haptic: false,
                              )
                            : null,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: _RepeatIconButton(
                        icon: Icons.keyboard_arrow_left_rounded,
                        size: 42,
                        onPressed: () => _sendCommand(RemoteCommand.dpadLeft),
                        onRepeat: appSettings.smoothPress
                            ? () => _sendCommand(
                                RemoteCommand.dpadLeft,
                                haptic: false,
                              )
                            : null,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 24),
                      child: _RepeatIconButton(
                        icon: Icons.keyboard_arrow_right_rounded,
                        size: 42,
                        onPressed: () => _sendCommand(RemoteCommand.dpadRight),
                        onRepeat: appSettings.smoothPress
                            ? () => _sendCommand(
                                RemoteCommand.dpadRight,
                                haptic: false,
                              )
                            : null,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _sendCommand(RemoteCommand.dpadCenter),
                    child: Container(
                      width: size * 0.38,
                      height: size * 0.38,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFFA04DFF), Color(0xFF4E8DFF)],
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(1.5),
                        child: Container(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF2E2F32),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNumberPadPage() {
    const buttonLabels = <String>[
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      'TV',
      '0',
      'Menu',
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 2),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 9,
            crossAxisSpacing: 10,
            childAspectRatio: 1.96,
          ),
          itemCount: buttonLabels.length,
          itemBuilder: (context, index) {
            final label = buttonLabels[index];
            final outlined = label == 'TV' || label == 'Menu';
            return _buildNumberPadButton(
              label: label,
              outlined: outlined,
              onTap: () => _handleNumberPadTap(label),
            );
          },
        );
      },
    );
  }

  Future<void> _handleNumberPadTap(String label) async {
    switch (label) {
      case 'TV':
        await _sendCommand(RemoteCommand.tv);
        return;
      case 'Menu':
        await _sendCommand(RemoteCommand.menu);
        return;
      case '0':
        await _sendCommand(RemoteCommand.digit0);
        return;
      case '1':
        await _sendCommand(RemoteCommand.digit1);
        return;
      case '2':
        await _sendCommand(RemoteCommand.digit2);
        return;
      case '3':
        await _sendCommand(RemoteCommand.digit3);
        return;
      case '4':
        await _sendCommand(RemoteCommand.digit4);
        return;
      case '5':
        await _sendCommand(RemoteCommand.digit5);
        return;
      case '6':
        await _sendCommand(RemoteCommand.digit6);
        return;
      case '7':
        await _sendCommand(RemoteCommand.digit7);
        return;
      case '8':
        await _sendCommand(RemoteCommand.digit8);
        return;
      case '9':
        await _sendCommand(RemoteCommand.digit9);
        return;
      default:
        return;
    }
  }

  Widget _buildNumberPadButton({
    required String label,
    required bool outlined,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: outlined ? Colors.transparent : const Color(0xFF343438),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: outlined
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.transparent,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.95),
              fontSize: label.length == 1 ? 17 : 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExactAppShortcut(
    String label,
    Widget iconWidget,
    VoidCallback onTap,
  ) {
    final compact = MediaQuery.sizeOf(context).height < 760;
    final tileSize = compact ? 58.0 : 64.0;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: compact ? 60 : 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: tileSize, height: tileSize, child: iconWidget),
            SizedBox(height: compact ? 3 : 4),
            SizedBox(
              height: compact ? 16 : 18,
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 8 : 9,
                  height: 0.98,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAccessRow() {
    Widget buildApplicationsRow() {
      final compact = MediaQuery.sizeOf(context).height < 760;
      final apps = appSettings.quickApps;
      if (apps.isEmpty) {
        return const SizedBox.shrink();
      }
      return SizedBox(
        height: compact ? 78 : 86,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var index = 0; index < apps.length; index += 1) ...[
                _buildQuickAppTile(apps[index]),
                if (index != apps.length - 1) SizedBox(width: compact ? 8 : 10),
              ],
            ],
          ),
        ),
      );
    }

    switch (appSettings.quickAccessMode) {
      case QuickAccessMode.applications:
        return buildApplicationsRow();
      case QuickAccessMode.coloredButtons:
        return Row(
          children: [
            Expanded(
              child: _ColoredQuickButton(
                color: const Color(0xFFFF3B30),
                onTap: () => _sendCommand(RemoteCommand.red),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ColoredQuickButton(
                color: const Color(0xFF34C759),
                onTap: () => _sendCommand(RemoteCommand.green),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ColoredQuickButton(
                color: const Color(0xFFFFCC00),
                onTap: () => _sendCommand(RemoteCommand.yellow),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ColoredQuickButton(
                color: const Color(0xFF007AFF),
                onTap: () => _sendCommand(RemoteCommand.blue),
              ),
            ),
          ],
        );
      case QuickAccessMode.mediaButtons:
        return Row(
          children: [
            Expanded(
              child: _MediaQuickButton(
                icon: Icons.skip_previous_rounded,
                onTap: () => _sendCommand(RemoteCommand.previous),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MediaQuickButton(
                icon: Icons.fast_rewind_rounded,
                onTap: () => _sendCommand(RemoteCommand.rewind),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MediaQuickButton(
                icon: Icons.play_arrow_rounded,
                onTap: () => _sendCommand(RemoteCommand.playPause),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MediaQuickButton(
                icon: Icons.fast_forward_rounded,
                onTap: () => _sendCommand(RemoteCommand.fastForward),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MediaQuickButton(
                icon: Icons.skip_next_rounded,
                onTap: () => _sendCommand(RemoteCommand.next),
              ),
            ),
          ],
        );
      case QuickAccessMode.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildQuickAppTile(QuickAccessAppDefinition app) {
    return _buildExactAppShortcut(
      app.label,
      _buildQuickAppFace(app),
      () => _handleQuickAppTap(app),
    );
  }

  Widget _buildQuickAppFace(QuickAccessAppDefinition app) {
    BoxDecoration decoration;
    Widget child;

    switch (app.id) {
      case 'prime_video':
        decoration = BoxDecoration(
          color: const Color(0xFF2D8FFF),
          borderRadius: BorderRadius.circular(14),
        );
        child = const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'prime\nvideo',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.black,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                height: 0.9,
              ),
            ),
          ),
        );
        break;
      case 'jio_hotstar':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1B4CFF), Color(0xFFEF3CB5), Color(0xFF7D3BFF)],
          ),
          borderRadius: BorderRadius.circular(14),
        );
        child = const Center(
          child: Icon(
            Icons.auto_awesome_rounded,
            color: Colors.white,
            size: 28,
          ),
        );
        break;
      case 'sony_liv':
        decoration = BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF14092C), Color(0xFF04040A)],
          ),
          borderRadius: BorderRadius.circular(14),
        );
        child = const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF38D4FF),
                        Color(0xFFFFB800),
                        Color(0xFFFF4A7B),
                      ],
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                  ),
                  child: SizedBox(width: 34, height: 4),
                ),
                SizedBox(height: 8),
                Text(
                  'liv',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 0.9,
                  ),
                ),
              ],
            ),
          ),
        );
        break;
      case 'zee5':
        decoration = BoxDecoration(
          color: const Color(0xFF1B1B1F),
          borderRadius: BorderRadius.circular(14),
        );
        child = Stack(
          alignment: Alignment.center,
          children: [
            for (final color in const [
              Color(0xFF6253FF),
              Color(0xFFFFB54A),
              Color(0xFF00D4B0),
            ])
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color.withValues(alpha: 0.9)),
                ),
              ),
            const Text(
              'Z5',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );
        break;
      case 'apple_tv':
        decoration = BoxDecoration(
          color: const Color(0xFF1A1B1F),
          borderRadius: BorderRadius.circular(14),
        );
        child = const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tv_rounded, color: Colors.white, size: 16),
              SizedBox(width: 5),
              Text(
                'tv',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
        break;
      default:
        decoration = BoxDecoration(
          color: app.backgroundColor,
          borderRadius: BorderRadius.circular(14),
        );
        child = Center(
          child: app.icon != null
              ? Icon(app.icon, color: app.iconColor ?? app.textColor, size: 34)
              : Text(
                  app.monogram ?? app.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: app.textColor,
                    fontSize: app.monogram == 'N' ? 50 : 15,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        );
    }

    return Container(decoration: decoration, child: child);
  }

  Widget _buildBottomControls() {
    final compact = MediaQuery.sizeOf(context).height < 760;
    final stageToggleIcon = _deckIndex == 0
        ? Icons.dialpad_rounded
        : appSettings.navigationLayout == RemoteNavigationLayout.touchpad
        ? Icons.touch_app_rounded
        : Icons.control_camera_rounded;
    return SizedBox(
      height: compact ? 154 : 170,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _buildVolumePill(),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _BottomCircularButton(
                        icon: Icons.keyboard_alt_outlined,
                        onTap: () => _showKeyboardSheet(),
                      ),
                      SizedBox(width: compact ? 10 : 12),
                      _BottomCircularButton(
                        icon: Icons.home_outlined,
                        onTap: () => _sendCommand(RemoteCommand.home),
                      ),
                      SizedBox(width: compact ? 10 : 12),
                      _BottomCircularButton(
                        icon: stageToggleIcon,
                        onTap: () => unawaited(_toggleDeckPage()),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 10 : 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _BottomCircularButton(
                        icon: Icons.volume_off_outlined,
                        onTap: () => _sendCommand(RemoteCommand.volumeMute),
                      ),
                      SizedBox(width: compact ? 10 : 12),
                      _BottomCircularButton(
                        icon: _isListening ? Icons.graphic_eq : Icons.mic_none,
                        onTap: () => _startVoiceSearch(),
                        isActive: _isListening,
                      ),
                      SizedBox(width: compact ? 10 : 12),
                      _BottomCircularButton(
                        icon: Icons.keyboard_return_rounded,
                        onTap: () => _sendCommand(RemoteCommand.back),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          _buildChannelPill(),
        ],
      ),
    );
  }

  Widget _buildVolumePill() {
    final compact = MediaQuery.sizeOf(context).height < 760;
    final volumeState = _volumeState;
    final hasVolume = volumeState != null;
    final isMuted = volumeState?.muted == true;
    final isIncreasing = _volumeAnimationDirection > 0;
    final accent = isMuted
        ? const Color(0xFF818A99)
        : isIncreasing
        ? _AppPalette.sky
        : _AppPalette.cherry;
    final gradientColors = isMuted
        ? const [Color(0xFF6D7686), Color(0xFF49515E)]
        : isIncreasing
        ? const [Color(0xFF2F6FFF), Color(0xFF56D0B3)]
        : const [Color(0xFFFFA267), Color(0xFFFF765E)];
    final fillFraction = hasVolume
        ? _displayedVolumeFraction.clamp(0.0, 1.0)
        : 0.16;
    final displayedLevel = hasVolume ? volumeState.level.toString() : '--';

    return Container(
      width: compact ? 54 : 56,
      height: compact ? 154 : 170,
      decoration: BoxDecoration(
        color: const Color(0xFF2E2E31),
        borderRadius: BorderRadius.circular(compact ? 26 : 28),
        border: Border.all(
          color: _showVolumeAnimation
              ? accent.withValues(alpha: 0.48)
              : Colors.white.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: _showVolumeAnimation ? 0.24 : 0.08),
            blurRadius: _showVolumeAnimation ? 20 : 8,
            spreadRadius: _showVolumeAnimation ? 1.5 : 0,
            offset: Offset(
              0,
              _showVolumeAnimation ? (isIncreasing ? -6 : 6) : 4,
            ),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8.0, bottom: 6),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              scale: _showVolumeAnimation && isIncreasing ? 1.18 : 1,
              child: _RepeatIconButton(
                icon: Icons.add,
                size: 24,
                onPressed: () => _handleVolumeStep(1),
                onRepeat: appSettings.smoothPress
                    ? () => _handleVolumeStep(1, haptic: false)
                    : null,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final meterHeight = constraints.maxHeight;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF25272B),
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          height: meterHeight,
                          alignment: Alignment.bottomCenter,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: AnimatedAlign(
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.bottomCenter,
                              heightFactor: hasVolume
                                  ? math.max(22.0 / meterHeight, fillFraction)
                                  : fillFraction,
                              child: Container(
                                height: meterHeight,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: gradientColors,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      AnimatedSlide(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        offset: Offset(
                          0,
                          _showVolumeAnimation
                              ? 0
                              : isIncreasing
                              ? 0.18
                              : -0.18,
                        ),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 220),
                          opacity: _showVolumeAnimation ? 0.9 : 0,
                          child: Align(
                            alignment: isIncreasing
                                ? Alignment.topCenter
                                : Alignment.bottomCenter,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Icon(
                                isIncreasing
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                color: accent.withValues(alpha: 0.92),
                                size: 14,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            isMuted ? 'MUTE' : 'VOL',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: Text(
                              displayedLevel,
                              key: ValueKey<String>(
                                '$displayedLevel-${isMuted ? 'muted' : 'live'}',
                              ),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8.0),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              scale: _showVolumeAnimation && !isIncreasing ? 1.18 : 1,
              child: _RepeatIconButton(
                icon: Icons.remove,
                size: 24,
                onPressed: () => _handleVolumeStep(-1),
                onRepeat: appSettings.smoothPress
                    ? () => _handleVolumeStep(-1, haptic: false)
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChannelPill() {
    final compact = MediaQuery.sizeOf(context).height < 760;
    return Container(
      width: compact ? 54 : 56,
      height: compact ? 154 : 170,
      decoration: BoxDecoration(
        color: const Color(0xFF2E2E31),
        borderRadius: BorderRadius.circular(compact ? 26 : 28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: _RepeatIconButton(
              icon: Icons.keyboard_arrow_up,
              size: 28,
              onPressed: () => _sendCommand(RemoteCommand.channelUp),
              onRepeat: appSettings.smoothPress
                  ? () => _sendCommand(RemoteCommand.channelUp, haptic: false)
                  : null,
            ),
          ),
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'CH',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: _RepeatIconButton(
              icon: Icons.keyboard_arrow_down,
              size: 28,
              onPressed: () => _sendCommand(RemoteCommand.channelDown),
              onRepeat: appSettings.smoothPress
                  ? () => _sendCommand(RemoteCommand.channelDown, haptic: false)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _TouchpadCursor extends StatelessWidget {
  const _TouchpadCursor();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
    );
  }
}

class _SceneNameDialog extends StatefulWidget {
  final String initialName;

  const _SceneNameDialog({required this.initialName});

  @override
  State<_SceneNameDialog> createState() => _SceneNameDialogState();
}

class _SceneNameDialogState extends State<_SceneNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    Navigator.of(context).pop(trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF171B22),
      title: const Text(
        'Save Scene Macro',
        style: TextStyle(color: Colors.white),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: const TextStyle(color: Colors.white),
        cursorColor: _AppPalette.mint,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          hintText: 'Movie night',
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.35)),
          filled: true,
          fillColor: const Color(0xFF20252D),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: _AppPalette.mint,
            foregroundColor: _AppPalette.background,
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _RepeatIconButton extends StatefulWidget {
  final IconData icon;
  final Future<void> Function() onPressed;
  final Future<void> Function()? onRepeat;
  final double size;

  const _RepeatIconButton({
    required this.icon,
    required this.onPressed,
    this.onRepeat,
    this.size = 34,
  });

  @override
  State<_RepeatIconButton> createState() => _RepeatIconButtonState();
}

class _RepeatIconButtonState extends State<_RepeatIconButton> {
  Timer? _repeatTimer;

  void _startRepeat() {
    if (widget.onRepeat == null) {
      return;
    }
    _repeatTimer?.cancel();
    _repeatTimer = Timer.periodic(const Duration(milliseconds: 110), (_) {
      unawaited(widget.onRepeat!.call());
    });
  }

  void _stopRepeat() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => unawaited(widget.onPressed()),
      onLongPressStart: (_) => _startRepeat(),
      onLongPressEnd: (_) => _stopRepeat(),
      onLongPressCancel: _stopRepeat,
      child: Icon(widget.icon, color: Colors.white, size: widget.size),
    );
  }
}

class _MediaQuickButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _MediaQuickButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: const Color(0xFF2C2C2E),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: Colors.white, size: 24),
      ),
    );
  }
}

class _ColoredQuickButton extends StatelessWidget {
  final Color color;
  final VoidCallback onTap;

  const _ColoredQuickButton({required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: const Color(0xFF2C2C2E),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

class _BottomCircularButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool isActive;

  const _BottomCircularButton({
    required this.icon,
    required this.onTap,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 760;
    final buttonSize = compact ? 52.0 : 50.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: buttonSize,
        height: buttonSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isActive
              ? const Color(0xFF3886D3).withValues(alpha: 0.24)
              : const Color(0xFF2E2E31),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: Icon(
          icon,
          color: isActive ? const Color(0xFF63A6FF) : Colors.white,
          size: compact ? 24 : 23,
        ),
      ),
    );
  }
}

class RemoteCommand {
  static const dpadUp = 'dpad_up';
  static const dpadDown = 'dpad_down';
  static const dpadLeft = 'dpad_left';
  static const dpadRight = 'dpad_right';
  static const dpadCenter = 'dpad_center';
  static const enter = 'enter';
  static const home = 'home';
  static const back = 'back';
  static const menu = 'menu';
  static const playPause = 'play_pause';
  static const play = 'play';
  static const pause = 'pause';
  static const rewind = 'rewind';
  static const fastForward = 'fast_forward';
  static const next = 'next';
  static const previous = 'previous';
  static const volumeUp = 'volume_up';
  static const volumeDown = 'volume_down';
  static const volumeMute = 'volume_mute';
  static const channelUp = 'channel_up';
  static const channelDown = 'channel_down';
  static const digit0 = 'digit_0';
  static const digit1 = 'digit_1';
  static const digit2 = 'digit_2';
  static const digit3 = 'digit_3';
  static const digit4 = 'digit_4';
  static const digit5 = 'digit_5';
  static const digit6 = 'digit_6';
  static const digit7 = 'digit_7';
  static const digit8 = 'digit_8';
  static const digit9 = 'digit_9';
  static const power = 'power';
  static const tv = 'tv';
  static const guide = 'guide';
  static const search = 'search';
  static const voiceAssist = 'voice_assist';
  static const red = 'prog_red';
  static const green = 'prog_green';
  static const yellow = 'prog_yellow';
  static const blue = 'prog_blue';
}

class _DeckDots extends StatelessWidget {
  final int activeIndex;
  final int count;
  final ValueChanged<int>? onDotTap;

  const _DeckDots({
    required this.activeIndex,
    required this.count,
    this.onDotTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < count; index += 1) ...[
          GestureDetector(
            onTap: onDotTap == null ? null : () => onDotTap!(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: index == activeIndex
                    ? Colors.white
                    : _AppPalette.softInk,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          if (index != count - 1) const SizedBox(width: 6),
        ],
      ],
    );
  }
}

class _BackdropDecor extends StatelessWidget {
  final bool remote;

  const _BackdropDecor({this.remote = false});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF111418), Color(0xFF0D0F13)],
                ),
              ),
            ),
          ),
          Positioned(
            top: remote ? -70 : -110,
            left: -90,
            child: _GlowOrb(
              size: remote ? 220 : 280,
              color: _AppPalette.cherry.withValues(alpha: 0.12),
            ),
          ),
          Positioned(
            top: remote ? 120 : 240,
            right: -80,
            child: _GlowOrb(
              size: remote ? 210 : 240,
              color: _AppPalette.sky.withValues(alpha: 0.13),
            ),
          ),
          Positioned(
            bottom: remote ? 80 : -60,
            left: remote ? -40 : 30,
            child: _GlowOrb(
              size: remote ? 170 : 200,
              color: _AppPalette.mint.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;

  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, Colors.transparent]),
      ),
    );
  }
}

class _GradientActionButton extends StatelessWidget {
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;

  const _GradientActionButton({
    required this.label,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 17),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 16,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Settings ────────────────────────────────────────────────────────────────

class SettingsScreen extends StatelessWidget {
  final TVDevice currentDevice;

  const SettingsScreen({super.key, required this.currentDevice});

  void _openSecondarySettings(BuildContext context, Widget screen) {
    unawaited(
      InterstitialAdController.instance.showOnSecondaryNavigation(
        onContinue: () {
          if (!context.mounted) {
            return;
          }
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsScaffold(
      title: 'Settings',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          const _SettingsSectionTitle(label: 'Remote'),
          const SizedBox(height: 8),
          _SettingsMenuCard(
            children: [
              _SettingsMenuTile(
                title: 'Remote layout',
                subtitle: 'Touchpad, D-pad, and quick access options',
                onTap: () => _openSecondarySettings(
                  context,
                  const RemoteLayoutSettingsScreen(),
                ),
              ),
              _SettingsMenuTile(
                title: 'Remote behavior',
                subtitle: 'Haptics, smooth press, screen awake, theater mode',
                onTap: () => _openSecondarySettings(
                  context,
                  const RemoteBehaviorSettingsScreen(),
                ),
              ),
              _SettingsMenuTile(
                title: 'Manage applications',
                subtitle: 'Reorder and customize quick access apps',
                onTap: () => _openSecondarySettings(
                  context,
                  const ManageApplicationsScreen(),
                ),
              ),
              _SettingsMenuTile(
                title: 'Connected devices',
                subtitle: 'Nicknames for your paired TVs and boxes',
                isLast: true,
                onTap: () => _openSecondarySettings(
                  context,
                  ConnectedDevicesScreen(currentDevice: currentDevice),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const NativeTemplateAdCard(),
          const SizedBox(height: 32),
          const _SettingsSectionTitle(label: 'Application'),
          const SizedBox(height: 8),
          _SettingsMenuCard(
            children: [
              _SettingsActionTile(title: 'FAQ\'s', onTap: () {}),
              _SettingsActionTile(
                title: 'Share this app',
                icon: Icons.share_rounded,
                onTap: () {},
              ),
              _SettingsActionTile(
                title: 'Rate us',
                icon: Icons.star_border_rounded,
                onTap: () {},
              ),
              _SettingsActionTile(
                title: 'Feedback',
                icon: Icons.chat_bubble_outline_rounded,
                onTap: () {},
              ),
              _SettingsActionTile(
                title: 'Legal / Privacy policy',
                icon: Icons.description_outlined,
                onTap: () {},
              ),
              _SettingsActionTile(
                title: 'Activate Premium',
                icon: Icons.workspace_premium_rounded,
                isLast: true,
                onTap: () {},
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class RemoteLayoutSettingsScreen extends StatelessWidget {
  const RemoteLayoutSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appSettings,
      builder: (context, _) {
        return _SettingsScaffold(
          title: 'Settings',
          showBottomBanner: true,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _SettingsSectionTitle(label: 'Remote layout'),
              const SizedBox(height: 14),
              const Text(
                'Navigation',
                style: TextStyle(
                  color: _AppPalette.mutedInk,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              _LayoutOptionCard(
                title: 'Touchpad',
                subtitle: 'Swipe based touchpad, quick and convenient.',
                selected:
                    appSettings.navigationLayout ==
                    RemoteNavigationLayout.touchpad,
                onTap: () => appSettings.setNavigationLayout(
                  RemoteNavigationLayout.touchpad,
                ),
                preview: Container(
                  width: 104,
                  height: 80,
                  decoration: BoxDecoration(
                    color: const Color(0xFF6A6A6A),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(
                        Icons.arrow_upward_rounded,
                        size: 16,
                        color: Colors.white54,
                      ),
                      Transform.translate(
                        offset: const Offset(0, 24),
                        child: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 16,
                          color: Colors.white54,
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(-32, 0),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          size: 16,
                          color: Colors.white54,
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(32, 0),
                        child: const Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _LayoutOptionCard(
                title: 'D-pad',
                subtitle: 'Tap based control, as found on physical remote.',
                selected:
                    appSettings.navigationLayout == RemoteNavigationLayout.dpad,
                onTap: () => appSettings.setNavigationLayout(
                  RemoteNavigationLayout.dpad,
                ),
                preview: Container(
                  width: 104,
                  height: 80,
                  decoration: const BoxDecoration(color: Colors.transparent),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 80,
                        height: 80,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF4A4A4A),
                        ),
                      ),
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF383838),
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(0, -22),
                        child: const Icon(
                          Icons.keyboard_arrow_up_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(0, 22),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(-22, 0),
                        child: const Icon(
                          Icons.keyboard_arrow_left_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(22, 0),
                        child: const Icon(
                          Icons.keyboard_arrow_right_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Quick access',
                style: TextStyle(
                  color: _AppPalette.mutedInk,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              _LayoutOptionCard(
                title: 'Applications',
                subtitle:
                    'Easily open applications installed on your television',
                selected:
                    appSettings.quickAccessMode == QuickAccessMode.applications,
                onTap: () => appSettings.setQuickAccessMode(
                  QuickAccessMode.applications,
                ),
              ),
              const SizedBox(height: 12),
              _LayoutOptionCard(
                title: 'Colored Buttons',
                subtitle: 'Red, Green, Yellow and Blue buttons',
                selected:
                    appSettings.quickAccessMode ==
                    QuickAccessMode.coloredButtons,
                onTap: () => appSettings.setQuickAccessMode(
                  QuickAccessMode.coloredButtons,
                ),
              ),
              const SizedBox(height: 12),
              _LayoutOptionCard(
                title: 'Media Buttons',
                subtitle:
                    'Media previous, rewind, play/pause, fast forward and next buttons',
                selected:
                    appSettings.quickAccessMode == QuickAccessMode.mediaButtons,
                onTap: () => appSettings.setQuickAccessMode(
                  QuickAccessMode.mediaButtons,
                ),
              ),
              const SizedBox(height: 12),
              _LayoutOptionCard(
                title: 'None',
                subtitle: 'Size of the navigation will increase',
                selected: appSettings.quickAccessMode == QuickAccessMode.none,
                onTap: () =>
                    appSettings.setQuickAccessMode(QuickAccessMode.none),
              ),
            ],
          ),
        );
      },
    );
  }
}

class RemoteBehaviorSettingsScreen extends StatelessWidget {
  const RemoteBehaviorSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appSettings,
      builder: (context, _) {
        return _SettingsScaffold(
          title: 'Settings',
          showBottomBanner: true,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _SettingsSectionTitle(label: 'Remote behavior'),
              const SizedBox(height: 14),
              _BehaviorToggleTile(
                title: 'Haptic Feedback',
                subtitle:
                    'A light vibration feedback when remote buttons are pressed',
                value: appSettings.hapticFeedback,
                onChanged: appSettings.setHapticFeedback,
              ),
              const SizedBox(height: 14),
              _BehaviorToggleTile(
                title: 'Smooth Press',
                subtitle:
                    'Try to mimic physical remote natural behavior when you press and hold volume, channel and navigation keys',
                value: appSettings.smoothPress,
                onChanged: appSettings.setSmoothPress,
              ),
              const SizedBox(height: 14),
              _BehaviorToggleTile(
                title: 'Keep Screen Awake',
                subtitle:
                    'Your screen will stay on while using the remote so you do not need to keep unlocking it',
                value: appSettings.keepScreenAwake,
                onChanged: appSettings.setKeepScreenAwake,
              ),
              const SizedBox(height: 14),
              _BehaviorToggleTile(
                title: 'Theater Mode',
                subtitle:
                    'Dims the screen when idle to save battery and reduce glare while watching TV',
                value: appSettings.theaterMode,
                onChanged: appSettings.setTheaterMode,
              ),
            ],
          ),
        );
      },
    );
  }
}

class ManageApplicationsScreen extends StatelessWidget {
  const ManageApplicationsScreen({super.key});

  Future<void> _showAddSheet(BuildContext context) async {
    final addable = appSettings.addableApps;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1C1F26),
      builder: (context) {
        if (addable.isEmpty) {
          return const SafeArea(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'All available quick apps are already added.',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          );
        }
        return SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: addable.length,
            separatorBuilder: (_, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final app = addable[index];
              return Material(
                color: const Color(0xFF252932),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    Navigator.of(context).pop();
                    appSettings.addQuickApp(app.id);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        _QuickAppBadge(app: app),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            app.label.replaceAll('\n', ' '),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.add_circle_outline,
                          color: _AppPalette.sky,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appSettings,
      builder: (context, _) {
        final apps = appSettings.quickApps;
        return _SettingsScaffold(
          title: 'Settings',
          showBottomBanner: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                onPressed: () => _showAddSheet(context),
                icon: const Icon(
                  Icons.add_circle,
                  color: _AppPalette.sky,
                  size: 26,
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Manage applications',
                    style: TextStyle(
                      color: _AppPalette.mutedInk,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (apps.isEmpty)
                const Expanded(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'No quick access apps yet. Use the add button to build your app row.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _AppPalette.mutedInk,
                          fontSize: 16,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: apps.length,
                    onReorder: appSettings.reorderQuickApps,
                    itemBuilder: (context, index) {
                      final app = apps[index];
                      return Container(
                        key: ValueKey(app.id),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF252932),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: const Icon(
                                Icons.drag_handle_rounded,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(width: 10),
                            _QuickAppBadge(app: app),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                app.label.replaceAll('\n', ' '),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  appSettings.removeQuickApp(app.id),
                              icon: const Icon(
                                Icons.cancel,
                                color: Color(0xFFFF6B6B),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class ConnectedDevicesScreen extends StatefulWidget {
  final TVDevice currentDevice;

  const ConnectedDevicesScreen({super.key, required this.currentDevice});

  @override
  State<ConnectedDevicesScreen> createState() => _ConnectedDevicesScreenState();
}

class _ConnectedDevicesScreenState extends State<ConnectedDevicesScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(appSettings.upsertConnectedDevice(widget.currentDevice));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appSettings,
      builder: (context, _) {
        final devices = appSettings.devices;
        return _SettingsScaffold(
          title: 'Connected devices',
          showBottomBanner: true,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              const _SettingsSectionTitle(label: 'Connected devices'),
              const SizedBox(height: 12),
              if (devices.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text(
                    'No saved devices yet.',
                    style: TextStyle(color: _AppPalette.mutedInk, fontSize: 16),
                  ),
                ),
              for (final device in devices) ...[
                _ConnectedDeviceCard(
                  device: device,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditConnectedDeviceScreen(device: device),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        );
      },
    );
  }
}

class EditConnectedDeviceScreen extends StatefulWidget {
  final ConnectedDeviceInfo device;

  const EditConnectedDeviceScreen({super.key, required this.device});

  @override
  State<EditConnectedDeviceScreen> createState() =>
      _EditConnectedDeviceScreenState();
}

class _EditConnectedDeviceScreenState extends State<EditConnectedDeviceScreen> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.device.displayName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsScaffold(
      title: 'Connected devices',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.device.defaultName,
              style: const TextStyle(
                color: _AppPalette.mutedInk,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 48),
            const Center(
              child: Text(
                'Device nickname',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 34),
            TextField(
              controller: _controller,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                border: UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFE0A5E9), width: 2),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFE0A5E9), width: 2),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Color(0xFFE0A5E9), width: 2),
                ),
              ),
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: _GradientActionButton(
                    label: 'Delete',
                    colors: const [Color(0xFFFF5A5F), Color(0xFFFF7A59)],
                    onTap: () async {
                      await appSettings.removeConnectedDevice(widget.device.id);
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _GradientActionButton(
                    label: 'Update',
                    colors: const [Color(0xFFA04DFF), Color(0xFF4E8DFF)],
                    onTap: () async {
                      await appSettings.renameConnectedDevice(
                        widget.device.id,
                        _controller.text.trim(),
                      );
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsScaffold extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final bool showBottomBanner;

  const _SettingsScaffold({
    required this.title,
    required this.child,
    this.trailing,
    this.showBottomBanner = false,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _AppPalette.background,
      body: Stack(
        children: [
          const _BackdropDecor(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ...?trailing == null ? null : <Widget>[trailing!],
                    ],
                  ),
                ),
                Expanded(child: child),
                if (showBottomBanner)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return AdaptiveBannerAdPanel(
                          maxWidth: constraints.maxWidth,
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSectionTitle extends StatelessWidget {
  final String label;

  const _SettingsSectionTitle({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _AppPalette.mutedInk,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _SettingsMenuCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsMenuCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1C1F26),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(children: children),
    );
  }
}

class _SettingsMenuTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isLast;

  const _SettingsMenuTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.vertical(
            bottom: isLast ? const Radius.circular(18) : Radius.zero,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: _AppPalette.softInk,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: _AppPalette.softInk),
              ],
            ),
          ),
        ),
        if (!isLast)
          Divider(
            height: 1,
            indent: 18,
            endIndent: 18,
            color: _AppPalette.border.withValues(alpha: 0.5),
          ),
      ],
    );
  }
}

class _LayoutOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? preview;

  const _LayoutOptionCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.preview,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: const Color(0xFF24262B),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? _AppPalette.sky : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: _AppPalette.softInk,
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            if (preview != null) ...[
              const SizedBox(width: 12),
              preview!,
              const SizedBox(width: 16),
            ] else
              const SizedBox(width: 16),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? _AppPalette.sky : Colors.white54,
                  width: 2,
                ),
              ),
              child: selected
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: _AppPalette.sky,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  final String title;
  final IconData? icon;
  final VoidCallback onTap;
  final bool isLast;

  const _SettingsActionTile({
    required this.title,
    this.icon,
    required this.onTap,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    var titleColor = Colors.white;
    if (title == 'Activate Premium') {
      titleColor = const Color(0xFFFFCC00);
    }
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.vertical(
            top: title == 'FAQ\'s' ? const Radius.circular(18) : Radius.zero,
            bottom: isLast ? const Radius.circular(18) : Radius.zero,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (icon != null)
                  Icon(icon, color: _AppPalette.softInk, size: 22)
                else
                  const Icon(Icons.chevron_right, color: _AppPalette.softInk),
              ],
            ),
          ),
        ),
        if (!isLast)
          Divider(
            height: 1,
            indent: 18,
            endIndent: 18,
            color: _AppPalette.border.withValues(alpha: 0.5),
          ),
      ],
    );
  }
}

class _BehaviorToggleTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final Future<void> Function(bool) onChanged;

  const _BehaviorToggleTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1F26),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: _AppPalette.softInk,
                    fontSize: 14,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: const Color(0xFF37D467),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: Colors.white24,
            onChanged: (value) {
              unawaited(onChanged(value));
            },
          ),
        ],
      ),
    );
  }
}

class _ConnectedDeviceCard extends StatelessWidget {
  final ConnectedDeviceInfo device;
  final VoidCallback onTap;

  const _ConnectedDeviceCard({required this.device, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF24262B),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white54, width: 1.5),
            ),
            child: const Icon(Icons.tv_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.displayName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  device.subtitle,
                  style: const TextStyle(
                    color: _AppPalette.softInk,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFF1A1B1F),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: const Text('Edit'),
          ),
        ],
      ),
    );
  }
}

class _QuickAppBadge extends StatelessWidget {
  final QuickAccessAppDefinition app;

  const _QuickAppBadge({required this.app});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: app.backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: app.icon != null
            ? Icon(app.icon, color: app.iconColor ?? app.textColor, size: 22)
            : Text(
                app.monogram ?? app.label.substring(0, 1),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: app.textColor,
                  fontWeight: FontWeight.w800,
                  fontSize: app.monogram == 'N' ? 26 : 13,
                ),
              ),
      ),
    );
  }
}
