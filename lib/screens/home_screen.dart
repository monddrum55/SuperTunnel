import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/vpn_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/location_card.dart';
import '../widgets/power_button.dart';
import '../config.dart';

class HomeScreen extends StatefulWidget {
  final ApiService api;
  final VpnService? vpn;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.api,
    required this.vpn,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<VpnLocation> _locations = [];

  VpnLocation? _selected;

  bool _connected = false;
  bool _busy = false;
  bool _initializing = true;
  bool _checking = false;
  bool _disconnecting = false;
  bool _loggingOut = false;

  String _ip = 'Checking...';
  String? _error;

  DateTime? _connectedAt;

  Duration _duration = Duration.zero;

  Timer? _timer;
  Timer? _monitor;

  int _ipRequest = 0;

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

  @override
  void initState() {
    super.initState();

    if (widget.vpn == null) {
      _initializing = false;
      unawaited(_refreshIp());
      return;
    }

    _initialize();

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_connectedAt == null || !mounted) {
        return;
      }

      setState(() {
        _duration = DateTime.now().difference(_connectedAt!);
      });
    });

    _monitor = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _checkConnection(),
    );
  }

  Future<void> _initialize() async {
    if (!mounted) return;

    setState(() {
      _initializing = true;
      _error = null;
    });

    try {
      final locations = await widget.api.locations();

      if (!mounted) return;

      setState(() {
        _locations = locations;

        if (locations.isNotEmpty) {
          _selected = locations.first;
        } else {
          _error = 'No VPN locations available.';
        }
      });

      await _refreshIp();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _initializing = false);
      }
    }
  }

  // ==========================================================
  // PUBLIC IP
  // ==========================================================

  Future<void> _refreshIp() async {
    final requestId = ++_ipRequest;

    debugPrint('[SuperTunnel] Refreshing IP request #$requestId');

    if (!mounted) return;

    setState(() {
      _ip = 'Checking...';
    });

    final result = await widget.api.publicIp();

    if (!mounted || requestId != _ipRequest) {
      return;
    }

    debugPrint('[SuperTunnel] Updating UI public IP: $result');

    setState(() {
      _ip = result;
    });
  }

  Future<void> _refreshIpAfterConnection() async {
    await Future.delayed(const Duration(seconds: 2));

    if (!mounted || !_connected) return;

    await _refreshIp();
  }

  // ==========================================================
  // CONNECTION MONITORING
  // ==========================================================

  Future<void> _checkConnection() async {
    if (_busy || _checking || !_connected) {
      return;
    }

    _checking = true;

    try {
      final active = await widget.vpn!.isConnected();

      if (!mounted || _busy || !_connected) {
        return;
      }

      if (!active) {
        setState(() {
          _connected = false;
          _connectedAt = null;
          _duration = Duration.zero;
          _error = 'VPN connection was interrupted.';
        });

        await _refreshIp();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unable to verify VPN status.';
        });
      }
    } finally {
      _checking = false;
    }
  }

  // ==========================================================
  // CONNECT / DISCONNECT
  // ==========================================================

  Future<void> _toggle() async {
    if (_busy || _initializing || _selected == null) {
      return;
    }

    setState(() {
      _busy = true;
      _disconnecting = _connected;
      _error = null;
    });

    try {
      if (_connected) {
        await _disconnect();
      } else {
        await _connect();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _disconnecting = false;
        });
      }
    }
  }

  Future<void> _connect() async {
    final location = _selected!;

    final session = await widget.api.createSession(location.id);

    try {
      if (session.hostname != location.hostname) {
        throw VpnException('VPN location does not match the server.');
      }

      await widget.vpn!.connect(session);
    } catch (_) {
      try {
        await widget.api.revokeSession();
      } catch (_) {}

      rethrow;
    }

    if (!mounted) return;

    setState(() {
      _connected = true;
      _connectedAt = DateTime.now();
      _duration = Duration.zero;
      _ip = 'Checking...';
    });

    // Refresh independently from VPN connection activation.
    unawaited(_refreshIpAfterConnection());
  }

  Future<void> _disconnect() async {
    await widget.vpn?.disconnect();

    if (mounted) {
      setState(() {
        _connected = false;
        _connectedAt = null;
        _duration = Duration.zero;
        _ip = 'Checking...';
      });
    }

    try {
      await widget.api.revokeSession();
    } finally {
      await _refreshIp();
    }
  }

  // ==========================================================
  // LOGOUT
  // ==========================================================

  Future<void> _logout() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _loggingOut = true;
      _error = null;
    });

    try {
      await widget.vpn?.disconnect();

      try {
        await widget.api.logout();
      } catch (_) {
        // The API service clears local authentication.
        // Server-side expiration remains the fallback.
      }

      if (mounted) {
        widget.onLogout();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
        _busy = false;
        _loggingOut = false;
      });
    }
  }

  // ==========================================================
  // LOCATION SELECTOR
  // ==========================================================

  Future<void> _chooseLocation() async {
    if (_connected || _busy || _initializing) {
      return;
    }

    final selected = await showModalBottomSheet<VpnLocation>(
      context: context,

      backgroundColor: AppColors.surface,

      showDragHandle: true,

      isScrollControlled: true,

      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),

      builder: (context) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.65,
            ),

            child: Column(
              mainAxisSize: MainAxisSize.min,

              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(22, 0, 22, 16),

                  child: Align(
                    alignment: Alignment.centerLeft,

                    child: Text(
                      'VPN locations',

                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                ),

                const Divider(height: 1),

                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,

                    itemCount: _locations.length,

                    itemBuilder: (context, index) {
                      final location = _locations[index];

                      final selected = _selected?.id == location.id;

                      final code = location.id.length >= 2
                          ? location.id.substring(0, 2)
                          : '--';

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 8,
                        ),

                        leading: CountryFlag(code: code),

                        title: Text(
                          location.country,

                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),

                        subtitle: Text(
                          location.hostname,

                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),

                        trailing: selected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.connected,
                              )
                            : null,

                        onTap: () {
                          Navigator.pop(context, location);
                        },
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() {
        _selected = selected;
      });
    }
  }

  // ==========================================================
  // DISPLAY VALUES
  // ==========================================================

  String get _formattedDuration {
    String two(int value) {
      return value.toString().padLeft(2, '0');
    }

    return '${two(_duration.inHours)}:'
        '${two(_duration.inMinutes % 60)}:'
        '${two(_duration.inSeconds % 60)}';
  }

  String get _status {
    if (_loggingOut) {
      return 'Signing out...';
    }

    if (_initializing) {
      return 'Loading...';
    }

    if (_busy) {
      return _disconnecting ? 'Disconnecting...' : 'Connecting...';
    }

    return _connected ? 'Connected' : 'Disconnected';
  }

  Color get _statusColor {
    if (_busy || _initializing) {
      return AppColors.warning;
    }

    return _connected ? AppColors.connected : AppColors.textSecondary;
  }

  String get _buttonHint {
    if (_busy || _initializing) {
      return 'Please wait';
    }

    if (_selected == null) {
      return 'No location selected';
    }

    return _connected ? 'Click to disconnect' : 'Click to connect';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _monitor?.cancel();

    super.dispose();
  }

  // ==========================================================
  // HEADER
  // ==========================================================

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,

      children: [
        AppBrand(connected: _connected),

        PopupMenuButton<String>(
          enabled: !_busy,

          tooltip: 'Account',

          color: AppColors.surfaceLight,

          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),

          onSelected: (value) {
            if (value == 'logout') {
              _logout();
            }
          },

          itemBuilder: (context) => [
            PopupMenuItem<String>(
              enabled: false,

              child: Text(
                widget.api.username,

                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),

            const PopupMenuDivider(),

            const PopupMenuItem<String>(
              value: 'logout',

              child: Row(
                children: [
                  Icon(Icons.logout_rounded, color: AppColors.error, size: 19),

                  SizedBox(width: 12),

                  Text('Sign out'),
                ],
              ),
            ),
          ],

          child: Container(
            width: 39,
            height: 39,

            decoration: BoxDecoration(
              color: AppColors.surface,

              shape: BoxShape.circle,

              border: Border.all(color: AppColors.border),
            ),

            alignment: Alignment.center,

            child: Text(
              widget.api.username.isEmpty
                  ? 'U'
                  : widget.api.username[0].toUpperCase(),

              style: const TextStyle(
                color: AppColors.primaryLight,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // STATUS
  // ==========================================================

  Widget _buildStatus() {
    return Column(
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),

          child: Row(
            key: ValueKey(_status),

            mainAxisAlignment: MainAxisAlignment.center,

            children: [
              Container(
                width: 8,
                height: 8,

                decoration: BoxDecoration(
                  color: _statusColor,
                  shape: BoxShape.circle,

                  boxShadow: [
                    BoxShadow(
                      color: _statusColor.withAlpha(80),
                      blurRadius: 9,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 9),

              Text(
                _status,

                style: TextStyle(
                  color: _statusColor,
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.4,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 9),

        Text(
          _formattedDuration,

          style: const TextStyle(
            color: AppColors.text,
            fontSize: 25,
            fontFamily: 'monospace',
            fontWeight: FontWeight.w500,
            letterSpacing: 1.5,
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // PUBLIC IP
  // ==========================================================

  Widget _buildIpCard() {
    return Container(
      padding: const EdgeInsets.only(left: 16, right: 5, top: 5, bottom: 5),

      decoration: BoxDecoration(
        color: AppColors.surface.withAlpha(140),

        borderRadius: BorderRadius.circular(16),

        border: Border.all(color: AppColors.border.withAlpha(150)),
      ),

      child: Row(
        children: [
          Icon(
            _connected ? Icons.lock_rounded : Icons.language_rounded,

            color: _connected ? AppColors.connected : AppColors.textSecondary,

            size: 18,
          ),

          const SizedBox(width: 10),

          const Text(
            'Public IP',

            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              _ip,

              textAlign: TextAlign.right,

              overflow: TextOverflow.ellipsis,

              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),

          IconButton(
            tooltip: 'Refresh public IP',

            onPressed: _busy ? null : _refreshIp,

            icon: const Icon(
              Icons.refresh_rounded,
              size: 17,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // ERROR MESSAGE
  // ==========================================================

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: AppColors.error.withAlpha(17),

        borderRadius: BorderRadius.circular(14),
      ),

      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 19,
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              _error ?? '',

              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ),

          if (_locations.isEmpty)
            TextButton(onPressed: _initialize, child: const Text('Retry'))
          else
            IconButton(
              onPressed: () {
                setState(() => _error = null);
              },

              icon: const Icon(Icons.close_rounded, size: 18),
            ),
        ],
      ),
    );
  }

  // ==========================================================
  // MAIN UI
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    final glowColor = _connected
        ? const Color(0xFF10372F)
        : const Color(0xFF14274A);

    return Scaffold(
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 500),

        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.25),
            radius: 0.95,

            colors: [glowColor, AppColors.background],
          ),
        ),

        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),

              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),

                child: Column(
                  mainAxisSize: MainAxisSize.min,

                  children: [
                    _buildHeader(),

                    const SizedBox(height: 32),

                    _buildStatus(),

                    const SizedBox(height: 18),

                    PowerButton(
                      connected: _connected,
                      loading: _busy || _initializing,
                      onPressed: _toggle,
                    ),

                    const SizedBox(height: 12),

                    Text(
                      _buttonHint,

                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 25),

                    const Align(
                      alignment: Alignment.centerLeft,

                      child: Text(
                        'VPN LOCATION',

                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    LocationCard(
                      location: _selected,
                      connected: _connected,

                      enabled: !_connected && !_busy && !_initializing,

                      onTap: _chooseLocation,
                    ),

                    const SizedBox(height: 12),

                    _buildIpCard(),

                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      _buildError(),
                    ],

                    const SizedBox(height: 19),

                    const Text(
                      'SuperTunnel  •  v${AppConfig.version}',

                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
