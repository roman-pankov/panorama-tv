import 'dart:async';
import 'panorama_forecast.dart';
import 'panorama_levels.dart';
import 'panorama_precipitation.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const panoramaPhotoCount = 6;

/// Each kind of weather cycles through its photos, a new one every 5 minutes.
String panoramaPhoto(String kind, DateTime time) =>
    'assets/panorama_${kind}_${time.millisecondsSinceEpoch ~/ 300000 % panoramaPhotoCount}.jpg';

/// A non-interactive weather layer for the PanoramaTV home screen.
class PanoramaWeather extends StatefulWidget {
  const PanoramaWeather({
    super.key,
    required this.child,
    required this.city,
    required this.showWeather,
    required this.shade,
    this.animateWeather = true,
    this.scene = 'auto',
    this.provider = WeatherProvider.openMeteo,
    this.preview,
    this.plate = .5,
    this.hidden = const {},
  });

  final Widget child;
  final List<String> city;
  final bool showWeather, animateWeather;
  final String scene;
  final WeatherProvider provider;
  final Forecast? preview;
  final double shade;

  /// Darkness of the plates behind the clock and the forecast, 0 to 1.
  final double plate;
  final Set<WeatherDetail> hidden;

  @override
  State<PanoramaWeather> createState() => _PanoramaWeatherState();
}

enum _WeatherKind { sun, cloudy, rain, snow }

class _PanoramaWeatherState extends State<PanoramaWeather> {
  Forecast? _weather;
  Timer? _clockTimer;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _weather = widget.preview;
    if (_weather == null) _refresh();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    bool success = false;
    try {
      final result =
          await Forecast.load(widget.city, provider: widget.provider);
      if (!mounted) return;
      setState(() => _weather = result);
      success = true;
    } catch (_) {
      if (mounted) setState(() => _weather = null);
    } finally {
      if (mounted)
        _refreshTimer = Timer(Duration(minutes: success ? 30 : 2), _refresh);
    }
  }

  _WeatherKind _kind(int code) {
    if (code <= 1) return _WeatherKind.sun;
    if (code <= 3 || code == 45 || code == 48) return _WeatherKind.cloudy;
    if ((code >= 71 && code <= 77) || code == 85 || code == 86)
      return _WeatherKind.snow;
    return _WeatherKind.rain;
  }

  @override
  Widget build(BuildContext context) {
    final data = _weather;
    final kind =
        _WeatherKind.values.where((k) => k.name == widget.scene).firstOrNull ??
            _kind(data?.code ?? 3);
    final today = DateTime.now();
    final photo = panoramaPhoto(kind.name, today);
    final date = DateFormat('d MMMM y', 'ru').format(today);
    final shade = widget.shade.clamp(0.0, 1.0).toDouble();
    return Stack(
      fit: StackFit.expand,
      children: [
        // The next photo fades in over the previous one, which stays opaque.
        AnimatedSwitcher(
          key: const ValueKey('panorama-offline'),
          duration: const Duration(seconds: 3),
          switchOutCurve: const Threshold(0),
          layoutBuilder: (current, previous) => Stack(
              fit: StackFit.expand,
              children: [...previous, if (current != null) current]),
          child: Image.asset(photo,
              key: ValueKey(photo), fit: BoxFit.cover, cacheWidth: 1500),
        ),
        DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
              const Color(0xff061327).withOpacity(.47 + shade * .5),
              const Color(0xff061327).withOpacity(.23 + shade * .38),
              Colors.black.withOpacity(shade * .15),
              const Color(0xff06101c).withOpacity(.45 + shade * .75),
              const Color(0xfa030b16)
            ],
                    stops: const [
              0,
              .14,
              .29,
              .66,
              1
            ]))),
        if (widget.animateWeather &&
            (kind == _WeatherKind.rain || kind == _WeatherKind.snow))
          PanoramaPrecipitation(snow: kind == _WeatherKind.snow),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.sizeOf(context).height * .37,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  MediaQuery.sizeOf(context).width * .052,
                  MediaQuery.sizeOf(context).height * .035,
                  MediaQuery.sizeOf(context).width * .052,
                  0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(
                      width: MediaQuery.sizeOf(context).width * .21,
                      child: FittedBox(
                          alignment: Alignment.topLeft,
                          child: _Plate(
                              opacity: widget.plate,
                              child: _Clock(date: date)))),
                  if (widget.showWeather && data == null)
                    Flexible(
                        child: _Plate(
                            opacity: widget.plate,
                            child: Text('${widget.city.first} · Нет данных',
                                maxLines: 1, overflow: TextOverflow.ellipsis))),
                  if (widget.showWeather && data != null)
                    SizedBox(
                        width: MediaQuery.sizeOf(context).width * .68,
                        child: FittedBox(
                            alignment: Alignment.topRight,
                            child: _Plate(
                                opacity: widget.plate,
                                child: _WeatherPanel(
                                    hidden: widget.hidden,
                                    city: widget.city.first,
                                    forecast: data,
                                    kindForCode: _kind)))),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }
}

/// Keeps white text readable over snow and bright sky.
class _Plate extends StatelessWidget {
  const _Plate({required this.opacity, required this.child});
  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
      key: const ValueKey('panorama-plate'),
      decoration: BoxDecoration(
          color: Colors.black.withOpacity(opacity),
          borderRadius: BorderRadius.circular(18)),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: child));
}

class _Clock extends StatelessWidget {
  const _Clock({required this.date});
  final String date;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(DateFormat('HH:mm').format(now),
            style: const TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w300,
                letterSpacing: -4,
                color: Colors.white)),
        Text(date[0].toUpperCase() + date.substring(1),
            style: const TextStyle(fontSize: 18, color: Colors.white70)),
      ],
    );
  }
}

class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel(
      {required this.city,
      required this.forecast,
      required this.kindForCode,
      required this.hidden});
  final Set<WeatherDetail> hidden;
  bool shows(WeatherDetail detail) => !hidden.contains(detail);
  final String city;
  final Forecast forecast;
  final _WeatherKind Function(int) kindForCode;
  String temp(num n) => '${n.round() > 0 ? '+' : ''}${n.round()}°';
  String name(int n) => switch (n) {
        0 => 'Ясно',
        1 => 'Малооблачно',
        2 => 'Облачно с прояснениями',
        3 => 'Облачно',
        45 || 48 => 'Туман',
        95 || 96 || 99 => 'Гроза',
        51 || 53 || 55 => 'Морось',
        _ => kindForCode(n) == _WeatherKind.snow ? 'Снег' : 'Дождь'
      };
  static String number(num n) =>
      n.toStringAsFixed(n >= 10 ? 0 : 1).replaceFirst('.', ',');

  /// "Слабый снег" while something is falling.
  String sky(Forecast f) {
    final rate = f.precipitation;
    final kind = kindForCode(f.code);
    final snow = kind == _WeatherKind.snow;
    if (rate == null || rate < .05 || (!snow && kind != _WeatherKind.rain)) {
      return name(f.code);
    }
    final strength = rate < (snow ? .5 : 2.5)
        ? 'Слабый'
        : rate < (snow ? 2 : 7.6)
            ? 'Умеренный'
            : 'Сильный';
    return '$strength ${snow ? 'снег' : 'дождь'}';
  }

  static String side(num? degrees) {
    const sides = [
      'северный',
      'с-восточный',
      'восточный',
      'ю-восточный',
      'южный',
      'ю-западный',
      'западный',
      'с-западный'
    ];
    return degrees == null ? '' : sides[(degrees / 45).round() % 8];
  }

  /// Snow is measured by the height of the new cover, the rest in water.
  String amount(int code, num? precipitation, num? snowfall) {
    if (kindForCode(code) == _WeatherKind.snow && (snowfall ?? 0) > 0) {
      return '${number(snowfall!)} см';
    }
    if (precipitation == null) return '—';
    return precipitation < .05 ? 'без осадков' : '${number(precipitation)} мм';
  }

  static const _muted = TextStyle(fontSize: 12, color: Colors.white70);

  Widget sunTime(String label, DateTime? time) => SizedBox(
      width: 56,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(time == null ? '—' : DateFormat('HH:mm').format(time),
            style: const TextStyle(fontSize: 16)),
        Text(label, style: _muted)
      ]));

  /// A label over a large value with its unit, and what the value means.
  Widget metric(String label, String value, String unit, Level level,
          [String note = '']) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: _muted),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(value, style: const TextStyle(fontSize: 23, height: 1.1)),
          const SizedBox(width: 3),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(unit, style: const TextStyle(fontSize: 10, height: 1.15)),
            if (note.isNotEmpty)
              Text(note, style: const TextStyle(fontSize: 10, height: 1.15))
          ])
        ]),
        Text(level.text,
            style: TextStyle(
                fontSize: 12,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: level.color))
      ]);

  Widget current(Forecast f) => Row(mainAxisSize: MainAxisSize.min, children: [
        _WeatherIcon(kind: kindForCode(f.code), size: 46, isDay: f.isDay),
        const SizedBox(width: 6),
        Text(temp(f.temp),
            style: const TextStyle(
                fontSize: 56, height: 1.05, fontWeight: FontWeight.w300))
      ]);

  Widget sunArc(Forecast f) {
    final path = f.sunPath(DateTime.now());
    final night = path?.night ?? false;
    return SizedBox(
        height: 90,
        child: Stack(children: [
          Positioned.fill(
              child: CustomPaint(
                  key: const ValueKey('panorama-sun-arc'),
                  painter: _SunArcPainter(path?.passed, night))),
          Positioned(
              left: 0,
              bottom: 0,
              child: night
                  ? sunTime('Закат', path!.from)
                  : sunTime('Восход', f.sunrise)),
          Positioned(
              right: 0,
              bottom: 0,
              child: night
                  ? sunTime('Восход', path!.to)
                  : sunTime('Закат', f.sunset)),
          Positioned(
              left: 60,
              right: 60,
              bottom: 0,
              height: 60,
              child: FittedBox(fit: BoxFit.scaleDown, child: current(f)))
        ]));
  }

  Widget metrics(List<Widget> children) => Container(
      margin: const EdgeInsets.only(top: 5),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
          color: Colors.white.withOpacity(.1),
          borderRadius: BorderRadius.circular(9)),
      child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 320),
              child: IntrinsicWidth(
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                    for (final child in children)
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: child)
                  ])))));

  Widget today(Forecast f) {
    final date = f.days.first.date.subtract(const Duration(days: 1));
    final values = [
      if (shows(WeatherDetail.wind))
        metric('Ветер', number(f.wind), 'м/с', Level.wind(f.wind),
            side(f.windFrom)),
      if (shows(WeatherDetail.pressure) && f.pressure != null)
        metric('Давление', '${f.pressure!.round()}', 'мм',
            Level.pressure(f.pressure!, f.elevation), 'рт. ст.'),
      if (shows(WeatherDetail.humidity) && f.humidity != null)
        metric('Влажность', '${f.humidity!.round()}', '%',
            Level.humidity(f.humidity!)),
      if (shows(WeatherDetail.precipitation) && f.precipitation != null)
        metric(
            'Осадки',
            number(f.precipitation!),
            'мм/ч',
            Level.precipitation(f.precipitation!,
                snow: kindForCode(f.code) == _WeatherKind.snow)),
    ];
    return SizedBox(
        width: 340,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
              '$city  ·  Сегодня, ${DateFormat('EEEE d MMMM', 'ru').format(date)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
          if (shows(WeatherDetail.sun)) sunArc(f) else current(f),
          const SizedBox(height: 3),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (shows(WeatherDetail.feels)) ...[
                  Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(
                          color: Colors.white12,
                          borderRadius: BorderRadius.circular(5)),
                      child: Text('По ощущению  ${temp(f.feels)}',
                          style: const TextStyle(fontSize: 12))),
                  const SizedBox(width: 10)
                ],
                Text(sky(f), style: const TextStyle(fontSize: 14))
              ])),
          if (values.isNotEmpty) metrics(values),
          if (shows(WeatherDetail.source) && !shows(WeatherDetail.days))
            sourceLabel(f)
        ]));
  }

  Widget sourceLabel(Forecast f) => Text(f.source,
      style: const TextStyle(fontSize: 10, color: Colors.white70));

  Widget day(
          ({
            DateTime date,
            num high,
            num low,
            int code,
            num? precipitation,
            num? snowfall,
            num? wind
          }) d) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text(DateFormat('EEE', 'ru').format(d.date).toUpperCase(),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        Text(DateFormat('d MMMM', 'ru').format(d.date), style: _muted),
        const SizedBox(height: 4),
        _WeatherIcon(kind: kindForCode(d.code), size: 40),
        const SizedBox(height: 4),
        Text(temp(d.high),
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 21)),
        Text(temp(d.low), style: _muted),
        const SizedBox(height: 4),
        if (shows(WeatherDetail.precipitation))
          Text(amount(d.code, d.precipitation, d.snowfall), style: _muted),
        if (shows(WeatherDetail.wind))
          Text(d.wind == null ? '—' : '${number(d.wind!)} м/с',
              style: d.wind == null
                  ? _muted
                  : _muted.copyWith(color: Level.wind(d.wind!).color))
      ]);

  @override
  Widget build(BuildContext context) {
    final f = forecast;
    return DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 14, shadows: [
          Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 1))
        ]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          today(f),
          if (shows(WeatherDetail.days)) ...[
            const SizedBox(width: 6),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final d in f.days)
                  Padding(
                      padding: const EdgeInsets.only(left: 12), child: day(d))
              ]),
              if (shows(WeatherDetail.source)) ...[
                const SizedBox(height: 4),
                sourceLabel(f)
              ]
            ])
          ]
        ]));
  }
}

/// The sun by day or the moon by night on its way across the sky.
class _SunArcPainter extends CustomPainter {
  _SunArcPainter(this.passed, this.night);
  final double? passed;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(28, size.height - 40),
        end = Offset(size.width - 28, size.height - 40),
        control = Offset(size.width / 2, size.height - 40 - 68);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white.withOpacity(.55);
    canvas.drawPath(path, line);
    final t = passed;
    if (t == null) return;
    final color = night ? const Color(0xffbcd8ff) : const Color(0xffffd23f);
    final metric = path.computeMetrics().first;
    // The travelled part is brighter.
    canvas.drawPath(
        metric.extractPath(0, metric.length * t),
        line
          ..strokeWidth = 2.4
          ..color = color);
    final at = start * ((1 - t) * (1 - t)) +
        control * (2 * t * (1 - t)) +
        end * (t * t);
    final paint = Paint()..color = color;
    if (night) {
      canvas.drawPath(
          Path.combine(
              PathOperation.difference,
              Path()..addOval(Rect.fromCircle(center: at, radius: 9)),
              Path()
                ..addOval(Rect.fromCircle(
                    center: at + const Offset(5, -3), radius: 8))),
          paint);
      return;
    }
    canvas.drawCircle(at, 7, paint);
    paint
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final ray = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(at + ray * 10, at + ray * 14, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SunArcPainter oldDelegate) =>
      oldDelegate.passed != passed || oldDelegate.night != night;
}

class _WeatherIcon extends StatelessWidget {
  const _WeatherIcon(
      {required this.kind, required this.size, this.isDay = true});
  final _WeatherKind kind;
  final double size;
  final bool isDay;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _WeatherPainter(kind, isDay));
}

class _WeatherPainter extends CustomPainter {
  _WeatherPainter(this.kind, this.isDay);
  final _WeatherKind kind;
  final bool isDay;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 64;
    final p = Paint()..style = PaintingStyle.fill;
    final center = Offset(32 * s, 29 * s);
    if (kind == _WeatherKind.sun) {
      p.color = isDay ? const Color(0xffffb629) : const Color(0xffffef9a);
      canvas.drawCircle(center, 14 * s, p);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4 * s
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * 3.141592653589793 / 4;
        canvas.drawLine(
            center + Offset(math.cos(a) * 21 * s, math.sin(a) * 21 * s),
            center + Offset(math.cos(a) * 28 * s, math.sin(a) * 28 * s),
            p);
      }
      return;
    }
    if (kind == _WeatherKind.cloudy) {
      p.color = const Color(0xffffc632);
      canvas.drawCircle(Offset(43 * s, 19 * s), 14 * s, p);
    }
    canvas.save();
    if (kind == _WeatherKind.snow) canvas.translate(0, -8 * s);
    p.color = const Color(0xffc7e5ff);
    canvas.drawOval(Rect.fromLTWH(10 * s, 22 * s, 43 * s, 24 * s), p);
    p.color = Colors.white;
    canvas.drawCircle(Offset(28 * s, 24 * s), 13 * s, p);
    canvas.drawOval(Rect.fromLTWH(17 * s, 29 * s, 42 * s, 16 * s), p);
    canvas.restore();
    if (kind == _WeatherKind.cloudy) return;
    if (kind == _WeatherKind.snow) {
      for (final c in const [Offset(16, 48), Offset(32, 55), Offset(48, 48)]) {
        _flake(canvas, c * s, 8 * s);
      }
      return;
    }
    p
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4 * s;
    p.color = const Color(0xff58eaff);
    for (final x in [20.0, 33.0, 46.0]) {
      canvas.drawLine(Offset(x * s, 50 * s), Offset((x - 4) * s, 60 * s), p);
    }
  }

  /// A six-armed flake with a pair of branches on every arm.
  void _flake(Canvas canvas, Offset center, double radius) {
    final pen = Paint()
      ..color = const Color(0xffe8fbff)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = radius * .2;
    Offset polar(double length, double angle) =>
        Offset(math.cos(angle), math.sin(angle)) * length;
    for (var arm = 0; arm < 6; arm++) {
      final angle = arm * math.pi / 3 - math.pi / 2;
      final fork = center + polar(radius * .55, angle);
      canvas.drawLine(center, center + polar(radius, angle), pen);
      for (final side in [-1, 1]) {
        canvas.drawLine(
            fork, fork + polar(radius * .38, angle + side * math.pi / 4), pen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WeatherPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.isDay != isDay;
}
