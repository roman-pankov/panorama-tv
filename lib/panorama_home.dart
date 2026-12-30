import 'panorama_city.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/app.dart';
import 'models/watch_next_program.dart';
import 'providers/apps_service.dart';
import 'providers/watch_next_service.dart';
import 'providers/tv_inputs_service.dart';
import 'panorama_forecast.dart';
import 'panorama_weather.dart';
import 'panorama_levels.dart';
import 'panorama_recent.dart';

import 'providers/settings_service.dart';
import 'flauncher_channel.dart';
part 'panorama_settings.dart';
part 'panorama_library.dart';
part 'panorama_sortable.dart';

const initialApps = [
  'ru.kinopoisk.tv',
  'com.google.android.youtube.tv',
  'ru.more.play',
  'com.netflix.ninja',
  'com.amazon.amazonvideo.livingroom'
];

class PanoramaHome extends StatefulWidget {
  final SharedPreferences prefs;
  const PanoramaHome(this.prefs, {super.key});
  @override
  State<PanoramaHome> createState() => _HomeState();
}

class _HomeState extends State<PanoramaHome> with WidgetsBindingObserver {
  final _nodes = <String, FocusNode>{};
  late final recent = RecentOrder(widget.prefs);
  String? _first;
  bool _needsFocus = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Keys of the paid sources removed in 0.10.0.
    for (final key in ['weatherKey', 'gismeteoKey']) {
      widget.prefs.remove(key);
    }
    homeChannel.setMethodCallHandler((call) async {
      if (call.method == 'home') showHome();
    });
  }

  static const homeChannel = MethodChannel('panorama/home');

  /// The Home button was pressed while Panorama TV replaces the stock shell.
  void showHome() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (moving != null) finishMove(false);
    setState(() => _needsFocus = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    homeChannel.setMethodCallHandler(null);
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        moving == null &&
        ModalRoute.of(context)?.isCurrent == true) {
      setState(() => _needsFocus = true);
    }
  }

  void focusFirst() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          moving != null ||
          ModalRoute.of(context)?.isCurrent != true) return;
      final n = _nodes[_first];
      if (n?.context != null) {
        n!.requestFocus();
        Scrollable.ensureVisible(n.context!, alignment: 0);
      }
    });
  }

  Future<void> manageFavorites() async {
    await panel(_Page.favorites);
    if (mounted) {
      refresh();
      focusFirst();
    }
  }

  SharedPreferences get p => widget.prefs;
  List<String> get city =>
      p.getStringList('city') ??
      const ['Санкт-Петербург', '59.93863', '30.31413'];
  int get columns => p.getInt('columns') ?? 5;
  bool get weather => p.getBool('weather') ?? true;
  WeatherProvider get provider =>
      WeatherProvider.saved(p.getString('weatherProvider'));
  bool get history => p.getBool('history') ?? true;
  double get shade => p.getDouble('shade') ?? .55;
  int get plate => p.getInt('plate') ?? 50;
  Set<WeatherDetail> get hiddenDetails {
    final names = p.getStringList('weatherHidden') ?? const [];
    return {
      for (final d in WeatherDetail.values)
        if (names.contains(d.name)) d
    };
  }

  double get opacity => p.getDouble('opacity') ?? 1;
  double get height => p.getDouble('height') ?? .17;
  AppsService get apps => context.read<AppsService>();
  List<String> get favorites => p.getStringList('favorites') ?? initialApps;
  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> guard(Future<void> Function() task) async {
    try {
      await task();
    } catch (e) {
      message('Не удалось выполнить действие');
    }
  }

  Future<int?> menu(String title, List<String> items, {int selected = 0}) =>
      showDialog<int>(
          context: context,
          builder: (ctx) => SimpleDialog(title: Text(title), children: [
                for (var i = 0; i < items.length; i++)
                  ListTile(
                      autofocus: i == selected,
                      focusColor: Colors.blue.shade700,
                      title: Text(items[i]),
                      onTap: () => Navigator.pop(ctx, i))
              ]));
  void save(List<String> list) {
    setState(() {
      p.setStringList('favorites', list);
    });
  }

  Future<void> edit(App app) async {
    final id = app.packageName;
    final list = [...favorites];
    final index = list.indexOf(id);
    final labels = [
      'Сделать главным',
      if (index < 0) 'Добавить в избранное',
      if (index > 0) 'Сдвинуть влево',
      if (index >= 0 && index < list.length - 1) 'Сдвинуть вправо',
      if (index >= 0) 'Убрать из избранного'
    ];
    final choice = await menu(app.name, labels);
    if (choice == null || !mounted) return;
    list.remove(id);
    switch (labels[choice]) {
      case 'Сделать главным':
        list.insert(0, id);
        break;
      case 'Добавить в избранное':
        list.add(id);
        break;
      case 'Сдвинуть влево':
        list.insert(index - 1, id);
        break;
      case 'Сдвинуть вправо':
        list.insert(index + 1, id);
        break;
    }
    save(list);
  }

  String? moving;
  List<String>? draft;
  void refresh() => setState(() {});
  void beginMove(App app) {
    setState(() {
      draft = [...favorites];
      moving = app.packageName;
    });
  }

  void finishMove(bool commit) {
    final list = draft;
    setState(() {
      moving = null;
      draft = null;
    });
    if (commit && list != null) save(list);
  }

  KeyEventResult moveKey(FocusNode node, KeyEvent e) {
    if (moving == null) return KeyEventResult.ignored;
    final key = e.logicalKey;
    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.gameButtonB) {
      if (e is KeyDownEvent) finishMove(false);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) return KeyEventResult.handled;
    if (key != LogicalKeyboardKey.arrowLeft &&
        key != LogicalKeyboardKey.arrowRight) return KeyEventResult.ignored;
    if (e is KeyUpEvent) return KeyEventResult.handled;
    final ids = draft!;
    final from = ids.indexOf(moving!);
    final step = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;
    var to = from + step;
    while (to >= 0 && to < ids.length) {
      final app = apps.getApp(ids[to]);
      if (app != null && !app.hidden) break;
      to += step;
    }
    if (to >= 0 && to < ids.length) {
      setState(() {
        ids.insert(to, ids.removeAt(from));
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = FocusManager.instance.primaryFocus?.context;
        if (target != null && target.mounted)
          Scrollable.ensureVisible(target,
              alignment: .5, duration: const Duration(milliseconds: 150));
      });
    }
    return KeyEventResult.handled;
  }

  Future<void> allApps() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/apps'),
        builder: (_) => _Library(this)));
    if (mounted) refresh();
  }

  Future<void> panel(_Page page) async {
    await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Закрыть',
        barrierColor: Colors.black38,
        transitionDuration: const Duration(milliseconds: 180),
        transitionBuilder: (_, a, __, child) => SlideTransition(
            position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                .animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
            child: child),
        pageBuilder: (_, __, ___) => _Panel(this, page));
  }

  Future<void> videoMenu(WatchNextProgram video) async {
    final settings = context.read<SettingsService>();
    final id = video.packageName;
    final choice = await menu(video.title, [
      'Скрыть это видео',
      if (id.isNotEmpty) 'Скрыть все из «${apps.getApp(id)?.name ?? id}»',
      'Настройки ряда'
    ]);
    if (!mounted || choice == null) return;
    if (choice == 0) {
      await settings.hideWatchNextProgram(video.id);
    } else if (choice == 1 && id.isNotEmpty) {
      await settings.hideWatchNextPackage(id);
    } else {
      await panel(_Page.history);
    }
  }

  Future<void> inputs() async {
    final service = context.read<TvInputsService>();
    await service.refreshInputs();
    if (!mounted) return;
    final list = service.inputs;
    if (list.isEmpty) {
      message('Используй кнопку выбора входа на пульте');
      return;
    }
    final i =
        await menu('Источники сигнала', list.map((t) => t.label).toList());
    if (i != null && mounted && !await service.switchInput(list[i].id))
      message('Вход недоступен');
  }

  void settings() => panel(_Page.root);

  @override
  Widget build(BuildContext context) {
    final service = context.watch<AppsService>();
    final watch = context.watch<WatchNextService>();
    final options = context.watch<SettingsService>();
    final hidden = options.hiddenWatchNextPackages.toSet();
    final skip = options.hiddenWatchNextProgramIds.toSet();
    final limit = options.continueWatchingMaxItems;
    final threshold = options.continueWatchingHideThreshold;
    final corners = (p.getInt('corners') ?? 12).toDouble();
    final fav = (draft ?? favorites)
        .map(service.getApp)
        .whereType<App>()
        .where((a) => !a.hidden)
        .toList();
    _first = fav.firstOrNull?.packageName;
    if (_needsFocus && _first != null && service.initialized) {
      _needsFocus = false;
      focusFirst();
    }
    final videos = recent
        .sort(watch.programs)
        .where((v) => service.getApp(v.packageName)?.hidden != true)
        .where((v) =>
            !hidden.contains(v.packageName) &&
            !skip.contains(v.id.toString()) &&
            (threshold == 0 ||
                v.duration <= 0 ||
                v.safeProgress < threshold / 100))
        .take(limit > 0 ? limit : watch.programs.length)
        .toList();
    return PopScope(
        canPop: moving == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && moving != null) finishMove(false);
        },
        child: Focus(
            canRequestFocus: false,
            onKeyEvent: moveKey,
            child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: LayoutBuilder(builder: (_, size) {
                  final h = size.maxHeight, w = size.maxWidth;
                  Widget title(String text) => Text(text,
                      style: TextStyle(
                          fontSize: h * .032, fontWeight: FontWeight.w600));
                  Widget strip(
                          double fraction, int count, List<Widget> children) =>
                      SizedBox(
                          height: fraction * h,
                          child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              clipBehavior: Clip.none,
                              child: Row(children: [
                                for (final child in children)
                                  Padding(
                                      key: child.key,
                                      padding: EdgeInsets.only(right: w * .014),
                                      child: SizedBox(
                                          width: w * (.91 / count - .014),
                                          height: fraction * h,
                                          child: child))
                              ])));
                  Widget action(String label, IconData icon, VoidCallback onTap,
                          {bool auto = false}) =>
                      _Target(
                          auto: auto,
                          tap: onTap,
                          radius: h * .05,
                          child: Container(
                              color: Colors.white12,
                              padding: EdgeInsets.symmetric(
                                  horizontal: w * .015, vertical: h * .014),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(icon, size: h * .03),
                                    SizedBox(width: w * .006),
                                    Text(label,
                                        style: TextStyle(fontSize: h * .023))
                                  ])));
                  return PanoramaWeather(
                      key: ValueKey(
                          (city.join('|'), p.getInt('forecastRevision') ?? 0)),
                      city: city,
                      animateWeather: p.getBool('precipitation') ?? true,
                      scene: p.getString('scene') ?? 'auto',
                      provider: provider,
                      showWeather: weather,
                      shade: shade,
                      plate: plate / 100,
                      hidden: hiddenDetails,
                      child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: w * .052),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Spacer(),
                                Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            title('Избранное'),
                                            SizedBox(width: w * .012),
                                            if (moving == null)
                                              _Target(
                                                  tap: manageFavorites,
                                                  radius: 16,
                                                  child: Container(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                              horizontal:
                                                                  w * .009,
                                                              vertical:
                                                                  h * .005),
                                                      color: Colors.white12,
                                                      child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            Icon(Icons.tune,
                                                                size: h * .025),
                                                            Text('  Изменить',
                                                                style: TextStyle(
                                                                    fontSize: h *
                                                                        .021))
                                                          ]))),
                                          ]),
                                      if (moving != null ||
                                          (p.getBool('hints') ?? true))
                                        Text(
                                            moving == null
                                                ? 'Удерживай OK для перемещения'
                                                : '← →  Переместить    OK  Сохранить    Назад  Отмена',
                                            style: TextStyle(
                                                fontSize: h * .021,
                                                color: Colors.white70))
                                    ]),
                                SizedBox(height: h * .023),
                                if (fav.isEmpty)
                                  action('Выбрать приложения', Icons.add,
                                      manageFavorites,
                                      auto: service.initialized)
                                else
                                  strip(height, columns, [
                                    for (final a in fav)
                                      _Sortable(
                                          key: ValueKey(a.packageName),
                                          index: fav.indexOf(a),
                                          count: fav.length,
                                          active: moving != null,
                                          selected: moving == a.packageName,
                                          child: _Target(
                                              node: _nodes.putIfAbsent(
                                                  a.packageName,
                                                  () => FocusNode(
                                                      debugLabel:
                                                          a.packageName)),
                                              auto: a == fav.first,
                                              radius: corners,
                                              moving: moving == a.packageName,
                                              tap: () {
                                                if (moving != null) {
                                                  finishMove(true);
                                                } else {
                                                  guard(() =>
                                                      service.launchApp(a));
                                                }
                                              },
                                              hold: moving == null
                                                  ? () => beginMove(a)
                                                  : null,
                                              child: Opacity(
                                                  opacity: opacity,
                                                  child: _Banner(
                                                      a,
                                                      h,
                                                      a == fav.first &&
                                                          (p.getBool('star') ??
                                                              true)))))
                                  ]),
                                if (history) ...[
                                  SizedBox(height: h * .035),
                                  title('Продолжить просмотр'),
                                  SizedBox(height: h * .021),
                                  if (videos.isNotEmpty)
                                    strip(.17, p.getInt('watchColumns') ?? 4, [
                                      for (final v in videos)
                                        _Target(
                                            key: ValueKey(v.id),
                                            radius: corners,
                                            hold: () => videoMenu(v),
                                            tap: () => guard(() async {
                                                  recent.watched(v);
                                                  if (!await watch.launch(v))
                                                    message('Видео недоступно');
                                                }),
                                            child: _poster(v, h, service))
                                    ])
                                  else
                                    SizedBox(
                                        height: h * .12,
                                        child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: action(
                                                watch.programs.isNotEmpty
                                                    ? 'Настроить источники'
                                                    : !watch.hasPermission
                                                        ? 'Разрешить доступ к истории'
                                                        : watch.initialized
                                                            ? 'Нет видео · Обновить'
                                                            : 'Загрузка истории…',
                                                Icons.play_circle_outline,
                                                () => guard(() async {
                                                      if (watch.programs
                                                          .isNotEmpty) {
                                                        await panel(
                                                            _Page.history);
                                                      } else if (watch
                                                          .hasPermission) {
                                                        await watch.refresh();
                                                      } else if (!await watch
                                                          .requestPermission()) {
                                                        message(
                                                            'Доступ к истории недоступен');
                                                      }
                                                    })))),
                                ],
                                SizedBox(height: h * .037),
                                Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      action('Все приложения', Icons.grid_view,
                                          allApps),
                                      SizedBox(width: w * .015),
                                      action('HDMI', Icons.input,
                                          () => guard(inputs)),
                                      SizedBox(width: w * .015),
                                      action('Настройки', Icons.tune, settings)
                                    ]),
                                SizedBox(height: h * .025),
                              ])));
                }))));
  }

  Widget _poster(WatchNextProgram v, double h, AppsService service) {
    final opts = context.read<SettingsService>();
    final source = service.getApp(v.packageName)?.name ?? 'Видео';
    final name = opts.continueWatchingShowPercentage && v.duration > 0
        ? '$source · ${(v.safeProgress * 100).round()}%'
        : source;
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Color(0xff223957)),
      if (Uri.tryParse(v.posterArtUri)?.scheme == 'https')
        Image.network(v.posterArtUri,
            fit: BoxFit.cover,
            cacheWidth: 460,
            errorBuilder: (_, __, ___) => const SizedBox()),
      const DecoratedBox(
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
            Colors.black38,
            Colors.transparent,
            Colors.black87
          ]))),
      Padding(
          padding: EdgeInsets.all(.016 * h),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (v.packageName.isNotEmpty)
                FutureBuilder<Uint8List>(
                    future: service.getAppIcon(v.packageName),
                    builder: (_, data) => data.data?.isNotEmpty == true
                        ? Padding(
                            padding: EdgeInsets.only(right: .008 * h),
                            child: Image.memory(data.data!,
                                key: ValueKey('icon:${v.packageName}'),
                                width: .036 * h,
                                height: .036 * h,
                                gaplessPlayback: true,
                                errorBuilder: (_, __, ___) => const SizedBox()))
                        : const SizedBox()),
              Expanded(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: .02 * h))),
            ]),
            const Spacer(),
            Text(v.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    TextStyle(fontSize: .026 * h, fontWeight: FontWeight.w600)),
            SizedBox(height: .01 * h),
            if (opts.continueWatchingShowProgress)
              LinearProgressIndicator(
                  value: v.safeProgress,
                  color: Colors.orange,
                  backgroundColor: Colors.white30)
          ]))
    ]);
  }
}

class _Banner extends StatelessWidget {
  final App app;
  final double h;
  final bool main;
  const _Banner(this.app, this.h, this.main);
  @override
  Widget build(BuildContext context) {
    final label = Center(
        child: Padding(
            padding: const EdgeInsets.all(8),
            child: Text(app.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: .031 * h, fontWeight: FontWeight.w700))));
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(
          color: Colors
              .primaries[
                  app.packageName.hashCode.abs() % Colors.primaries.length]
              .shade800),
      FutureBuilder<Uint8List>(
          future: context.read<AppsService>().getAppBanner(app.packageName),
          builder: (_, data) => data.data?.isNotEmpty == true
              ? Image.memory(data.data!,
                  fit: BoxFit.cover, errorBuilder: (_, __, ___) => label)
              : label),
      if (main)
        Positioned(
            left: 7,
            top: 6,
            child: Icon(Icons.star,
                color: Colors.white,
                size: .025 * h,
                shadows: const [Shadow(blurRadius: 5)]))
    ]);
  }
}

class _Target extends StatefulWidget {
  final Widget child;
  final VoidCallback tap;
  final VoidCallback? hold;
  final FocusNode? node;
  final bool moving;
  final bool auto;
  final double radius;
  const _Target(
      {super.key,
      required this.tap,
      required this.child,
      this.node,
      this.moving = false,
      this.auto = false,
      this.hold,
      this.radius = 12});
  @override
  State<_Target> createState() => _TargetState();
}

class _TargetState extends State<_Target> {
  bool focused = false;
  Timer? timer;
  void stop() {
    timer?.cancel();
    timer = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  KeyEventResult key(FocusNode node, KeyEvent e) {
    if (![
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.gameButtonA,
      LogicalKeyboardKey.space
    ].contains(e.logicalKey)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) {
      stop();
      timer = Timer(const Duration(milliseconds: 650), () {
        if (widget.hold != null) {
          stop();
          widget.hold!();
        }
      });
    } else if (e is KeyUpEvent && timer != null) {
      stop();
      widget.tap();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
      focusNode: widget.node,
      autofocus: widget.auto,
      onKeyEvent: key,
      onFocusChange: (active) {
        if (!active) stop();
        setState(() => focused = active);
        if (active)
          Scrollable.ensureVisible(context,
              alignment: .5, duration: const Duration(milliseconds: 170));
      },
      child: GestureDetector(
          onTap: widget.tap,
          onLongPress: widget.hold,
          child: AnimatedScale(
              duration: const Duration(milliseconds: 125),
              scale: focused ? 1.035 : 1,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.radius),
                      boxShadow: focused || widget.moving
                          ? [
                              BoxShadow(
                                  color: widget.moving
                                      ? Colors.amber
                                      : Colors.white,
                                  spreadRadius: widget.moving ? 5 : 3)
                            ]
                          : null,
                      color:
                          focused ? Colors.blue.shade800 : Colors.transparent),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(widget.radius),
                      child: widget.child)))));
}
