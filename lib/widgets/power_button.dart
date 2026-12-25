import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class PowerButton extends StatefulWidget {
  final bool connected;
  final bool loading;
  final VoidCallback onPressed;

  const PowerButton({
    super.key,
    required this.connected,
    required this.loading,
    required this.onPressed,
  });

  @override
  State<PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<PowerButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool _hovered = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );

    if (widget.loading) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(PowerButton oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.loading != oldWidget.loading) {
      if (widget.loading) {
        _controller.repeat();
      } else {
        _controller.stop();
        _controller.reset();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.loading
        ? AppColors.warning
        : widget.connected
        ? AppColors.connected
        : AppColors.primary;

    return Semantics(
      button: true,
      enabled: !widget.loading,
      label: widget.connected ? 'Disconnect VPN' : 'Connect VPN',
      child: MouseRegion(
        cursor: widget.loading
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,

        onEnter: (_) {
          setState(() => _hovered = true);
        },

        onExit: (_) {
          setState(() => _hovered = false);
        },

        child: AnimatedScale(
          duration: const Duration(milliseconds: 180),
          scale: _hovered && !widget.loading ? 1.035 : 1.0,

          child: SizedBox(
            width: 236,
            height: 236,

            child: Stack(
              alignment: Alignment.center,

              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  width: 202,
                  height: 202,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withAlpha(13),

                    boxShadow: [
                      BoxShadow(
                        color: color.withAlpha(_hovered ? 50 : 30),
                        blurRadius: 38,
                        spreadRadius: 6,
                      ),
                    ],
                  ),
                ),

                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    return CustomPaint(
                      size: const Size(230, 230),
                      painter: _RingPainter(
                        color: color,
                        progress: _controller.value,
                        loading: widget.loading,
                      ),
                    );
                  },
                ),

                AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  width: 184,
                  height: 184,

                  padding: const EdgeInsets.all(7),

                  decoration: BoxDecoration(
                    shape: BoxShape.circle,

                    border: Border.all(color: color.withAlpha(120), width: 1.5),

                    color: AppColors.background,
                  ),

                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),

                    decoration: BoxDecoration(
                      shape: BoxShape.circle,

                      gradient: RadialGradient(
                        center: const Alignment(-0.3, -0.4),
                        radius: 1,

                        colors: [
                          Color.alphaBlend(
                            color.withAlpha(55),
                            AppColors.surfaceLight,
                          ),

                          AppColors.surface,
                        ],
                      ),

                      border: Border.all(color: color.withAlpha(170), width: 2),
                    ),

                    child: Material(
                      color: Colors.transparent,

                      child: InkWell(
                        customBorder: const CircleBorder(),

                        onTap: widget.loading ? null : widget.onPressed,

                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),

                            child: Icon(
                              Icons.power_settings_new_rounded,
                              key: ValueKey(widget.connected),
                              color: color,
                              size: 76,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final Color color;
  final double progress;
  final bool loading;

  _RingPainter({
    required this.color,
    required this.progress,
    required this.loading,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    final radius = size.width / 2 - 4;

    for (int i = 0; i < 64; i++) {
      final angle = (i / 64) * math.pi * 2;

      final major = i % 8 == 0;

      final length = major ? 10.0 : 5.0;

      final start = Offset(
        center.dx + math.cos(angle) * (radius - length),
        center.dy + math.sin(angle) * (radius - length),
      );

      final end = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );

      final paint = Paint()
        ..isAntiAlias = true
        ..color = color.withAlpha(major ? 155 : 65)
        ..strokeWidth = major ? 2 : 1.2
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(start, end, paint);
    }

    if (loading) {
      final paint = Paint()
        ..isAntiAlias = true
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - 14),
        progress * math.pi * 2,
        math.pi * 0.65,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.progress != progress ||
        oldDelegate.loading != loading;
  }
}
