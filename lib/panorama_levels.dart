import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Parts of the forecast that can be switched off in the settings.
enum WeatherDetail {
  sun('Восход и закат'),
  feels('По ощущению'),
  wind('Ветер'),
  pressure('Давление'),
  humidity('Влажность'),
  precipitation('Осадки'),
  days('Прогноз на 4 дня'),
  source('Источник прогноза');

  const WeatherDetail(this.label);
  final String label;
}

/// A value put into words, coloured from calm to extreme.
class Level {
  const Level(this.text, this.color);
  final String text;
  final Color color;

  static const _calm = Color(0xff8ee6a0),
      _moderate = Color(0xffffe27a),
      _strong = Color(0xffffb057),
      _extreme = Color(0xffff7b72),
      _low = Color(0xff8fd0ff);

  /// Metres per second, after the Beaufort scale.
  static Level wind(num speed) => speed < .3
      ? const Level('штиль', _calm)
      : speed < 3.4
          ? const Level('слабый', _calm)
          : speed < 8
              ? const Level('умеренный', _moderate)
              : speed < 14
                  ? const Level('сильный', _strong)
                  : const Level('очень сильный', _extreme);

  /// Millimetres of mercury against what is usual at this height.
  static Level pressure(num mm, num? elevation) {
    final difference = mm - 760 * math.exp(-(elevation ?? 0) / 8400);
    if (difference <= -18) return const Level('очень низкое', _extreme);
    if (difference <= -7) return const Level('низкое', _low);
    if (difference < 7) return const Level('в норме', _calm);
    if (difference < 18) return const Level('высокое', _strong);
    return const Level('очень высокое', _extreme);
  }

  static Level humidity(num percent) => percent < 30
      ? const Level('сухо', _strong)
      : percent <= 65
          ? const Level('комфортно', _calm)
          : percent <= 85
              ? const Level('влажно', _moderate)
              : const Level('очень влажно', _low);

  /// Millimetres of water per hour.
  static Level precipitation(num rate, {required bool snow}) => rate < .05
      ? const Level('нет', _calm)
      : rate < (snow ? .5 : 2.5)
          ? const Level('слабые', _low)
          : rate < (snow ? 2 : 7.6)
              ? const Level('умеренные', _moderate)
              : const Level('сильные', _extreme);
}
