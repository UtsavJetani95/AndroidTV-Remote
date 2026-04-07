import 'dart:io';
import '../models/tv_device.dart';

class TVConnectionService {
  SecureSocket? _socket;

  Future<bool> connect(
      TVDevice device, {
        Duration timeout = const Duration(seconds: 10),
      }) async {
    try {
      _socket = await SecureSocket.connect(
        device.ipAddress,
        device.port,
        timeout: timeout,
        // For early development; replace with proper certificate handling later
        onBadCertificate: (_) => true,
      );
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> sendCommand(List<int> data) async {
    final s = _socket;
    if (s == null) return false;
    try {
      s.add(data);
      await s.flush();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> disconnect() async {
    try {
      await _socket?.close();
    } finally {
      _socket = null;
    }
  }
}
