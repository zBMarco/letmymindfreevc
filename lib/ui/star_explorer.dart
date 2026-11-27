import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../star/star_fx.dart';
import '../store.dart';
import 'theme.dart';

/// Opens the full-screen explorer: the star in deep space, turn it, zoom in, pan.
void openStarExplorer(BuildContext context, AppStore store, {double zoom = 1}) {
  if (store.haptics) HapticFeedback.mediumImpact();
  Navigator.of(context).push(PageRouteBuilder(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 550),
    reverseTransitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (_, _, _) => StarExplorer(store: store, zoom: zoom),
    transitionsBuilder: (_, a, _, child) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(opacity: c, child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(c), child: child));
    },
  ));
}

/// Same effective temperature ramp the shader uses (Kelvin).
double starTempK(double l) {
  double mix(double a, double b, double k) => a + (b - a) * k.clamp(0.0, 1.0);
  if (l < .35) return mix(9500, 5800, l / .35);
  if (l < .6) return mix(5800, 4400, (l - .35) / .25);
  if (l < .85) return mix(4400, 3400, (l - .6) / .25);
  return mix(3400, 2700, (l - .85) / .3);
}

/// Harvard spectral class (O B A F G K M) with its 0–9 subclass, hotter = lower number.
String spectralClass(double t) {
  const bands = [('O', 30000.0, 50000.0), ('B', 10000.0, 30000.0), ('A', 7500.0, 10000.0), ('F', 6000.0, 7500.0), ('G', 5200.0, 6000.0), ('K', 3700.0, 5200.0), ('M', 2400.0, 3700.0)];
  for (final (l, lo, hi) in bands) {
    if (t >= lo) return '$l${((hi - t) / (hi - lo) * 10).floor().clamp(0, 9)}';
  }
  return 'M9';
}

String _kindOf(double t) {
  if (t >= 7500) return 'Estrella blanca-azulada';
  if (t >= 6000) return 'Estrella blanco-amarilla';
  if (t >= 5200) return 'Enana amarilla, como el Sol';
  if (t >= 3700) return 'Enana naranja';
  return 'Estrella roja';
}

String _thousands(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class StarExplorer extends StatefulWidget {
  final AppStore store;

  /// Starting zoom, relative to the default view.
  final double zoom;
  const StarExplorer({super.key, required this.store, this.zoom = 1});
  @override
  State<StarExplorer> createState() => _StarExplorerState();
}

class _StarExplorerState extends State<StarExplorer> with SingleTickerProviderStateMixin {
  static const _baseZoom = 1.8, _minZoom = .9, _maxZoom = 16.0;
  final cam = StarCamera()
    ..space = true
    ..zoom = _baseZoom
    ..pitch = .18;
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Bumped every frame so the constellations follow the camera.
  final _frame = ValueNotifier<int>(0);

  // gesture state
  double _startZoom = 1;
  Offset _lastFocal = Offset.zero;
  double _vYaw = 0, _vPitch = 0;
  bool _dragging = false;
  bool autoSpin = true;
  bool showInfo = false;
  bool hint = true;
  double _idle = 0;

  // eruptions
  final _rnd = Random();
  double _nextAuto = 0;
  bool _erupting = false;
  double? _flyT;
  double _flyFromX = 0, _flyFromY = 0, _flyToX = 0, _flyToY = 0, _flyAngle = 0;

  // reset animation
  double? _resetT;
  late double _fromYaw, _fromPitch, _fromZoom, _fromPx, _fromPy;

  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    cam.zoom = (_baseZoom * widget.zoom).clamp(_minZoom, _maxZoom);
    cam.detail = 1 + ((cam.zoom - 2.4) / 2.4).clamp(0.0, 1.0);
    _zoomLevel = cam.zoom < 2.6 ? 0 : (cam.zoom < 6 ? 1 : 2);
    _scheduleAuto(first: true);
    if (fx.debugFlareT != null && cam.zoom > 2.6) {
      // browser preview (?ft=): look at the frozen flare (it erupts at angle .8)
      final r = .16 * (.8 + .55 * min(store.load, 1.1)) * 1.12;
      cam
        ..panX = cos(.8) * r
        ..panY = sin(.8) * r;
    }
    _ticker = createTicker(_tick)..start();
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) setState(() => hint = false);
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  double get _px => 1 / max(1.0, MediaQuery.of(context).size.shortestSide);

  /// Radius of the star in view units (same formula as StarFx, without the wobble).
  double get _starR => .16 * (.8 + .55 * min(fx.smoothLoad, 1.1));

  bool get _nebula => store.star.phase == Phase.nebula;

  /// Stressed stars are more active: eruptions every ~7 s near the limit, every ~14 s when calm.
  void _scheduleAuto({bool first = false}) {
    final calm = 14 - 8 * store.load.clamp(0.0, 1.0);
    _nextAuto = fx.time + (first ? 2.5 : calm * (.7 + .6 * _rnd.nextDouble()));
  }

  void _autoErupt() {
    _scheduleAuto();
    if (_nebula || _dragging || _flyT != null) return;
    if (cam.zoom < 2.6) {
      fx.eruption(_rnd.nextDouble() * pi * 2);
      return;
    }
    // zoomed in: only when you're already looking at the edge (never yank the camera on its own)
    final d = sqrt(cam.panX * cam.panX + cam.panY * cam.panY);
    if (d > _starR * .7) fx.eruption(atan2(cam.panY, cam.panX) + (_rnd.nextDouble() - .5) * .5);
  }

  /// The flare button: far away it erupts right away; zoomed in, the camera first flies
  /// to the nearest edge so you can watch it from up close.
  void _flareNow() {
    if (_nebula) return;
    if (store.haptics) HapticFeedback.heavyImpact();
    _resetT = null;
    final d = sqrt(cam.panX * cam.panX + cam.panY * cam.panY);
    final angle = d > _starR * .05 ? atan2(cam.panY, cam.panX) : _rnd.nextDouble() * pi * 2;
    if (cam.zoom < 2.6) {
      fx.eruption(angle);
      _scheduleAuto();
      return;
    }
    final r = _starR * 1.12;
    _flyFromX = cam.panX;
    _flyFromY = cam.panY;
    _flyToX = cos(angle) * r;
    _flyToY = sin(angle) * r;
    _flyAngle = angle;
    _flyT = 0;
  }

  void _tick(Duration e) {
    final dt = _last == Duration.zero ? .016 : ((e - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = e;
    _frame.value++;
    final erupting = fx.flaring;
    if (erupting != _erupting) setState(() => _erupting = erupting);
    if (!erupting && fx.time > _nextAuto) _autoErupt();
    final ft = _flyT;
    if (ft != null) {
      final t = min(1.0, ft + dt / .9);
      final k = Curves.easeInOutCubic.transform(t);
      cam
        ..panX = _flyFromX + (_flyToX - _flyFromX) * k
        ..panY = _flyFromY + (_flyToY - _flyFromY) * k;
      _flyT = t >= 1 ? null : t;
      if (t >= 1) {
        fx.eruption(_flyAngle);
        _scheduleAuto();
        if (store.haptics) HapticFeedback.mediumImpact();
      }
    }
    final rt = _resetT;
    if (rt != null) {
      final t = min(1.0, rt + dt / .7);
      final k = Curves.easeInOutCubic.transform(t);
      double lerp(double a, double b) => a + (b - a) * k;
      cam
        ..yaw = lerp(_fromYaw, 0)
        ..pitch = lerp(_fromPitch, .18)
        ..zoom = lerp(_fromZoom, _baseZoom)
        ..panX = lerp(_fromPx, 0)
        ..panY = lerp(_fromPy, 0);
      _resetT = t >= 1 ? null : t;
      _sync();
      return;
    }
    if (_dragging) return;
    // inertia after a flick
    cam.yaw += _vYaw * dt;
    cam.pitch = (cam.pitch + _vPitch * dt).clamp(-1.35, 1.35);
    final damp = exp(-dt * 2.6);
    _vYaw *= damp;
    _vPitch *= damp;
    _idle += dt;
    // turns slowly on its own while you just look at it
    if (autoSpin && _idle > 1.2) cam.yaw += dt * .06 * min(1.0, (_idle - 1.2) / 2);
  }

  void _sync() {
    cam.detail = 1 + ((cam.zoom - 2.4) / 2.4).clamp(0.0, 1.0);
    final lvl = cam.zoom < 2.6 ? 0 : (cam.zoom < 6 ? 1 : 2);
    if (lvl != _zoomLevel) setState(() => _zoomLevel = lvl);
  }

  int _zoomLevel = 0;

  void _onScaleStart(ScaleStartDetails d) {
    _dragging = true;
    _resetT = null;
    _flyT = null;
    _startZoom = cam.zoom;
    _lastFocal = d.focalPoint;
    _vYaw = _vPitch = 0;
    _idle = 0;
    if (hint) setState(() => hint = false);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final delta = d.focalPoint - _lastFocal;
    _lastFocal = d.focalPoint;
    if (d.pointerCount >= 2) {
      cam.zoom = (_startZoom * d.scale).clamp(_minZoom, _maxZoom);
      _pan(delta);
    } else {
      // one finger turns the star; when zoomed in a lot the motion slows down so you can aim
      final k = .0065 / sqrt(cam.zoom / _baseZoom).clamp(1.0, 4.0);
      cam.yaw += delta.dx * k;
      cam.pitch = (cam.pitch - delta.dy * k).clamp(-1.35, 1.35);
      final dt = 1 / 60;
      _vYaw = _vYaw * .5 + delta.dx * k / dt * .5;
      _vPitch = _vPitch * .5 - delta.dy * k / dt * .5;
    }
    _sync();
  }

  void _pan(Offset delta) {
    final u = _px / cam.zoom;
    final lim = .45;
    cam.panX = (cam.panX - delta.dx * u).clamp(-lim, lim);
    cam.panY = (cam.panY + delta.dy * u).clamp(-lim, lim);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    _dragging = false;
    _idle = 0;
    if (d.pointerCount > 0) {
      _vYaw = _vPitch = 0;
    }
    _vYaw = _vYaw.clamp(-4.0, 4.0);
    _vPitch = _vPitch.clamp(-4.0, 4.0);
  }

  void _onWheel(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      cam.zoom = (cam.zoom * exp(-e.scrollDelta.dy * .0015)).clamp(_minZoom, _maxZoom);
      _idle = 0;
      _sync();
    }
  }

  void _reset() {
    if (store.haptics) HapticFeedback.selectionClick();
    _fromYaw = cam.yaw % (2 * pi);
    if (_fromYaw > pi) _fromYaw -= 2 * pi;
    cam.yaw = _fromYaw;
    _fromPitch = cam.pitch;
    _fromZoom = cam.zoom;
    _fromPx = cam.panX;
    _fromPy = cam.panY;
    _vYaw = _vPitch = 0;
    _resetT = 0;
  }

  void _zoomBy(double f) {
    if (store.haptics) HapticFeedback.selectionClick();
    _resetT = null;
    cam.zoom = (cam.zoom * f).clamp(_minZoom, _maxZoom);
    _idle = 0;
    _sync();
  }

  String _caption(double load, bool nebula) {
    if (nebula) return 'Nebulosa: gas y polvo de tu supernova. Aquí se está formando tu nueva estrella.';
    if (_erupting) {
      return _zoomLevel == 0
          ? 'Llamarada: el campo magnético se enreda, se rompe y se reconecta. Suelta en minutos tanta energía que lanza plasma al espacio.'
          : 'De cerca: el plasma brilla siguiendo las líneas del campo magnético, como hilos. Los arcos se encienden uno por uno y el de arriba sale disparado (eyección de masa coronal).';
    }
    final spots = load > .5;
    return switch (_zoomLevel) {
      0 => 'La corona: gas a más de un millón de grados que escapa de la superficie. Los arcos rojos del borde son protuberancias.',
      1 => spots
          ? 'Manchas estelares: zonas más frías (y oscuras) donde el campo magnético frena el calor. Aparecen cuando tu estrella está estresada.'
          : 'La fotosfera, la superficie visible. Las zonas brillantes cerca del borde son fáculas, más calientes que su alrededor.',
      _ => 'Granulación: cada celda es una burbuja de plasma caliente que sube, se enfría y se hunde por las líneas oscuras. En el Sol cada una mide como un país.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return Scaffold(
      backgroundColor: Colors.black,
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final nebula = store.star.phase == Phase.nebula;
          final lvl = store.level;
          final color = Color(lvl.color);
          final load = store.load;
          final temp = starTempK(fx.smoothLoad);
          final won = store.unlockedRewards;
          return Stack(children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: _onWheel,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: _onScaleUpdate,
                  onScaleEnd: _onScaleEnd,
                  onDoubleTap: _reset,
                  child: StarView(camera: cam),
                ),
              ),
            ),
            // the constellations you earned with your streak, fixed in the sky around your star
            if (won.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _SkyConstellations(won, cam, nebula ? 0 : _starR, _frame)),
                ),
              ),
            // soft shade so the titles read over a bright surface
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: pad.top + 110,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xB3000000), Color(0x00000000)])),
                ),
              ),
            ),
            // top bar
            Positioned(
              top: pad.top + 8,
              left: 14,
              right: 14,
              child: Row(children: [
                _RoundBtn(icon: Icons.close_rounded, label: 'Cerrar', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Tu estrella', style: sans(13, w: FontWeight.w500, color: C.muted)),
                    Text(nebula ? 'Nebulosa' : lvl.name,
                        style: sans(22, w: FontWeight.w600, color: color).copyWith(shadows: [Shadow(color: color.withValues(alpha: .6), blurRadius: 18)])),
                  ]),
                ),
                _RoundBtn(
                  icon: Icons.threesixty_rounded,
                  label: autoSpin ? 'Dejar de girar' : 'Girar sola',
                  on: autoSpin,
                  onTap: () => setState(() => autoSpin = !autoSpin),
                ),
                const SizedBox(width: 8),
                _RoundBtn(icon: Icons.center_focus_strong_rounded, label: 'Centrar', onTap: _reset),
              ]),
            ),
            // zoom buttons (handy with a mouse, and for one hand)
            Positioned(
              right: 14,
              top: MediaQuery.of(context).size.height * .38,
              child: Column(children: [
                if (store.star.phase != Phase.nebula) ...[
                  _RoundBtn(icon: Icons.bolt_rounded, label: 'Provocar una llamarada', on: _erupting, onTap: _flareNow),
                  const SizedBox(height: 16),
                ],
                _RoundBtn(icon: Icons.add_rounded, label: 'Acercar', onTap: () => _zoomBy(1.6)),
                const SizedBox(height: 8),
                _RoundBtn(icon: Icons.remove_rounded, label: 'Alejar', onTap: () => _zoomBy(1 / 1.6)),
              ]),
            ),
            // hint
            Positioned(
              left: 0,
              right: 0,
              top: pad.top + 76,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: hint ? 1 : 0,
                  duration: const Duration(milliseconds: 600),
                  child: Center(
                    child: Glass(
                      blur: true,
                      radius: 99,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      child: Text(
                        'Arrastra para girar · pellizca para acercar · ⚡ para ver una llamarada'
                        '${won.isEmpty ? '' : '\nGira para encontrar ${won.length == 1 ? 'tu constelación' : 'tus ${won.length} constelaciones'}'}',
                        textAlign: TextAlign.center,
                        style: sans(12, color: C.text, height: 1.45),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // bottom: what you are looking at + data sheet
            Positioned(
              left: 14,
              right: 14,
              bottom: pad.bottom + 14,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: GestureDetector(
                    onTap: () => setState(() => showInfo = !showInfo),
                    child: Glass(
                      blur: true,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.bottomCenter,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Row(children: [
                            Text(['Vista lejana', 'Superficie', 'De cerca'][_zoomLevel], style: label()),
                            const Spacer(),
                            Text('×${(cam.zoom / _baseZoom).toStringAsFixed(1)}', style: nums(12, color: C.muted)),
                            const SizedBox(width: 10),
                            Icon(showInfo ? Icons.expand_more_rounded : Icons.expand_less_rounded, size: 20, color: C.muted),
                          ]),
                          const SizedBox(height: 6),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 400),
                            child: Text(_caption(load, nebula), key: ValueKey('$_zoomLevel$nebula${load > .5}$_erupting'), style: sans(13.5, color: C.text, height: 1.4)),
                          ),
                          if (showInfo && !nebula) ...[
                            const SizedBox(height: 14),
                            Text('Ficha estelar', style: label()),
                            const SizedBox(height: 8),
                            _Row('Tipo', _kindOf(temp)),
                            _Row('Clase espectral', spectralClass(temp)),
                            _Row('Temperatura superficial', '${_thousands((temp / 50).round() * 50)} K'),
                            _Row('Carga', '${(load * 100).round()}%'),
                            _Row('Manchas', load > .5 ? 'Sí, por el estrés' : 'Sin manchas'),
                            _Row('Supernovas · renacimientos', '${store.star.supernovas} · ${store.star.rebirths}'),
                            _Row('Constelaciones en tu cielo', '${won.length} de ${rewards.length}'),
                            const SizedBox(height: 8),
                            Text(
                              'El color sale de la temperatura con la ley de Planck: mientras más carga, más fría y roja. '
                              'Si sueltas tareas, se calienta y se vuelve blanca-azulada. El Sol es G2, 5,800 K.',
                              style: sans(12, color: C.faint, height: 1.45),
                            ),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Screen point where the sky direction [w] shows up in the explorer, or null when it's
/// behind you. It's the inverse of the shader's camera: orbit() and the deep-space
/// view ray in shaders/star.frag (keep them in sync).
@visibleForTesting
Offset? skyToScreen(StarCamera cam, Size size, (double, double, double) w) {
  final m = min(size.width, size.height);
  final fov = 1.1 / (1 + .08 * (cam.zoom - 1));
  final cy = cos(cam.yaw), sy = sin(cam.yaw), cp = cos(cam.pitch), sp = sin(cam.pitch);
  final (wx, wy, wz) = w;
  // undo the yaw, then the pitch
  final x = cy * wx + sy * wz, z1 = -sy * wx + cy * wz;
  final y = cp * wy + sp * z1, z = -sp * wy + cp * z1;
  if (z > -.15) return null;
  return Offset(size.width / 2 + x / -z / fov * m, size.height / 2 - y / -z / fov * m);
}

/// Where each constellation sits in the sky, in the order you earn them: (azimuth, elevation)
/// in degrees. 0, 0 is straight ahead from the starting view, so the first one shows up
/// right above your star and the rest are spread around for you to find by turning.
const _skySpots = [
  (0.0, 37.0), (40.0, -18.0), (-45.0, 12.0), (85.0, 25.0), (-90.0, -20.0), (130.0, 0.0),
  (-135.0, 35.0), (175.0, -25.0), (150.0, 48.0), (-170.0, 12.0), (-20.0, -48.0),
];

/// Earned constellations drawn on the sky sphere with the same camera the shader uses
/// (see orbit() and the cosmos background in shaders/star.frag), so they turn with the
/// Milky Way and hide behind the star.
class _SkyConstellations extends CustomPainter {
  final List<Reward> won;
  final StarCamera cam;

  /// Radius of the star disk in view units (0 = nothing covers the sky).
  final double starR;
  _SkyConstellations(this.won, this.cam, this.starR, Listenable frame) : super(repaint: frame);

  /// Angular size of a constellation (tangent units, about 20°).
  static const _span = .36;
  static final _labels = <String, TextPainter>{};

  static (double, double, double) _dir(double azDeg, double elDeg) {
    final az = azDeg * pi / 180, el = elDeg * pi / 180;
    return (sin(az) * cos(el), sin(el), -cos(az) * cos(el));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = min(size.width, size.height);
    if (m <= 0) return;
    final c = Offset(size.width / 2, size.height / 2);
    Offset? project((double, double, double) w) => skyToScreen(cam, size, w);

    canvas.save();
    if (starR > 0) {
      // the star sits in front of the sky: cut its disk out
      final center = Offset(c.dx - cam.panX * cam.zoom * m, c.dy + cam.panY * cam.zoom * m);
      final hole = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(Rect.fromCircle(center: center, radius: starR * cam.zoom * m * 1.04));
      canvas.clipPath(hole);
    }
    final time = fx.time;
    final line = Paint()
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final dot = Paint();
    for (var i = 0; i < won.length && i < _skySpots.length; i++) {
      final r = won[i];
      final (az, el) = _skySpots[i];
      final (ox, oy, oz) = _dir(az, el);
      // tangent plane at the center: east (screen right) and north (screen up) at the start
      var ex = -oz, ez = ox;
      final el2 = sqrt(ex * ex + ez * ez);
      ex /= el2;
      ez /= el2;
      final nx = -oy * ez, ny = ez * ox - ex * oz, nz = oy * ex;
      final pts = <Offset?>[
        for (final (u, v) in r.pts) project((ox + _span * ((u - .5) * ex + (.5 - v) * nx), oy + _span * (.5 - v) * ny, oz + _span * ((u - .5) * ez + (.5 - v) * nz))),
      ];
      if (pts.every((p) => p == null)) continue;
      final color = Color(r.color);
      final a = .8 + .2 * sin(time * .5 + i * 1.7);
      line.color = color.withValues(alpha: .5 * a);
      for (final (p, q) in r.edges) {
        final pp = pts[p], qq = pts[q];
        if (pp != null && qq != null) canvas.drawLine(pp, qq, line);
      }
      for (var k = 0; k < pts.length; k++) {
        final p = pts[k];
        if (p == null) continue;
        final tw = .75 + .25 * sin(time * (1.3 + k * .37) + i * 2.1 + k);
        glow.color = color.withValues(alpha: .75 * a * tw);
        canvas.drawCircle(p, 5.5, glow);
        dot.color = Colors.white.withValues(alpha: .95 * tw);
        canvas.drawCircle(p, 2.1, dot);
      }
      // name above the figure (below it would sit on the star's glow)
      final above = project((ox + _span * .6 * nx, oy + _span * .6 * ny, oz + _span * .6 * nz));
      if (above != null) {
        final tp = _labels.putIfAbsent(
            r.name,
            () => TextPainter(
                  text: TextSpan(text: r.name.toUpperCase(), style: sans(10.5, w: FontWeight.w600, color: color, ls: 1.6)),
                  textDirection: TextDirection.ltr,
                )..layout());
        canvas.saveLayer(Rect.fromCenter(center: above, width: tp.width + 8, height: tp.height + 8), Paint()..color = Colors.white.withValues(alpha: .7 * a));
        tp.paint(canvas, above - Offset(tp.width / 2, tp.height / 2));
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SkyConstellations old) => old.won.length != won.length || old.starR != starR;
}

class _Row extends StatelessWidget {
  final String k, v;
  const _Row(this.k, this.v);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(child: Text(k, style: sans(13, color: C.muted))),
          Text(v, style: nums(13, w: FontWeight.w500)),
        ]),
      );
}

class _RoundBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _RoundBtn({required this.icon, required this.label, required this.onTap, this.on = false});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Glass(
            blur: true,
            radius: 99,
            tint: on ? Colors.white.withValues(alpha: .22) : null,
            padding: const EdgeInsets.all(10),
            child: Icon(icon, size: 22, color: C.text),
          ),
        ),
      );
}
