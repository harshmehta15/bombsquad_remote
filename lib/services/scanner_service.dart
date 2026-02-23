import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/server_entry.dart';

/// Scans the local network for BombSquad game servers via UDP broadcast.
class ScannerService {
  static const int _scanPort = 43210;
  static const int _bsPacketRemoteGameQuery = 8;
  static const int _bsPacketRemoteGameResponse = 9;
  static const Duration _pruneTimeout = Duration(seconds: 5);

  RawDatagramSocket? _socket;
  Timer? _scanTimer;
  Timer? _pruneTimer;
  final Map<String, ServerEntry> _serverEntries = {};

  final StreamController<List<ServerEntry>> _serversController =
      StreamController<List<ServerEntry>>.broadcast();

  /// Stream of currently discovered servers.
  Stream<List<ServerEntry>> get serversStream => _serversController.stream;

  /// Current list of discovered servers.
  List<ServerEntry> get servers => _serverEntries.values.toList();

  /// Start scanning for BombSquad games.
  Future<void> startScan() async {
    await stopScan();
    _serverEntries.clear();
    _emitServers();

    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    _socket!.broadcastEnabled = true;

    _socket!.listen((RawSocketEvent event) {
      if (event == RawSocketEvent.read) {
        final datagram = _socket!.receive();
        if (datagram != null) {
          _handleResponse(datagram);
        }
      }
    });

    // Send query every second
    _sendQuery();
    _scanTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _sendQuery();
    });

    // Prune stale servers every second
    _pruneTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _pruneStaleServers();
    });
  }

  /// Stop scanning.
  Future<void> stopScan() async {
    _scanTimer?.cancel();
    _scanTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _socket?.close();
    _socket = null;
  }

  void _sendQuery() {
    if (_socket == null) return;

    final data = Uint8List(1);
    data[0] = _bsPacketRemoteGameQuery;

    // Send to broadcast address
    try {
      _socket!.send(data, InternetAddress('255.255.255.255'), _scanPort);
    } catch (e) {
      // Ignore broadcast errors
    }

    // Also try sending to all network interface broadcast addresses
    _sendToAllBroadcasts(data);
  }

  Future<void> _sendToAllBroadcasts(Uint8List data) async {
    try {
      final interfaces = await NetworkInterface.list();
      for (final interface_ in interfaces) {
        for (final addr in interface_.addresses) {
          if (addr.type == InternetAddressType.IPv4) {
            // Compute broadcast address from the IP (assume /24)
            final parts = addr.address.split('.');
            if (parts.length == 4) {
              final broadcastAddr = '${parts[0]}.${parts[1]}.${parts[2]}.255';
              try {
                _socket?.send(data, InternetAddress(broadcastAddr), _scanPort);
              } catch (e) {
                // Ignore
              }
            }
          }
        }
      }
    } catch (e) {
      // Ignore
    }
  }

  void _handleResponse(Datagram datagram) {
    final data = datagram.data;
    if (data.isNotEmpty && data[0] == _bsPacketRemoteGameResponse) {
      // Extract game name from bytes 1..end
      final name = utf8.decode(data.sublist(1), allowMalformed: true);

      if (!_serverEntries.containsKey(name)) {
        _serverEntries[name] = ServerEntry(
          address: datagram.address,
          port: datagram.port,
          name: name,
        );
        _emitServers();
      } else {
        _serverEntries[name]!.lastPingTime = DateTime.now();
      }
    }
  }

  void _pruneStaleServers() {
    final now = DateTime.now();
    final toRemove = <String>[];
    _serverEntries.forEach((name, entry) {
      if (now.difference(entry.lastPingTime) > _pruneTimeout) {
        toRemove.add(name);
      }
    });
    if (toRemove.isNotEmpty) {
      for (final name in toRemove) {
        _serverEntries.remove(name);
      }
      _emitServers();
    }
  }

  void _emitServers() {
    _serversController.add(_serverEntries.values.toList());
  }

  void dispose() {
    stopScan();
    _serversController.close();
  }
}
