import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// A small, self-contained precipitation layer for a panorama background.
///
/// The layer intentionally owns its ticker and repaint boundary so that a
/// moving sky does not rebuild the rest of the panorama UI. Every particle is
/// a sprite from one pre-rendered atlas, so a frame costs a single draw call.
class PanoramaPrecipitation extends StatefulWidget {
  const PanoramaPrecipitation({
    super.key,
    required this.snow,
  });

  final bool snow;

  @override
  State<PanoramaPrecipitation> createState() => _PanoramaPrecipitationState();
}

class _PanoramaPrecipitationState extends State<PanoramaPrecipitation>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _PrecipitationClock _clock;
  late final Ticker _ticker;
  late final ui.Image _atlas;
  bool _appActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _atlas = _buildAtlas();
    _clock = _PrecipitationClock();
    _ticker = createTicker(_clock.advance);
    _ticker.start();
  }

  void _updateTickerActivity() {
    if (!_ticker.isActive) return;
    _ticker.muted = !_appActive || !TickerMode.of(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (mounted) _updateTickerActivity();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (mounted) _updateTickerActivity();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _clock.dispose();
    _atlas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _PrecipitationPainter(
                clock: _clock,
                atlas: _atlas,
                snow: widget.snow,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PrecipitationClock extends ChangeNotifier {
  // Slightly under 1/30 s so vsync jitter does not drop a 60 Hz screen to 20.
  static const _frameStep = 1 / 32;

  double time = 0;
  double _lastPublished = -1;

  void advance(Duration elapsed) {
    final next = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    if (_lastPublished >= 0 && next - _lastPublished < _frameStep) return;
    _lastPublished = next;
    time = next;
    notifyListeners();
  }
}

enum _Sprite {
  soft(Rect.fromLTWH(0, 0, 64, 64)),
  dot(Rect.fromLTWH(64, 0, 64, 64)),
  star(Rect.fromLTWH(128, 0, 64, 64)),
  fern(Rect.fromLTWH(192, 0, 64, 64)),
  streak(Rect.fromLTWH(256, 0, 8, 128)),
  ripple(Rect.fromLTWH(264, 0, 64, 32));

  const _Sprite(this.rect);
  final Rect rect;
}

ui.Image _buildAtlas() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const white = Color(0xffffffff), clear = Color(0x00ffffff);

  void disc(Offset center, List<double> stops) {
    canvas.drawCircle(
        center,
        30,
        Paint()
          ..shader = ui.Gradient.radial(
              center, 30, [white, white.withOpacity(.55), clear], stops));
  }

  disc(const Offset(32, 32), [0, .35, 1]);
  disc(const Offset(96, 32), [.45, .65, 1]);

  void flake(Offset center, List<(double, double)> branches) {
    final pen = Paint()
      ..color = white
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    for (var arm = 0; arm < 6; arm++) {
      canvas.drawLine(Offset.zero, const Offset(0, -29), pen);
      for (final (at, length) in branches) {
        for (final side in [-1.0, 1.0]) {
          canvas.drawLine(Offset(0, -at),
              Offset(side * length * .87, -at - length * .5), pen);
        }
      }
      canvas.rotate(math.pi / 3);
    }
    canvas.drawCircle(Offset.zero, 4.5, pen);
    canvas.restore();
  }

  flake(const Offset(160, 32), [(17, 11)]);
  flake(const Offset(224, 32), [(11, 9), (20, 7)]);

  canvas.drawRRect(
      RRect.fromLTRBR(258.5, 0, 261.5, 128, const Radius.circular(1.5)),
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(260, 0),
            const Offset(260, 128),
            [clear, white.withOpacity(.5), white],
            [0, .55, 1]));
  canvas.drawOval(
      const Rect.fromLTWH(268, 6, 56, 20),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = white);

  final picture = recorder.endRecording();
  final image = picture.toImageSync(328, 128);
  picture.dispose();
  return image;
}

/// A group of particles at a similar distance from the viewer.
class _Layer {
  const _Layer(this.sprites,
      {required this.count,
      required this.size,
      required this.speed,
      required this.alpha});

  final List<_Sprite> sprites;
  final int count;

  /// Sprite height and fall speed, both in screen heights.
  final (double, double) size, speed;
  final (double, double) alpha;
}

const _snowLayers = [
  _Layer([_Sprite.soft],
      count: 220, size: (.004, .008), speed: (.025, .045), alpha: (.35, .65)),
  _Layer([_Sprite.dot],
      count: 100, size: (.007, .012), speed: (.05, .08), alpha: (.55, .85)),
  _Layer([_Sprite.star, _Sprite.fern],
      count: 42, size: (.018, .038), speed: (.07, .12), alpha: (.65, .95)),
  _Layer([_Sprite.soft],
      count: 9, size: (.045, .09), speed: (.14, .2), alpha: (.12, .24)),
];

const _rainLayers = [
  _Layer([_Sprite.streak],
      count: 220, size: (.028, .05), speed: (.65, .85), alpha: (.18, .34)),
  _Layer([_Sprite.streak],
      count: 110, size: (.06, .095), speed: (1.0, 1.3), alpha: (.3, .5)),
  _Layer([_Sprite.streak],
      count: 30, size: (.12, .19), speed: (1.5, 1.9), alpha: (.35, .6)),
  _Layer([_Sprite.ripple],
      count: 46, size: (.006, .016), speed: (1.3, 2.2), alpha: (.25, .55)),
];

class _Particle {
  const _Particle(this.layer, this.sprite, this.x, this.y, this.depth,
      this.phase, this.spin);
  final _Layer layer;
  final _Sprite sprite;
  final double x, y, depth, phase, spin;
}

List<_Particle> _makeParticles(List<_Layer> layers) {
  final random = math.Random(7);
  return [
    for (final layer in layers)
      for (var i = 0; i < layer.count; i++)
        _Particle(
          layer,
          layer.sprites[i % layer.sprites.length],
          random.nextDouble(),
          random.nextDouble(),
          random.nextDouble(),
          random.nextDouble() * math.pi * 2,
          random.nextDouble() * 2 - 1,
        ),
  ];
}

class _PrecipitationPainter extends CustomPainter {
  _PrecipitationPainter(
      {required this.clock, required this.atlas, required this.snow})
      : super(repaint: clock);

  final _PrecipitationClock clock;
  final ui.Image atlas;
  final bool snow;

  static final _snow = _makeParticles(_snowLayers);
  static final _rain = _makeParticles(_rainLayers);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final particles = snow ? _snow : _rain;
    final transforms = Float32List(particles.length * 4);
    final rects = Float32List(particles.length * 4);
    final colors = Int32List(particles.length);
    final t = clock.time, w = size.width, h = size.height;
    // Slow gusts shared by all particles, nearer ones are pushed further.
    final gust = math.sin(t * .17) * .06 + math.sin(t * .41 + 1.3) * .025;

    double lerp((double, double) range, double at) =>
        range.$1 + (range.$2 - range.$1) * at;

    for (var i = 0; i < particles.length; i++) {
      final p = particles[i];
      final layer = p.layer;
      final speed = lerp(layer.speed, p.depth);
      var scale = lerp(layer.size, p.depth) * h / p.sprite.rect.height;
      var alpha = lerp(layer.alpha, p.depth);
      var angle = 0.0;
      final double x, y;

      if (p.sprite == _Sprite.ripple) {
        // The speed of a splash is its number of rings per second.
        final life = t * speed + p.phase;
        final age = life % 1;
        x = (p.x + life.floor() * .381966) % 1;
        y = .66 + p.y * .32;
        scale *= .3 + age;
        alpha *= (1 - age) * (1 - age);
      } else if (snow) {
        y = (p.y + t * speed) % 1.12 - .06;
        final sway = math.sin(t * (.5 + p.depth * .7) + p.phase) *
            (.006 + p.depth * .012);
        x = (p.x + sway + gust * (.3 + speed * 5) + t * .006) % 1.08 - .04;
        angle = p.phase + t * p.spin * .7;
      } else {
        y = (p.y + t * speed) % 1.3 - .2;
        final slant = .17 + gust * .5;
        x = (p.x - y * slant * h / w) % 1.15 - .05;
        angle = math.atan(slant);
      }

      final cos = math.cos(angle) * scale, sin = math.sin(angle) * scale;
      final cx = p.sprite.rect.width / 2, cy = p.sprite.rect.height / 2;
      final j = i * 4;
      transforms[j] = cos;
      transforms[j + 1] = sin;
      transforms[j + 2] = x * w - cos * cx + sin * cy;
      transforms[j + 3] = y * h - sin * cx - cos * cy;
      rects[j] = p.sprite.rect.left;
      rects[j + 1] = p.sprite.rect.top;
      rects[j + 2] = p.sprite.rect.right;
      rects[j + 3] = p.sprite.rect.bottom;
      final tint = snow ? 0xffffff : 0xd6e9ff;
      colors[i] = ((alpha * 255).round() << 24) | tint;
    }

    canvas.drawRawAtlas(atlas, transforms, rects, colors, BlendMode.modulate,
        null, Paint()..filterQuality = FilterQuality.low);
  }

  @override
  bool shouldRepaint(covariant _PrecipitationPainter oldDelegate) =>
      oldDelegate.snow != snow || oldDelegate.atlas != atlas;
}
