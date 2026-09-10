import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Threads that carry the page's orbital motif into the next chapter.
///
/// The parent supplies scroll progress, so this scene has no independent clock.
class ScrollChapterBridge extends StatelessWidget {
  const ScrollChapterBridge({
    super.key,
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _ChapterBridgePainter(
            progress: progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0,
            color: color,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _ChapterBridgePainter extends CustomPainter {
  const _ChapterBridgePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;

    final width = size.width;
    final height = size.height;
    final center = Offset(width / 2, height / 2);
    final spread = math.min(width * 0.35, 370.0);
    final scale = (height / 100).clamp(0.65, 1.25);
    final pearl = Color.lerp(color, Colors.white, 0.72)!;
    final pulse = math.pow(math.sin(progress * math.pi), 4).toDouble();
    final haloRadius = height * (0.31 + pulse * 0.12);

    canvas.drawCircle(
      center,
      haloRadius,
      Paint()
        ..shader = ui.Gradient.radial(center, haloRadius, [
          color.withValues(alpha: 0.12 + pulse * 0.1),
          color.withValues(alpha: 0),
        ]),
    );

    final threadPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, height), [
        color.withValues(alpha: 0.02),
        color.withValues(alpha: 0.48),
        color.withValues(alpha: 0.8),
        color.withValues(alpha: 0.48),
        color.withValues(alpha: 0.02),
      ], [
        0,
        0.2,
        0.5,
        0.8,
        1,
      ]);
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5.5 * scale
      ..color = color.withValues(alpha: 0.1)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * scale);

    for (var index = 0; index < 5; index++) {
      final lane = index - 2.0;
      final startX = center.dx + lane / 2 * spread;
      final endX = center.dx - lane / 2 * spread * 0.9;
      final neckX = center.dx + lane * 2.8 * scale;
      final path = Path()
        ..moveTo(startX, 0)
        ..cubicTo(
          startX,
          height * 0.25,
          neckX + lane * 5 * scale,
          height * 0.25,
          neckX,
          height * 0.5,
        )
        ..cubicTo(
          neckX - lane * 5 * scale,
          height * 0.75,
          endX,
          height * 0.75,
          endX,
          height,
        );

      threadPaint.strokeWidth = (index.isEven ? 1.75 : 1.1) * scale;
      canvas.drawPath(path, glowPaint);
      canvas.drawPath(path, threadPaint);

      // Small lane offsets make one scroll gesture ripple across all threads.
      final travel = (progress * 1.2 - index * 0.045).clamp(0.0, 1.0);
      final visibility = math.sin(travel * math.pi).clamp(0.0, 1.0);
      if (visibility < 0.001) continue;
      final metric = path.computeMetrics().first;
      final head = metric.length * travel;
      final tail = math.max(0.0, head - metric.length * 0.2);
      final tailPoint = metric.getTangentForOffset(tail)?.position;
      final headPoint = metric.getTangentForOffset(head)?.position;
      if (tailPoint == null || headPoint == null) continue;

      canvas.drawPath(
        metric.extractPath(tail, head),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (index.isEven ? 2.8 : 2.1) * scale
          ..shader = ui.Gradient.linear(tailPoint, headPoint, [
            color.withValues(alpha: 0),
            color.withValues(alpha: visibility * 0.95),
            pearl.withValues(alpha: visibility),
          ], [
            0,
            0.55,
            1,
          ]),
      );
      canvas.drawCircle(
        headPoint,
        2.3 * scale,
        Paint()..color = pearl.withValues(alpha: visibility),
      );
    }

    canvas.drawCircle(
      center,
      (2.0 + pulse * 1.5) * scale,
      Paint()
        ..shader = ui.Gradient.radial(
          center - Offset(scale, scale),
          5 * scale,
          [pearl, color.withValues(alpha: 0.8)],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _ChapterBridgePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
