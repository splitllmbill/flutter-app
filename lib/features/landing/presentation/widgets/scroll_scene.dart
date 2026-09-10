import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'scroll_chapter_bridge.dart';

/// A reversible transition driven by the native scroll position, not a timer.
/// The untransformed anchor keeps layout and section-link offsets stable.
class ScrollScene extends StatefulWidget {
  const ScrollScene({
    super.key,
    required this.controller,
    required this.motionEnabled,
    required this.child,
    required this.accent,
    this.isHero = false,
  });

  final ScrollController controller;
  final bool motionEnabled;
  final Widget child;
  final Color accent;
  final bool isHero;

  @override
  State<ScrollScene> createState() => _ScrollSceneState();
}

class _ScrollSceneState extends State<ScrollScene> {
  final _anchor = GlobalKey();

  @override
  void initState() {
    super.initState();
    _refreshAfterLayout();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshAfterLayout();
  }

  void _refreshAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    final header = 80 + MediaQuery.paddingOf(context).top;
    final compact = viewport.width < 700;
    return SizedBox(
      key: _anchor,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: widget.controller,
        child: RepaintBoundary(child: widget.child),
        builder: (context, child) {
          final anchor = _anchor.currentContext?.findRenderObject();
          var entrance = 1.0;
          var departure = 0.0;
          if (widget.motionEnabled && anchor is RenderBox && anchor.hasSize) {
            final top = anchor.localToGlobal(Offset.zero).dy;
            final bottom = top + anchor.size.height;
            entrance = widget.isHero
                ? 1
                : ((viewport.height - top) / (viewport.height * 0.68))
                    .clamp(0.0, 1.0);
            departure = widget.isHero
                ? ((header - top) /
                        math.max(anchor.size.height, viewport.height))
                    .clamp(0.0, 1.0)
                : ((header + viewport.height * 0.22 - bottom) /
                        (viewport.height * 0.45))
                    .clamp(0.0, 1.0);
          }
          // The entering panel opens fully before its copy reaches reading height.
          final open = Curves.easeInOutCubic.transform(entrance);
          final close =
              widget.isHero ? departure : Curves.easeIn.transform(departure);
          final scale = 1 - (1 - open) * 0.12 - close * 0.10;
          final lift = (1 - open) * (compact ? 58 : 108) + close * 66;
          final inset = (1 - open) * (compact ? 18 : 58) + close * 16;
          final radius = (1 - open) * 38 + close * 24;
          final transition = math.max(1 - open, close);
          return Transform.translate(
            offset: Offset(0, lift),
            child: Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0003)
                ..rotateX((1 - open) * (compact ? 0.025 : 0.055))
                ..scaleByDouble(scale, scale, 1, 1),
              child: Opacity(
                opacity: (1 - (1 - open) * 0.72 - close * 0.48).clamp(0.0, 1.0),
                alwaysIncludeSemantics: true,
                child: ClipPath(
                  clipper: _PanelClipper(inset, radius),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          widget.accent.withValues(alpha: transition * 0.08),
                          widget.accent.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: Stack(children: [
                      child!,
                      if (!widget.isHero)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: compact ? 54 : 78,
                          child: ExcludeSemantics(
                              child: IgnorePointer(
                            child: ScrollChapterBridge(
                              progress: widget.motionEnabled ? entrance : 1,
                              color: widget.accent,
                            ),
                          )),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PanelClipper extends CustomClipper<Path> {
  const _PanelClipper(this.inset, this.radius);
  final double inset;
  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(RRect.fromRectAndRadius(
      Rect.fromLTRB(inset, 0, math.max(inset, size.width - inset), size.height),
      Radius.circular(radius),
    ));

  @override
  bool shouldReclip(_PanelClipper oldClipper) =>
      inset != oldClipper.inset || radius != oldClipper.radius;
}
