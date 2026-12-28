import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'config.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'services/api_service.dart';
import 'services/vpn_service_factory.dart';
import 'services/vpn_service.dart';
import 'theme/app_theme.dart';

// ============================================================
// APPLICATION STARTUP
// ============================================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
    await windowManager.ensureInitialized();

    const options = WindowOptions(
      size: Size(400, 680),

      minimumSize: Size(380, 620),

      maximumSize: Size(460, 820),

      center: true,

      backgroundColor: AppColors.background,

      skipTaskbar: false,

      title: 'SuperTunnel',

      titleBarStyle: TitleBarStyle.normal,
    );

    windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();

      await windowManager.focus();
    });
  }

  runApp(const SuperTunnelApp());
}

// ============================================================
// APPLICATION STATE
// ============================================================

enum AppAuthState { restoring, login, authenticated, unavailable }

// ============================================================
// APPLICATION
// ============================================================

class SuperTunnelApp extends StatefulWidget {
  const SuperTunnelApp({super.key});

  @override
  State<SuperTunnelApp> createState() => _SuperTunnelAppState();
}

class _SuperTunnelAppState extends State<SuperTunnelApp> {
  final ApiService _api = ApiService();

  late final VpnService? _vpn = VpnServiceFactory.create();

  AppAuthState _state = AppAuthState.restoring;

  String? _message;

  String? _restoreError;

  bool _restoring = false;

  bool _endingSession = false;

  @override
  void initState() {
    super.initState();

    if (VpnServiceFactory.clientSupported) {
      _restoreSession();
    }
  }

  // ==========================================================
  // AUTOMATIC SESSION RESTORATION
  // ==========================================================

  Future<void> _restoreSession() async {
    if (_restoring) return;

    _restoring = true;

    setState(() {
      _state = AppAuthState.restoring;
      _restoreError = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        _api.restoreSession(),
        Future<void>.delayed(AppConfig.splashDuration),
      ]);

      if (!mounted) return;

      final result = results.first as SessionRestoreResult;

      setState(() {
        switch (result) {
          case SessionRestoreResult.authenticated:
            _state = AppAuthState.authenticated;

            _message = null;

            break;

          case SessionRestoreResult.noSession:
            _state = AppAuthState.login;

            _message = null;

            break;

          case SessionRestoreResult.expired:
            _state = AppAuthState.login;

            _message =
                'Your session expired. '
                'Please sign in again.';

            break;

          case SessionRestoreResult.unavailable:
          case SessionRestoreResult.storageError:
            _state = AppAuthState.unavailable;

            _restoreError = _api.restoreError;

            break;
        }
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _state = AppAuthState.unavailable;

        _restoreError = 'Unable to restore your login.';
      });
    } finally {
      _restoring = false;
    }
  }

  // ==========================================================
  // MANUAL LOGIN
  // ==========================================================

  void _onLogin() {
    if (!mounted) return;

    setState(() {
      _state = AppAuthState.authenticated;

      _message = null;

      _restoreError = null;
    });
  }

  // ==========================================================
  // MANUAL LOGOUT
  // ==========================================================

  void _onLogout() {
    if (!mounted) return;

    setState(() {
      _state = AppAuthState.login;

      _message = _api.storageWarning;

      _restoreError = null;
    });
  }

  // ==========================================================
  // FORGET SAVED LOGIN
  // ==========================================================

  Future<void> _forgetSavedLogin() async {
    if (_restoring) return;

    _restoring = true;

    setState(() {
      _state = AppAuthState.restoring;
    });

    try {
      await _api.discardSavedSession();

      if (!mounted) return;

      setState(() {
        _state = AppAuthState.login;

        _message = null;

        _restoreError = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _state = AppAuthState.unavailable;

        _restoreError = e.toString();
      });
    } finally {
      _restoring = false;
    }
  }

  // ==========================================================
  // EXPIRED SESSION
  // ==========================================================

  Future<void> _endExpiredSession() async {
    if (_endingSession) return;

    setState(() {
      _endingSession = true;
    });

    try {
      // Keep using the existing VPN disconnection logic.

      await _vpn?.disconnect();

      await _api.logout();

      if (!mounted) return;

      setState(() {
        _state = AppAuthState.login;

        _message =
            _api.storageWarning ??
            'Your session expired. '
                'Please sign in again.';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _message = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _endingSession = false;
        });
      }
    }
  }

  // ==========================================================
  // AUTHENTICATED HOME
  // ==========================================================

  Widget _buildAuthenticatedHome() {
    return Stack(
      key: const ValueKey('authenticated'),

      children: [
        HomeScreen(
          key: const ValueKey('home'),

          api: _api,

          vpn: _vpn,

          onLogout: _onLogout,
        ),

        ValueListenableBuilder<bool>(
          valueListenable: _api.sessionExpired,

          builder: (context, expired, child) {
            if (!expired) {
              return const SizedBox.shrink();
            }

            return Positioned.fill(
              child: Material(
                color: AppColors.background.withAlpha(230),

                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(28),

                    child: Container(
                      padding: const EdgeInsets.all(24),

                      decoration: BoxDecoration(
                        color: AppColors.surface,

                        borderRadius: BorderRadius.circular(22),

                        border: Border.all(color: AppColors.border),
                      ),

                      child: Column(
                        mainAxisSize: MainAxisSize.min,

                        children: [
                          const Icon(
                            Icons.schedule_rounded,

                            color: AppColors.warning,

                            size: 46,
                          ),

                          const SizedBox(height: 20),

                          const Text(
                            'Session expired',

                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),

                          const SizedBox(height: 12),

                          const Text(
                            'Please sign in again to '
                            'continue using SuperTunnel.',

                            textAlign: TextAlign.center,

                            style: TextStyle(
                              color: AppColors.textSecondary,

                              fontSize: 14,

                              height: 1.5,
                            ),
                          ),

                          if (_message != null) ...[
                            const SizedBox(height: 14),

                            Text(
                              _message!,

                              textAlign: TextAlign.center,

                              style: const TextStyle(
                                color: AppColors.error,
                                fontSize: 12,
                              ),
                            ),
                          ],

                          const SizedBox(height: 25),

                          FilledButton(
                            onPressed: _endingSession
                                ? null
                                : _endExpiredSession,

                            child: _endingSession
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,

                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Disconnect & Sign In'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  // ==========================================================
  // SCREEN SELECTION
  // ==========================================================

  Widget _buildScreen() {
    if (!VpnServiceFactory.clientSupported) {
      return const Scaffold(
        body: Center(child: Text('Platform support coming soon.')),
      );
    }

    switch (_state) {
      case AppAuthState.restoring:
        return const SplashScreen(key: ValueKey('restoring'));

      case AppAuthState.unavailable:
        return SplashScreen(
          key: const ValueKey('unavailable'),

          busy: false,

          error: _restoreError,

          onRetry: _restoreSession,

          onForget: _forgetSavedLogin,
        );

      case AppAuthState.login:
        return LoginScreen(
          key: const ValueKey('login'),

          api: _api,

          onLogin: _onLogin,

          message: _message,
        );

      case AppAuthState.authenticated:
        return _buildAuthenticatedHome();
    }
  }

  @override
  void dispose() {
    _api.dispose();

    super.dispose();
  }

  // ==========================================================
  // MAIN UI
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,

      debugShowCheckedModeBanner: false,

      theme: AppTheme.dark,

      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),

        switchInCurve: Curves.easeOut,

        switchOutCurve: Curves.easeIn,

        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,

            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.035, 0),
                end: Offset.zero,
              ).animate(animation),

              child: child,
            ),
          );
        },

        child: _buildScreen(),
      ),
    );
  }
}
