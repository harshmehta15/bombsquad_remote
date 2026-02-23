/// Holds the current state of the gamepad inputs.
class GamepadState {
  bool punchPressed = false;
  bool jumpPressed = false;
  bool throwPressed = false;
  bool bombPressed = false;
  bool menuPressed = false;
  double dPadH = 0.0; // -1.0 to 1.0
  double dPadV = 0.0; // -1.0 to 1.0

  /// Compile state into protocol v1 format (16-bit).
  int toProtocolV1() {
    int s = 0;
    if (punchPressed) s |= 1;
    if (jumpPressed) s |= 1 << 1;
    if (throwPressed) s |= 1 << 2;
    if (bombPressed) s |= 1 << 3;
    if (menuPressed) s |= 1 << 4;
    // bits 5-9: d-pad H (sign bit + 4 mag bits)
    s |= (dPadH > 0 ? 1 : 0) << 5;
    s |= (dPadH.abs().clamp(0.0, 1.0) * 15.0).round() << 6;
    // bits 10-14: d-pad V (sign bit + 4 mag bits)
    s |= (dPadV > 0 ? 1 : 0) << 10;
    s |= (dPadV.abs().clamp(0.0, 1.0) * 15.0).round() << 11;
    return s & 0xFFFF;
  }

  /// Compile state into protocol v2 format (24-bit).
  int toProtocolV2() {
    int s = 0;
    if (menuPressed) s |= 1;
    if (jumpPressed) s |= 1 << 1;
    if (punchPressed) s |= 1 << 2;
    if (throwPressed) s |= 1 << 3;
    if (bombPressed) s |= 1 << 4;

    // bits 8-15: d-pad H (0-255, 128 = center)
    int hVal = (256.0 * (0.5 + dPadH * 0.5)).toInt().clamp(0, 255);
    s |= hVal << 8;
    // bits 16-23: d-pad V (0-255, 128 = center)
    int vVal = (256.0 * (0.5 + dPadV * 0.5)).toInt().clamp(0, 255);
    s |= vVal << 16;
    return s & 0xFFFFFF;
  }

  GamepadState copy() {
    return GamepadState()
      ..punchPressed = punchPressed
      ..jumpPressed = jumpPressed
      ..throwPressed = throwPressed
      ..bombPressed = bombPressed
      ..menuPressed = menuPressed
      ..dPadH = dPadH
      ..dPadV = dPadV;
  }
}
