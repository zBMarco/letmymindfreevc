import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models.dart';
import '../star/star_fx.dart';
import 'pages_goals.dart' show ConstellationPainter;

/// Palette. The night sky is the only background, and color means the same thing everywhere:
/// it comes from the star's own temperature scale (see [starLevels]). Cool blue-white is calm
/// and done, orange is soon, red is overdue or at the limit, violet is the nebula.
class C {
  static const bg = Color(0xFF04050D); // night sky
  static const text = Color(0xFFEDEAF6); // starlight
  static const muted = Color(0xFFA4A5C3);
  static const faint = Color(0xFF6F7399);
  static const ink = Color(0xFF080914); // text on a filled button
  static const glass = Color(0xB3090B18); // matte panel: a dark filter over the sky
  static const glass2 = Color(0x14FFFFFF);
  static const line = Color(0x1AFFFFFF);
  static const line2 = Color(0x33FFFFFF);
  static const ok = Color(0xFFA8C6FF); // calm: a hot, blue-white star
  static const warn = Color(0xFFFFA45C); // restless
  static const hot = Color(0xFFFF6B5A); // at the limit
  static const violet = Color(0xFFD7A8FF); // nebula
  static const sky = Color(0xFF7CC8FF);
}

/// Alegreya Sans: a humanist sans for everything you read and tap. Its x-height is small,
/// so sizes are scaled up to read like the rest of iOS at the same number.
const _xh = 1.08;

FontWeight _weight(FontWeight w) => w == FontWeight.w600 ? FontWeight.w700 : w; // the family has no 600

TextStyle sans(double size, {FontWeight w = FontWeight.w400, Color color = C.text, double? height, double ls = 0, bool italic = false}) =>
    GoogleFonts.alegreyaSans(
      fontSize: size * _xh,
      fontWeight: _weight(w),
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      height: height,
      letterSpacing: ls,
      fontFeatures: const [FontFeature.liningFigures()],
    );

/// Same face with lining, tabular figures, for times, percentages and counts that change in place.
TextStyle nums(double size, {FontWeight w = FontWeight.w400, Color color = C.text}) =>
    sans(size, w: w, color: color).copyWith(fontFeatures: const [FontFeature.liningFigures(), FontFeature.tabularFigures()]);

/// Alegreya italic: names of things in the sky (your star's state, constellations, page titles),
/// set the way star atlases set them.
TextStyle serif(double size, {FontWeight w = FontWeight.w500, Color color = C.text, double? height, bool italic = true}) => GoogleFonts.alegreya(
      fontSize: size,
      fontWeight: w,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color,
      height: height,
      fontFeatures: const [FontFeature.liningFigures()],
    );

/// Section heading inside a page.
TextStyle label() => serif(17, color: C.muted);

/// Page title.
TextStyle pageTitle() => serif(34, height: 1.1);

ThemeData buildTheme() => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: C.bg,
      colorScheme: const ColorScheme.dark(primary: Color(0xFFFFD58A), surface: C.bg),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );

/// Matte panel over the sky. Its rim is lit from above, where your star is.
/// [blur] only where it matters (nav, sheets, overlays) to keep scrolling smooth.
class Glass extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final bool blur;
  final Color? tint;
  final Color? border;
  const Glass({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 20, this.blur = false, this.tint, this.border});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final box = CustomPaint(
      foregroundPainter: border == null ? RimPainter(radius) : null,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: tint ?? (blur ? const Color(0xC7070913) : C.glass),
          borderRadius: r,
          border: border != null ? Border.all(color: border!) : null,
        ),
        child: child,
      ),
    );
    if (!blur) return box;
    return ClipRRect(borderRadius: r, child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22), child: box));
  }
}

/// 1px outline that is brighter on top and fades toward the bottom, like a rim lit from above.
class RimPainter extends CustomPainter {
  final double radius;
  final double top, bottom;
  const RimPainter(this.radius, {this.top = .16, this.bottom = .035});
  @override
  void paint(Canvas canvas, Size s) {
    final rect = (Offset.zero & s).deflate(.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: top), Colors.white.withValues(alpha: bottom)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant RimPainter old) => old.radius != radius || old.top != top || old.bottom != bottom;
}

/// Button. [primary] is filled with your star's color; the rest are outlined.
class Pill extends StatefulWidget {
  final String text;
  final VoidCallback? onTap;
  final Color? color;
  final bool primary;
  final bool small;
  final IconData? icon;
  const Pill(this.text, {super.key, this.onTap, this.color, this.primary = false, this.small = false, this.icon});
  @override
  State<Pill> createState() => _PillState();
}

class _PillState extends State<Pill> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final accent = widget.color;
    final star = Theme.of(context).colorScheme.primary;
    final fg = widget.primary ? C.ink : (accent ?? C.text);
    return Semantics(
      button: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? .96 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: Container(
            constraints: BoxConstraints(minHeight: widget.small ? 38 : 48),
            padding: EdgeInsets.symmetric(horizontal: widget.small ? 14 : 22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.small ? 12 : 14),
              color: widget.primary ? star : (accent != null ? accent.withValues(alpha: .10) : Colors.transparent),
              border: widget.primary ? null : Border.all(color: accent?.withValues(alpha: .45) ?? C.line2),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: widget.small ? 16 : 19, color: fg), const SizedBox(width: 7)],
              Text(widget.text, style: sans(widget.small ? 14.5 : 16.5, w: FontWeight.w500, color: fg)),
            ]),
          ),
        ),
      ),
    );
  }
}

class Chip2 extends StatelessWidget {
  final String text;
  final bool on;
  final Color? dot;
  final String? count;
  final VoidCallback onTap;
  const Chip2(this.text, {super.key, this.on = false, this.dot, this.count, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: on ? C.text : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? C.text : C.line2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (dot != null) ...[Orb(color: dot!, size: 10), const SizedBox(width: 7)],
            Text(text, style: sans(14.5, w: FontWeight.w500, color: on ? C.ink : C.text)),
            if (count != null) ...[const SizedBox(width: 6), Text(count!, style: nums(13, color: on ? C.ink.withValues(alpha: .6) : C.faint))],
          ]),
        ),
      ),
    );
  }
}

/// A planet: matte, lit from one side by your star. Types of tasks, goals and legend dots.
/// Planets reflect light and don't glow; only stars do (see [StarDot]).
class Orb extends StatelessWidget {
  final Color color;
  final double size;
  const Orb({super.key, required this.color, this.size = 18});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-.45, -.55),
            radius: 1.05,
            colors: [Color.lerp(color, Colors.white, .45)!, color, Color.lerp(color, C.bg, .82)!],
            stops: const [0, .42, 1],
          ),
        ),
      );
}

/// A star: it gives off its own light, so it glows. Used for your star's states.
class StarDot extends StatelessWidget {
  final Color color;
  final double size;
  const StarDot({super.key, required this.color, this.size = 18});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color.lerp(color, Colors.white, .7)!, color], stops: const [0, 1]),
          boxShadow: [BoxShadow(color: color.withValues(alpha: .55), blurRadius: size * .8)],
        ),
      );
}

/// Your load read on the star's own temperature scale: one segment per state in [starLevels],
/// lit up to where your tasks weigh now. In the nebula it counts the tasks left to rebirth.
class LoadScale extends StatelessWidget {
  final double value;
  final bool nebula;
  final double height;
  const LoadScale({super.key, required this.value, required this.nebula, this.height = 6});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => CustomPaint(size: Size(double.infinity, height + 8), painter: _ScalePainter(v, nebula, height)),
      );
}

class _ScalePainter extends CustomPainter {
  final double v;
  final bool nebula;
  final double h;
  _ScalePainter(this.v, this.nebula, this.h);

  @override
  void paint(Canvas canvas, Size s) {
    const gap = 3.0;
    final y = (s.height - h) / 2;
    final segs = nebula
        ? [for (var i = 0; i < 3; i++) (i / 3, (i + 1) / 3, C.violet)]
        : [for (var i = 0; i < 4; i++) (i == 0 ? 0.0 : starLevels[i - 1].max, starLevels[i].max, Color(starLevels[i].color))];
    final fill = v.clamp(0.0, 1.0);
    for (var i = 0; i < segs.length; i++) {
      final (a, b, c) = segs[i];
      final x0 = a * s.width + (i == 0 ? 0 : gap / 2);
      final x1 = b * s.width - (i == segs.length - 1 ? 0 : gap / 2);
      final r = Radius.circular(h / 2);
      canvas.drawRRect(RRect.fromLTRBR(x0, y, x1, y + h, r), Paint()..color = c.withValues(alpha: .16));
      if (fill > a) {
        final xe = min(x1, fill * s.width);
        if (xe > x0) canvas.drawRRect(RRect.fromLTRBR(x0, y, xe, y + h, r), Paint()..color = c);
      }
    }
    if (!nebula) {
      // where the needle sits on the scale
      final x = (fill * s.width).clamp(1.0, s.width - 1);
      canvas.drawRRect(RRect.fromLTRBR(x - 1, 0, x + 1, s.height, const Radius.circular(1)), Paint()..color = C.text);
    }
  }

  @override
  bool shouldRepaint(covariant _ScalePainter old) => old.v != v || old.nebula != nebula || old.h != h;
}

/// iOS-style switch tinted with your star's color.
class Toggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const Toggle({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) =>
      Switch.adaptive(value: value, onChanged: onChanged, activeTrackColor: Theme.of(context).colorScheme.primary, activeThumbColor: Colors.white);
}

/// Live night sky behind the whole app, tinted by the star's current color.
class SkyBackground extends StatefulWidget {
  final Color tint;
  final bool nebula;

  /// Constellations earned with the goal streak, drawn faintly in the sky.
  final List<Reward> constellations;
  const SkyBackground({super.key, required this.tint, required this.nebula, this.constellations = const []});
  @override
  State<SkyBackground> createState() => _SkyBackgroundState();
}

final _stars = List.generate(160, (i) {
  final r = Random(i * 7919);
  return (r.nextDouble(), r.nextDouble(), r.nextDouble() * 1.1 + .25, r.nextDouble() * 6.28, .4 + r.nextDouble() * 1.8);
});

class _SkyBackgroundState extends State<SkyBackground> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _t = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    var frame = 0;
    _ticker = createTicker((e) {
      if (frame++ % 2 == 0) _t.value = e.inMicroseconds / 1e6;
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(painter: _SkyPainter(_t, widget.tint, widget.nebula, widget.constellations), size: Size.infinite),
      );
}

class _SkyPainter extends CustomPainter {
  final ValueNotifier<double> t;
  final Color tint;
  final bool nebula;
  final List<Reward> constellations;
  _SkyPainter(this.t, this.tint, this.nebula, this.constellations) : super(repaint: t);

  // where each earned constellation sits in the sky (x, y, size as fraction of width)
  static const _slots = [
    (.70, .14, .26), (.06, .40, .24), (.66, .52, .22), (.10, .70, .26), (.62, .80, .25), (.30, .03, .22),
    (.74, .30, .20), (.04, .14, .22), (.40, .60, .20), (.36, .86, .22), (.38, .26, .24),
  ];

  @override
  void paint(Canvas canvas, Size s) {
    final time = t.value;
    canvas.drawRect(Offset.zero & s, Paint()..color = C.bg);
    final blobs = [
      (.18, .10, .75, .05, nebula ? const Color(0xFFC878FF) : tint, .20),
      (.92, .38, .60, .04, const Color(0xFF785AFF), .13),
      (.25, .88, .70, .035, const Color(0xFF28A0E6), .10),
      (.80, .95, .50, .06, const Color(0xFFFF5AB4), .07),
    ];
    final m = max(s.width, s.height);
    for (var i = 0; i < blobs.length; i++) {
      final (x, y, r, sp, c, a) = blobs[i];
      final center = Offset((x + sin(time * sp + i) * .05) * s.width, (y + cos(time * sp * .8 + i) * .04) * s.height);
      final rad = r * m;
      canvas.drawCircle(
        center,
        rad,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(colors: [c.withValues(alpha: a), c.withValues(alpha: a * .35), c.withValues(alpha: 0)], stops: const [0, .5, 1])
              .createShader(Rect.fromCircle(center: center, radius: rad)),
      );
    }
    for (var i = 0; i < constellations.length && i < _slots.length; i++) {
      final (x, y, w) = _slots[i];
      final side = w * s.width;
      final a = .32 + .1 * sin(time * .4 + i);
      ConstellationPainter.paintInto(canvas, Rect.fromLTWH(x * s.width, y * s.height, side, side), constellations[i], alpha: a);
    }
    final p = Paint();
    for (final (x, y, r, ph, sp) in _stars) {
      p.color = Colors.white.withValues(alpha: .25 + .5 * (sin(time * sp * .5 + ph)).abs());
      canvas.drawCircle(Offset(x * s.width, y * s.height), r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) => old.tint != tint || old.nebula != nebula || old.constellations.length != constellations.length;
}

/// Small helper so pages can rebuild every second (live timers).
class Every extends StatefulWidget {
  final Duration period;
  final WidgetBuilder builder;
  const Every({super.key, this.period = const Duration(seconds: 1), required this.builder});
  @override
  State<Every> createState() => _EveryState();
}

class _EveryState extends State<Every> {
  late final Stream<int> _s = Stream.periodic(widget.period, (i) => i);
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(stream: _s, builder: (c, _) => widget.builder(c));
}

StarFx get fx => StarFx.instance;
