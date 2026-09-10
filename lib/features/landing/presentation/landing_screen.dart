import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'widgets/orbital_atmosphere.dart';
import 'widgets/scroll_scene.dart';

class _Colors {
  static const background = Color(0xFF080A12);
  static const surface = Color(0xFF121520);
  static const ink = Color(0xFFF2F1FA);
  static const muted = Color(0xFFA7A9BA);
  static const purple = Color(0xFFB7A2FF);
  static const peach = Color(0xFFFFBEA3);
  static const mint = Color(0xFFB4E5CC);
  static const line = Color(0xFF292C3B);
}

TextStyle _type(
  double size, {
  Color color = _Colors.ink,
  FontWeight weight = FontWeight.w400,
  double height = 1.4,
  double spacing = 0,
}) =>
    TextStyle(
      fontFamily: 'PlusJakartaSans',
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
      letterSpacing: spacing,
    );

/// Native marketing page. The content remains usable with every effect paused.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final _scroll = ScrollController();
  final _demoKey = GlobalKey();
  final _featuresKey = GlobalKey();
  bool _paused = false;
  bool _heroVisible = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_trackHero);
  }

  void _trackHero() {
    final visible = _scroll.offset < 1050;
    if (visible != _heroVisible) setState(() => _heroVisible = visible);
  }

  @override
  void dispose() {
    _scroll.removeListener(_trackHero);
    _scroll.dispose();
    super.dispose();
  }

  bool get _motionEnabled =>
      !_paused &&
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.of(context).accessibleNavigation;

  void _goTo(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) return;
    final box = target.findRenderObject() as RenderBox;
    final top = box.localToGlobal(Offset.zero).dy + _scroll.offset;
    final offset = (top - 96 - MediaQuery.paddingOf(context).top)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (!_motionEnabled) {
      _scroll.jumpTo(offset);
      return;
    }
    _scroll.animateTo(
      offset,
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motionEnabled;
    final inset = MediaQuery.paddingOf(context);
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _Colors.background,
        colorScheme: const ColorScheme.dark(
          primary: _Colors.purple,
          surface: _Colors.surface,
          onSurface: _Colors.ink,
        ),
      ),
      child: Scaffold(
        body: Stack(children: [
          SingleChildScrollView(
            controller: _scroll,
            padding: EdgeInsets.only(top: 80 + inset.top, bottom: inset.bottom),
            child: Column(children: [
              ScrollScene(
                controller: _scroll,
                motionEnabled: motion,
                accent: _Colors.purple,
                isHero: true,
                child: _Hero(
                  motion: motion && _heroVisible,
                  onDemo: () => _goTo(_demoKey),
                ),
              ),
              const _Occasions(),
              ScrollScene(
                key: _demoKey,
                controller: _scroll,
                motionEnabled: motion,
                accent: _Colors.purple,
                child: _Walkthrough(motion: motion),
              ),
              ScrollScene(
                key: _featuresKey,
                controller: _scroll,
                motionEnabled: motion,
                accent: _Colors.peach,
                child: const _Features(),
              ),
              ScrollScene(
                controller: _scroll,
                motionEnabled: motion,
                accent: _Colors.mint,
                child: const _FinalCta(),
              ),
              const _Footer(),
            ]),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: _Header(
              onDemo: () => _goTo(_demoKey),
              onFeatures: () => _goTo(_featuresKey),
              motion: motion,
              onToggleMotion: () => setState(() => _paused = !_paused),
            ),
          ),
          Positioned(
            top: 78 + inset.top,
            left: 0,
            right: 0,
            child: ExcludeSemantics(
                child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _scroll,
                builder: (context, _) {
                  final progress = _scroll.hasClients &&
                          _scroll.position.hasContentDimensions &&
                          _scroll.position.maxScrollExtent > 0
                      ? (_scroll.offset / _scroll.position.maxScrollExtent)
                          .clamp(0.0, 1.0)
                      : 0.0;
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: progress,
                      child: Container(
                        height: 2,
                        decoration: const BoxDecoration(
                            gradient: LinearGradient(
                          colors: [_Colors.purple, _Colors.peach, _Colors.mint],
                        )),
                      ),
                    ),
                  );
                },
              ),
            )),
          ),
        ]),
      ),
    );
  }
}

class _Container extends StatelessWidget {
  const _Container({required this.child, this.vertical = 0});
  final Widget child;
  final double vertical;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width >= 860 ? 56 : 24,
              vertical: vertical,
            ),
            child: child,
          ),
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header(
      {required this.onDemo,
      required this.onFeatures,
      required this.motion,
      required this.onToggleMotion});
  final VoidCallback onDemo;
  final VoidCallback onFeatures;
  final VoidCallback onToggleMotion;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 20;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 80 + MediaQuery.paddingOf(context).top,
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          decoration: const BoxDecoration(
            color: Color(0xE6080A12),
            border: Border(bottom: BorderSide(color: _Colors.line, width: 0.5)),
          ),
          child: _Container(
            child: SizedBox(
              height: 80,
              child: Row(children: [
                Expanded(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child:
                            FittedBox(fit: BoxFit.scaleDown, child: _Logo()))),
                if (width >= 1000 && !largeText) ...[
                  _NavButton('How it works', onPressed: onDemo),
                  const SizedBox(width: 16),
                  _NavButton('Features', onPressed: onFeatures),
                  const SizedBox(width: 40),
                ],
                IconButton(
                  tooltip: motion ? 'Pause animations' : 'Play animations',
                  onPressed: onToggleMotion,
                  icon: Icon(
                      motion ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 20,
                      color: _Colors.muted),
                ),
                if (width >= 620 && !largeText) ...[
                  _NavButton('Log In', onPressed: () => context.go('/login')),
                  const SizedBox(width: 18),
                ],
                const SizedBox(width: 4),
                _Action('Get Started',
                    compact: true,
                    onPressed: () => context.go('/login?mode=signup')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Transform.rotate(
          angle: -0.2,
          child: const Icon(Icons.call_split_rounded,
              size: 31, color: _Colors.purple),
        ),
        const SizedBox(width: 8),
        Text('SplitLLM',
            style: _type(21, weight: FontWeight.w800, spacing: -0.8)),
      ]);
}

class _NavButton extends StatelessWidget {
  const _NavButton(this.label, {required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: _Colors.ink,
          textStyle: _type(13, weight: FontWeight.w500),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        ),
        child: Text(label),
      );
}

class _Action extends StatelessWidget {
  const _Action(this.label,
      {required this.onPressed,
      this.secondary = false,
      this.compact = false,
      this.icon = Icons.arrow_outward_rounded});
  final String label;
  final VoidCallback onPressed;
  final bool secondary;
  final bool compact;
  final IconData icon;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          foregroundColor: secondary ? _Colors.ink : _Colors.background,
          backgroundColor: secondary ? const Color(0xFF191C28) : _Colors.purple,
          padding: EdgeInsets.symmetric(
              horizontal: compact
                  ? 16
                  : (MediaQuery.sizeOf(context).width < 450 ? 18 : 25),
              vertical: compact ? 15 : 22),
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: secondary
                ? const BorderSide(color: _Colors.line)
                : BorderSide.none,
          ),
          textStyle: _type(compact ? 12 : 14, weight: FontWeight.w700),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(label)),
          if (!compact) ...[
            const SizedBox(width: 14),
            Icon(icon, size: 18),
          ],
        ]),
      );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.motion, required this.onDemo});
  final bool motion;
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide =
        width >= 1000 && MediaQuery.textScalerOf(context).scale(16) < 25;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Entrance(
            motion: motion,
            start: 0,
            child: const _Eyebrow('SHARED EXPENSES. UNCOMPLICATED.')),
        const SizedBox(height: 27),
        _Entrance(
            motion: motion,
            start: 0.1,
            child: Text('Good times.\nAll square.',
                style: _type(wide ? 86 : math.min(64, (width - 48) * 0.16),
                    weight: FontWeight.w600,
                    height: 1.03,
                    spacing: wide ? -5 : -2.8))),
        const SizedBox(height: 30),
        _Entrance(
            motion: motion,
            start: 0.2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: Text(
                  'You make the plans. We’ll do the math.\n'
                  'Scan receipts, split with friends, and get back to the good part.',
                  style: _type(17, color: _Colors.muted, height: 1.75)),
            )),
        const SizedBox(height: 34),
        _Entrance(
            motion: motion,
            start: 0.3,
            child: Wrap(spacing: 12, runSpacing: 12, children: [
              _Action('Start splitting',
                  onPressed: () => context.go('/login?mode=signup')),
              _Action('See it in action',
                  onPressed: onDemo,
                  secondary: true,
                  icon: Icons.play_arrow_rounded),
            ])),
        const SizedBox(height: 24),
        _Entrance(
            motion: motion,
            start: 0.4,
            child: Row(children: [
              const Icon(Icons.auto_awesome_rounded,
                  size: 14, color: _Colors.purple),
              const SizedBox(width: 8),
              Flexible(
                  child: Text('A little AI. A lot less “who owes what?”',
                      style: _type(12, color: _Colors.muted))),
            ])),
      ],
    );
    return _Container(
      vertical: wide ? 38 : 48,
      child: Column(children: [
        if (wide)
          Row(children: [
            Expanded(flex: 10, child: copy),
            Expanded(flex: 11, child: _HeroScene(motion: motion)),
          ])
        else ...[
          Align(alignment: Alignment.centerLeft, child: copy),
          const SizedBox(height: 12),
          _HeroScene(motion: motion),
        ],
        const SizedBox(height: 8),
        SizedBox(
            width: double.infinity,
            child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 24,
                children: [
                  Text('LESS MATH. MORE LIVING.',
                      style: _type(10, color: _Colors.muted, spacing: 2)),
                  TextButton.icon(
                    onPressed: onDemo,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.south_rounded, size: 14),
                    label:
                        Text('Explore', style: _type(12, color: _Colors.muted)),
                    style: TextButton.styleFrom(foregroundColor: _Colors.muted),
                  ),
                ])),
      ]),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text, {this.color = _Colors.purple});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text,
      style: _type(10, color: color, weight: FontWeight.w700, spacing: 2.1));
}

/// The sculpture and floating receipt repaint independently of the hero copy.
class _HeroScene extends StatefulWidget {
  const _HeroScene({required this.motion});
  final bool motion;

  @override
  State<_HeroScene> createState() => _HeroSceneState();
}

class _HeroSceneState extends State<_HeroScene>
    with SingleTickerProviderStateMixin {
  late final _clock =
      AnimationController(vsync: this, duration: const Duration(seconds: 10));

  @override
  void initState() {
    super.initState();
    if (widget.motion) _clock.repeat();
  }

  @override
  void didUpdateWidget(covariant _HeroScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.motion != oldWidget.motion) {
      if (widget.motion) {
        _clock.repeat();
      } else {
        _clock.stop();
      }
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final sceneHeight = constraints.maxWidth < 500 ? 420.0 : 610.0;
        // Artwork has one design coordinate system and scales down as a unit.
        return SizedBox(
          height: sceneHeight,
          width: double.infinity,
          child: ExcludeSemantics(
            child: MediaQuery.withNoTextScaling(
                child: RepaintBoundary(
              child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                        child: OrbitalAtmosphere(motionEnabled: widget.motion)),
                    SizedBox(
                      width: constraints.maxWidth,
                      height: sceneHeight,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: SizedBox(
                          width: 550,
                          height: 550,
                          child: AnimatedBuilder(
                            animation: _clock,
                            builder: (context, child) {
                              final t = widget.motion ? _clock.value : 0.35;
                              final float = math.sin(t * math.pi * 2) * 9;
                              return Stack(clipBehavior: Clip.none, children: [
                                Positioned(
                                    left: 147,
                                    top: 100 + float,
                                    child: Transform.rotate(
                                        angle: -0.075,
                                        child: const _MiniReceipt())),
                                Positioned(
                                    left: 8,
                                    top: 330 - float * 0.6,
                                    child: Transform.rotate(
                                        angle: -0.07,
                                        child: const _BalanceChip(
                                            name: 'Alex',
                                            initials: 'A',
                                            color: _Colors.peach))),
                                Positioned(
                                    right: 0,
                                    top: 275 + float * 0.7,
                                    child: Transform.rotate(
                                        angle: 0.06,
                                        child: const _BalanceChip(
                                            name: 'Jamie',
                                            initials: 'J',
                                            color: _Colors.purple))),
                                Positioned(
                                    left: 210,
                                    bottom: 33 + float * 0.5,
                                    child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 16, vertical: 11),
                                        decoration: BoxDecoration(
                                            color: const Color(0xFF1A2C25),
                                            borderRadius:
                                                BorderRadius.circular(30),
                                            border: Border.all(
                                                color: _Colors.mint
                                                    .withValues(alpha: 0.3))),
                                        child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                  Icons.check_circle_rounded,
                                                  color: _Colors.mint,
                                                  size: 17),
                                              const SizedBox(width: 8),
                                              Text('Friendship: balanced',
                                                  style: _type(12,
                                                      color: _Colors.mint,
                                                      weight: FontWeight.w600)),
                                            ]))),
                              ]);
                            },
                          ),
                        ),
                      ),
                    ),
                  ]),
            )),
          ),
        );
      });
}

class _MiniReceipt extends StatelessWidget {
  const _MiniReceipt();
  @override
  Widget build(BuildContext context) => Container(
        width: 260,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFFF0EEE9),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
                color: Color(0x50000000), blurRadius: 40, offset: Offset(0, 18))
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.restaurant_rounded,
                color: Color(0xFF282536), size: 22),
            const Spacer(),
            Text('FRIDAY, 8:42 PM',
                style: _type(9, color: const Color(0xFF686373), spacing: 1)),
          ]),
          const SizedBox(height: 24),
          Text('The dinner was good.',
              style: _type(15,
                  color: const Color(0xFF252331), weight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('The math is on us.',
              style: _type(13, color: const Color(0xFF777180))),
          const SizedBox(height: 21),
          for (final row in [
            ('Wood-fired pizza', '\$48.00'),
            ('Pasta for the table', '\$42.00'),
            ('Drinks & dessert', '\$36.00')
          ])
            Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                      child: Text(row.$1,
                          style: _type(10, color: const Color(0xFF777180)))),
                  Text(row.$2,
                      style: _type(11,
                          color: const Color(0xFF393544),
                          weight: FontWeight.w600)),
                ])),
          const Divider(color: Color(0xFFD0CDD5), height: 26),
          Row(children: [
            Text('TOTAL',
                style: _type(10, color: const Color(0xFF777180), spacing: 1)),
            const SizedBox(width: 12),
            Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text('\$126.00',
                        style: _type(25,
                            color: const Color(0xFF282536),
                            weight: FontWeight.w800,
                            spacing: -1)))),
          ]),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
                color: const Color(0xFFE0D9F3),
                borderRadius: BorderRadius.circular(6)),
            child: Text('4 FRIENDS · 1 GOOD NIGHT',
                textAlign: TextAlign.center,
                style: _type(9,
                    color: const Color(0xFF5D477F),
                    weight: FontWeight.w700,
                    spacing: 1)),
          ),
        ]),
      );
}

class _BalanceChip extends StatelessWidget {
  const _BalanceChip(
      {required this.name, required this.initials, required this.color});
  final String name;
  final String initials;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: 174,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1B1D2B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 12))
          ],
        ),
        child: Row(children: [
          CircleAvatar(
              radius: 18,
              backgroundColor: color,
              child: Text(initials,
                  style: _type(13,
                      color: _Colors.background, weight: FontWeight.w800))),
          const SizedBox(width: 12),
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: _type(11, color: _Colors.muted)),
                        Text('\$31.50',
                            style: _type(20,
                                weight: FontWeight.w700, spacing: -0.7)),
                      ]))),
        ]),
      );
}

class _Occasions extends StatelessWidget {
  const _Occasions();
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
            border: Border.symmetric(
                horizontal: BorderSide(color: _Colors.line, width: 0.5))),
        child: _Container(
          vertical: 28,
          child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 32,
              runSpacing: 20,
              children: [
                Text('FOR THE THINGS YOU DO TOGETHER',
                    style: _type(9, color: _Colors.muted, spacing: 1.8)),
                for (final item in [
                  (Icons.restaurant_outlined, 'Long dinners'),
                  (Icons.flight_takeoff_rounded, 'Big adventures'),
                  (Icons.home_outlined, 'Shared spaces')
                ])
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(item.$1, size: 19, color: _Colors.purple),
                    const SizedBox(width: 9),
                    Text(item.$2, style: _type(14, weight: FontWeight.w500)),
                  ]),
              ]),
        ),
      );
}

class _Walkthrough extends StatefulWidget {
  const _Walkthrough({required this.motion});
  final bool motion;
  @override
  State<_Walkthrough> createState() => _WalkthroughState();
}

class _WalkthroughState extends State<_Walkthrough> {
  int _stage = 0;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    const titles = [
      'One receipt. Zero typing.',
      'Everyone gets their share.',
      'All square. All good.'
    ];
    const descriptions = [
      'Snap the receipt. AI picks out the items, total, and currency. You give it a quick check.',
      'Split equally, by percentage, or your own amounts. Everyone knows exactly where they stand.',
      'Share a payment link and keep track of what’s settled. Back to making plans.',
    ];
    final info =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const _Eyebrow('01 / FROM “I GOT THIS” TO “WE’RE EVEN”'),
      const SizedBox(height: 24),
      Text('Less figuring it out.\nMore living it up.',
          style: _type(wide ? 44 : 34,
              weight: FontWeight.w600, height: 1.16, spacing: -1.7)),
      const SizedBox(height: 36),
      for (var i = 0; i < 3; i++)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _stage = i),
              child: AnimatedContainer(
                duration: widget.motion
                    ? const Duration(milliseconds: 350)
                    : Duration.zero,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: _stage == i ? _Colors.surface : Colors.transparent,
                  border: Border.all(
                      color: _stage == i ? _Colors.line : Colors.transparent),
                ),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('0${i + 1}',
                          style: _type(12,
                              color:
                                  _stage == i ? _Colors.purple : _Colors.muted,
                              weight: FontWeight.w700)),
                      const SizedBox(width: 16),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(['Scan it.', 'Split it.', 'Settle it.'][i],
                                style: _type(17,
                                    color: _stage == i
                                        ? _Colors.ink
                                        : _Colors.muted,
                                    weight: FontWeight.w600)),
                            if (_stage == i) ...[
                              const SizedBox(height: 8),
                              Text(descriptions[i],
                                  style: _type(14,
                                      color: _Colors.muted, height: 1.7)),
                            ],
                          ])),
                      Icon(Icons.arrow_outward_rounded,
                          size: 15,
                          color: _stage == i ? _Colors.purple : _Colors.line),
                    ]),
              ),
            )),
    ]);
    final demoContent = _stage == 0
        ? _ReceiptDemo(motion: widget.motion)
        : _SharesDemo(settled: _stage == 2, motion: widget.motion);
    final demo = Container(
      key: const ValueKey('split-demo'),
      width: double.infinity,
      padding: EdgeInsets.all(wide ? 32 : 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF3D3557)),
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF211D34), Color(0xFF11151D)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.auto_awesome_rounded,
              size: 16, color: _Colors.purple),
          const SizedBox(width: 8),
          Expanded(
              child: Text('THE SPLIT, SIMPLIFIED',
                  style: _type(9, color: _Colors.purple, spacing: 1.5))),
          const SizedBox(width: 12),
          Text('DEMO', style: _type(9, color: _Colors.muted, spacing: 1.5)),
        ]),
        const SizedBox(height: 32),
        AnimatedSwitcher(
          duration:
              widget.motion ? const Duration(milliseconds: 400) : Duration.zero,
          child: Align(
              key: ValueKey(_stage),
              alignment: Alignment.centerLeft,
              child: Text(titles[_stage],
                  style: _type(24, weight: FontWeight.w600, spacing: -0.8))),
        ),
        const SizedBox(height: 24),
        if (widget.motion)
          AnimatedSize(
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: demoContent,
          )
        else
          demoContent,
        const SizedBox(height: 26),
        Wrap(
            spacing: 16,
            runSpacing: 14,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Action(['Split this bill', 'Settle up', 'Replay demo'][_stage],
                  icon: _stage == 2 ? Icons.replay_rounded : Icons.east_rounded,
                  onPressed: () => setState(() => _stage = (_stage + 1) % 3)),
              Text('Sample dinner · 4 friends',
                  style: _type(11, color: _Colors.muted)),
            ]),
      ]),
    );
    return _Container(
      vertical: wide ? 112 : 72,
      child: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: info),
              const SizedBox(width: 88),
              Expanded(child: demo),
            ])
          : Column(children: [info, const SizedBox(height: 28), demo]),
    );
  }
}

class _ReceiptDemo extends StatelessWidget {
  const _ReceiptDemo({required this.motion});
  final bool motion;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: motion ? 0 : 1, end: 1),
        duration: motion ? const Duration(milliseconds: 1500) : Duration.zero,
        builder: (context, progress, child) => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(children: [
            child!,
            if (progress < 1)
              Positioned.fill(
                  child: LayoutBuilder(
                      builder: (context, constraints) => Stack(children: [
                            Positioned(
                                top: progress * constraints.maxHeight,
                                left: 0,
                                right: 0,
                                child: Container(
                                    height: 2,
                                    decoration: const BoxDecoration(
                                        color: _Colors.purple,
                                        boxShadow: [
                                          BoxShadow(
                                              color: _Colors.purple,
                                              blurRadius: 20,
                                              spreadRadius: 6)
                                        ]))),
                          ]))),
          ]),
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
              color: const Color(0xFF10121B),
              borderRadius: BorderRadius.circular(14)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.restaurant_rounded,
                  color: _Colors.peach, size: 20),
              const SizedBox(width: 10),
              Expanded(
                  child: Text('Dinner with friends',
                      style: _type(14, weight: FontWeight.w600))),
            ]),
            const SizedBox(height: 24),
            for (final item in [
              ('Wood-fired pizza', '\$48.00'),
              ('Pasta for the table', '\$42.00'),
              ('Drinks & dessert', '\$36.00')
            ])
              Padding(
                  padding: const EdgeInsets.only(bottom: 15),
                  child: Row(children: [
                    Expanded(
                        child: Text(item.$1,
                            style: _type(12, color: _Colors.muted))),
                    const SizedBox(width: 8),
                    Text(item.$2, style: _type(13)),
                  ])),
            const Divider(color: _Colors.line, height: 24),
            Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text('Total', style: _type(13, color: _Colors.muted)),
                  Text('\$126.00',
                      style: _type(28, weight: FontWeight.w700, spacing: -1)),
                ]),
          ]),
        ),
      );
}

class _SharesDemo extends StatelessWidget {
  const _SharesDemo({required this.settled, required this.motion});
  final bool settled;
  final bool motion;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Entrance(
              motion: motion,
              start: i * 0.12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(
                    color: const Color(0xFF10121B),
                    borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  CircleAvatar(
                      radius: 17,
                      backgroundColor: [
                        _Colors.purple,
                        _Colors.peach,
                        _Colors.mint,
                        const Color(0xFFA9C9EB)
                      ][i],
                      child: Text(['Y', 'A', 'J', 'S'][i],
                          style: _type(12,
                              color: _Colors.background,
                              weight: FontWeight.w700))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(['You', 'Alex', 'Jamie', 'Sam'][i],
                          style: _type(14))),
                  if (settled) ...[
                    Text('Settled', style: _type(12, color: _Colors.mint)),
                    const SizedBox(width: 8),
                    const Icon(Icons.check_circle_rounded,
                        color: _Colors.mint, size: 18),
                  ] else
                    TweenAnimationBuilder<double>(
                        tween: Tween(begin: motion ? 0 : 31.5, end: 31.5),
                        duration: motion
                            ? const Duration(milliseconds: 1000)
                            : Duration.zero,
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => Text(
                            '\$${value.toStringAsFixed(2)}',
                            style: _type(17, weight: FontWeight.w600))),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Text(
            settled
                ? 'Example complete. No real payment was made.'
                : '\$126.00 ÷ 4 friends. Every cent accounted for.',
            style: _type(11, color: _Colors.muted)),
      ]);
}

class _Features extends StatelessWidget {
  const _Features();

  static const _items = [
    (
      icon: Icons.document_scanner_outlined,
      label: 'AI RECEIPT SCANNING',
      title: 'Your receipt.\nAlready read.',
      text:
          'Items, taxes, tips, and totals. Snap a photo and let AI handle the first draft.',
      color: _Colors.purple,
      tag: 'Less typing. More accuracy.'
    ),
    (
      icon: Icons.public_rounded,
      label: '31 CURRENCIES',
      title: 'Different currencies.\nSame page.',
      text:
          'A coffee in euros. Dinner in dollars. Keep your group’s balance in one currency.',
      color: _Colors.peach,
      tag: 'USD  /  EUR  /  GBP  /  INR'
    ),
    (
      icon: Icons.move_down_rounded,
      label: 'SPLITWISE IMPORT',
      title: 'New app.\nSame history.',
      text:
          'Bring your expenses, payments, and balances with you. Your group doesn’t start over.',
      color: _Colors.mint,
      tag: 'Your history comes along.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
          color: Color(0xFF0D0F18),
          border: Border.symmetric(
              horizontal: BorderSide(color: _Colors.line, width: 0.5))),
      child: _Container(
        vertical: wide ? 100 : 72,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('02 / SMALL DETAILS. BIG DIFFERENCE.'),
          const SizedBox(height: 22),
          Text('Made for real life.\nAnd everyone in yours.',
              style: _type(wide ? 46 : 34,
                  weight: FontWeight.w600, height: 1.16, spacing: -1.6)),
          const SizedBox(height: 48),
          if (wide)
            IntrinsicHeight(
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  for (var i = 0; i < _items.length; i++) ...[
                    if (i > 0) const SizedBox(width: 20),
                    Expanded(child: _feature(i)),
                  ],
                ]))
          else
            Column(children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                _feature(i),
              ]
            ]),
          const SizedBox(height: 38),
          Wrap(spacing: 28, runSpacing: 16, children: [
            for (final item in [
              (Icons.group_outlined, 'Organized groups'),
              (Icons.link_rounded, 'Payment links'),
              (Icons.notifications_none_rounded, 'Updates for everyone')
            ])
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(item.$1, color: _Colors.muted, size: 18),
                const SizedBox(width: 10),
                Text(item.$2, style: _type(13, color: _Colors.muted)),
              ]),
          ]),
        ]),
      ),
    );
  }

  Widget _feature(int i) => _FeatureCard(
      icon: _items[i].icon,
      label: _items[i].label,
      title: _items[i].title,
      text: _items[i].text,
      color: _items[i].color,
      tag: _items[i].tag);
}

class _FeatureCard extends StatefulWidget {
  const _FeatureCard(
      {required this.icon,
      required this.label,
      required this.title,
      required this.text,
      required this.color,
      required this.tag});
  final IconData icon;
  final String label;
  final String title;
  final String text;
  final String tag;
  final Color color;
  @override
  State<_FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<_FeatureCard> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
              color: _hover
                  ? widget.color.withValues(alpha: 0.08)
                  : _Colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: _hover
                      ? widget.color.withValues(alpha: 0.6)
                      : _Colors.line)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: widget.color.withValues(alpha: 0.15))),
                child: Icon(widget.icon, color: widget.color, size: 26)),
            const SizedBox(height: 28),
            _Eyebrow(widget.label, color: widget.color),
            const SizedBox(height: 14),
            Text(widget.title,
                style: _type(26,
                    weight: FontWeight.w600, height: 1.2, spacing: -0.8)),
            const SizedBox(height: 18),
            Text(widget.text,
                style: _type(14, color: _Colors.muted, height: 1.75)),
            const SizedBox(height: 32),
            Container(height: 1, color: _Colors.line),
            const SizedBox(height: 20),
            Text(widget.tag,
                style: _type(11, color: widget.color, spacing: 0.3)),
          ]),
        ),
      );
}

class _FinalCta extends StatelessWidget {
  const _FinalCta();
  @override
  Widget build(BuildContext context) => _Container(
        vertical: 112,
        child: Column(children: [
          const _Eyebrow('LIFE IS BETTER SHARED.'),
          const SizedBox(height: 28),
          Text('Keep the memories.\nSplit the rest.',
              textAlign: TextAlign.center,
              style: _type(MediaQuery.sizeOf(context).width >= 860 ? 64 : 40,
                  weight: FontWeight.w600, height: 1.1, spacing: -2.4)),
          const SizedBox(height: 26),
          Text('For your next dinner, your next trip, your everyday together.',
              textAlign: TextAlign.center,
              style: _type(16, color: _Colors.muted, height: 1.7)),
          const SizedBox(height: 32),
          _Action('Get Started',
              onPressed: () => context.go('/login?mode=signup')),
        ]),
      );
}

class _Footer extends StatelessWidget {
  const _Footer();
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: _Colors.line, width: 0.5))),
        child: _Container(
          vertical: 32,
          child: Column(children: [
            Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 60,
                runSpacing: 20,
                children: [
                  _Logo(),
                  Wrap(spacing: 16, runSpacing: 8, children: [
                    _NavButton('Privacy Policy',
                        onPressed: () => context.go('/privacy')),
                    _NavButton('Terms of Service',
                        onPressed: () => context.go('/terms')),
                    _NavButton('Contact Us',
                        onPressed: () => launchUrl(
                            Uri.parse('mailto:support@splitllm.com'))),
                  ]),
                ]),
            const SizedBox(height: 24),
            Text('© 2026 SplitLLM. Developed and maintained by siv19.dev',
                textAlign: TextAlign.center,
                style: _type(11, color: _Colors.muted)),
          ]),
        ),
      );
}

/// Finite entrance animation; never delays interactivity or accessibility.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.child, required this.motion, this.start = 0});
  final Widget child;
  final bool motion;
  final double start;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: motion ? 0 : 1, end: 1),
        duration: motion ? const Duration(milliseconds: 1100) : Duration.zero,
        child: child,
        builder: (context, value, child) {
          final progress = motion
              ? Curves.easeOutCubic
                  .transform(((value - start) / (1 - start)).clamp(0.0, 1.0))
              : 1.0;
          return Opacity(
              opacity: progress,
              alwaysIncludeSemantics: true,
              child: Transform.translate(
                  offset: Offset(0, (1 - progress) * 24), child: child));
        },
      );
}
