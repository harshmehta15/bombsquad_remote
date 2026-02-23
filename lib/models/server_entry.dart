import 'dart:io';

/// Represents a discovered BombSquad game server on the network.
class ServerEntry {
  final InternetAddress address;
  final int port;
  final String name;
  DateTime lastPingTime;

  ServerEntry({
    required this.address,
    required this.port,
    required this.name,
    DateTime? lastPingTime,
  }) : lastPingTime = lastPingTime ?? DateTime.now();
}
