import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// A small, self-contained canvas scene: two satin ribbons sharing an orbit.
///
/// Animation invalidates only the painter. The composed still frame also works
/// when the surrounding page requests reduced motion.
class OrbitalAtmosphere extends StatefulWidget {
  const OrbitalAtmosphere({super.key, required this.motionEnabled});

  final bool motionEnabled;

  @override
  State<OrbitalAtmosphere> createState() => _OrbitalAtmosphereState();
}

class _OrbitalAtmosphereState extends State<OrbitalAtmosphere>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _motion = _OrbitMotion();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 28),
      value: 0.18,
    )..addListener(_tick);
    if (widget.motionEnabled) _controller.repeat();
  }

  void _tick() => _motion.tick(_controller.value);

  @override
  void didUpdateWidget(covariant OrbitalAtmosphere oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motionEnabled == widget.motionEnabled) return;
    if (widget.motionEnabled) {
      _controller.repeat();
    } else {
      _controller.stop();
      _motion.rest();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return MouseRegion(
            opaque: false,
            onHover: widget.motionEnabled
                ? (event) {
                    if (constraints.maxWidth <= 0 ||
                        constraints.maxHeight <= 0) {
                      return;
                    }
                    _motion.target = Offset(
                      (event.localPosition.dx / constraints.maxWidth - 0.5)
                          .clamp(-0.5, 0.5),
                      (event.localPosition.dy / constraints.maxHeight - 0.5)
                          .clamp(-0.5, 0.5),
                    );
                  }
                : null,
            onExit: (_) => _motion.target = Offset.zero,
            child: CustomPaint(
              painter: _OrbitalPainter(_motion),
              child: const SizedBox.expand(),
            ),
          );
        },
      ),
    );
  }
}

class _OrbitMotion extends ChangeNotifier {
  double phase = 0.18 * math.pi * 2;
  Offset pointer = Offset.zero;
  Offset target = Offset.zero;

  void tick(double value) {
    phase = value * math.pi * 2;
    pointer = Offset.lerp(pointer, target, 0.065)!;
    notifyListeners();
  }

  void rest() {
    pointer = Offset.zero;
    target = Offset.zero;
    notifyListeners();
  }
}

class _OrbitalPainter extends CustomPainter {
  _OrbitalPainter(this.motion) : super(repaint: motion);

  final _OrbitMotion motion;
  static const _tau = math.pi * 2;
  static const _lavender = Color(0xFFAB9BF3);
  static const _ink = Color(0xFF5141AB);
  static const _pearl = Color(0xFFFFF7F0);
  static const _palettes = [
    [
      Color(0xFF8070D9),
      Color(0xFFC4B5FF),
      Color(0xFFE3DDFC),
      Color(0xFF9A86E7),
      Color(0xFF6C5ABA),
      Color(0xFFD2C4F8),
      Color(0xFF8070D9),
    ],
    [
      Color(0xFFBEABEC),
      Color(0xFFE8B9A4),
      Color(0xFFFFDBBD),
      Color(0xFFEAD7E8),
      Color(0xFFAC98DD),
      Color(0xFFDBC4F1),
      Color(0xFFBEABEC),
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;
    final unit = math.min(size.width * 0.405, size.height * 0.405);
    final center = Offset(size.width * 0.5, size.height * 0.49);
    final phase = motion.phase;
    final pointer = motion.pointer;

    canvas.save();
    canvas.translate(
      center.dx + pointer.dx * unit * 0.035,
      center.dy + pointer.dy * unit * 0.035,
    );

    // The light is part of the sculpture, leaving the host surface transparent.
    final lightBounds =
        Rect.fromCircle(center: Offset.zero, radius: unit * 1.2);
    canvas.drawOval(
      lightBounds,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, unit * 1.18, [
          _lavender.withValues(alpha: 0),
          _lavender.withValues(alpha: 0.045),
          _lavender.withValues(alpha: 0),
        ], [
          0.2,
          0.7,
          1,
        ]),
    );
    _drawOrbit(canvas, unit, phase, pointer);
    _drawParticles(canvas, unit, phase, pointer, foreground: false);

    final samples = size.width < 420 ? 88 : 112;
    const lanes = 8;
    final segments = <_RibbonSegment>[];
    final ribbonRows = <List<List<_RibbonVertex>>>[];

    for (var ribbon = 0; ribbon < 2; ribbon++) {
      final rows = <List<_RibbonVertex>>[];
      for (var step = 0; step <= samples; step++) {
        final angle = step / samples * _tau;
        rows.add([
          for (var lane = 0; lane <= lanes; lane++)
            _vertex(angle, lane / lanes * 2 - 1, ribbon, phase, pointer),
        ]);
      }
      ribbonRows.add(rows);
      for (var step = 0; step < samples; step++) {
        segments.add(
          _RibbonSegment(
            rows[step],
            rows[step + 1],
            (rows[step][lanes ~/ 2].depth + rows[step + 1][lanes ~/ 2].depth) /
                2,
          ),
        );
      }
    }

    // Sorting both ribbons together makes the crossings interweave in depth.
    segments.sort((a, b) => a.depth.compareTo(b.depth));
    final positions = <Offset>[];
    final colors = <Color>[];
    final indices = <int>[];
    for (final segment in segments) {
      final start = positions.length;
      for (final row in [segment.first, segment.second]) {
        for (final vertex in row) {
          positions.add(vertex.point * unit);
          colors.add(vertex.color);
        }
      }
      for (var lane = 0; lane < lanes; lane++) {
        final a = start + lane;
        final b = a + lanes + 1;
        indices.addAll([a, b, a + 1, a + 1, b, b + 1]);
      }
    }
    final mesh = ui.Vertices(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
      indices: indices,
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();

    // Fine engraved fibers catch the light on the nearer half of each ribbon.
    final fiberPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.45, unit * 0.0021)
      ..strokeCap = StrokeCap.round;
    for (var ribbon = 0; ribbon < 2; ribbon++) {
      for (var lane = 0; lane <= lanes; lane++) {
        final path = Path();
        var connected = false;
        for (var step = 0; step <= samples; step++) {
          final vertex = ribbonRows[ribbon][step][lane];
          if (vertex.depth < 0.06) {
            connected = false;
            continue;
          }
          final point = vertex.point * unit;
          if (!connected) {
            path.moveTo(point.dx, point.dy);
            connected = true;
          } else {
            path.lineTo(point.dx, point.dy);
          }
        }
        fiberPaint.color = (lane.isEven ? _pearl : _ink).withValues(
          alpha: lane.isEven ? 0.23 : 0.07,
        );
        canvas.drawPath(path, fiberPaint);
      }
    }

    _drawParticles(canvas, unit, phase, pointer, foreground: true);
    _drawPearl(canvas, unit, phase, pointer, 0.63, 0, 0.026);
    _drawPearl(canvas, unit, phase, pointer, 3.68, 1, 0.019);
    canvas.restore();
  }

  _RibbonVertex _vertex(
    double angle,
    double across,
    int ribbon,
    double phase,
    Offset pointer,
  ) {
    final warm = ribbon == 1;
    final twist =
        angle * (warm ? 2 : 1) + (warm ? 0.75 : 0.1) + math.sin(phase) * 0.3;
    final width = warm ? 0.064 : 0.137;
    final radius = (warm ? 1.065 : 0.985) +
        math.sin(angle * 3 + phase) * (warm ? 0.018 : 0.027);
    final radial = radius + across * width * math.cos(twist);
    final x = math.cos(angle) * radial;
    final y = math.sin(angle) * radial * (warm ? 1.015 : 0.96);
    final z = math.sin(angle * 2 + phase) * 0.085 +
        across * width * 1.2 * math.sin(twist);
    final point = _project(x, y, z, ribbon, phase, pointer);

    final palettePosition = ((angle / _tau + math.sin(phase) * 0.025) % 1) * 6;
    final colorIndex = palettePosition.floor();
    final base = Color.lerp(
      _palettes[ribbon][colorIndex],
      _palettes[ribbon][colorIndex + 1],
      palettePosition - colorIndex,
    )!;
    final light = (math.cos(angle - 4.1) * 0.5 + 0.5);
    final sheenCenter = math.sin(angle + phase) * 0.32;
    final sheen = math.exp(-math.pow((across - sheenCenter) * 2.3, 2));
    final edgeShade = math.pow(across.abs(), 3).toDouble() * 0.19;
    final shadow = (1 - light) * 0.23 + edgeShade;
    final shaded = Color.lerp(base, _ink, shadow)!;
    final polished = Color.lerp(
      shaded,
      _pearl,
      sheen * (warm ? 0.43 : 0.46) + light * 0.12,
    )!;
    return _RibbonVertex(point.point, point.depth, polished);
  }

  _ProjectedPoint _project(
    double x,
    double y,
    double z,
    int ribbon,
    double phase,
    Offset pointer,
  ) {
    final tilt = (ribbon == 0 ? 0.35 : 0.78) +
        math.sin(phase) * 0.065 +
        pointer.dy * 0.15;
    final turn = -0.18 + math.cos(phase) * 0.055 + pointer.dx * 0.15;
    final rotation = (ribbon == 0 ? -0.47 : 0.48) +
        math.sin(phase) * (ribbon == 0 ? 0.055 : -0.075);
    final yy = y * math.cos(tilt) - z * math.sin(tilt);
    final zz = y * math.sin(tilt) + z * math.cos(tilt);
    final xx = x * math.cos(turn) + zz * math.sin(turn);
    final depth = -x * math.sin(turn) + zz * math.cos(turn);
    final perspective = 1 / (1 - depth * 0.105);
    return _ProjectedPoint(
      Offset(
            xx * math.cos(rotation) - yy * math.sin(rotation),
            xx * math.sin(rotation) + yy * math.cos(rotation),
          ) *
          perspective,
      depth,
    );
  }

  void _drawOrbit(Canvas canvas, double unit, double phase, Offset pointer) {
    final orbit = Path();
    for (var i = 0; i <= 144; i++) {
      final angle = i / 144 * _tau;
      final point = _project(
            math.cos(angle) * 1.205,
            math.sin(angle) * 1.205,
            0,
            0,
            phase,
            pointer,
          ).point *
          unit;
      if (i == 0) {
        orbit.moveTo(point.dx, point.dy);
      } else {
        orbit.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(
      orbit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..shader = ui.Gradient.linear(
          Offset(-unit, -unit),
          Offset(unit, unit),
          [
            _lavender.withValues(alpha: 0.03),
            _lavender.withValues(alpha: 0.28),
            _lavender.withValues(alpha: 0.02),
          ],
          [0, 0.5, 1],
        ),
    );
  }

  void _drawParticles(
    Canvas canvas,
    double unit,
    double phase,
    Offset pointer, {
    required bool foreground,
  }) {
    final paint = Paint();
    for (var i = 0; i < 30; i++) {
      final angle = i * 2.399963 + phase * (i.isEven ? 1 : -1);
      final radius = 1.08 + (math.sin(i * 9.31) * 0.5 + 0.5) * 0.14;
      final point = _project(
        math.cos(angle) * radius,
        math.sin(angle) * radius,
        math.sin(i * 3.7) * 0.15,
        i % 2,
        phase,
        pointer,
      );
      if ((point.depth >= 0) != foreground) continue;
      final opacity = 0.15 + (math.sin(i * 1.8 + phase) * 0.5 + 0.5) * 0.39;
      paint.color = (i % 4 == 0 ? const Color(0xFFD6A184) : _lavender)
          .withValues(alpha: opacity);
      final dotRadius = unit * (i % 7 == 0 ? 0.008 : 0.0035);
      canvas.drawCircle(point.point * unit, dotRadius, paint);
    }
  }

  void _drawPearl(
    Canvas canvas,
    double unit,
    double phase,
    Offset pointer,
    double startingAngle,
    int ribbon,
    double scale,
  ) {
    final angle = startingAngle + phase;
    final position = _vertex(angle, 1.05, ribbon, phase, pointer).point * unit;
    final radius = unit * scale;
    canvas.drawCircle(
      position + Offset(0, radius * 0.25),
      radius * 1.35,
      Paint()
        ..color = _ink.withValues(alpha: 0.12)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.7),
    );
    canvas.drawCircle(
      position,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(
          position + Offset(-radius * 0.36, -radius * 0.4),
          radius * 1.65,
          [_pearl, const Color(0xFFD8CCFC), const Color(0xFF8E77CF)],
          [0, 0.48, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitalPainter oldDelegate) =>
      oldDelegate.motion != motion;
}

class _ProjectedPoint {
  const _ProjectedPoint(this.point, this.depth);

  final Offset point;
  final double depth;
}

class _RibbonVertex extends _ProjectedPoint {
  const _RibbonVertex(super.point, super.depth, this.color);

  final Color color;
}

class _RibbonSegment {
  const _RibbonSegment(this.first, this.second, this.depth);

  final List<_RibbonVertex> first;
  final List<_RibbonVertex> second;
  final double depth;
}
