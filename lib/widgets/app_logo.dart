import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class AppLogo extends StatelessWidget {
  final double size;
  final bool connected;
  final bool glow;

  const AppLogo({
    super.key,
    this.size = 64,
    this.connected = false,
    this.glow = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = connected ? AppColors.connected : AppColors.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: color.withAlpha(45),
                  blurRadius: 38,
                  spreadRadius: 4,
                ),
              ]
            : [],
      ),
      child: CustomPaint(painter: _LogoPainter(connected: connected)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  final bool connected;

  _LogoPainter({required this.connected});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final shield = Path()
      ..moveTo(w * 0.50, h * 0.04)
      ..lineTo(w * 0.89, h * 0.19)
      ..quadraticBezierTo(w * 0.94, h * 0.21, w * 0.94, h * 0.28)
      ..lineTo(w * 0.94, h * 0.46)
      ..cubicTo(w * 0.94, h * 0.70, w * 0.75, h * 0.87, w * 0.50, h * 0.97)
      ..cubicTo(w * 0.25, h * 0.87, w * 0.06, h * 0.70, w * 0.06, h * 0.46)
      ..lineTo(w * 0.06, h * 0.28)
      ..quadraticBezierTo(w * 0.06, h * 0.21, w * 0.11, h * 0.19)
      ..close();

    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: connected
          ? [const Color(0xFF66F3C5), AppColors.connectedDark]
          : [const Color(0xFF7FAFFF), const Color(0xFF326BEE)],
    );

    final background = Paint()
      ..isAntiAlias = true
      ..shader = gradient.createShader(Offset.zero & size);

    canvas.drawPath(shield, background);

    final symbol = Path()
      ..moveTo(w * 0.68, h * 0.31)
      ..cubicTo(w * 0.56, h * 0.22, w * 0.31, h * 0.25, w * 0.31, h * 0.38)
      ..cubicTo(w * 0.31, h * 0.50, w * 0.69, h * 0.43, w * 0.69, h * 0.58)
      ..cubicTo(w * 0.69, h * 0.72, w * 0.44, h * 0.76, w * 0.31, h * 0.65);

    final symbolPaint = Paint()
      ..color = Colors.white
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(symbol, symbolPaint);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) {
    return oldDelegate.connected != connected;
  }
}

class AppBrand extends StatelessWidget {
  final bool connected;

  const AppBrand({super.key, this.connected = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: 33, connected: connected),

        const SizedBox(width: 10),

        const Text(
          'Super',
          style: TextStyle(
            color: AppColors.text,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
        ),

        AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 300),
          style: TextStyle(
            color: connected ? AppColors.connected : AppColors.primaryLight,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
          child: const Text('Tunnel'),
        ),
      ],
    );
  }
}
