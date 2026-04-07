import 'dart:convert';

import 'package:android_tv_remote_package/models/tv_device.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

enum RemoteNavigationLayout { touchpad, dpad }

enum QuickAccessMode { applications, coloredButtons, mediaButtons, none }

class QuickAccessAppDefinition {
  final String id;
  final String label;
  final String? monogram;
  final IconData? icon;
  final String action;
  final Color backgroundColor;
  final Color textColor;
  final Color? iconColor;

  const QuickAccessAppDefinition({
    required this.id,
    required this.label,
    required this.action,
    required this.backgroundColor,
    required this.textColor,
    this.monogram,
    this.icon,
    this.iconColor,
  });
}

class ConnectedDeviceInfo {
  final String id;
  final String defaultName;
  final String subtitle;
  final String nickname;

  const ConnectedDeviceInfo({
    required this.id,
    required this.defaultName,
    required this.subtitle,
    required this.nickname,
  });

  String get displayName {
    final trimmed = nickname.trim();
    return trimmed.isEmpty ? defaultName : trimmed;
  }

  ConnectedDeviceInfo copyWith({
    String? defaultName,
    String? subtitle,
    String? nickname,
  }) {
    return ConnectedDeviceInfo(
      id: id,
      defaultName: defaultName ?? this.defaultName,
      subtitle: subtitle ?? this.subtitle,
      nickname: nickname ?? this.nickname,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'defaultName': defaultName,
      'subtitle': subtitle,
      'nickname': nickname,
    };
  }

  factory ConnectedDeviceInfo.fromJson(Map<String, dynamic> json) {
    return ConnectedDeviceInfo(
      id: json['id'] as String? ?? '',
      defaultName: json['defaultName'] as String? ?? 'Android TV',
      subtitle: json['subtitle'] as String? ?? '',
      nickname: json['nickname'] as String? ?? '',
    );
  }
}

class RemoteMacro {
  final String id;
  final String name;
  final List<String> actions;

  const RemoteMacro({
    required this.id,
    required this.name,
    required this.actions,
  });

  RemoteMacro copyWith({String? id, String? name, List<String>? actions}) {
    return RemoteMacro(
      id: id ?? this.id,
      name: name ?? this.name,
      actions: actions ?? this.actions,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{'id': id, 'name': name, 'actions': actions};
  }

  factory RemoteMacro.fromJson(Map<String, dynamic> json) {
    return RemoteMacro(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'New scene',
      actions: (json['actions'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .toList(growable: false),
    );
  }
}

class AppSettingsController extends ChangeNotifier {
  static const String _navigationKey = 'settings.navigationLayout';
  static const String _quickAccessModeKey = 'settings.quickAccessMode';
  static const String _hapticKey = 'settings.hapticFeedback';
  static const String _smoothPressKey = 'settings.smoothPress';
  static const String _keepAwakeKey = 'settings.keepScreenAwake';
  static const String _theaterModeKey = 'settings.theaterMode';
  static const String _quickAppsKey = 'settings.quickApps';
  static const String _devicesKey = 'settings.devices';
  static const String _macrosKey = 'settings.macros';

  SharedPreferences? _prefs;

  RemoteNavigationLayout _navigationLayout = RemoteNavigationLayout.dpad;
  QuickAccessMode _quickAccessMode = QuickAccessMode.applications;
  bool _hapticFeedback = true;
  bool _smoothPress = true;
  bool _keepScreenAwake = true;
  bool _theaterMode = false;
  List<String> _quickAppIds = <String>[
    'prime_video',
    'jio_hotstar',
    'sony_liv',
    'zee5',
    'apple_tv',
  ];
  final List<ConnectedDeviceInfo> _devices = <ConnectedDeviceInfo>[];
  final List<RemoteMacro> _macros = <RemoteMacro>[];

  RemoteNavigationLayout get navigationLayout => _navigationLayout;
  QuickAccessMode get quickAccessMode => _quickAccessMode;
  bool get hapticFeedback => _hapticFeedback;
  bool get smoothPress => _smoothPress;
  bool get keepScreenAwake => _keepScreenAwake;
  bool get theaterMode => _theaterMode;
  List<ConnectedDeviceInfo> get devices =>
      List<ConnectedDeviceInfo>.unmodifiable(_devices);
  List<RemoteMacro> get macros => List<RemoteMacro>.unmodifiable(_macros);

  List<QuickAccessAppDefinition> get quickApps {
    return _quickAppIds
        .map(appDefinitionById)
        .whereType<QuickAccessAppDefinition>()
        .toList(growable: false);
  }

  List<QuickAccessAppDefinition> get availableApps {
    return _appCatalog.values.toList(growable: false);
  }

  List<QuickAccessAppDefinition> get addableApps {
    final selected = _quickAppIds.toSet();
    return availableApps.where((app) => !selected.contains(app.id)).toList();
  }

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final prefs = _prefs!;

    _navigationLayout = _navigationFromName(prefs.getString(_navigationKey));
    _quickAccessMode = _quickAccessModeFromName(
      prefs.getString(_quickAccessModeKey),
    );
    _hapticFeedback = prefs.getBool(_hapticKey) ?? true;
    _smoothPress = prefs.getBool(_smoothPressKey) ?? true;
    _keepScreenAwake = prefs.getBool(_keepAwakeKey) ?? true;
    _theaterMode = prefs.getBool(_theaterModeKey) ?? false;

    final savedQuickApps = prefs.getStringList(_quickAppsKey);
    if (savedQuickApps != null && savedQuickApps.isNotEmpty) {
      _quickAppIds = savedQuickApps
          .where(_appCatalog.containsKey)
          .toList(growable: true);
      if (_quickAppIds.isEmpty) {
        _quickAppIds = <String>[
          'prime_video',
          'jio_hotstar',
          'sony_liv',
          'zee5',
          'apple_tv',
        ];
      } else if (_quickAppIds.length == 4 &&
          _quickAppIds.join(',') == 'netflix,youtube,prime_video,disney_plus') {
        _quickAppIds = <String>[
          'prime_video',
          'jio_hotstar',
          'sony_liv',
          'zee5',
          'apple_tv',
        ];
      }
    }

    final rawDevices = prefs.getString(_devicesKey);
    if (rawDevices != null && rawDevices.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDevices) as List<dynamic>;
        _devices
          ..clear()
          ..addAll(
            decoded.whereType<Map<dynamic, dynamic>>().map(
              (item) =>
                  ConnectedDeviceInfo.fromJson(Map<String, dynamic>.from(item)),
            ),
          );
      } catch (_) {
        _devices.clear();
      }
    }

    final rawMacros = prefs.getString(_macrosKey);
    if (rawMacros != null && rawMacros.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMacros) as List<dynamic>;
        _macros
          ..clear()
          ..addAll(
            decoded
                .whereType<Map<dynamic, dynamic>>()
                .map(
                  (item) =>
                      RemoteMacro.fromJson(Map<String, dynamic>.from(item)),
                )
                .where((item) => item.id.isNotEmpty && item.actions.isNotEmpty),
          );
      } catch (_) {
        _macros.clear();
      }
    }

    await WakelockPlus.toggle(enable: _keepScreenAwake);
    await prefs.remove('settings.lastConnectedId');
  }

  QuickAccessAppDefinition? appDefinitionById(String id) => _appCatalog[id];

  ConnectedDeviceInfo? infoForDevice(TVDevice device) {
    final id = deviceId(device);
    for (final item in _devices) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  String displayNameForDevice(TVDevice device) {
    return infoForDevice(device)?.displayName ?? device.name;
  }

  String deviceId(TVDevice device) {
    return '${device.hostname}|${device.ipAddress}';
  }

  Future<void> setNavigationLayout(RemoteNavigationLayout value) async {
    if (_navigationLayout == value) {
      return;
    }
    _navigationLayout = value;
    notifyListeners();
    await _prefs?.setString(_navigationKey, value.name);
  }

  Future<void> setQuickAccessMode(QuickAccessMode value) async {
    if (_quickAccessMode == value) {
      return;
    }
    _quickAccessMode = value;
    notifyListeners();
    await _prefs?.setString(_quickAccessModeKey, value.name);
  }

  Future<void> setHapticFeedback(bool value) async {
    if (_hapticFeedback == value) {
      return;
    }
    _hapticFeedback = value;
    notifyListeners();
    await _prefs?.setBool(_hapticKey, value);
  }

  Future<void> setSmoothPress(bool value) async {
    if (_smoothPress == value) {
      return;
    }
    _smoothPress = value;
    notifyListeners();
    await _prefs?.setBool(_smoothPressKey, value);
  }

  Future<void> setKeepScreenAwake(bool value) async {
    if (_keepScreenAwake == value) {
      return;
    }
    _keepScreenAwake = value;
    notifyListeners();
    await WakelockPlus.toggle(enable: value);
    await _prefs?.setBool(_keepAwakeKey, value);
  }

  Future<void> setTheaterMode(bool value) async {
    if (_theaterMode == value) {
      return;
    }
    _theaterMode = value;
    notifyListeners();
    await _prefs?.setBool(_theaterModeKey, value);
  }

  Future<void> addQuickApp(String id) async {
    if (!_appCatalog.containsKey(id) || _quickAppIds.contains(id)) {
      return;
    }
    _quickAppIds.add(id);
    notifyListeners();
    await _prefs?.setStringList(_quickAppsKey, _quickAppIds);
  }

  Future<void> removeQuickApp(String id) async {
    if (!_quickAppIds.remove(id)) {
      return;
    }
    notifyListeners();
    await _prefs?.setStringList(_quickAppsKey, _quickAppIds);
  }

  Future<void> reorderQuickApps(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= _quickAppIds.length ||
        newIndex < 0 ||
        newIndex > _quickAppIds.length) {
      return;
    }
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    final item = _quickAppIds.removeAt(oldIndex);
    _quickAppIds.insert(newIndex, item);
    notifyListeners();
    await _prefs?.setStringList(_quickAppsKey, _quickAppIds);
  }

  Future<void> upsertConnectedDevice(TVDevice device) async {
    final id = deviceId(device);
    final existingIndex = _devices.indexWhere((item) => item.id == id);
    final updated = ConnectedDeviceInfo(
      id: id,
      defaultName: device.name,
      subtitle: device.ipAddress,
      nickname: existingIndex >= 0 ? _devices[existingIndex].nickname : '',
    );

    if (existingIndex >= 0) {
      _devices[existingIndex] = updated;
    } else {
      _devices.insert(0, updated);
    }
    notifyListeners();
    await _persistDevices();
  }

  Future<void> renameConnectedDevice(String id, String nickname) async {
    final index = _devices.indexWhere((item) => item.id == id);
    if (index < 0) {
      return;
    }
    _devices[index] = _devices[index].copyWith(nickname: nickname);
    notifyListeners();
    await _persistDevices();
  }

  Future<void> removeConnectedDevice(String id) async {
    _devices.removeWhere((item) => item.id == id);
    notifyListeners();
    await _persistDevices();
  }

  Future<void> saveMacro(RemoteMacro macro) async {
    final trimmedName = macro.name.trim();
    final sanitized = macro.copyWith(
      name: trimmedName.isEmpty ? 'New scene' : trimmedName,
      actions: macro.actions
          .where((item) => item.trim().isNotEmpty)
          .toList(growable: false),
    );
    if (sanitized.actions.isEmpty) {
      return;
    }

    final existingIndex = _macros.indexWhere((item) => item.id == sanitized.id);
    if (existingIndex >= 0) {
      _macros[existingIndex] = sanitized;
    } else {
      _macros.insert(0, sanitized);
    }

    notifyListeners();
    await _persistMacros();
  }

  Future<void> removeMacro(String id) async {
    _macros.removeWhere((item) => item.id == id);
    notifyListeners();
    await _persistMacros();
  }

  Future<void> _persistDevices() async {
    final raw = jsonEncode(
      _devices.map((device) => device.toJson()).toList(growable: false),
    );
    await _prefs?.setString(_devicesKey, raw);
  }

  Future<void> _persistMacros() async {
    final raw = jsonEncode(
      _macros.map((macro) => macro.toJson()).toList(growable: false),
    );
    await _prefs?.setString(_macrosKey, raw);
  }

  RemoteNavigationLayout _navigationFromName(String? raw) {
    return RemoteNavigationLayout.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => RemoteNavigationLayout.dpad,
    );
  }

  QuickAccessMode _quickAccessModeFromName(String? raw) {
    return QuickAccessMode.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => QuickAccessMode.applications,
    );
  }
}

const Map<String, QuickAccessAppDefinition> _appCatalog =
    <String, QuickAccessAppDefinition>{
      'netflix': QuickAccessAppDefinition(
        id: 'netflix',
        label: 'Netflix',
        monogram: 'N',
        action: 'launch:com.netflix.ninja',
        backgroundColor: Color(0xFFB91C1C),
        textColor: Colors.white,
      ),
      'youtube': QuickAccessAppDefinition(
        id: 'youtube',
        label: 'YouTube',
        icon: Icons.play_arrow_rounded,
        iconColor: Colors.white,
        action: 'launch:com.google.android.youtube.tv',
        backgroundColor: Color(0xFFEA4335),
        textColor: Colors.white,
      ),
      'prime_video': QuickAccessAppDefinition(
        id: 'prime_video',
        label: 'Prime Video',
        monogram: 'prime',
        action: 'launch:com.amazon.amazonvideo.livingroom',
        backgroundColor: Color(0xFF5E8FCE),
        textColor: Colors.white,
      ),
      'disney_plus': QuickAccessAppDefinition(
        id: 'disney_plus',
        label: 'Disney+',
        monogram: 'D+',
        action: 'launch:com.disney.disneyplus',
        backgroundColor: Color(0xFF244E79),
        textColor: Colors.white,
      ),
      'jio_hotstar': QuickAccessAppDefinition(
        id: 'jio_hotstar',
        label: 'JioHotstar',
        monogram: 'Jio',
        action: 'launch:in.startv.hotstar',
        backgroundColor: Color(0xFF824FD6),
        textColor: Colors.white,
      ),
      'sony_liv': QuickAccessAppDefinition(
        id: 'sony_liv',
        label: 'Sony LIV',
        monogram: 'LIV',
        action: 'launch:com.sonyliv',
        backgroundColor: Color(0xFF5C48D8),
        textColor: Colors.white,
      ),
      'zee5': QuickAccessAppDefinition(
        id: 'zee5',
        label: 'ZEE5',
        monogram: 'Z5',
        action: 'launch:com.graymatrix.did',
        backgroundColor: Color(0xFF3B3B50),
        textColor: Colors.white,
      ),
      'apple_tv': QuickAccessAppDefinition(
        id: 'apple_tv',
        label: 'Apple TV',
        monogram: 'tv',
        action: 'launch:com.apple.atve.androidtv.appletv',
        backgroundColor: Color(0xFF1E1F24),
        textColor: Colors.white,
      ),
      'hbo_max': QuickAccessAppDefinition(
        id: 'hbo_max',
        label: 'Max',
        monogram: 'HBO',
        action: 'launch:com.wbd.stream',
        backgroundColor: Color(0xFF2C245D),
        textColor: Colors.white,
      ),
    };
