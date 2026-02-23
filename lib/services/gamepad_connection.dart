import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/gamepad_state.dart';

/// Manages the UDP connection lifecycle with a BombSquad game server.
class GamepadConnection extends ChangeNotifier {
  // Protocol message types
  static const int _remoteMsgIdRequest = 2;
  static const int _remoteMsgIdResponse = 3;
  static const int _remoteMsgDisconnect = 4;
  static const int _remoteMsgState = 5;
  static const int _remoteMsgStateAck = 6;
  static const int _remoteMsgDisconnectAck = 7;
  static const int _remoteMsgState2 = 10;

  // Error codes
  static const int _errorVersionMismatch = 0;
  static const int _errorGameShuttingDown = 1;
  static const int _errorNotAcceptingConnections = 2;

  RawDatagramSocket? _socket;
  InternetAddress? _addr;
  final List<InternetAddress> _addrs = [];
  final int _port;
  late int _requestID;
  int _id = -1;
  int _uniqueID = 0;

  bool _connected = false;
  bool _shuttingDown = false;
  bool _dead = false;
  bool _usingProtocolV2 = false;

  int _nextState = 0;
  int _requestedState = 0;
  int _lastSentState = 0;

  final List<int> _statesV1 = List<int>.filled(256, 0);
  final List<int> _statesV2 = List<int>.filled(256, 0);
  final List<int> _stateBirthTimes = List<int>.filled(256, 0);
  int _lastNullStateTime = 0;

  double _currentLag = 0.0;
  double _averageLag = 0.0;
  int _lastLagUpdateTime = 0;

  Timer? _processTimer;
  Timer? _idRequestTimer;

  final String _playerName;
  final String _rawAddress;

  String _statusText = 'Connecting…';
  int _statusColor = 0xFFFF8800;
  bool _shouldPrintConnected = false;

  /// Current connection status text.
  String get statusText => _statusText;

  /// Current status text color.
  int get statusColor => _statusColor;

  /// Whether we are connected.
  bool get isConnected => _connected;

  GamepadConnection({
    required List<String> addresses,
    required int port,
    required String playerName,
  }) : _port = port,
       _playerName = playerName,
       _rawAddress = addresses.first {
    final now = DateTime.now().millisecondsSinceEpoch;
    _requestID = now % 10000;

    // Initialize birth times
    for (int i = 0; i < 256; i++) {
      _stateBirthTimes[i] = now;
    }
  }

  /// Start the connection process.
  Future<void> connect() async {
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);

    // Resolve addresses
    for (final raw in [_rawAddress]) {
      try {
        final addr = InternetAddress(raw);
        _addrs.add(addr);
      } catch (e) {
        try {
          final addresses = await InternetAddress.lookup(raw);
          if (addresses.isNotEmpty) {
            _addrs.add(addresses.first);
          }
        } catch (e) {
          _statusText = 'Unable to resolve host.';
          notifyListeners();
          return;
        }
      }
    }

    if (_addrs.isEmpty) {
      _statusText = 'Unable to resolve host.';
      notifyListeners();
      return;
    }

    // Get or create unique ID
    final prefs = await SharedPreferences.getInstance();
    _uniqueID = prefs.getInt('uniqueId') ?? 0;
    if (_uniqueID == 0) {
      _uniqueID = Random().nextInt(0xFFFF);
      while (_uniqueID == 0) {
        _uniqueID = Random().nextInt(0xFFFF);
      }
      await prefs.setInt('uniqueId', _uniqueID);
    }

    // Start listening for responses
    _socket!.listen((RawSocketEvent event) {
      if (event == RawSocketEvent.read) {
        final datagram = _socket!.receive();
        if (datagram != null) {
          _readFromSocket(datagram);
        }
      }
    });

    // Send initial ID request
    _sendIdRequest();

    // Start process timer (100ms)
    _processTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      _process();
    });

    // Keep sending ID requests until connected
    _idRequestTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_id == -1) {
        _sendIdRequest();
      } else {
        _idRequestTimer?.cancel();
      }
    });
  }

  /// Update gamepad state and send to server.
  void updateState(GamepadState state, {bool force = false}) {
    if (_usingProtocolV2) {
      _doStateChangeV2(state, force);
    } else {
      _doStateChangeV1(state, force);
    }
  }

  void _doStateChangeV1(GamepadState state, bool force) {
    int s = state.toProtocolV1();

    if (s == _lastSentState && !force) return;

    _stateBirthTimes[_nextState] = DateTime.now().millisecondsSinceEpoch;
    _statesV1[_nextState] = s;
    _nextState = (_nextState + 1) % 256;
    _lastSentState = s;

    int unackedCount = (_nextState - _requestedState) & 0xFF;
    if (unackedCount < 3) {
      _shipUnAckedStatesV1();
    }
  }

  void _doStateChangeV2(GamepadState state, bool force) {
    int s = state.toProtocolV2();

    if (s == _lastSentState && !force) return;

    _stateBirthTimes[_nextState] = DateTime.now().millisecondsSinceEpoch;
    _statesV2[_nextState] = s;
    _nextState = (_nextState + 1) % 256;
    _lastSentState = s;

    int unackedCount = (_nextState - _requestedState) & 0xFF;
    if (unackedCount < 3) {
      _shipUnAckedStatesV2();
    }
  }

  void _shipUnAckedStatesV1() {
    if (_id == -1 || !_connected || _socket == null || _addr == null) return;

    int statesToSend = (_nextState - _requestedState) & 0xFF;
    if (statesToSend > 11) statesToSend = 11;
    if (statesToSend < 1) return;

    final data = Uint8List(4 + 2 * statesToSend);
    data[0] = _remoteMsgState;
    data[1] = _id;
    data[2] = statesToSend;

    int s = (_nextState - statesToSend) & 0xFF;
    data[3] = s & 0xFF;

    int index = 4;
    for (int i = 0; i < statesToSend; i++) {
      data[index++] = _statesV1[s] & 0xFF;
      data[index++] = (_statesV1[s] >> 8) & 0xFF;
      s = (s + 1) % 256;
    }

    try {
      _socket!.send(data, _addr!, _port);
    } catch (e) {
      _handleSendError();
    }
  }

  void _shipUnAckedStatesV2() {
    if (_id == -1 || !_connected || _socket == null || _addr == null) return;

    int statesToSend = (_nextState - _requestedState) & 0xFF;
    if (statesToSend > 11) statesToSend = 11;
    if (statesToSend < 1) return;

    final data = Uint8List(4 + 3 * statesToSend);
    data[0] = _remoteMsgState2;
    data[1] = _id;
    data[2] = statesToSend;

    int s = (_nextState - statesToSend) & 0xFF;
    data[3] = s & 0xFF;

    int index = 4;
    for (int i = 0; i < statesToSend; i++) {
      data[index++] = _statesV2[s] & 0xFF;
      data[index++] = (_statesV2[s] >> 8) & 0xFF;
      data[index++] = (_statesV2[s] >> 16) & 0xFF;
      s = (s + 1) % 256;
    }

    try {
      _socket!.send(data, _addr!, _port);
    } catch (e) {
      _handleSendError();
    }
  }

  void _sendIdRequest() {
    if (_connected || _id != -1 || _socket == null) return;

    // Build device name with unique ID for reconnection
    String name = _playerName.replaceAll('#', '');
    String deviceName = '$name#device$_uniqueID';

    final nameBytes = deviceName.codeUnits;
    int dLen = nameBytes.length;
    if (dLen > 99) dLen = 99;

    final data = Uint8List(5 + dLen);
    data[0] = _remoteMsgIdRequest;
    data[1] = 121; // old protocol version
    data[2] = _requestID & 0xFF;
    data[3] = (_requestID >> 8) & 0xFF;
    data[4] = 50; // protocol version request (supports state2)

    for (int i = 0; i < dLen; i++) {
      data[5 + i] = nameBytes[i];
    }

    for (final addr in _addrs) {
      try {
        _socket!.send(data, addr, _port);
      } catch (e) {
        // Ignore
      }
    }
  }

  void _sendDisconnectPacket() {
    if (_id == -1 || _socket == null || _addr == null) return;

    final data = Uint8List(2);
    data[0] = _remoteMsgDisconnect;
    data[1] = _id;
    try {
      _socket!.send(data, _addr!, _port);
    } catch (e) {
      // Ignore
    }
  }

  void _readFromSocket(Datagram datagram) {
    final buffer = datagram.data;
    final amt = buffer.length;
    if (_dead) return;

    if (amt > 0) {
      if (buffer[0] == _remoteMsgIdResponse) {
        if (amt == 3 && !_connected) {
          _addr = datagram.address;
          _id = buffer[1];
          _usingProtocolV2 = (buffer[2] == 100);
          _nextState = 0;
          _connected = true;
          _shouldPrintConnected = true;
          notifyListeners();
        }
      } else if (buffer[0] == _remoteMsgStateAck) {
        if (amt == 2) {
          final time = DateTime.now().millisecondsSinceEpoch;
          int stateDiff = (buffer[1] - _requestedState) & 0xFF;
          if (stateDiff > 0 && stateDiff < 128) {
            _requestedState = (_requestedState + (stateDiff - 1)) % 256;
            int lag = time - _stateBirthTimes[_requestedState];
            if (lag > _currentLag) {
              _currentLag = lag.toDouble();
            }
            _requestedState = (_requestedState + 1) % 256;
          }
        }
      } else if (buffer[0] == _remoteMsgDisconnectAck) {
        if (amt == 1) {
          _connected = false;
          _onDisconnected('Disconnected.');
        }
      } else if (buffer[0] == _remoteMsgDisconnect) {
        if (amt == 2) {
          String msg;
          if (buffer[1] == _errorVersionMismatch) {
            msg = 'Version mismatch. Update BombSquad and BombSquad Remote.';
          } else if (buffer[1] == _errorGameShuttingDown) {
            msg = 'The game has shut down.';
          } else if (buffer[1] == _errorNotAcceptingConnections) {
            msg = 'The game is full or not accepting connections.';
          } else {
            msg = 'Disconnected by server.';
          }
          _connected = false;
          _onDisconnected(msg);
        }
      }
    }
  }

  String? _disconnectMessage;
  String? get disconnectMessage => _disconnectMessage;

  void _onDisconnected(String message) {
    _disconnectMessage = message;
    notifyListeners();
  }

  void _handleSendError() {
    _connected = false;
    _onDisconnected('The game has shut down.');
  }

  void _process() {
    if (_dead) return;

    final t = DateTime.now().millisecondsSinceEpoch;

    if (_shuttingDown) {
      if (!_connected || t - _lastLagUpdateTime > 5000) {
        _dead = true;
        _processTimer?.cancel();
        _socket?.close();
        return;
      }
      _sendDisconnectPacket();
      return;
    }

    // Re-send unacked states
    int stateDiff = (_requestedState - _nextState) & 0xFF;
    if (stateDiff < 128) {
      // Up to date — send keepalive occasionally
      if (t - _lastNullStateTime > 3000) {
        final dummyState = GamepadState()
          ..dPadH = 0
          ..dPadV = 0;
        updateState(dummyState, force: true);
        _lastNullStateTime = t;
      }
    } else {
      // Ship unacked states
      if (_usingProtocolV2) {
        _shipUnAckedStatesV2();
      } else {
        _shipUnAckedStatesV1();
      }
    }

    if (_id == -1) {
      _sendIdRequest();
    }

    // Update lag meter
    if (t - _lastLagUpdateTime > 2000) {
      double smoothing = 0.5;
      _averageLag = smoothing * _averageLag + (1.0 - smoothing) * _currentLag;

      if (_shouldPrintConnected) {
        _statusText = 'Connected.';
        _statusColor = 0xFF00FF00;
        _shouldPrintConnected = false;
      } else if (_connected) {
        double val = (_averageLag * 0.5) / 1000.0;
        if (val < 0.1) {
          _statusColor = 0xFF88FF88;
        } else if (val < 0.2) {
          _statusColor = 0xFFFFB366;
        } else {
          _statusColor = 0xFFFF6666;
        }
        _statusText = 'Lag: ${val.toStringAsFixed(2)} seconds';
      } else {
        _statusColor = 0xFFFF8800;
        _statusText = 'Connecting…';
      }
      _currentLag = 0.0;
      _lastLagUpdateTime = t;
      notifyListeners();
    }
  }

  /// Gracefully disconnect and clean up.
  Future<void> disconnect() async {
    if (_dead) return;

    _sendDisconnectPacket();
    _shuttingDown = true;
    _lastLagUpdateTime = DateTime.now().millisecondsSinceEpoch;

    // Give it a moment to send the disconnect
    await Future.delayed(const Duration(milliseconds: 300));

    _dead = true;
    _processTimer?.cancel();
    _idRequestTimer?.cancel();
    _socket?.close();
    _socket = null;
  }

  @override
  void dispose() {
    disconnect();
    super.dispose();
  }
}
