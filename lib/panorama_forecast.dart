import 'dart:convert';
import 'dart:io';

enum WeatherProvider {
  openMeteo('Open-Meteo'),
  ecmwf('ECMWF', model: 'ecmwf_ifs025'),
  icon('DWD ICON', model: 'icon_global');

  const WeatherProvider(this.label, {this.model});
  final String label;
  final String? model;

  static WeatherProvider saved(String? name) =>
      values.where((v) => v.name == name).firstOrNull ?? openMeteo;
}

typedef ForecastFetch = Future<Map<String, dynamic>> Function(Uri url);

class Forecast {
  const Forecast(
      {required this.temp,
      required this.feels,
      required this.wind,
      required this.code,
      required this.isDay,
      required this.days,
      required this.source,
      this.precipitation,
      this.gust,
      this.windFrom,
      this.humidity,
      this.pressure,
      this.sunrise,
      this.sunset,
      this.utcOffset,
      this.elevation});
  final num temp, feels, wind;
  final int code;
  final bool isDay;
  final List<
      ({
        DateTime date,
        num high,
        num low,
        int code,
        num? precipitation,
        num? snowfall,
        num? wind
      })> days;
  final String source;

  /// Current rate in mm of water per hour.
  final num? precipitation;
  final num? gust, windFrom, humidity;

  /// Millimetres of mercury.
  final num? pressure;

  /// Today, local time of the city.
  final DateTime? sunrise, sunset;
  final Duration? utcOffset;

  /// Metres above sea level, needed to tell whether the pressure is unusual.
  final num? elevation;

  /// The current day or night: its ends and how much of it has passed, 0 to 1.
  ({bool night, double passed, DateTime from, DateTime to})? sunPath(
      DateTime now) {
    final rise = sunrise, set = sunset, offset = utcOffset;
    if (rise == null || set == null || offset == null) return null;
    // Sunrise and sunset are wall-clock times of the city.
    final city = now.toUtc().add(offset);
    final wall =
        DateTime(city.year, city.month, city.day, city.hour, city.minute);
    const day = Duration(days: 1);
    // The neighbouring days differ by a minute or so, today's times will do.
    final night = wall.isBefore(rise) || wall.isAfter(set);
    final from = !night
        ? rise
        : wall.isBefore(rise)
            ? set.subtract(day)
            : set;
    final to = !night
        ? set
        : wall.isBefore(rise)
            ? rise
            : rise.add(day);
    final passed =
        wall.difference(from).inSeconds / to.difference(from).inSeconds;
    return (night: night, passed: passed.clamp(0.0, 1.0), from: from, to: to);
  }

  /// Models report drizzle or rain in hard frost; below zero it is drawn as
  /// snow. Freezing rain has its own codes and is left as is.
  static int frozen(int code, num temperature) {
    final liquid = (code >= 51 && code <= 55) ||
        (code >= 61 && code <= 65) ||
        (code >= 80 && code <= 82);
    return liquid && temperature < 0 ? 71 : code;
  }

  factory Forecast.openMeteo(Map<String, dynamic> json,
      {String source = 'Open-Meteo'}) {
    final f = json['current'], d = json['daily'];
    num? day(String key, int i) => (d[key] as List?)?[i] as num?;
    DateTime? time(String key) {
      final value = (d[key] as List?)?.first as String?;
      return value == null ? null : DateTime.parse(value);
    }

    final water = f['precipitation'] as num?;
    final hPa = f['surface_pressure'] as num?;
    return Forecast(
        temp: f['temperature_2m'],
        feels: f['apparent_temperature'],
        wind: f['wind_speed_10m'],
        isDay: f['is_day'] == 1,
        code: frozen(f['weather_code'], f['temperature_2m']),
        source: source,
        // The current amount covers the last `interval` seconds.
        precipitation: water == null
            ? null
            : water * 3600 / (f['interval'] as num? ?? 3600),
        gust: f['wind_gusts_10m'],
        windFrom: f['wind_direction_10m'],
        humidity: f['relative_humidity_2m'],
        pressure: hPa == null ? null : hPa * .750062,
        sunrise: time('sunrise'),
        sunset: time('sunset'),
        elevation: json['elevation'],
        utcOffset: json['utc_offset_seconds'] == null
            ? null
            : Duration(seconds: (json['utc_offset_seconds'] as num).toInt()),
        days: [
          for (int i = 1; i <= 4; i++)
            (
              date: DateTime.parse(d['time'][i]),
              high: d['temperature_2m_max'][i] as num,
              low: d['temperature_2m_min'][i] as num,
              code: frozen(
                  d['weather_code'][i] as int, d['temperature_2m_max'][i]),
              precipitation: day('precipitation_sum', i),
              snowfall: day('snowfall_sum', i),
              wind: day('wind_speed_10m_max', i)
            )
        ]);
  }

  static Future<Map<String, dynamic>> _get(Uri url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(url);
      request.followRedirects = false;
      final response =
          await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200)
        throw const HttpException('Forecast unavailable');
      return jsonDecode(await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8))) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  static Future<Forecast> load(List<String> city,
      {WeatherProvider provider = WeatherProvider.openMeteo,
      ForecastFetch fetch = _get}) async {
    Future<Forecast> openMeteo(String source, [String? model]) async =>
        Forecast.openMeteo(
            await fetch(Uri.https('api.open-meteo.com', '/v1/forecast', {
              'latitude': city[1],
              'longitude': city[2],
              'current': 'temperature_2m,apparent_temperature,weather_code,'
                  'is_day,precipitation,relative_humidity_2m,surface_pressure,'
                  'wind_speed_10m,wind_direction_10m,wind_gusts_10m',
              'wind_speed_unit': 'ms',
              'daily': 'weather_code,temperature_2m_max,temperature_2m_min,'
                  'sunrise,sunset,precipitation_sum,snowfall_sum,'
                  'wind_speed_10m_max',
              'timezone': 'auto',
              'forecast_days': '5',
              if (model != null) 'models': model
            })),
            source: source);

    if (provider.model != null) {
      try {
        return await openMeteo(
            '${provider.label} · Open-Meteo', provider.model);
      } catch (_) {
        return openMeteo('Open-Meteo · резерв');
      }
    }
    return openMeteo('Open-Meteo');
  }
}
