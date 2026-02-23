import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/gamepad_state.dart';
import '../services/gamepad_connection.dart';
import '../widgets/gamepad_painter.dart';

/// Full-screen landscape gamepad controller screen.
class GamepadScreen extends StatefulWidget {
  final List<String> addresses;
  final int port;
  final String playerName;

  const GamepadScreen({
    super.key,
    required this.addresses,
    required this.port,
    required this.playerName,
  });

  @override
  State<GamepadScreen> createState() => _GamepadScreenState();
}

class _GamepadScreenState extends State<GamepadScreen> {
  late GamepadConnection _connection;
  final GamepadState _state = GamepadState();
  bool _hasPopped = false;

  // Loaded textures
  ui.Image? _bgImage;
  ui.Image? _bombImage;
  ui.Image? _bombPressedImage;
  ui.Image? _jumpImage;
  ui.Image? _jumpPressedImage;
  ui.Image? _punchImage;
  ui.Image? _punchPressedImage;
  ui.Image? _throwImage;
  ui.Image? _throwPressedImage;
  ui.Image? _centerImage;
  ui.Image? _thumbImage;
  ui.Image? _thumbPressedImage;
  ui.Image? _leaveImage;
  ui.Image? _settingsImage;
  ui.Image? _startImage;

  // Touch tracking

  bool _dPadTouchIsMove = false;
  double _dPadTouchStartX = 0;
  double _dPadTouchStartY = 0;

  // Joystick state (normalized 0..1)
  double _joystickCenterX = 0.15;
  double _joystickCenterY = 0.6;
  double _joystickX = 0.15;
  double _joystickY = 0.6;

  // Button states for rendering
  bool _punchPressed = false;
  bool _jumpPressed = false;
  bool _throwPressed = false;
  bool _bombPressed = false;
  bool _thumbActive = false;
  bool _quitHover = false;
  bool _settingsHover = false;
  bool _startHover = false;

  // Layout preferences
  double _dPadScale = 1.0;
  double _buttonScale = 1.0;
  double _dPadOffsX = 0.4;
  double _dPadOffsY = 0.0;
  double _buttonOffsX = -0.2;
  double _buttonOffsY = 0.0;
  String _dPadType = 'floating';

  // Touch tracking per pointer
  final Map<int, String> _pointerActions = {};

  @override
  void initState() {
    super.initState();

    // Force landscape and hide system UI
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _connection = GamepadConnection(
      addresses: widget.addresses,
      port: widget.port,
      playerName: widget.playerName,
    );
    _connection.addListener(_onConnectionUpdate);
    _connection.connect();

    _loadPrefs();
    _loadImages();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _dPadScale = prefs.getDouble('dPadScale') ?? 1.0;
      _buttonScale = prefs.getDouble('buttonScale') ?? 1.0;
      _dPadOffsX = prefs.getDouble('dPadOffsX') ?? 0.4;
      _dPadOffsY = prefs.getDouble('dPadOffsY') ?? 0.0;
      _buttonOffsX = prefs.getDouble('buttonOffsX') ?? -0.2;
      _buttonOffsY = prefs.getDouble('buttonOffsY') ?? 0.0;
      _dPadType = prefs.getString('dPadType') ?? 'floating';
    });
    _updateJoystickCenter();
  }

  Future<void> _savePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('dPadScale', _dPadScale);
    await prefs.setDouble('buttonScale', _buttonScale);
    await prefs.setDouble('dPadOffsX', _dPadOffsX);
    await prefs.setDouble('dPadOffsY', _dPadOffsY);
    await prefs.setDouble('buttonOffsX', _buttonOffsX);
    await prefs.setDouble('buttonOffsY', _buttonOffsY);
    await prefs.setString('dPadType', _dPadType);
  }

  void _updateJoystickCenter() {
    _joystickCenterX = 0.0 + 0.1 * _dPadScale + _dPadOffsX * 0.2;
    _joystickCenterY = 0.6 - 0.0 * _dPadScale - _dPadOffsY * 0.3;
    _joystickX = _joystickCenterX;
    _joystickY = _joystickCenterY;
  }

  Future<void> _loadImages() async {
    final imageNames = [
      'controllerbg',
      'button_bomb',
      'button_bomb_pressed',
      'button_jump',
      'button_jump_pressed',
      'button_punch',
      'button_punch_pressed',
      'button_throw',
      'button_throw_pressed',
      'center',
      'thumb',
      'thumb_pressed',
      'button_leave',
      'button_settings',
      'button_start',
    ];

    // Load all images in parallel
    final futures = imageNames.map((name) async {
      try {
        final data = await rootBundle.load('assets/images/$name.png');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        return frame.image;
      } catch (e) {
        debugPrint('Failed to load image: $name: $e');
        return null;
      }
    }).toList();

    final images = await Future.wait(futures);

    if (mounted) {
      setState(() {
        _bgImage = images[0];
        _bombImage = images[1];
        _bombPressedImage = images[2];
        _jumpImage = images[3];
        _jumpPressedImage = images[4];
        _punchImage = images[5];
        _punchPressedImage = images[6];
        _throwImage = images[7];
        _throwPressedImage = images[8];
        _centerImage = images[9];
        _thumbImage = images[10];
        _thumbPressedImage = images[11];
        _leaveImage = images[12];
        _settingsImage = images[13];
        _startImage = images[14];
      });
    }
  }

  void _onConnectionUpdate() {
    if (_connection.disconnectMessage != null && mounted && !_hasPopped) {
      _hasPopped = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_connection.disconnectMessage!),
          backgroundColor: Colors.red.shade700,
        ),
      );
      Navigator.pop(context);
      return;
    }
    if (mounted) setState(() {});
  }

  // --- Layout calculations ---

  Size _getSize() {
    return MediaQuery.of(context).size;
  }

  // --- Touch handling ---

  void _handlePointerDown(PointerDownEvent event) {
    final size = _getSize();
    final x = event.position.dx / size.width;
    final y = event.position.dy / size.height;
    final pointerId = event.pointer;

    // Check quit/settings/start buttons using width-normalized Y
    // matching the original GL coordinate system
    final wy = event.position.dy / size.width; // width-normalized Y
    final tbWidth = 0.1 * _buttonScale;
    final tbHeight = 0.05 * _buttonScale;
    final tbsy = 1.6;
    final tboy = 0.15 * tbHeight * tbsy;
    final tbHitY = 0.035 * _buttonScale + tboy;
    final tbHitW = tbWidth * 1.1;
    final tbHitH = tbHeight * tbsy;

    // Check quit button
    if (_pointInBox(x, wy, 0.06 * _buttonScale, tbHitY, tbHitW, tbHitH)) {
      _pointerActions[pointerId] = 'quit';
      setState(() => _quitHover = true);
      return;
    }

    // Check settings button
    if (_pointInBox(x, wy, 0.17 * _buttonScale, tbHitY, tbHitW, tbHitH)) {
      _pointerActions[pointerId] = 'settings';
      setState(() => _settingsHover = true);
      return;
    }

    // Check start button
    if (_pointInBox(x, wy, 0.28 * _buttonScale, tbHitY, tbHitW, tbHitH)) {
      _pointerActions[pointerId] = 'start';
      setState(() => _startHover = true);
      return;
    }

    // Check dpad area (left half)
    if (x < 0.5) {
      _dPadTouchIsMove = _dPadType == 'fixed';
      _dPadTouchStartX = x;
      _dPadTouchStartY = y;
      _pointerActions[pointerId] = 'dpad';
      setState(() {
        _thumbActive = true;
        _joystickX = x;
        _joystickY = y;
      });
      return;
    }

    // Otherwise — button area
    _pointerActions[pointerId] = 'buttons';
    _updateButtonsForPointer(event.position.dx, event.position.dy);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final size = _getSize();
    final x = event.position.dx / size.width;
    final y = event.position.dy / size.height;
    final pointerId = event.pointer;
    final action = _pointerActions[pointerId];

    if (action == 'dpad') {
      if (!_dPadTouchIsMove) {
        if ((x - _dPadTouchStartX).abs() > 0.01 ||
            (y - _dPadTouchStartY).abs() > 0.01) {
          _dPadTouchIsMove = true;
          _joystickCenterX = _dPadTouchStartX;
          _joystickCenterY = _dPadTouchStartY;
        }
      }

      if (_dPadTouchIsMove) {
        final s = 30.0 / _dPadScale;
        double xVal = (x - _joystickCenterX) * s;
        double yVal = (y - _joystickCenterY) * s;

        // Clamp to unit box
        double xClamped = xVal;
        double yClamped = yVal;

        if (xClamped > 1.0) {
          double m = 1.0 / xClamped;
          xClamped *= m;
          yClamped *= m;
        } else if (xClamped < -1.0) {
          double m = -1.0 / xClamped;
          xClamped *= m;
          yClamped *= m;
        }
        if (yClamped > 1.0) {
          double m = 1.0 / yClamped;
          xClamped *= m;
          yClamped *= m;
        } else if (yClamped < -1.0) {
          double m = -1.0 / yClamped;
          xClamped *= m;
          yClamped *= m;
        }

        // Update joystick visual position
        setState(() {
          _joystickX = _joystickCenterX + xVal / s;
          _joystickY = _joystickCenterY + yVal / s;
        });

        // Floating mode: have dpad follow touch
        double dist = sqrt(xVal * xVal + yVal * yVal);
        if (_dPadType == 'floating') {
          if (dist > 1.5) {
            double sc = 1.5 / dist;
            _joystickCenterX = _joystickX - sc * (xVal / s);
            _joystickCenterY = _joystickY - sc * (yVal / s);
          }
        } else if (_dPadType == 'fixed') {
          if (dist > 1.01) {
            double sc = 1.01 / dist;
            setState(() {
              _joystickX = _joystickCenterX + sc * (xVal / s);
              _joystickY = _joystickCenterY + sc * (yVal / s);
            });
          }
        }

        _state.dPadH = xClamped.clamp(-1.0, 1.0);
        _state.dPadV = yClamped.clamp(-1.0, 1.0);
        _connection.updateState(_state);
      }
    } else if (action == 'buttons') {
      _updateButtonsForPointer(event.position.dx, event.position.dy);
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    final pointerId = event.pointer;
    final size = _getSize();
    final x = event.position.dx / size.width;
    final y = event.position.dy / size.height;
    final action = _pointerActions.remove(pointerId);

    if (action == 'quit' || action == 'settings' || action == 'start') {
      // Use width-normalized Y for hit testing
      final wy = event.position.dy / size.width;
      final tbWidth = 0.1 * _buttonScale;
      final tbHeight = 0.05 * _buttonScale;
      final tbsy = 1.6;
      final tboy = 0.15 * tbHeight * tbsy;
      final tbHitY = 0.035 * _buttonScale + tboy;
      final tbHitW = tbWidth * 1.1;
      final tbHitH = tbHeight * tbsy;

      if (action == 'quit') {
        setState(() => _quitHover = false);
        if (_pointInBox(x, wy, 0.06 * _buttonScale, tbHitY, tbHitW, tbHitH)) {
          if (!_hasPopped) {
            _hasPopped = true;
            _connection.disconnect();
            Navigator.pop(context);
          }
        }
        return;
      }

      if (action == 'settings') {
        setState(() => _settingsHover = false);
        if (_pointInBox(x, wy, 0.17 * _buttonScale, tbHitY, tbHitW, tbHitH)) {
          _showSettings();
        }
        return;
      }

      if (action == 'start') {
        setState(() => _startHover = false);
        if (_pointInBox(x, wy, 0.28 * _buttonScale, tbHitY, tbHitW, tbHitH)) {
          _state.menuPressed = true;
          _connection.updateState(_state);
          _state.menuPressed = false;
          _connection.updateState(_state);
        }
        return;
      }
    }

    if (action == 'dpad') {
      // Handle tap-without-move for directional navigation
      if (!_dPadTouchIsMove) {
        double toRight = x - _joystickCenterX;
        double toLeft = _joystickCenterX - x;
        double toBottom = y - _joystickCenterY;
        double toTop = _joystickCenterY - y;

        if (toRight > toLeft && toRight > toTop && toRight > toBottom) {
          _state.dPadH = 1.0;
          _state.dPadV = 0.0;
        } else if (toLeft > toRight && toLeft > toTop && toLeft > toBottom) {
          _state.dPadH = -1.0;
          _state.dPadV = 0.0;
        } else if (toTop > toRight && toTop > toLeft && toTop > toBottom) {
          _state.dPadH = 0.0;
          _state.dPadV = -1.0;
        } else {
          _state.dPadH = 0.0;
          _state.dPadV = 1.0;
        }
        _connection.updateState(_state);

        _state.dPadH = 0.0;
        _state.dPadV = 0.0;
        _connection.updateState(_state);
      }

      setState(() {
        _thumbActive = false;
        _updateJoystickCenter();
      });
      _state.dPadH = 0;
      _state.dPadV = 0;
      _connection.updateState(_state);
      return;
    }

    if (action == 'buttons') {
      _releaseAllButtons();
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    final pointerId = event.pointer;
    final action = _pointerActions.remove(pointerId);

    if (action == 'dpad') {
      setState(() {
        _thumbActive = false;
        _updateJoystickCenter();
      });
      _state.dPadH = 0;
      _state.dPadV = 0;
      _connection.updateState(_state);
    } else if (action == 'quit') {
      setState(() => _quitHover = false);
    } else if (action == 'settings') {
      setState(() => _settingsHover = false);
    } else if (action == 'start') {
      setState(() => _startHover = false);
    } else if (action == 'buttons') {
      _releaseAllButtons();
    }
  }

  void _updateButtonsForPointer(double px, double py) {
    final size = _getSize();
    final x = px / size.width;
    final y = py / size.height;

    if (x < 0.5) return; // left half is dpad

    final bCenterX = 0.95 - 0.1 * _buttonScale + _buttonOffsX * 0.2;
    final bCenterY = 0.6 - 0.0 * _buttonScale - _buttonOffsY * 0.3;
    final bSep = 0.1 * _buttonScale;

    // Calculate distances to each button
    final punchBx = bCenterX - bSep;
    final punchBy = bCenterY;
    final throwBx = bCenterX;
    final throwBy = bCenterY - bSep;
    final jumpBx = bCenterX;
    final jumpBy = bCenterY + bSep;
    final bombBx = bCenterX + bSep;
    final bombBy = bCenterY;

    double punchDist = _dist(x, y, punchBx, punchBy);
    double throwDist = _dist(x, y, throwBx, throwBy);
    double jumpDist = _dist(x, y, jumpBx, jumpBy);
    double bombDist = _dist(x, y, bombBx, bombBy);

    double threshold = 0.3 / (4.0 / _buttonScale);

    bool newPunch = punchDist < threshold;
    bool newThrow = throwDist < threshold;
    bool newJump = jumpDist < threshold;
    bool newBomb = bombDist < threshold;

    // Ensure at least one button is pressed if in button area
    final s = 4.0 / _buttonScale;
    double bx = (x - bCenterX) * s;
    double by = (y - bCenterY) * s;
    double bufferMult = 2.0;
    if (x > 0.5 &&
        bx > -1.0 * bufferMult &&
        bx < 1.0 * bufferMult &&
        by > -1.0 * bufferMult &&
        by < 1.0 * bufferMult) {
      if (!newPunch && !newThrow && !newJump && !newBomb) {
        // Find closest
        if (punchDist < throwDist &&
            punchDist < jumpDist &&
            punchDist < bombDist) {
          newPunch = true;
        } else if (throwDist < punchDist &&
            throwDist < jumpDist &&
            throwDist < bombDist) {
          newThrow = true;
        } else if (jumpDist < punchDist &&
            jumpDist < throwDist &&
            jumpDist < bombDist) {
          newJump = true;
        } else {
          newBomb = true;
        }
      }
    }

    bool changed = false;

    if (newPunch != _punchPressed) {
      _punchPressed = newPunch;
      _state.punchPressed = newPunch;
      changed = true;
    }
    if (newThrow != _throwPressed) {
      _throwPressed = newThrow;
      _state.throwPressed = newThrow;
      changed = true;
    }
    if (newJump != _jumpPressed) {
      _jumpPressed = newJump;
      _state.jumpPressed = newJump;
      changed = true;
    }
    if (newBomb != _bombPressed) {
      _bombPressed = newBomb;
      _state.bombPressed = newBomb;
      changed = true;
    }

    if (changed) {
      _connection.updateState(_state);
      setState(() {});
    }
  }

  void _releaseAllButtons() {
    bool changed = false;
    if (_punchPressed) {
      _punchPressed = false;
      _state.punchPressed = false;
      changed = true;
    }
    if (_throwPressed) {
      _throwPressed = false;
      _state.throwPressed = false;
      changed = true;
    }
    if (_jumpPressed) {
      _jumpPressed = false;
      _state.jumpPressed = false;
      changed = true;
    }
    if (_bombPressed) {
      _bombPressed = false;
      _state.bombPressed = false;
      changed = true;
    }
    if (changed) {
      _connection.updateState(_state);
      setState(() {});
    }
  }

  double _dist(double x1, double y1, double x2, double y2) {
    return sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2));
  }

  bool _pointInBox(
    double x,
    double y,
    double bx,
    double by,
    double sx,
    double sy,
  ) {
    return x >= bx - 0.5 * sx &&
        x <= bx + 0.5 * sx &&
        y >= by - 0.5 * sy &&
        y <= by + 0.5 * sy;
  }

  // --- Settings dialog ---

  void _showSettings() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            contentPadding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            actionsPadding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            title: const Text('Settings', style: TextStyle(fontSize: 16)),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 280,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    overlayShape: SliderComponentShape.noOverlay,
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // D-Pad Type (at top, matching original order)
                      _buildSectionLabel('D-Pad Type'),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Radio<String>(
                            value: 'floating',
                            groupValue: _dPadType,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) {
                              setDialogState(() => _dPadType = v!);
                              setState(() {});
                            },
                          ),
                          const Text(
                            'Floating',
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(width: 12),
                          Radio<String>(
                            value: 'fixed',
                            groupValue: _dPadType,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) {
                              setDialogState(() => _dPadType = v!);
                              setState(() {});
                            },
                          ),
                          const Text('Fixed', style: TextStyle(fontSize: 13)),
                        ],
                      ),

                      // D-Pad Size
                      _buildSectionLabel('D-Pad Size'),
                      _buildSlider(_dPadScale, 0.5, 1.5, (v) {
                        setDialogState(() => _dPadScale = v);
                        setState(() => _updateJoystickCenter());
                      }),

                      // D-Pad Position
                      _buildSectionLabel('D-Pad Position'),
                      _buildSlider(_dPadOffsX, -0.25, 1.0, (v) {
                        setDialogState(() => _dPadOffsX = v);
                        setState(() => _updateJoystickCenter());
                      }),
                      _buildSlider(_dPadOffsY, -1.0, 0.8, (v) {
                        setDialogState(() => _dPadOffsY = v);
                        setState(() => _updateJoystickCenter());
                      }),

                      // Button Size
                      _buildSectionLabel('Button Size'),
                      _buildSlider(_buttonScale, 0.5, 1.5, (v) {
                        setDialogState(() => _buttonScale = v);
                        setState(() {});
                      }),

                      // Button Position
                      _buildSectionLabel('Button Position'),
                      _buildSlider(_buttonOffsX, -0.8, 0.25, (v) {
                        setDialogState(() => _buttonOffsX = v);
                        setState(() {});
                      }),
                      _buildSlider(_buttonOffsY, -1.0, 0.8, (v) {
                        setDialogState(() => _buttonOffsY = v);
                        setState(() {});
                      }),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  _savePrefs();
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 0),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }

  Widget _buildSlider(
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return SizedBox(
      height: 28,
      child: Slider(value: value, min: min, max: max, onChanged: onChanged),
    );
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnectionUpdate);
    _connection.dispose();

    // Restore orientation based on landscape lock preference
    _restoreOrientation();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    super.dispose();
  }

  Future<void> _restoreOrientation() async {
    final prefs = await SharedPreferences.getInstance();
    final landscapeLock = prefs.getBool('landscapeLock') ?? true;
    if (landscapeLock) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Gamepad canvas
          Listener(
            onPointerDown: _handlePointerDown,
            onPointerMove: _handlePointerMove,
            onPointerUp: _handlePointerUp,
            onPointerCancel: _handlePointerCancel,
            child: SizedBox.expand(
              child: CustomPaint(
                painter: GamepadPainter(
                  bgImage: _bgImage,
                  bombImage: _bombImage,
                  bombPressedImage: _bombPressedImage,
                  jumpImage: _jumpImage,
                  jumpPressedImage: _jumpPressedImage,
                  punchImage: _punchImage,
                  punchPressedImage: _punchPressedImage,
                  throwImage: _throwImage,
                  throwPressedImage: _throwPressedImage,
                  centerImage: _centerImage,
                  thumbImage: _thumbImage,
                  thumbPressedImage: _thumbPressedImage,
                  leaveImage: _leaveImage,
                  settingsImage: _settingsImage,
                  startImage: _startImage,
                  punchPressed: _punchPressed,
                  jumpPressed: _jumpPressed,
                  throwPressed: _throwPressed,
                  bombPressed: _bombPressed,

                  thumbActive: _thumbActive,
                  quitHover: _quitHover,
                  settingsHover: _settingsHover,
                  startHover: _startHover,
                  joystickCenterX: _joystickCenterX,
                  joystickCenterY: _joystickCenterY,
                  joystickX: _joystickX,
                  joystickY: _joystickY,
                  dPadScale: _dPadScale,
                  buttonScale: _buttonScale,
                  dPadOffsX: _dPadOffsX,
                  dPadOffsY: _dPadOffsY,
                  buttonOffsX: _buttonOffsX,
                  buttonOffsY: _buttonOffsY,
                ),
              ),
            ),
          ),

          // Lag meter / status at bottom center
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Center(
              child: Text(
                _connection.statusText,
                style: TextStyle(
                  color: Color(_connection.statusColor),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
