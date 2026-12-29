import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';

class LoginScreen extends StatefulWidget {
  final ApiService api;

  final VoidCallback onLogin;

  final String? message;

  const LoginScreen({
    super.key,
    required this.api,
    required this.onLogin,
    this.message,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController();

  final _password = TextEditingController();

  bool _loading = false;

  bool _hidden = true;

  bool _rememberMe = false;

  String? _error;

  String? _message;

  @override
  void initState() {
    super.initState();

    _message = widget.message;
  }

  // ==========================================================
  // LOGIN
  // ==========================================================

  Future<void> _login() async {
    if (_loading) return;

    final username = _username.text.trim();

    final password = _password.text;

    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _error = 'Enter your username and password.';
        _message = null;
      });

      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });

    try {
      await widget.api.login(username, password, rememberMe: _rememberMe);

      _password.clear();

      if (mounted) {
        widget.onLogin();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  void dispose() {
    _username.dispose();

    _password.dispose();

    super.dispose();
  }

  // ==========================================================
  // REMEMBER ME
  // ==========================================================

  Widget _buildRememberMe() {
    return Row(
      children: [
        Checkbox(
          value: _rememberMe,

          activeColor: AppColors.primary,

          checkColor: Colors.white,

          visualDensity: VisualDensity.compact,

          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),

          onChanged: _loading
              ? null
              : (value) {
                  setState(() {
                    _rememberMe = value ?? false;
                  });
                },
        ),

        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(6),

            onTap: _loading
                ? null
                : () {
                    setState(() {
                      _rememberMe = !_rememberMe;
                    });
                  },

            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),

              child: Text(
                'Remember me',

                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),

        const Tooltip(
          message:
            'Remember your login on this device '
            'until your current session expires.',

          child: Icon(
            Icons.info_outline_rounded,
            color: AppColors.textMuted,
            size: 17,
          ),
        ),
      ],
    );
  }

  // ==========================================================
  // MESSAGE
  // ==========================================================

  Widget _buildMessage(String message, Color color) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: color.withAlpha(18),

        borderRadius: BorderRadius.circular(12),

        border: Border.all(color: color.withAlpha(45)),
      ),

      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: color),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              message,

              style: TextStyle(color: color, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================
  // UI
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.72),
            radius: 1.05,

            colors: [Color(0xFF15284B), AppColors.background],
          ),
        ),

        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),

            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 350),

              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  const AppLogo(size: 82, glow: true),

                  const SizedBox(height: 20),

                  const Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Super',

                          style: TextStyle(color: AppColors.text),
                        ),

                        TextSpan(
                          text: 'Tunnel',

                          style: TextStyle(color: AppColors.primaryLight),
                        ),
                      ],
                    ),

                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.4,
                    ),
                  ),

                  const SizedBox(height: 8),

                  const Text(
                    'Your private connection.',

                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),

                  const SizedBox(height: 36),

                  const Align(
                    alignment: Alignment.centerLeft,

                    child: Text(
                      'Welcome back',

                      style: TextStyle(
                        color: AppColors.text,
                        fontSize: 21,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),

                  const SizedBox(height: 7),

                  const Align(
                    alignment: Alignment.centerLeft,

                    child: Text(
                      'Sign in to access your network.',

                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  TextField(
                    controller: _username,

                    enabled: !_loading,

                    autofocus: true,

                    autocorrect: false,

                    enableSuggestions: false,

                    textInputAction: TextInputAction.next,

                    decoration: const InputDecoration(
                      hintText: 'Username',

                      prefixIcon: Icon(Icons.person_outline_rounded, size: 21),
                    ),
                  ),

                  const SizedBox(height: 14),

                  TextField(
                    controller: _password,

                    enabled: !_loading,

                    obscureText: _hidden,

                    autocorrect: false,

                    enableSuggestions: false,

                    onSubmitted: (_) => _login(),

                    decoration: InputDecoration(
                      hintText: 'Password',

                      prefixIcon: const Icon(
                        Icons.lock_outline_rounded,
                        size: 21,
                      ),

                      suffixIcon: IconButton(
                        tooltip: _hidden ? 'Show password' : 'Hide password',

                        onPressed: () {
                          setState(() {
                            _hidden = !_hidden;
                          });
                        },

                        icon: Icon(
                          _hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,

                          size: 20,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 9),

                  _buildRememberMe(),

                  if (_message != null) ...[
                    const SizedBox(height: 10),

                    _buildMessage(_message!, AppColors.warning),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 10),

                    _buildMessage(_error!, AppColors.error),
                  ],

                  const SizedBox(height: 15),

                  FilledButton(
                    onPressed: _loading ? null : _login,

                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,

                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,

                            children: [
                              Text('Sign In'),

                              SizedBox(width: 10),

                              Icon(Icons.arrow_forward_rounded, size: 19),
                            ],
                          ),
                  ),

                  const SizedBox(height: 30),

                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,

                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 14,
                        color: AppColors.textMuted,
                      ),

                      SizedBox(width: 7),

                      Text(
                        'SuperTunnel  •  '
                        'v${AppConfig.version}',

                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
