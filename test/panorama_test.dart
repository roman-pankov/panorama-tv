import 'package:flauncher/models/app.dart';
import 'package:flauncher/panorama_forecast.dart';
import 'package:flauncher/panorama_levels.dart';
import 'package:flauncher/panorama_recent.dart';
import 'package:flauncher/panorama_weather.dart';
import 'package:flauncher/panorama_precipitation.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/models/watch_next_program.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/providers/watch_next_service.dart';
import 'package:flauncher/panorama_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mocks.mocks.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  Map<String, dynamic> openMeteo() => <String, dynamic>{
        'current': {
          'interval': 900,
          'temperature_2m': -3,
          'apparent_temperature': -7,
          'wind_speed_10m': 2,
          'wind_direction_10m': 315,
          'wind_gusts_10m': 6,
          'relative_humidity_2m': 85,
          'surface_pressure': 1000,
          'precipitation': .1,
          'is_day': 1,
          'weather_code': 71
        },
        'daily': {
          'time': [for (var i = 1; i <= 5; i++) '2026-07-0$i'],
          'sunrise': ['2026-07-01T04:05'],
          'sunset': ['2026-07-01T20:45'],
          'temperature_2m_max': [1, 2, 3, 4, 5],
          'temperature_2m_min': [-1, -2, -3, -4, -5],
          'precipitation_sum': [0, 0, 1.5, 0, 3],
          'snowfall_sum': [0, 0, 0, 0, 0],
          'wind_speed_10m_max': [3, 4, 5, 6, 7],
          'weather_code': [0, 1, 2, 3, 61]
        }
      };

  testWidgets('Forecast details and both precipitation layers', (t) async {
    final weather = Forecast.openMeteo(openMeteo());
    for (final scene in ['snow', 'rain']) {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: PanoramaWeather(
                  city: const ['Санкт-Петербург', '59.94', '30.31'],
                  showWeather: true,
                  shade: .55,
                  scene: scene,
                  preview: weather,
                  child: const SizedBox()))));
      await t.pump(const Duration(milliseconds: 200));
      for (final text in [
        'Санкт-Петербург  ·  Сегодня, среда 1 июля',
        'Слабый снег',
        'По ощущению  -7°',
        'Восход',
        '04:05',
        'Закат',
        '20:45',
        'с-западный',
        '750',
        '85',
        '0,4',
        '2 июля',
        '1,5 мм',
        '7,0 м/с'
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(
          t
              .widget<PanoramaPrecipitation>(find.byType(PanoramaPrecipitation))
              .snow,
          scene == 'snow');
    }
    await t.pumpWidget(const SizedBox());
  });
  test('Wind, pressure and humidity are put into words', () {
    expect(Level.wind(2.6).text, 'слабый');
    expect(Level.wind(11).text, 'сильный');
    expect(Level.pressure(767, 17).text, 'высокое');
    expect(Level.pressure(757, 17).text, 'в норме');
    // 745 mm is usual 170 m above the sea.
    expect(Level.pressure(745, 170).text, 'в норме');
    expect(Level.pressure(745, 0).text, 'низкое');
    expect(Level.humidity(96).text, 'очень влажно');
    expect(Level.precipitation(.4, snow: true).text, 'слабые');
  });
  testWidgets('Hidden weather details leave the panel', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(960, 540);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    Future<void> show(Set<WeatherDetail> hidden) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: PanoramaWeather(
                  city: const ['Санкт-Петербург', '59.94', '30.31'],
                  showWeather: true,
                  shade: .55,
                  hidden: hidden,
                  preview: Forecast.openMeteo(openMeteo()),
                  child: const SizedBox()))));
      await t.pump();
    }

    await show({});
    for (final text in ['Восход', 'Ветер', 'слабый', 'низкое', '2 июля']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await show(WeatherDetail.values.toSet());
    for (final text in [
      'Восход',
      'Ветер',
      'Давление',
      '2 июля',
      'Open-Meteo'
    ]) {
      expect(find.text(text), findsNothing, reason: text);
    }
    expect(find.text('-3°'), findsOneWidget);
    await show({WeatherDetail.days});
    expect(find.text('Open-Meteo'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  test('Sun moves along the arc by day and the moon by night', () {
    final f = Forecast.openMeteo(openMeteo()..['utc_offset_seconds'] = 14400);
    ({bool night, double passed, DateTime from, DateTime to}) at(
            int hour, int minute) =>
        f.sunPath(DateTime.utc(2026, 7, 1, hour - 4, minute))!;
    expect([at(4, 5).night, at(4, 5).passed], [false, 0]);
    expect(at(12, 25).passed, closeTo(.5, .001));
    expect([at(20, 45).night, at(20, 45).passed], [false, 1]);
    // Night runs from 20:45 to 04:05, its middle is 00:25.
    expect([at(0, 25).night, at(0, 25).to], [true, DateTime(2026, 7, 1, 4, 5)]);
    expect(at(0, 25).passed, closeTo(.5, .001));
    expect(at(21, 0).from, DateTime(2026, 7, 1, 20, 45));
    expect(at(21, 0).passed, closeTo(15 / 440, .001));
  });
  test('Selected model is requested and falls back to Open-Meteo', () async {
    final models = <String?>[];
    Future<Map<String, dynamic>> fetch(Uri url) async {
      final model = url.queryParameters['models'];
      models.add(model);
      if (model == 'icon_global') throw Exception('down');
      return openMeteo();
    }

    Future<String> source(WeatherProvider provider) async =>
        (await Forecast.load(const ['Санкт-Петербург', '59.94', '30.31'],
                provider: provider, fetch: fetch))
            .source;
    expect(await source(WeatherProvider.ecmwf), 'ECMWF · Open-Meteo');
    expect(await source(WeatherProvider.icon), 'Open-Meteo · резерв');
    expect(models, ['ecmwf_ifs025', 'icon_global', null]);
    expect(WeatherProvider.saved('yandex'), WeatherProvider.openMeteo);
    expect(WeatherProvider.saved('gismeteo'), WeatherProvider.openMeteo);
  });
  testWidgets('Own shell switch asks for the Android service', (t) async {
    var serviceOn = false;
    var opened = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('me.efesser.flauncher/method'), (call) async {
      if (call.method == 'checkAccessibilityPermission') return serviceOn;
      if (call.method == 'requestAccessibilityPermission') {
        opened++;
        return true;
      }
      return null;
    });
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1920, 1080);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'weatherKey': 'old'});
    final prefs = await SharedPreferences.getInstance();
    final apps = MockAppsService(), watch = MockWatchNextService();
    when(apps.initialized).thenReturn(true);
    when(apps.applications).thenReturn([]);
    for (final key in initialApps) {
      when(apps.getApp(key)).thenReturn(null);
    }
    when(watch.programs).thenReturn([]);
    when(watch.hasPermission).thenReturn(true);
    when(watch.initialized).thenReturn(true);
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<SettingsService>.value(
          value: SettingsService(prefs)),
      ChangeNotifierProvider<AppsService>.value(value: apps),
      ChangeNotifierProvider<WatchNextService>.value(value: watch)
    ], child: MaterialApp(home: PanoramaHome(prefs))));
    await t.pumpAndSettle();
    Future<void> press(String text) async {
      await t.tap(find.text(text));
      await t.pumpAndSettle();
    }

    expect(prefs.containsKey('weatherKey'), false);
    await press('Настройки');
    await press('Основная оболочка');
    expect(find.textContaining('Выключено'), findsOneWidget);
    await press('Panorama TV вместо штатной');
    expect(prefs.getBool('homeButton'), true);
    expect(opened, 1);
    expect(find.textContaining('Ещё не работает'), findsOneWidget);
    await press('Panorama TV вместо штатной');
    expect(prefs.getBool('homeButton'), false);
    expect(opened, 1);

    // Home closes whatever is open and returns to the panorama.
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        'panorama/home',
        const StandardMethodCodec().encodeMethodCall(const MethodCall('home')),
        (_) {});
    await t.pumpAndSettle();
    expect(find.text('Основная оболочка'), findsNothing);
    expect(find.text('Избранное'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  test('Last watched video goes first, not the most watched one', () async {
    SharedPreferences.setMockInitialValues({});
    final recent = RecentOrder(await SharedPreferences.getInstance());
    WatchNextProgram video(String title, int position, int engaged) =>
        WatchNextProgram.fromMap({
          'title': title,
          'packageName': 'app',
          'duration': 100,
          'playbackPosition': position,
          'lastEngagementTime': engaged
        });
    List<String> order(List<WatchNextProgram> list, int now) => [
          for (final v in recent.sort(list,
              now: DateTime.fromMillisecondsSinceEpoch(now)))
            v.title
        ];
    const t = 1800000000000;
    final a = video('a', 90, t + 2), b = video('b', 10, t + 1);
    expect(order([b, a], t + 10), ['a', 'b']);
    // The app moved the position but kept the old time.
    expect(order([a, video('b', 20, t + 1)], t + 20), ['b', 'a']);
    recent.watched(a, now: DateTime.fromMillisecondsSinceEpoch(t + 30));
    expect(order([a, video('b', 20, t + 1)], t + 40), ['a', 'b']);
    expect(order([a, video('b', 20, t + 1), video('c', 0, 0)], t + 50),
        ['c', 'a', 'b']);
  });
  test('Liquid precipitation in frost is shown as snow', () {
    final json = openMeteo();
    json['current']['weather_code'] = 61;
    json['daily']['weather_code'] = [3, 51, 80, 66, 61];
    json['daily']['temperature_2m_max'] = [1, -7, -1, -2, 0];
    final f = Forecast.openMeteo(json);
    expect(f.code, 71);
    expect([for (final d in f.days) d.code], [71, 71, 66, 61]);
  });
  testWidgets('Background photo changes every five minutes', (t) async {
    final start = DateTime.fromMillisecondsSinceEpoch(300000 * 600);
    String at(int minutes) =>
        panoramaPhoto('snow', start.add(Duration(minutes: minutes)));
    expect(at(0), at(4));
    expect(at(5), isNot(at(0)));
    expect(at(30), at(0));
    for (final kind in ['sun', 'cloudy', 'rain', 'snow']) {
      for (var i = 0; i < panoramaPhotoCount; i++) {
        await t
            .runAsync(() => rootBundle.load('assets/panorama_${kind}_$i.jpg'));
      }
    }
  });
  for (final width in [960.0, 1280.0, 1920.0]) {
    testWidgets('Panorama $width: focus, reordering and history', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, width * 9 / 16);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'height': .19});
      final prefs = await SharedPreferences.getInstance();
      final apps = MockAppsService(), watch = MockWatchNextService();
      when(apps.initialized).thenReturn(true);
      for (final key in initialApps) {
        when(apps.getApp(key)).thenReturn(
            App(packageName: key, name: key, version: '1', hidden: false));
        when(apps.getAppBanner(key)).thenAnswer((_) async => Uint8List(0));
        when(apps.getAppIcon(key)).thenAnswer((_) async => Uint8List(0));
      }
      when(apps.applications)
          .thenReturn(initialApps.map((k) => apps.getApp(k)!).toList());
      final settings = SettingsService(prefs);
      when(watch.programs).thenReturn([
        WatchNextProgram.fromMap({
          'title': 'Фильм',
          'packageName': initialApps.first,
          'duration': 100,
          'playbackPosition': 12
        })
      ]);
      await t.pumpWidget(MultiProvider(providers: [
        ChangeNotifierProvider<SettingsService>.value(value: settings),
        ChangeNotifierProvider<AppsService>.value(value: apps),
        ChangeNotifierProvider<WatchNextService>.value(value: watch)
      ], child: MaterialApp(home: PanoramaHome(prefs))));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('panorama-offline')), findsOneWidget);
      expect(find.text('Избранное'), findsOneWidget);
      expect(find.text('Фильм'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, initialApps.first);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      expect(
          prefs.getStringList('favorites'), isNot(contains(initialApps.first)));
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      expect(prefs.getStringList('favorites')?.last, initialApps.first);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus?.debugLabel, initialApps[1]);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump(const Duration(milliseconds: 220));
      await t.sendKeyDownEvent(LogicalKeyboardKey.select);
      await t.pump(const Duration(milliseconds: 800));
      await t.sendKeyUpEvent(LogicalKeyboardKey.select);
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byIcon(Icons.chevron_left), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.textContaining('Сохранить'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump(const Duration(milliseconds: 220));
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(prefs.getStringList('favorites')?.first, initialApps[2]);
      await t.sendKeyDownEvent(LogicalKeyboardKey.select);
      await t.pump(const Duration(milliseconds: 800));
      await t.sendKeyUpEvent(LogicalKeyboardKey.select);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump(const Duration(milliseconds: 220));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(prefs.getStringList('favorites')?.first, initialApps[2]);
      expect(find.textContaining('Сохранить'), findsNothing);
      await t.tap(find.text('Все приложения'));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('grid:${initialApps.first}')), findsOneWidget);
      expect(find.text('Избранное'), findsNothing);
      await t.sendKeyDownEvent(LogicalKeyboardKey.select);
      await t.pump(const Duration(milliseconds: 800));
      await t.sendKeyUpEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      expect(find.text('Сделать главным'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text('Настройки'));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      expect(SettingsService(prefs).hiddenWatchNextPackages,
          contains(initialApps.first));
      expect(find.text('Фильм'), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.select);
      await t.pumpAndSettle();
      expect(find.text('Фильм'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }
      Future<void> press(Finder target) async {
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await press(find.text('Настройки'));
      await press(find.text('Погода и фон'));
      await press(find.text('Что показывать в погоде'));
      await press(find.text('Давление'));
      expect(prefs.getStringList('weatherHidden'), ['pressure']);
      await press(find.text('Давление'));
      expect(prefs.getStringList('weatherHidden'), isEmpty);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.textContaining('${DateTime.now().year}'), findsOneWidget);
      await t.ensureVisible(find.text('Затемнение часов и погоды'));
      await press(find.text('Затемнение часов и погоды'));
      await press(find.text('65%'));
      expect(prefs.getInt('plate'), 65);
      await press(find.text('Источник прогноза'));
      await press(find.text('ECMWF'));
      expect(prefs.getString('weatherProvider'), 'ecmwf');
      await t.pumpWidget(const SizedBox());
    });
  }
}
