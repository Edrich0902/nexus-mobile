import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:nexus_mobile/design/widgets/widgets.dart';

/// Full-bleed atmospheric backdrop matching Listening's Stack + transparent NxPage pattern.
class SportsHubBackdrop extends StatelessWidget {
  const SportsHubBackdrop({
    required this.child,
    this.leftColor,
    this.rightColor,
    this.bannerUrl,
    this.leftBadgeUrl,
    this.rightBadgeUrl,
    this.centerBadgeUrl,
    super.key,
  });

  final Widget child;
  final Color? leftColor;
  final Color? rightColor;
  final String? bannerUrl;
  final String? leftBadgeUrl;
  final String? rightBadgeUrl;
  final String? centerBadgeUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.nx;
    final lc = leftColor ?? c.acc;
    final rc = rightColor ?? lc;

    return ColoredBox(
      color: c.surface2,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Dual radial aurora blobs
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.85, -0.9),
                        radius: 1.25,
                        colors: [lc.withValues(alpha: 0.34), Colors.transparent],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.85, -0.8),
                        radius: 1.2,
                        colors: [rc.withValues(alpha: 0.24), Colors.transparent],
                      ),
                    ),
                  ),
                  // Blurred team banner artwork (16:9 fanart)
                  if (bannerUrl != null && bannerUrl!.isNotEmpty)
                    Opacity(
                      opacity: 0.28,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: NxImage(url: bannerUrl, fit: BoxFit.cover),
                      ),
                    ),
                  // 50/50 split home/away crest watermarks for Event Center
                  if (leftBadgeUrl != null && leftBadgeUrl!.isNotEmpty)
                    Align(
                      alignment: const Alignment(-1.15, -0.65),
                      child: Opacity(
                        opacity: 0.14,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                          child: SizedBox(width: 240, height: 240, child: NxImage(url: leftBadgeUrl, fit: BoxFit.contain)),
                        ),
                      ),
                    ),
                  if (rightBadgeUrl != null && rightBadgeUrl!.isNotEmpty)
                    Align(
                      alignment: const Alignment(1.15, -0.65),
                      child: Opacity(
                        opacity: 0.14,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                          child: SizedBox(width: 240, height: 240, child: NxImage(url: rightBadgeUrl, fit: BoxFit.contain)),
                        ),
                      ),
                    ),
                  // Centered tournament crest watermark
                  if (centerBadgeUrl != null && centerBadgeUrl!.isNotEmpty)
                    Align(
                      alignment: const Alignment(0, -0.75),
                      child: Opacity(
                        opacity: 0.12,
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                          child: SizedBox(width: 240, height: 240, child: NxImage(url: centerBadgeUrl, fit: BoxFit.contain)),
                        ),
                      ),
                    ),
                  // Smooth bottom fade into surface2 (matching Listening)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          c.surface2.withValues(alpha: 0.35),
                          c.surface2.withValues(alpha: 0.85),
                          c.surface2,
                        ],
                        stops: const [0.0, 0.42, 0.78, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
