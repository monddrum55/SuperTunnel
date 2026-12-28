import 'dart:io';

abstract final class AppFeatures {
  static const bool macosVpnEnabled = bool.fromEnvironment(
    'ENABLE_MACOS_VPN',
    defaultValue: false,
  );

  static bool get vpnEnabled {
    return Platform.isMacOS && macosVpnEnabled;
  }

  static bool get vpnTemporarilyDisabled {
    return Platform.isMacOS && !macosVpnEnabled;
  }

  static String get vpnUnavailableMessage {
    if (vpnTemporarilyDisabled) {
      return 'VPN is temporarily unavailable on macOS.';
    }

    return 'VPN is unavailable on this platform.';
  }
}
