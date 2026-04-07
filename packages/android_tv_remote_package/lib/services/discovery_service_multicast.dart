import 'dart:async';
import 'dart:io';

import 'package:multicast_dns/multicast_dns.dart';

import '../models/tv_device.dart';

class TVDiscoveryService {
  static const String _domain = 'local';

  static const List<_ServiceDefinition> _serviceDefinitions = [
    _ServiceDefinition(
      serviceType: '_androidtvremote._tcp',
      source: 'android_tv_remote',
      pairingPort: 6467,
      controlPort: 6466,
    ),
    _ServiceDefinition(
      serviceType: '_googlecast._tcp',
      source: 'google_cast',
      pairingPort: 6467,
      controlPort: 6466,
    ),
  ];

  MDnsClient? _mdns;
  bool _started = false;

  Future<void> _ensureStarted() async {
    if (_started) return;
    _mdns = MDnsClient(
      rawDatagramSocketFactory: (
        dynamic host,
        int port, {
        bool reuseAddress = true,
        bool reusePort = true,
        int ttl = 255,
      }) {
        return RawDatagramSocket.bind(
          host,
          port,
          reuseAddress: reuseAddress,
          reusePort: reusePort,
          ttl: ttl,
        );
      },
    );
    await _mdns!.start();
    _started = true;
  }

  Future<List<TVDevice>> discoverDevices({int timeoutSeconds = 10}) async {
    await _ensureStarted();

    final devices = <TVDevice>[];
    final subscriptions = <StreamSubscription<dynamic>>[];
    final completer = Completer<List<TVDevice>>();

    void finishDiscovery() {
      if (!completer.isCompleted) {
        completer.complete(List.unmodifiable(devices));
      }
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    }

    final timer = Timer(Duration(seconds: timeoutSeconds), () {
      finishDiscovery();
    });

    try {
      for (final definition in _serviceDefinitions) {
        final fullType = '${definition.serviceType}.$_domain';
        final ptrStream = _mdns!.lookup<PtrResourceRecord>(
          ResourceRecordQuery.serverPointer(fullType),
        );

        final ptrSubscription = ptrStream.listen((ptr) async {
          final srvStream = _mdns!.lookup<SrvResourceRecord>(
            ResourceRecordQuery.service(ptr.domainName),
          );

          final srvSubscription = srvStream.listen((srv) async {
            final ip = await _resolveIpAddress(srv.target);
            if (ip == null || ip.isEmpty) {
              return;
            }

            final device = TVDevice(
              name: _extractServiceName(ptr.domainName),
              hostname: srv.target,
              ipAddress: ip,
              pairingPort: definition.pairingPort,
              controlPort: definition.controlPort,
              source: definition.source,
            );

            final existingIndex = devices.indexWhere(
              (existing) => existing.ipAddress == device.ipAddress,
            );
            if (existingIndex == -1) {
              devices.add(device);
            } else if (devices[existingIndex].source != 'android_tv_remote' &&
                device.source == 'android_tv_remote') {
              devices[existingIndex] = device;
            }
          });

          subscriptions.add(srvSubscription);
        });

        subscriptions.add(ptrSubscription);
      }

      return await completer.future;
    } finally {
      timer.cancel();
    }
  }

  Future<String?> _resolveIpAddress(String host) async {
    if (_mdns == null) return null;

    try {
      await for (final record in _mdns!.lookup<IPAddressResourceRecord>(
        ResourceRecordQuery.addressIPv4(host),
      )) {
        return record.address.address;
      }
    } catch (_) {
      // Fallback below.
    }

    try {
      await for (final record in _mdns!.lookup<IPAddressResourceRecord>(
        ResourceRecordQuery.addressIPv6(host),
      )) {
        return record.address.address;
      }
    } catch (_) {
      // Fallback below.
    }

    try {
      final addresses = await InternetAddress.lookup(
        host,
        type: InternetAddressType.any,
      );
      if (addresses.isNotEmpty) {
        return addresses.first.address;
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  String _extractServiceName(String domainName) {
    final idx = domainName.indexOf('._');
    if (idx > 0) {
      return domainName.substring(0, idx);
    }
    final parts = domainName.split('.');
    return parts.isNotEmpty ? parts.first : domainName;
  }

  Future<void> stopDiscovery() async {
    if (_mdns != null && _started) {
      _mdns!.stop();
      _started = false;
    }
  }

  Future<void> dispose() async {
    await stopDiscovery();
  }
}

class _ServiceDefinition {
  final String serviceType;
  final String source;
  final int pairingPort;
  final int controlPort;

  const _ServiceDefinition({
    required this.serviceType,
    required this.source,
    required this.pairingPort,
    required this.controlPort,
  });
}
