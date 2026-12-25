class AppConfig {
  AppConfig._();

  // ==========================================================
  // APPLICATION
  // ==========================================================

  static const String appName = 'SuperTunnel';

  static const String version = '1.2.0';

  // ==========================================================
  // BACKEND
  // ==========================================================

  static const String apiBaseUrl = 'https://api.supertunnel.net/api/v1';

  static const String publicIpUrl = 'https://api.ipify.org';

  // ==========================================================
  // VPN CONFIGURATION
  // ==========================================================

  static const String linuxCertificate = '/etc/ssl/certs/ISRG_Root_X1.pem';

  // ==========================================================
  // TIMEOUTS
  // ==========================================================

  static const Duration apiTimeout = Duration(seconds: 20);

  static const Duration vpnTimeout = Duration(seconds: 60);

  static const Duration restoreTimeout = Duration(seconds: 12);

  static const Duration splashDuration = Duration(milliseconds: 900);

  // ==========================================================
  // SECURE STORAGE
  // ==========================================================

  static const String sessionStorageKey = 'net.supertunnel.auth.session.v1';
}
