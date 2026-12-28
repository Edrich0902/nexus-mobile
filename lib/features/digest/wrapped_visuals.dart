import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum WrappedTexture { none, halftone, blueprint, stripes, spotlight }

class WrappedTextureLayer extends StatelessWidget {
  const WrappedTextureLayer({required this.texture, super.key});

  final WrappedTexture texture;

  @override
  Widget build(BuildContext context) {
    if (texture == WrappedTexture.none) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(
        painter: _TexturePainter(texture),
        size: Size.infinite,
      ),
    );
  }
}

class _TexturePainter extends CustomPainter {
  const _TexturePainter(this.texture);

  final WrappedTexture texture;

  @override
  void paint(Canvas canvas, Size size) {
    switch (texture) {
      case WrappedTexture.halftone:
        final p = Paint()..color = const Color(0x28000000);
        for (double y = 10; y < size.height; y += 22) {
          for (double x = 10; x < size.width; x += 22) {
            canvas.drawCircle(Offset(x, y), 1.4, p);
          }
        }
      case WrappedTexture.blueprint:
        final p = Paint()
          ..color = const Color(0x1C94C5FF)
          ..strokeWidth = 1;
        for (double y = 0; y < size.height; y += 36) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        for (double x = 0; x < size.width; x += 36) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
      case WrappedTexture.stripes:
        final p = Paint()
          ..color = const Color(0x0DFFFFFF)
          ..strokeWidth = 12;
        for (double i = -size.height; i < size.width + size.height; i += 32) {
          canvas.drawLine(Offset(i, 0), Offset(i - size.height, size.height), p);
        }
      case WrappedTexture.spotlight:
        final rect = Offset.zero & size;
        final paint = Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, -0.85),
            radius: 1.0,
            colors: [Color(0x4534D399), Color(0x00000000)],
          ).createShader(rect);
        canvas.drawRect(rect, paint);
      case WrappedTexture.none:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _TexturePainter oldDelegate) => oldDelegate.texture != texture;
}

class CheckeredBar extends StatelessWidget {
  const CheckeredBar({this.height = 12, this.squares = 12, super.key});

  final double height;
  final int squares;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _CheckeredPainter(squares)),
    ),
  );
}

class _CheckeredPainter extends CustomPainter {
  const _CheckeredPainter(this.squares);

  final int squares;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = 2;
    final cellH = size.height / rows;
    final cellW = cellH;
    final cols = (size.width / cellW).ceil();
    final white = Paint()..color = const Color(0xD9FFFFFF);
    final dark = Paint()..color = const Color(0x33000000);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        canvas.drawRect(
          Rect.fromLTWH(c * cellW, r * cellH, cellW, cellH),
          (r + c).isEven ? white : dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckeredPainter oldDelegate) => false;
}

class BarcodeStrip extends StatelessWidget {
  const BarcodeStrip({this.width = 110, this.height = 22, super.key});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: CustomPaint(painter: _BarcodePainter()),
  );
}

class _BarcodePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const pattern = [2.0, 2.0, 4.0, 1.0, 2.0, 3.0, 1.0, 2.0, 5.0, 2.0, 1.0, 3.0, 2.0, 1.0, 4.0, 2.0, 2.0, 3.0, 1.0, 2.0];
    final paint = Paint()..color = const Color(0xCCFFFFFF);
    double x = 0;
    for (var i = 0; i < pattern.length && x < size.width; i++) {
      final w = pattern[i] * 1.9;
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      }
      x += w;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class NotchedTicket extends StatelessWidget {
  const NotchedTicket({
    required this.notchColor,
    required this.child,
    this.rotation = 0.025,
    super.key,
  });

  final Color notchColor;
  final Widget child;
  final double rotation;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: rotation,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F7F2),
            borderRadius: BorderRadius.circular(18),
            border: const Border(top: BorderSide(color: Color(0xFF10B981), width: 7)),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 28, offset: Offset(0, 16))],
          ),
          child: child,
        ),
        Positioned(
          left: -10,
          top: 0,
          bottom: 0,
          child: Center(
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(color: notchColor, shape: BoxShape.circle),
            ),
          ),
        ),
        Positioned(
          right: -10,
          top: 0,
          bottom: 0,
          child: Center(
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(color: notchColor, shape: BoxShape.circle),
            ),
          ),
        ),
      ],
    ),
  );
}

class OrbitRings extends StatefulWidget {
  const OrbitRings({required this.color, required this.child, super.key});

  final Color color;
  final Widget child;

  @override
  State<OrbitRings> createState() => _OrbitRingsState();
}

class _OrbitRingsState extends State<OrbitRings> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 22),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 280,
    height: 280,
    child: Stack(
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) => CustomPaint(
            size: const Size(280, 280),
            painter: _OrbitPainter(_ctrl.value * math.pi * 2, widget.color),
          ),
        ),
        widget.child,
      ],
    ),
  );
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.angle, this.color);

  final double angle;
  final Color color;

  void _dashedCircle(Canvas canvas, Offset center, double radius, double rot, double alpha) {
    final p = Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    const dashes = 28;
    const sweep = (math.pi * 2) / dashes * 0.52;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        rot + (i * math.pi * 2 / dashes),
        sweep,
        false,
        p,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    _dashedCircle(canvas, c, 98, angle, 0.58);
    _dashedCircle(canvas, c, 122, -angle * 0.65, 0.42);
    _dashedCircle(canvas, c, 138, angle * 0.4, 0.22);
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) => oldDelegate.angle != angle;
}

class PulsingBpmRing extends StatefulWidget {
  const PulsingBpmRing({required this.bpm, required this.accent, super.key});

  final int? bpm;
  final Color accent;

  @override
  State<PulsingBpmRing> createState() => _PulsingBpmRingState();
}

class _PulsingBpmRingState extends State<PulsingBpmRing> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    final b = (widget.bpm ?? 110).clamp(60, 180);
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (60000 / b).round()),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ctrl,
    builder: (_, child) => Transform.scale(
      scale: 1 + _ctrl.value * 0.08,
      child: child,
    ),
    child: Container(
      width: 172,
      height: 172,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black26,
        border: Border.all(color: widget.accent, width: 6),
        boxShadow: [BoxShadow(color: widget.accent.withValues(alpha: 0.4), blurRadius: 48)],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${widget.bpm ?? '—'}', style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w900, color: Colors.white, height: 1)),
          Text('BPM', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2, color: widget.accent)),
        ],
      ),
    ),
  );
}

class StartLights extends StatelessWidget {
  const StartLights({required this.lightsOut, super.key});

  final bool lightsOut;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFF09090B),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.white24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          AnimatedContainer(
            duration: Duration(milliseconds: 220 + i * 40),
            margin: const EdgeInsets.symmetric(horizontal: 5),
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: lightsOut ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
              boxShadow: [
                BoxShadow(
                  color: lightsOut ? const Color(0xAA22C55E) : const Color(0xAAEF4444),
                  blurRadius: 14,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class ContributionDotMatrix extends StatelessWidget {
  const ContributionDotMatrix({required this.seed, required this.accent, super.key});

  final int seed;
  final Color accent;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (var i = 0; i < 42; i++)
        _dot(i),
    ],
  );

  Widget _dot(int i) {
    final score = (i * 17 + seed) % 11;
    final color = score > 8
        ? accent
        : score > 5
            ? accent.withValues(alpha: 0.65)
            : score > 3
                ? accent.withValues(alpha: 0.3)
                : Colors.white.withValues(alpha: 0.08);
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3.5),
        boxShadow: score > 8 ? [BoxShadow(color: accent.withValues(alpha: 0.6), blurRadius: 8)] : null,
      ),
    );
  }
}

class ConicDial extends StatelessWidget {
  const ConicDial({required this.percent, required this.label, required this.accent, super.key});

  final int percent;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: percent.clamp(0, 100) / 100),
        duration: const Duration(milliseconds: 950),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => SizedBox(
          width: 144,
          height: 144,
          child: CustomPaint(
            painter: _DialPainter(v, accent),
            child: Center(
              child: Text(
                '${(v * 100).round()}%',
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.4, color: Colors.white70)),
    ],
  );
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.progress, this.accent);

  final double progress;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    final bg = Paint()
      ..color = const Color(0x22FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;
    final fg = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14;
    canvas.drawCircle(center, radius, bg);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      fg,
    );
  }

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) => oldDelegate.progress != progress;
}

class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..forward();

  static const _colors = [
    Color(0xFFB8FF3D),
    Color(0xFFFF5A5F),
    Color(0xFF38BDF8),
    Color(0xFFFBBF24),
    Color(0xFFE879F9),
    Color(0xFF34D399),
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final t = Curves.easeOutCubic.transform(_ctrl.value);
        final opacity = (1 - _ctrl.value).clamp(0.0, 1.0);
        return Stack(
          alignment: Alignment.center,
          children: [
            for (var i = 0; i < 26; i++)
              Transform.translate(
                offset: Offset(
                  math.cos((i / 26) * math.pi * 2) * (110 + (i % 4) * 45) * t,
                  math.sin((i / 26) * math.pi * 2) * (110 + (i % 4) * 45) * t,
                ),
                child: Transform.rotate(
                  angle: i * 0.8 + t * 4,
                  child: Opacity(
                    opacity: opacity,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _colors[i % _colors.length],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class ShimmerOverlay extends StatefulWidget {
  const ShimmerOverlay({super.key});

  @override
  State<ShimmerOverlay> createState() => _ShimmerOverlayState();
}

class _ShimmerOverlayState extends State<ShimmerOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3800),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final x = -1.6 + _ctrl.value * 3.2;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(x - 0.5, -1),
              end: Alignment(x + 0.5, 1),
              colors: const [
                Color(0x00FFFFFF),
                Color(0x28FFFFFF),
                Color(0x00FFFFFF),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class StaggerIn extends StatefulWidget {
  const StaggerIn({required this.child, this.delayMs = 0, this.offsetY = 24, super.key});

  final Widget child;
  final int delayMs;
  final double offsetY;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ctrl,
    builder: (_, child) {
      final t = Curves.easeOutCubic.transform(_ctrl.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, widget.offsetY * (1 - t)),
          child: child,
        ),
      );
    },
    child: widget.child,
  );
}
