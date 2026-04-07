import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:path_provider/path_provider.dart';

import '../models/tv_device.dart';
import 'discovery_service_multicast.dart';

class DartRemoteClient {
  final TVDiscoveryService _discoveryService = TVDiscoveryService();

  static const int _pairingStatusOk = 200;
  static const int _pairingProtocolVersion = 2;
  static const int _encodingHexadecimal = 3;
  static const int _roleInput = 1;
  static const int _remoteDirectionShort = 3;
  static const int _voiceChunkMinBytes = 8192;
  static const int _voiceChunkMaxBytes = 20 * 1024;
  static const int _requestedFeatures =
      1 | // ping
      2 | // keys
      4 | // ime
      8 | // voice
      32 | // power
      64 | // volume
      512; // app links

  SecureSocket? _pairingSocket;
  SecureSocket? _controlSocket;
  SecurityContext? _context;
  StreamSubscription<List<int>>? _pairingSocketSub;
  StreamSubscription<List<int>>? _controlSocketSub;
  final List<int> _pairingBuffer = <int>[];
  final List<int> _controlBuffer = <int>[];

  String? _host;
  int _controlPort = 6466;
  int _activeFeatures = _requestedFeatures;
  int _imeCounter = 0;
  int _imeFieldCounter = 0;
  bool _imeVisible = false;
  String? _clientCertificatePem;
  String _lastTransportText = '';
  int? _voiceSessionId;
  final List<int> _voiceSamplesBuffer = <int>[];
  bool _voiceFlushInProgress = false;
  bool _voiceSessionOpen = false;
  bool _voiceSessionStarting = false;

  Completer<void>? _pairingStartedCompleter;
  Completer<void>? _pairingFinishedCompleter;
  Completer<void>? _remoteReadyCompleter;
  Completer<void>? _imeReadyCompleter;
  Completer<int>? _voiceBeginCompleter;
  Completer<void>? _voiceFlushCompleter;

  Function(String)? _onStatus;
  void Function(RemoteVolumeState)? _onVolumeChanged;
  RemoteVolumeState? _lastVolumeState;

  void setOnVolumeChanged(void Function(RemoteVolumeState)? onChanged) {
    _onVolumeChanged = onChanged;
    final lastVolumeState = _lastVolumeState;
    if (onChanged != null && lastVolumeState != null) {
      onChanged(lastVolumeState);
    }
  }

  Future<Map<String, dynamic>> generateCertificates() async {
    try {
      Directory dir;
      try {
        dir = await getApplicationDocumentsDirectory();
      } catch (_) {
        dir = Directory.systemTemp;
      }

      final certFile = File('${dir.path}/android_tv_remote_cert.pem');
      final keyFile = File('${dir.path}/android_tv_remote_key.pem');

      if (await certFile.exists() && await keyFile.exists()) {
        final certPem = await certFile.readAsString();
        final keyPem = await keyFile.readAsString();
        _clientCertificatePem = certPem;
        _context = _buildContext(certPem, keyPem);
        return {
          'success': true,
          'derPath': certFile.path,
          'pkcs12Path': keyFile.path,
        };
      }

      final keyPair = CryptoUtils.generateRSAKeyPair();
      final privateKey = keyPair.privateKey as RSAPrivateKey;
      final publicKey = keyPair.publicKey as RSAPublicKey;

      final csr = X509Utils.generateRsaCsrPem(
        {'CN': 'android_tv_remote'},
        privateKey,
        publicKey,
      );

      final certPem = X509Utils.generateSelfSignedCertificate(
        privateKey,
        csr,
        1825,
      );
      final keyPem = CryptoUtils.encodeRSAPrivateKeyToPem(privateKey);

      try {
        await certFile.writeAsString(certPem);
        await keyFile.writeAsString(keyPem);
      } catch (_) {
        // In-memory certificates are enough for the TLS handshake.
      }

      _clientCertificatePem = certPem;
      _context = _buildContext(certPem, keyPem);

      return {
        'success': true,
        'derPath': certFile.path,
        'pkcs12Path': keyFile.path,
      };
    } catch (e) {
      return {'success': false, 'error': 'Certificate generation failed: $e'};
    }
  }

  SecurityContext _buildContext(String certPem, String keyPem) {
    final context = SecurityContext(withTrustedRoots: true);
    context.useCertificateChainBytes(utf8.encode(certPem));
    context.usePrivateKeyBytes(utf8.encode(keyPem));
    return context;
  }

  Future<bool> startDiscovery({
    required Function(List<TVDevice>) onDevices,
  }) async {
    try {
      final devices = await _discoveryService.discoverDevices(
        timeoutSeconds: 10,
      );
      onDevices(devices);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> connect({
    required String host,
    required int port,
    int controlPort = 6466,
  }) async {
    try {
      await disconnect();
      _host = host;
      _controlPort = controlPort;
      _activeFeatures = _requestedFeatures;
      _pairingSocket = await _openSocket(host, port);
      _startPairingReader();
      return true;
    } catch (_) {
      await disconnect();
      return false;
    }
  }

  Future<bool> startPairing({
    required Function(String) onPin,
    required Function(String) onStatus,
  }) async {
    _onStatus = onStatus;
    try {
      onStatus('CONNECTING');
      _pairingStartedCompleter = Completer<void>();

      final sent = await _sendPairingMessage(_createPairingRequestMessage());
      if (!sent) {
        onStatus('FAILED');
        return false;
      }

      await _pairingStartedCompleter!.future.timeout(
        const Duration(seconds: 30),
      );
      onStatus('WAITING_PIN');
      return true;
    } catch (_) {
      onStatus('FAILED');
      return false;
    } finally {
      _pairingStartedCompleter = null;
    }
  }

  Future<bool> sendPin(String pin) async {
    try {
      final normalizedPin = pin.trim().toUpperCase();
      if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(normalizedPin)) {
        _onStatus?.call('FAILED');
        return false;
      }

      final secret = _buildPairingSecret(normalizedPin);
      _pairingFinishedCompleter = Completer<void>();

      final sent = await _sendPairingMessage(_createSecretMessage(secret));
      if (!sent) {
        _onStatus?.call('FAILED');
        return false;
      }

      await _pairingFinishedCompleter!.future.timeout(
        const Duration(seconds: 10),
      );

      final host = _host;
      if (host == null) {
        _onStatus?.call('FAILED');
        return false;
      }

      _remoteReadyCompleter = Completer<void>();
      _controlSocket = await _openSocket(host, _controlPort);
      _startControlReader();
      await _remoteReadyCompleter!.future.timeout(const Duration(seconds: 10));

      _onStatus?.call('SUCCESS');
      return true;
    } catch (_) {
      _onStatus?.call('FAILED');
      return false;
    } finally {
      _pairingFinishedCompleter = null;
      _remoteReadyCompleter = null;
    }
  }

  Future<bool> sendCommand(String command) async {
    final keycode = _commandToKeycode(command);
    if (keycode == null) return false;
    return _sendControlMessage(_createKeycodeMessage(keycode));
  }

  Future<bool> launchApp(String appLinkOrPackage) async {
    if (_controlSocket == null || (_activeFeatures & 512) != 512) {
      return false;
    }

    final normalized = appLinkOrPackage.trim();
    if (normalized.isEmpty) {
      return false;
    }

    final launchLink =
        normalized.contains('://')
            ? normalized
            : 'market://launch?id=$normalized';
    return _sendControlMessage(_createAppLinkLaunchMessage(launchLink));
  }

  Future<bool> sendText(String text) async {
    final sanitized = _normalizeRemoteText(text, trim: false);
    if (sanitized.isEmpty) return false;

    return syncText(sanitized);
  }

  Future<bool> syncText(String text) async {
    final normalized = _normalizeRemoteText(text, trim: false);
    if (normalized == _lastTransportText) {
      return true;
    }

    final shouldUseIme =
        _imeVisible || _shouldPreferImeTextInjection(normalized);
    if (shouldUseIme) {
      final sent = _imeVisible
          ? await _sendControlMessage(
              _createTextInputMessage(
                normalized,
                imeCounter: _imeCounter,
                imeFieldCounter: _imeFieldCounter,
              ),
            )
          : await _syncTextWithSyntheticIme(
              fromText: _lastTransportText,
              toText: normalized,
            );
      if (sent) {
        _lastTransportText = normalized;
        return true;
      }
    }

    final sent = await _syncTextWithKeycodes(
      fromText: _lastTransportText,
      toText: normalized,
    );
    if (sent) {
      _lastTransportText = normalized;
    }
    return sent;
  }

  Future<bool> prepareSearch() async {
    if (_imeVisible) {
      return true;
    }

    _imeReadyCompleter = Completer<void>();
    final opened = await sendCommand('search');
    if (!opened) {
      _imeReadyCompleter = null;
      return false;
    }

    _lastTransportText = '';
    try {
      await _imeReadyCompleter!.future.timeout(const Duration(seconds: 2));
      return true;
    } catch (_) {
      // Many TVs open search but never emit IME-ready callbacks. In that case,
      // we still want to allow synthetic text entry into the newly opened UI.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      return true;
    } finally {
      _imeReadyCompleter = null;
    }
  }

  Future<bool> startVoiceSession() async {
    if (_controlSocket == null ||
        (_activeFeatures & 8) != 8 ||
        _voiceSessionStarting ||
        _voiceSessionOpen) {
      return false;
    }

    _voiceSessionStarting = true;
    await stopVoiceSession();
    _voiceBeginCompleter = Completer<int>();
    final opened = await sendCommand('search');
    if (!opened) {
      _voiceBeginCompleter = null;
      _voiceSessionStarting = false;
      return false;
    }

    try {
      final sessionId = await _voiceBeginCompleter!.future.timeout(
        const Duration(seconds: 2),
      );
      final acknowledged = await _sendControlMessage(
        _createVoiceBeginMessage(sessionId),
      );
      if (!acknowledged) {
        _resetVoiceState(completePending: false);
        return false;
      }
      _voiceSessionId = sessionId;
      _voiceSessionOpen = true;
      return true;
    } catch (_) {
      _resetVoiceState(completePending: false);
      return false;
    } finally {
      _voiceSessionStarting = false;
      _voiceBeginCompleter = null;
    }
  }

  Future<bool> sendVoiceAudio(Uint8List audioChunk) async {
    final sessionId = _voiceSessionId;
    if (!_voiceSessionOpen || sessionId == null || audioChunk.isEmpty) {
      return false;
    }

    _voiceSamplesBuffer.addAll(audioChunk);
    return _flushVoiceSamples(force: false, sessionId: sessionId);
  }

  Future<void> stopVoiceSession() async {
    await _waitForVoiceFlush();

    final sessionId = _voiceSessionId;
    if (sessionId != null) {
      await _flushVoiceSamples(force: true, sessionId: sessionId);
      await _sendControlMessage(_createVoiceEndMessage(sessionId));
    }

    _resetVoiceState(completePending: false);
  }

  Future<void> disconnect() async {
    try {
      await _pairingSocketSub?.cancel();
      await _controlSocketSub?.cancel();
      await _pairingSocket?.close();
      await _controlSocket?.close();
    } finally {
      await _waitForVoiceFlush();
      _pairingSocketSub = null;
      _controlSocketSub = null;
      _pairingSocket = null;
      _controlSocket = null;
      _pairingBuffer.clear();
      _controlBuffer.clear();
      _host = null;
      _controlPort = 6466;
      _activeFeatures = _requestedFeatures;
      _imeCounter = 0;
      _imeFieldCounter = 0;
      _imeVisible = false;
      _lastTransportText = '';
      _lastVolumeState = null;
      _resetVoiceState();
      _completeErrorIfPending(
        _pairingStartedCompleter,
        StateError('Disconnected'),
      );
      _completeErrorIfPending(
        _pairingFinishedCompleter,
        StateError('Disconnected'),
      );
      _completeErrorIfPending(
        _remoteReadyCompleter,
        StateError('Disconnected'),
      );
      _completeErrorIfPending(_imeReadyCompleter, StateError('Disconnected'));
      _pairingStartedCompleter = null;
      _pairingFinishedCompleter = null;
      _remoteReadyCompleter = null;
      _imeReadyCompleter = null;
    }
  }

  Future<SecureSocket> _openSocket(String host, int port) async {
    final context = _context ?? SecurityContext(withTrustedRoots: true);
    return SecureSocket.connect(
      host,
      port,
      context: context,
      timeout: const Duration(seconds: 10),
      onBadCertificate: (_) => true,
    );
  }

  void _startPairingReader() {
    _pairingSocketSub?.cancel();
    _pairingSocketSub = _pairingSocket?.listen(
      (data) {
        _pairingBuffer.addAll(data);
        _drainSocketBuffer(_pairingBuffer, _handlePairingMessage);
      },
      onError: (Object error) {
        _completeErrorIfPending(_pairingStartedCompleter, error);
        _completeErrorIfPending(_pairingFinishedCompleter, error);
      },
      onDone: () {
        _completeErrorIfPending(
          _pairingStartedCompleter,
          StateError('Pairing socket closed'),
        );
        _completeErrorIfPending(
          _pairingFinishedCompleter,
          StateError('Pairing socket closed'),
        );
      },
      cancelOnError: true,
    );
  }

  void _startControlReader() {
    _controlSocketSub?.cancel();
    _controlSocketSub = _controlSocket?.listen(
      (data) {
        _controlBuffer.addAll(data);
        _drainSocketBuffer(_controlBuffer, _handleControlMessage);
      },
      onError: (Object error) {
        _completeErrorIfPending(_remoteReadyCompleter, error);
        _completeErrorIfPending(_imeReadyCompleter, error);
        _completeErrorIfPending(_voiceBeginCompleter, error);
      },
      onDone: () {
        _completeErrorIfPending(
          _remoteReadyCompleter,
          StateError('Control socket closed'),
        );
        _completeErrorIfPending(
          _imeReadyCompleter,
          StateError('Control socket closed'),
        );
        _completeErrorIfPending(
          _voiceBeginCompleter,
          StateError('Control socket closed'),
        );
      },
      cancelOnError: true,
    );
  }

  void _drainSocketBuffer(
    List<int> buffer,
    void Function(Uint8List payload) onMessage,
  ) {
    while (buffer.isNotEmpty) {
      final lengthInfo = _readVarintFromList(buffer, 0);
      if (lengthInfo == null) return;

      final messageStart = lengthInfo.nextIndex;
      final messageEnd = messageStart + lengthInfo.value;
      if (buffer.length < messageEnd) return;

      final payload = Uint8List.fromList(
        buffer.sublist(messageStart, messageEnd),
      );
      buffer.removeRange(0, messageEnd);
      onMessage(payload);
    }
  }

  void _handlePairingMessage(Uint8List data) {
    final message = _parseOuterMessage(data);
    final status = message.status;
    if (status != null && status != _pairingStatusOk) {
      _completeErrorIfPending(
        _pairingStartedCompleter,
        StateError('Pairing failed with status $status'),
      );
      _completeErrorIfPending(
        _pairingFinishedCompleter,
        StateError('Pairing failed with status $status'),
      );
      return;
    }

    if (message.hasPairingRequestAck) {
      unawaited(_sendPairingMessage(_createOptionsMessage()));
      return;
    }

    if (message.hasOptions) {
      unawaited(_sendPairingMessage(_createConfigurationMessage()));
      return;
    }

    if (message.hasConfigurationAck) {
      if (!(_pairingStartedCompleter?.isCompleted ?? true)) {
        _pairingStartedCompleter!.complete();
      }
      return;
    }

    if (message.hasSecretAck) {
      if (!(_pairingFinishedCompleter?.isCompleted ?? true)) {
        _pairingFinishedCompleter!.complete();
      }
    }
  }

  void _handleControlMessage(Uint8List data) {
    final fields = _parseFields(data);

    for (final field in fields) {
      switch (field.fieldNumber) {
        case 1:
          final serverFeatures = _parseFirstVarintField(field.bytesValue, 1);
          if (serverFeatures != null) {
            _activeFeatures = serverFeatures & _requestedFeatures;
          }
          unawaited(
            _sendControlMessage(_createRemoteConfigureMessage(_activeFeatures)),
          );
          break;
        case 2:
          unawaited(
            _sendControlMessage(_createRemoteSetActiveMessage(_activeFeatures)),
          );
          break;
        case 8:
          final pingValue = _parseFirstVarintField(field.bytesValue, 1) ?? 0;
          unawaited(_sendControlMessage(_createRemotePingResponse(pingValue)));
          break;
        case 21:
          _handleImeBatchEdit(field.bytesValue);
          break;
        case 22:
          _handleImeShowRequest(field.bytesValue);
          break;
        case 20:
          _handleImeKeyInject(field.bytesValue);
          break;
        case 30:
          _handleVoiceBegin(field.bytesValue);
          break;
        case 32:
          _handleVoiceEnd(field.bytesValue);
          break;
        case 50:
          _handleVolumeLevel(field.bytesValue);
          break;
        case 40:
          if (!(_remoteReadyCompleter?.isCompleted ?? true)) {
            _remoteReadyCompleter!.complete();
          }
          break;
        default:
          break;
      }
    }
  }

  Future<bool> _sendPairingMessage(List<int> payload) async {
    final socket = _pairingSocket;
    if (socket == null) return false;
    return _sendMessage(socket, payload);
  }

  Future<bool> _sendControlMessage(List<int> payload) async {
    final socket = _controlSocket;
    if (socket == null) return false;
    return _sendMessage(socket, payload);
  }

  Future<bool> _sendMessage(SecureSocket socket, List<int> payload) async {
    socket.add(_varint(payload.length));
    socket.add(payload);
    await socket.flush();
    return true;
  }

  void _handleImeBatchEdit(Uint8List? data) {
    if (data == null) {
      return;
    }
    _imeCounter = _parseFirstVarintField(data, 1) ?? _imeCounter;
    _imeFieldCounter = _parseFirstVarintField(data, 2) ?? _imeFieldCounter;
    _imeVisible = true;
    _completeImeReady();
  }

  void _handleImeKeyInject(Uint8List? data) {
    if (data == null) {
      return;
    }
    final textFieldStatus = _parseFirstMessageField(data, 2);
    _updateImeFieldStatus(textFieldStatus);
  }

  void _handleImeShowRequest(Uint8List? data) {
    if (data == null) {
      return;
    }
    final textFieldStatus = _parseFirstMessageField(data, 2);
    _updateImeFieldStatus(textFieldStatus);
  }

  void _updateImeFieldStatus(Uint8List? textFieldStatus) {
    if (textFieldStatus == null) {
      return;
    }
    final counterField = _parseFirstVarintField(textFieldStatus, 1);
    if (counterField != null) {
      _imeFieldCounter = counterField;
    }
    _imeVisible = true;
    _completeImeReady();
  }

  void _completeImeReady() {
    if (!(_imeReadyCompleter?.isCompleted ?? true)) {
      _imeReadyCompleter!.complete();
    }
  }

  void _handleVoiceBegin(Uint8List? data) {
    if (data == null) {
      return;
    }

    final sessionId = _parseFirstVarintField(data, 1);
    if (sessionId == null || sessionId < 0) {
      _completeErrorIfPending(
        _voiceBeginCompleter,
        StateError('Voice session was rejected by the TV'),
      );
      return;
    }

    _voiceSessionId = sessionId;
    if (!(_voiceBeginCompleter?.isCompleted ?? true)) {
      _voiceBeginCompleter!.complete(sessionId);
    }
  }

  void _handleVoiceEnd(Uint8List? data) {
    final sessionId = _parseFirstVarintField(data, 1);
    if (sessionId == null || sessionId == _voiceSessionId) {
      _resetVoiceState(completePending: false);
    }
  }

  void _handleVolumeLevel(Uint8List? data) {
    if (data == null) {
      return;
    }

    final previous = _lastVolumeState;
    final resolvedMax = math.max(
      _parseFirstVarintField(data, 6) ?? previous?.max ?? 100,
      1,
    );
    final resolvedLevel = (
      _parseFirstVarintField(data, 7) ?? previous?.level ?? 0
    ).clamp(0, resolvedMax);
    final mutedValue =
        _parseFirstVarintField(data, 8) ?? (previous?.muted == true ? 1 : 0);

    final next = RemoteVolumeState(
      level: resolvedLevel,
      max: resolvedMax,
      muted: mutedValue != 0,
    );

    if (next == previous) {
      return;
    }

    _lastVolumeState = next;
    _onVolumeChanged?.call(next);
  }

  Future<void> _waitForVoiceFlush() async {
    final completer = _voiceFlushCompleter;
    if (completer != null && !completer.isCompleted) {
      await completer.future;
    }
  }

  Future<bool> _flushVoiceSamples({
    required bool force,
    required int sessionId,
  }) async {
    if (_voiceFlushInProgress) {
      await _waitForVoiceFlush();
      if (!force) {
        return true;
      }
    }

    _voiceFlushInProgress = true;
    _voiceFlushCompleter = Completer<void>();
    var success = true;

    try {
      while (_voiceSamplesBuffer.length >= _voiceChunkMinBytes ||
          (force && _voiceSamplesBuffer.isNotEmpty)) {
        final chunkLength = math.min(
          _voiceSamplesBuffer.length,
          _voiceChunkMaxBytes,
        );
        if (!force && chunkLength < _voiceChunkMinBytes) {
          break;
        }

        final rawChunk = Uint8List.fromList(
          _voiceSamplesBuffer.sublist(0, chunkLength),
        );
        _voiceSamplesBuffer.removeRange(0, chunkLength);
        final chunk =
            rawChunk.length >= _voiceChunkMinBytes
                  ? rawChunk
                  : Uint8List(_voiceChunkMinBytes)
              ..setRange(0, rawChunk.length, rawChunk);

        final sent = await _sendControlMessage(
          _createVoicePayloadMessage(sessionId, chunk),
        );
        success = success && sent;
        if (!sent) {
          break;
        }
      }
    } finally {
      _voiceFlushInProgress = false;
      _voiceFlushCompleter?.complete();
      _voiceFlushCompleter = null;
    }

    return success;
  }

  void _resetVoiceState({bool completePending = true}) {
    _voiceSessionId = null;
    _voiceSamplesBuffer.clear();
    _voiceSessionOpen = false;
    _voiceSessionStarting = false;
    if (completePending) {
      _completeErrorIfPending(
        _voiceBeginCompleter,
        StateError('Voice session closed'),
      );
    }
    _voiceBeginCompleter = null;
  }

  Future<bool> _syncTextWithKeycodes({
    required String fromText,
    required String toText,
  }) async {
    final commonPrefixLength = _commonPrefixLength(fromText, toText);
    final deletesNeeded = fromText.length - commonPrefixLength;
    final appendText = toText.substring(commonPrefixLength);

    for (var index = 0; index < deletesNeeded; index += 1) {
      final sentDelete = await _sendControlMessage(_createKeycodeMessage(67));
      if (!sentDelete) {
        return false;
      }
    }

    for (final rune in appendText.runes) {
      final keycode = _characterToKeycode(String.fromCharCode(rune));
      if (keycode == null) {
        return false;
      }
      final sentCharacter = await _sendControlMessage(
        _createKeycodeMessage(keycode),
      );
      if (!sentCharacter) {
        return false;
      }
    }

    return true;
  }

  Future<bool> _syncTextWithSyntheticIme({
    required String fromText,
    required String toText,
  }) async {
    final commonPrefixLength = _commonPrefixLength(fromText, toText);
    final deletesNeeded = fromText.length - commonPrefixLength;
    final appendText = toText.substring(commonPrefixLength);

    for (var index = 0; index < deletesNeeded; index += 1) {
      final sentDelete = await _sendControlMessage(_createKeycodeMessage(67));
      if (!sentDelete) {
        return false;
      }
    }

    if (appendText.isEmpty) {
      return true;
    }

    return _sendControlMessage(
      _createTextInputMessage(appendText, imeCounter: 0, imeFieldCounter: 0),
    );
  }

  int _commonPrefixLength(String left, String right) {
    final minLength = math.min(left.length, right.length);
    for (var index = 0; index < minLength; index += 1) {
      if (left.codeUnitAt(index) != right.codeUnitAt(index)) {
        return index;
      }
    }
    return minLength;
  }

  Uint8List _buildPairingSecret(String pairingCode) {
    final clientCertificatePem = _clientCertificatePem;
    final serverCertificatePem = _pairingSocket?.peerCertificate?.pem;
    if (clientCertificatePem == null || serverCertificatePem == null) {
      throw StateError('Missing certificates for pairing secret');
    }

    final clientModulus = X509Utils.getModulusFromRSAX509Pem(
      clientCertificatePem,
    );
    final clientExponent = _getCertificateExponent(clientCertificatePem);
    final serverModulus = X509Utils.getModulusFromRSAX509Pem(
      serverCertificatePem,
    );
    final serverExponent = _getCertificateExponent(serverCertificatePem);

    final digestInput = BytesBuilder(copy: false)
      ..add(_bigIntToBytes(clientModulus))
      ..add(_intToBytes(clientExponent))
      ..add(_bigIntToBytes(serverModulus))
      ..add(_intToBytes(serverExponent))
      ..add(_hexToBytes(pairingCode.substring(2)));

    final hash = CryptoUtils.getHashPlain(
      Uint8List.fromList(digestInput.takeBytes()),
      algorithmName: 'SHA-256',
    );

    final expectedPrefix = int.parse(pairingCode.substring(0, 2), radix: 16);
    if (hash.first != expectedPrefix) {
      throw StateError('Unexpected hash for pairing code $pairingCode');
    }

    return hash;
  }

  int _getCertificateExponent(String certificatePem) {
    final certificateData = X509Utils.x509CertificateFromPem(certificatePem);
    final exponent =
        certificateData.tbsCertificate?.subjectPublicKeyInfo.exponent;
    if (exponent == null) {
      throw StateError('Certificate exponent missing');
    }
    return exponent;
  }

  Uint8List _bigIntToBytes(BigInt value) {
    final hex = value.toRadixString(16);
    return _hexToBytes(hex.length.isOdd ? '0$hex' : hex);
  }

  Uint8List _intToBytes(int value) {
    final hex = value.toRadixString(16);
    return _hexToBytes(hex.length.isOdd ? '0$hex' : hex);
  }

  Uint8List _hexToBytes(String hex) {
    final normalized = hex.length.isOdd ? '0$hex' : hex;
    final bytes = <int>[];
    for (var i = 0; i < normalized.length; i += 2) {
      bytes.add(int.parse(normalized.substring(i, i + 2), radix: 16));
    }
    return Uint8List.fromList(bytes);
  }

  List<int> _createPairingRequestMessage() {
    return _createOuterMessage(
      pairingRequest: _encodeMessage(<List<int>>[
        _stringField(1, 'atvremote'),
        _stringField(2, 'Android TV Remote'),
      ]),
    );
  }

  List<int> _createOptionsMessage() {
    final encoding = _encodeMessage(<List<int>>[
      _intField(1, _encodingHexadecimal),
      _intField(2, 6),
    ]);

    return _createOuterMessage(
      options: _encodeMessage(<List<int>>[
        _messageField(1, encoding),
        _intField(3, _roleInput),
      ]),
    );
  }

  List<int> _createConfigurationMessage() {
    final encoding = _encodeMessage(<List<int>>[
      _intField(1, _encodingHexadecimal),
      _intField(2, 6),
    ]);

    return _createOuterMessage(
      configuration: _encodeMessage(<List<int>>[
        _messageField(1, encoding),
        _intField(2, _roleInput),
      ]),
    );
  }

  List<int> _createSecretMessage(Uint8List secret) {
    return _createOuterMessage(
      secret: _encodeMessage(<List<int>>[_bytesField(1, secret)]),
    );
  }

  List<int> _createOuterMessage({
    List<int>? pairingRequest,
    List<int>? options,
    List<int>? configuration,
    List<int>? secret,
  }) {
    return _encodeMessage(<List<int>>[
      _intField(1, _pairingProtocolVersion),
      _intField(2, _pairingStatusOk),
      if (pairingRequest != null) _messageField(10, pairingRequest),
      if (options != null) _messageField(20, options),
      if (configuration != null) _messageField(30, configuration),
      if (secret != null) _messageField(40, secret),
    ]);
  }

  List<int> _createKeycodeMessage(int keycode) {
    final keyInject = _encodeMessage(<List<int>>[
      _intField(1, keycode),
      _intField(2, _remoteDirectionShort),
    ]);
    return _messageField(10, keyInject);
  }

  List<int> _createTextInputMessage(
    String text, {
    required int imeCounter,
    required int imeFieldCounter,
  }) {
    final position = text.isEmpty ? 0 : text.length - 1;
    final imeObject = _encodeMessage(<List<int>>[
      _intField(1, position),
      _intField(2, position),
      _stringField(3, text),
    ]);

    final editInfo = _encodeMessage(<List<int>>[
      _intField(1, 1),
      _messageField(2, imeObject),
    ]);

    final batchEdit = _encodeMessage(<List<int>>[
      _intField(1, imeCounter),
      _intField(2, imeFieldCounter),
      _messageField(3, editInfo),
    ]);

    return _messageField(21, batchEdit);
  }

  List<int> _createVoiceBeginMessage(int sessionId, {String? packageName}) {
    return _messageField(
      30,
      _encodeMessage(<List<int>>[
        _intField(1, sessionId),
        if (packageName != null && packageName.isNotEmpty)
          _stringField(2, packageName),
      ]),
    );
  }

  List<int> _createVoicePayloadMessage(int sessionId, Uint8List samples) {
    return _messageField(
      31,
      _encodeMessage(<List<int>>[
        _intField(1, sessionId),
        _bytesField(2, samples),
      ]),
    );
  }

  List<int> _createVoiceEndMessage(int sessionId) {
    return _messageField(
      32,
      _encodeMessage(<List<int>>[_intField(1, sessionId)]),
    );
  }

  List<int> _createAppLinkLaunchMessage(String appLink) {
    return _messageField(
      90,
      _encodeMessage(<List<int>>[_stringField(1, appLink)]),
    );
  }

  List<int> _createRemoteConfigureMessage(int features) {
    final deviceInfo = _encodeMessage(<List<int>>[
      _intField(3, 1),
      _stringField(4, '1'),
      _stringField(5, 'atvremote'),
      _stringField(6, '1.0.0'),
    ]);

    final configure = _encodeMessage(<List<int>>[
      _intField(1, features),
      _messageField(2, deviceInfo),
    ]);

    return _messageField(1, configure);
  }

  List<int> _createRemoteSetActiveMessage(int features) {
    final setActive = _encodeMessage(<List<int>>[_intField(1, features)]);
    return _messageField(2, setActive);
  }

  List<int> _createRemotePingResponse(int value) {
    final response = _encodeMessage(<List<int>>[_intField(1, value)]);
    return _messageField(9, response);
  }

  List<int> _encodeMessage(List<List<int>> fields) {
    final bytes = <int>[];
    for (final field in fields) {
      bytes.addAll(field);
    }
    return bytes;
  }

  List<int> _messageField(int fieldNumber, List<int> message) {
    return <int>[
      ..._fieldTag(fieldNumber, 2),
      ..._varint(message.length),
      ...message,
    ];
  }

  List<int> _stringField(int fieldNumber, String value) {
    final bytes = utf8.encode(value);
    return <int>[
      ..._fieldTag(fieldNumber, 2),
      ..._varint(bytes.length),
      ...bytes,
    ];
  }

  List<int> _bytesField(int fieldNumber, Uint8List value) {
    return <int>[
      ..._fieldTag(fieldNumber, 2),
      ..._varint(value.length),
      ...value,
    ];
  }

  List<int> _intField(int fieldNumber, int value) {
    return <int>[..._fieldTag(fieldNumber, 0), ..._varint(value)];
  }

  List<int> _fieldTag(int fieldNumber, int wireType) {
    return _varint((fieldNumber << 3) | wireType);
  }

  List<int> _varint(int value) {
    var current = value;
    final bytes = <int>[];
    while ((current & ~0x7F) != 0) {
      bytes.add((current & 0x7F) | 0x80);
      current >>= 7;
    }
    bytes.add(current & 0x7F);
    return bytes;
  }

  _OuterMessage _parseOuterMessage(Uint8List data) {
    int? status;
    var hasPairingRequestAck = false;
    var hasOptions = false;
    var hasConfigurationAck = false;
    var hasSecretAck = false;

    for (final field in _parseFields(data)) {
      switch (field.fieldNumber) {
        case 2:
          status = field.intValue;
          break;
        case 11:
          hasPairingRequestAck = true;
          break;
        case 20:
          hasOptions = true;
          break;
        case 31:
          hasConfigurationAck = true;
          break;
        case 41:
          hasSecretAck = true;
          break;
        default:
          break;
      }
    }

    return _OuterMessage(
      status: status,
      hasPairingRequestAck: hasPairingRequestAck,
      hasOptions: hasOptions,
      hasConfigurationAck: hasConfigurationAck,
      hasSecretAck: hasSecretAck,
    );
  }

  List<_ParsedField> _parseFields(Uint8List data) {
    final fields = <_ParsedField>[];
    var index = 0;

    while (index < data.length) {
      final tag = _readVarint(data, index);
      if (tag == null) break;

      final fieldNumber = tag.value >> 3;
      final wireType = tag.value & 0x07;
      index = tag.nextIndex;

      switch (wireType) {
        case 0:
          final value = _readVarint(data, index);
          if (value == null) return fields;
          fields.add(
            _ParsedField(
              fieldNumber: fieldNumber,
              wireType: wireType,
              intValue: value.value,
            ),
          );
          index = value.nextIndex;
          break;
        case 2:
          final length = _readVarint(data, index);
          if (length == null) return fields;
          final start = length.nextIndex;
          final end = start + length.value;
          if (end > data.length) return fields;
          fields.add(
            _ParsedField(
              fieldNumber: fieldNumber,
              wireType: wireType,
              bytesValue: Uint8List.fromList(data.sublist(start, end)),
            ),
          );
          index = end;
          break;
        case 1:
          index += 8;
          break;
        case 5:
          index += 4;
          break;
        default:
          return fields;
      }
    }

    return fields;
  }

  int? _parseFirstVarintField(Uint8List? data, int fieldNumber) {
    if (data == null) return null;
    for (final field in _parseFields(data)) {
      if (field.fieldNumber == fieldNumber && field.intValue != null) {
        return field.intValue;
      }
    }
    return null;
  }

  Uint8List? _parseFirstMessageField(Uint8List? data, int fieldNumber) {
    if (data == null) return null;
    for (final field in _parseFields(data)) {
      if (field.fieldNumber == fieldNumber && field.bytesValue != null) {
        return field.bytesValue;
      }
    }
    return null;
  }

  _VarintResult? _readVarintFromList(List<int> data, int index) {
    var result = 0;
    var shift = 0;
    var currentIndex = index;

    while (currentIndex < data.length) {
      final byte = data[currentIndex];
      result |= (byte & 0x7F) << shift;
      currentIndex += 1;
      if ((byte & 0x80) == 0) {
        return _VarintResult(result, currentIndex);
      }
      shift += 7;
    }

    return null;
  }

  _VarintResult? _readVarint(Uint8List data, int index) {
    var result = 0;
    var shift = 0;
    var currentIndex = index;

    while (currentIndex < data.length) {
      final byte = data[currentIndex];
      result |= (byte & 0x7F) << shift;
      currentIndex += 1;
      if ((byte & 0x80) == 0) {
        return _VarintResult(result, currentIndex);
      }
      shift += 7;
    }

    return null;
  }

  String _normalizeRemoteText(String text, {required bool trim}) {
    final withoutNewlines = text.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final sanitized = withoutNewlines.replaceAll(RegExp(r'[^\x20-\x7E]'), '');
    return trim ? sanitized.trim() : sanitized;
  }

  bool _shouldPreferImeTextInjection(String text) {
    if (text.isEmpty) {
      return _lastTransportText.isNotEmpty;
    }
    return RegExp(r"[A-Za-z@._,\-'/; ]").hasMatch(text);
  }

  int? _characterToKeycode(String character) {
    final lower = character.toLowerCase();
    if (lower.length != 1) {
      return null;
    }

    final codeUnit = lower.codeUnitAt(0);
    if (codeUnit >= 97 && codeUnit <= 122) {
      return 29 + (codeUnit - 97);
    }
    if (codeUnit >= 48 && codeUnit <= 57) {
      return 7 + (codeUnit - 48);
    }

    switch (lower) {
      case ' ':
        return 62;
      case '.':
        return 56;
      case ',':
        return 55;
      case '-':
        return 69;
      case '\'':
        return 75;
      case '/':
        return 76;
      case '@':
        return 77;
      case ';':
        return 74;
      default:
        return null;
    }
  }

  void _completeErrorIfPending<T>(Completer<T>? completer, Object error) {
    if (completer == null || completer.isCompleted) return;
    completer.completeError(error);
  }

  int? _commandToKeycode(String command) {
    switch (command) {
      case 'dpad_up':
        return 19;
      case 'dpad_down':
        return 20;
      case 'dpad_left':
        return 21;
      case 'dpad_right':
        return 22;
      case 'dpad_center':
        return 23;
      case 'enter':
        return 66;
      case 'home':
        return 3;
      case 'back':
        return 4;
      case 'menu':
        return 82;
      case 'play_pause':
        return 85;
      case 'play':
        return 126;
      case 'pause':
        return 127;
      case 'rewind':
        return 89;
      case 'fast_forward':
        return 90;
      case 'next':
        return 87;
      case 'previous':
        return 88;
      case 'volume_up':
        return 24;
      case 'volume_down':
        return 25;
      case 'volume_mute':
        return 164;
      case 'channel_up':
        return 166;
      case 'channel_down':
        return 167;
      case 'digit_0':
        return 7;
      case 'digit_1':
        return 8;
      case 'digit_2':
        return 9;
      case 'digit_3':
        return 10;
      case 'digit_4':
        return 11;
      case 'digit_5':
        return 12;
      case 'digit_6':
        return 13;
      case 'digit_7':
        return 14;
      case 'digit_8':
        return 15;
      case 'digit_9':
        return 16;
      case 'power':
        return 26;
      case 'tv':
        return 170;
      case 'guide':
        return 172;
      case 'search':
        return 84;
      case 'voice_assist':
        return 231;
      default:
        return null;
    }
  }
}

class _OuterMessage {
  final int? status;
  final bool hasPairingRequestAck;
  final bool hasOptions;
  final bool hasConfigurationAck;
  final bool hasSecretAck;

  const _OuterMessage({
    required this.status,
    required this.hasPairingRequestAck,
    required this.hasOptions,
    required this.hasConfigurationAck,
    required this.hasSecretAck,
  });
}

class _ParsedField {
  final int fieldNumber;
  final int wireType;
  final int? intValue;
  final Uint8List? bytesValue;

  const _ParsedField({
    required this.fieldNumber,
    required this.wireType,
    this.intValue,
    this.bytesValue,
  });
}

class _VarintResult {
  final int value;
  final int nextIndex;

  const _VarintResult(this.value, this.nextIndex);
}
