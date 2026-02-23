import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/server_entry.dart';
import '../services/scanner_service.dart';
import 'gamepad_screen.dart';

/// Scan screen that discovers BombSquad games on the network.
/// UI matches the original Android BombSquad Remote project.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ScannerService _scanner = ScannerService();
  final TextEditingController _nameController = TextEditingController();
  List<ServerEntry> _servers = [];
  StreamSubscription? _subscription;
  DateTime? _lastTapTime;

  @override
  void initState() {
    super.initState();
    _loadPlayerName();
    _startScan();
  }

  Future<void> _loadPlayerName() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString('playerName') ?? 'The Dude';
    _nameController.text = name;
  }

  Future<void> _savePlayerName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('playerName', name);
  }

  Future<void> _startScan() async {
    await _scanner.startScan();
    _subscription = _scanner.serversStream.listen((servers) {
      if (mounted) {
        setState(() => _servers = servers);
      }
    });
  }

  void _connectToServer(ServerEntry server) {
    // Prevent double-tap launching two gamepad screens
    final now = DateTime.now();
    if (_lastTapTime != null &&
        now.difference(_lastTapTime!) < const Duration(seconds: 2)) {
      return;
    }
    _lastTapTime = now;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GamepadScreen(
          addresses: [server.address.address],
          port: server.port,
          playerName: _nameController.text,
        ),
      ),
    );
  }

  void _showManualConnectDialog() async {
    final prefs = await SharedPreferences.getInstance();
    final lastAddr = prefs.getString('manualConnectAddress') ?? '';
    final controller = TextEditingController(text: lastAddr);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Enter an Address'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '192.168.1.100'),
          keyboardType: TextInputType.url,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final addr = controller.text.trim();
              if (addr.isNotEmpty) {
                await prefs.setString('manualConnectAddress', addr);
                if (context.mounted) {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GamepadScreen(
                        addresses: [addr],
                        port: 43210,
                        playerName: _nameController.text,
                      ),
                    ),
                  );
                }
              }
            },
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }

  void _showSettingsDialog() async {
    final prefs = await SharedPreferences.getInstance();
    bool landscapeLock = prefs.getBool('landscapeLock') ?? true;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              titlePadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              contentPadding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
              actionsPadding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              title: const Text('Settings', style: TextStyle(fontSize: 16)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Landscape lock
                  SwitchListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: const Text(
                      'Landscape Lock',
                      style: TextStyle(fontSize: 14),
                    ),
                    subtitle: Text(
                      landscapeLock ? 'Locked to landscape' : 'Free rotation',
                      style: const TextStyle(fontSize: 12),
                    ),
                    secondary: Icon(
                      landscapeLock
                          ? Icons.screen_lock_landscape
                          : Icons.screen_rotation,
                      size: 20,
                    ),
                    value: landscapeLock,
                    onChanged: (val) {
                      setDialogState(() => landscapeLock = val);
                      prefs.setBool('landscapeLock', val);
                      if (val) {
                        SystemChrome.setPreferredOrientations([
                          DeviceOrientation.landscapeLeft,
                          DeviceOrientation.landscapeRight,
                        ]);
                      } else {
                        SystemChrome.setPreferredOrientations([]);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _scanner.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/controllerbg.png'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // App bar row
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Text(
                      'BombSquad Remote',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.settings, color: Colors.white70),
                      tooltip: 'Settings',
                      onPressed: _showSettingsDialog,
                    ),
                    IconButton(
                      icon: const Icon(Icons.link, color: Colors.white70),
                      tooltip: 'Join by Address…',
                      onPressed: _showManualConnectDialog,
                    ),
                  ],
                ),
              ),

              // Orientation hint
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                child: Text(
                  '💡 Tip: Rotate your device to portrait if the keyboard covers input fields.',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),

              // Player name row
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    const Text(
                      'Player Name',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 200,
                      height: 40,
                      child: TextField(
                        controller: _nameController,
                        maxLength: 10,
                        onChanged: _savePlayerName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                        decoration: const InputDecoration(
                          counterText: '',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: Colors.white38),
                          ),
                          focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Searching indicator
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Colors.white60,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Searching for BombSquad games…',
                            style: TextStyle(color: Colors.white, fontSize: 15),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Tap on the name of a game to join it.\nMake sure you are on the same wifi network as the game.',
                            style: TextStyle(
                              color: Colors.white60,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 4),

              // Game list
              Expanded(
                child: _servers.isEmpty
                    ? const SizedBox.shrink()
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 0,
                        ),
                        itemCount: _servers.length,
                        itemBuilder: (context, index) {
                          final server = _servers[index];
                          return InkWell(
                            onTap: () => _connectToServer(server),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 10,
                              ),
                              child: Text(
                                server.name,
                                style: const TextStyle(
                                  color: Color(0xFFCCCCFF),
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
