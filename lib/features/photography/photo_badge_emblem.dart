import 'package:material_ui/material_ui.dart';

class PhotoBadgeEmblem extends StatelessWidget {
  const PhotoBadgeEmblem({
    required this.category,
    required this.tier,
    required this.unlocked,
    required this.icon,
    this.size = 46,
    super.key,
  });

  final String category;
  final String tier;
  final bool unlocked;
  final IconData icon;
  final double size;

  Color _iconColor() {
    if (!unlocked) return const Color(0xFF5B6664);
    return switch (tier) {
      'bronze' => const Color(0xFFF8D2A6),
      'silver' => const Color(0xFFF1F5F9),
      'gold' => const Color(0xFFFEF08A),
      _ => const Color(0xFF6EE7B7),
    };
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _EmblemPainter(category: category, tier: tier, unlocked: unlocked),
          ),
          Icon(icon, size: size * 0.37, color: _iconColor()),
        ],
      ),
    );
  }
}

class _EmblemPainter extends CustomPainter {
  _EmblemPainter({required this.category, required this.tier, required this.unlocked});

  final String category;
  final String tier;
  final bool unlocked;

  List<Color> _stops() {
    if (!unlocked) return const [Color(0xFF2D3635), Color(0xFF1D2423), Color(0xFF121716)];
    return switch (tier) {
      'bronze' => const [Color(0xFFF2BD88), Color(0xFFB86827), Color(0xFF63310D)],
      'silver' => const [Color(0xFFF8FAFC), Color(0xFF94A3B8), Color(0xFF475569)],
      'gold' => const [Color(0xFFFEF08A), Color(0xFFEAB308), Color(0xFF854D0E)],
      _ => const [Color(0xFFA7F3D0), Color(0xFF14B8A6), Color(0xFF065F46)],
    };
  }

  Path _poly(List<Offset> pts, Size s) {
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final p = Offset(pts[i].dx * s.width / 48, pts[i].dy * s.height / 48);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  Path _outer(Size s) => switch (category) {
        'Volume' => _poly(const [Offset(24, 3), Offset(42, 13.5), Offset(42, 34.5), Offset(24, 45), Offset(6, 34.5), Offset(6, 13.5)], s),
        'Collections' => Path()
          ..moveTo(24 * s.width / 48, 3 * s.height / 48)
          ..lineTo(41 * s.width / 48, 9 * s.height / 48)
          ..lineTo(41 * s.width / 48, 25 * s.height / 48)
          ..quadraticBezierTo(41 * s.width / 48, 37 * s.height / 48, 24 * s.width / 48, 45 * s.height / 48)
          ..quadraticBezierTo(7 * s.width / 48, 37 * s.height / 48, 7 * s.width / 48, 25 * s.height / 48)
          ..lineTo(7 * s.width / 48, 9 * s.height / 48)
          ..close(),
        'Darkroom' => _poly(const [Offset(14, 4), Offset(34, 4), Offset(44, 16), Offset(24, 45), Offset(4, 16)], s),
        'AI Coach' => _poly(const [
            Offset(24, 2), Offset(28.8, 7.6), Offset(36.1, 6.1), Offset(37.7, 13.4), Offset(44.5, 17.5),
            Offset(42, 24.5), Offset(44.5, 31.5), Offset(37.7, 35.6), Offset(36.1, 42.9), Offset(28.8, 41.4),
            Offset(24, 46), Offset(19.2, 41.4), Offset(11.9, 42.9), Offset(10.3, 35.6), Offset(3.5, 31.5),
            Offset(6, 24.5), Offset(3.5, 17.5), Offset(10.3, 13.4), Offset(11.9, 6.1), Offset(19.2, 7.6),
          ], s),
        'Score' => _poly(const [Offset(16, 3), Offset(32, 3), Offset(45, 16), Offset(45, 32), Offset(32, 45), Offset(16, 45), Offset(3, 32), Offset(3, 16)], s),
        'Craft' => Path()..addOval(Rect.fromLTWH(s.width * 3 / 48, s.height * 3 / 48, s.width * 42 / 48, s.height * 42 / 48)),
        _ => _poly(const [Offset(8, 4), Offset(40, 4), Offset(43, 12), Offset(40, 31), Offset(24, 45), Offset(8, 31), Offset(5, 12)], s),
      };

  Path _inner(Size s) => switch (category) {
        'Volume' => _poly(const [Offset(24, 7), Offset(38.5, 15.5), Offset(38.5, 32.5), Offset(24, 41), Offset(9.5, 32.5), Offset(9.5, 15.5)], s),
        'Collections' => Path()
          ..moveTo(24 * s.width / 48, 7 * s.height / 48)
          ..lineTo(37 * s.width / 48, 11.8 * s.height / 48)
          ..lineTo(37 * s.width / 48, 24.5 * s.height / 48)
          ..quadraticBezierTo(37 * s.width / 48, 34.5 * s.height / 48, 24 * s.width / 48, 41 * s.height / 48)
          ..quadraticBezierTo(11 * s.width / 48, 34.5 * s.height / 48, 11 * s.width / 48, 24.5 * s.height / 48)
          ..lineTo(11 * s.width / 48, 11.8 * s.height / 48)
          ..close(),
        'Darkroom' => _poly(const [Offset(16, 8), Offset(32, 8), Offset(39.5, 17), Offset(24, 40), Offset(8.5, 17)], s),
        'Score' => _poly(const [Offset(17.5, 7), Offset(30.5, 7), Offset(41, 17.5), Offset(41, 30.5), Offset(30.5, 41), Offset(17.5, 41), Offset(7, 30.5), Offset(7, 17.5)], s),
        'Challenges' => _poly(const [Offset(11.5, 8), Offset(36.5, 8), Offset(39, 13.5), Offset(36.5, 29), Offset(24, 40), Offset(11.5, 29), Offset(9, 13.5)], s),
        _ => Path()..addOval(Rect.fromLTWH(s.width * 8 / 48, s.height * 8 / 48, s.width * 32 / 48, s.height * 32 / 48)),
      };

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = _outer(size);
    final inner = _inner(size);

    if (unlocked && (tier == 'platinum' || tier == 'gold')) {
      canvas.drawPath(
        outer,
        Paint()
          ..color = (tier == 'platinum' ? const Color(0xFF14B8A6) : const Color(0xFFEAB308)).withValues(alpha: 0.25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }

    canvas
      ..drawPath(
        outer,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _stops(),
            stops: const [0, 0.48, 1],
          ).createShader(rect),
      )
      ..drawPath(
        inner,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: unlocked
                ? const [Color(0xFF1A2321), Color(0xFF090E0D)]
                : const [Color(0xFF141918), Color(0xFF0B0E0E)],
          ).createShader(rect),
      )
      ..drawPath(
        inner,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: unlocked ? 0.24 : 0.05),
              Colors.white.withValues(alpha: 0),
            ],
            stops: const [0, 0.46],
          ).createShader(rect),
      );
  }

  @override
  bool shouldRepaint(_EmblemPainter old) =>
      old.category != category || old.tier != tier || old.unlocked != unlocked;
}
