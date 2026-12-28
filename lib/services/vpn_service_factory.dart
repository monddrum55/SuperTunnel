import 'dart:io';

import 'macos_vpn_service.dart';
import 'vpn_service.dart';

class VpnServiceFactory {
  VpnServiceFactory._();

  static bool get clientSupported {
    return Platform.isLinux || Platform.isMacOS;
  }

  static VpnService? create() {
    if (Platform.isLinux) {
      return null;
    }

    if (Platform.isMacOS) {
      return MacOSVpnService();
    }

    throw UnsupportedError('VPN is unavailable on this platform.');
  }
}
