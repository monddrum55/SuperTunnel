import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';

class SplashScreen extends StatelessWidget {
  final String? error;

  final VoidCallback? onRetry;

  final VoidCallback? onForget;

  final bool busy;

  const SplashScreen({
    super.key,
    this.error,
    this.onRetry,
    this.onForget,
    this.busy = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.35),
            radius: 1.1,

            colors: [Color(0xFF15284B), AppColors.background],
          ),
        ),

        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),

            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),

              child: Column(
                mainAxisSize: MainAxisSize.min,

                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.75, end: 1),

                    duration: const Duration(milliseconds: 650),

                    curve: Curves.easeOutCubic,

                    builder: (context, value, child) {
                      return Transform.scale(scale: value, child: child);
                    },

                    child: const AppLogo(size: 96, glow: true),
                  ),

                  const SizedBox(height: 25),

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

                  const SizedBox(height: 9),

                  const Text(
                    'Your private connection.',

                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),

                  const SizedBox(height: 46),

                  if (busy) ...[
                    const SizedBox(
                      width: 25,
                      height: 25,

                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.primary,
                      ),
                    ),

                    const SizedBox(height: 18),

                    const Text(
                      'Restoring your session...',

                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ] else ...[
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.warning,
                      size: 30,
                    ),

                    const SizedBox(height: 15),

                    const Text(
                      'Unable to restore session',

                      textAlign: TextAlign.center,

                      style: TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                      ),
                    ),

                    const SizedBox(height: 10),

                    Text(
                      error ?? 'Check your internet connection.',

                      textAlign: TextAlign.center,

                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 25),

                    FilledButton.icon(
                      onPressed: onRetry,

                      icon: const Icon(Icons.refresh_rounded),

                      label: const Text('Try again'),
                    ),

                    const SizedBox(height: 8),

                    TextButton(
                      onPressed: onForget,

                      child: const Text('Forget saved login'),
                    ),
                  ],

                  const SizedBox(height: 40),

                  const Text(
                    'SuperTunnel  •  v${AppConfig.version}',

                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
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
