part of 'panorama_home.dart';

enum _Page {
  root,
  look,
  history,
  sources,
  weather,
  apps,
  favorites,
  shell,
  details
}

class _Panel extends StatefulWidget {
  final _HomeState home;
  final _Page page;
  const _Panel(this.home, this.page);
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> with WidgetsBindingObserver {
  /// Whether the accessibility service is on in Android; null while unknown.
  bool? service;
  final channel = FLauncherChannel();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.page == _Page.shell) checkService();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.page == _Page.shell) {
      checkService();
    }
  }

  Future<void> checkService() => home.guard(() async {
        final enabled = await channel.checkAccessibilityPermission();
        if (mounted) setState(() => service = enabled);
      });

  Future<void> openAccessibility() => home.guard(() async {
        if (!await channel.requestAccessibilityPermission()) {
          home.message('Не удалось открыть настройки Android');
        }
      });

  Future<void> toggleShell() async {
    final on = !(p.getBool('homeButton') ?? false);
    await change(() => p.setBool('homeButton', on));
    if (on && service == false) await openAccessibility();
  }

  _HomeState get home => widget.home;
  SharedPreferences get p => home.p;
  bool first = true;
  Widget item(String title, VoidCallback onTap,
      {String? value, bool? enabled, IconData? icon, Key? key}) {
    final auto = first;
    first = false;
    return Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: 7),
        child: ListTile(
            autofocus: auto,
            onTap: onTap,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            tileColor: Colors.white.withOpacity(.055),
            focusColor: const Color(0xff19589c),
            leading: icon == null ? null : Icon(icon, color: Colors.white),
            title: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500)),
            trailing: enabled != null
                ? Icon(enabled ? Icons.toggle_on : Icons.toggle_off,
                    size: 34,
                    color: enabled ? Colors.lightBlueAccent : Colors.white54)
                : value == null
                    ? const Icon(Icons.chevron_right)
                    : Text(value,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 15))));
  }

  Future<void> change(Future<dynamic> Function() task) async {
    await home.guard(() async {
      await task();
    });
    if (home.mounted) home.refresh();
    if (mounted) setState(() {});
  }

  Widget option(String title, int current, List<int> values,
      Future<dynamic> Function(int) apply,
      [String suffix = '']) {
    return item(title, () async {
      final index = await showDialog<int>(
          context: context,
          builder: (ctx) => SimpleDialog(title: Text(title), children: [
                for (final v in values)
                  ListTile(
                      autofocus: v == current,
                      focusColor: Colors.blue.shade800,
                      title: Text('$v$suffix'),
                      trailing: v == current ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(ctx, v))
              ]));
      if (index != null && mounted) await change(() => apply(index));
    }, value: '$current$suffix');
  }

  Future<void> editProvider() async {
    const choices = WeatherProvider.values;
    final index = await home.menu(
        'Источник прогноза',
        [
          for (final c in choices) '${c == home.provider ? '✓ ' : ''}${c.label}'
        ],
        selected: home.provider.index);
    if (!mounted || index == null) return;
    await p.setString('weatherProvider', choices[index].name);
    await p.setInt('forecastRevision', (p.getInt('forecastRevision') ?? 0) + 1);
  }

  @override
  Widget build(BuildContext context) {
    first = true;
    final settings = context.watch<SettingsService>();
    final apps = context.watch<AppsService>();
    final watch = context.watch<WatchNextService>();
    final hidden = settings.hiddenWatchNextPackages.toSet();
    final active = watch.programs
        .map((v) => v.packageName)
        .where((id) => id.isNotEmpty)
        .toSet();
    final sources = {
      ...active,
      ...hidden,
      ...apps.applications.map((a) => a.packageName)
    }..remove('ru.panorama.tvhome');
    final names = {for (final id in sources) id: apps.getApp(id)?.name ?? id};
    final ids = sources.toList()
      ..sort((a, b) {
        if (active.contains(a) != active.contains(b))
          return active.contains(a) ? -1 : 1;
        return names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase());
      });
    final page = widget.page;
    const titles = {
      _Page.root: 'Настройки',
      _Page.favorites: 'Избранное',
      _Page.history: 'Продолжить просмотр',
      _Page.sources: 'Источники видео',
      _Page.look: 'Внешний вид',
      _Page.weather: 'Погода и фон',
      _Page.apps: 'Все приложения',
      _Page.shell: 'Основная оболочка',
      _Page.details: 'Что показывать в погоде'
    };
    Widget link(_Page next, IconData icon) =>
        item(titles[next]!, () => home.panel(next), icon: icon);
    final children = <Widget>[
      if (page == _Page.root) ...[
        link(_Page.history, Icons.play_circle_outline),
        link(_Page.shell, Icons.home_outlined),
        link(_Page.favorites, Icons.star_outline),
        link(_Page.look, Icons.palette_outlined),
        link(_Page.apps, Icons.grid_view_rounded),
        link(_Page.weather, Icons.landscape_outlined),
        item('Настройки телевизора', () => home.guard(apps.openSettings),
            icon: Icons.settings_outlined),
        item(
            'О Panorama TV',
            () => home.menu('Panorama TV · 0.13.0', [
                  'LTvLauncher · GPLv3',
                  'Погода · Open-Meteo / ECMWF / DWD',
                  'Фото · Unsplash'
                ]),
            icon: Icons.info_outline),
      ],
      if (page == _Page.shell) ...[
        item('Panorama TV вместо штатной', toggleShell,
            enabled: p.getBool('homeButton') ?? false),
        Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
                !(p.getBool('homeButton') ?? false)
                    ? 'Выключено: кнопка Home открывает штатную оболочку.'
                    : service == true
                        ? 'Включено: Panorama TV открывается по кнопке Home и после включения телевизора.'
                        : 'Ещё не работает. В специальных возможностях Android включи «Panorama TV: кнопка Home».',
                style: const TextStyle(color: Colors.white70))),
        item('Специальные возможности Android', openAccessibility,
            value: service == null
                ? null
                : service!
                    ? 'служба включена'
                    : 'служба выключена',
            icon: Icons.accessibility_new),
      ],
      if (page == _Page.favorites) ...[
        const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text(
                'OK добавляет или убирает плитку. Для сортировки удерживай OK на главном экране.',
                style: TextStyle(color: Colors.white70))),
        for (final a in apps.applications
            .where((a) => !a.hidden && a.packageName != 'ru.panorama.tvhome'))
          item(a.name, () {
            final selected = [...home.favorites];
            if (!selected.remove(a.packageName)) selected.add(a.packageName);
            home.save(selected);
            setState(() {});
          },
              key: ValueKey('favorite:${a.packageName}'),
              enabled: home.favorites.contains(a.packageName))
      ],
      if (page == _Page.history) ...[
        link(_Page.sources, Icons.filter_alt_outlined),
        item('Показывать ряд',
            () => change(() => p.setBool('history', !home.history)),
            enabled: home.history),
        option('Максимум видео', settings.continueWatchingMaxItems,
            [4, 8, 12, 15, 20, 30], settings.setContinueWatchingMaxItems),
        option('Карточек в ряду', p.getInt('watchColumns') ?? 4, [3, 4, 5],
            (n) => p.setInt('watchColumns', n)),
        option(
            'Скрывать после просмотра',
            settings.continueWatchingHideThreshold,
            [0, 75, 85, 90, 95, 100],
            settings.setContinueWatchingHideThreshold,
            '%'),
        const Text('0% — показывать даже досмотренные видео.',
            style: TextStyle(color: Colors.white70)),
        const SizedBox(height: 12),
        item(
            'Полоса прогресса',
            () => change(() => settings.setContinueWatchingShowProgress(
                !settings.continueWatchingShowProgress)),
            enabled: settings.continueWatchingShowProgress),
        item(
            'Процент просмотра',
            () => change(() => settings.setContinueWatchingShowPercentage(
                !settings.continueWatchingShowPercentage)),
            enabled: settings.continueWatchingShowPercentage),
        if (settings.hiddenWatchNextProgramIds.isNotEmpty)
          item('Вернуть скрытые видео',
              () => change(settings.clearHiddenWatchNextPrograms),
              value: settings.hiddenWatchNextProgramIds.length.toString()),
      ],
      if (page == _Page.sources) ...[
        const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
                'Отключи ненужные приложения. Сначала показаны источники из текущей истории.',
                style: TextStyle(color: Colors.white70))),
        for (final id in ids)
          item(
              names[id]!,
              () => change(() => hidden.contains(id)
                  ? settings.unhideWatchNextPackage(id)
                  : settings.hideWatchNextPackage(id)),
              enabled: !hidden.contains(id),
              key: ValueKey('source:$id')),
        if (hidden.isNotEmpty)
          item('Включить все источники',
              () => change(settings.unhideAllWatchNextPackages)),
      ],
      if (page == _Page.look) ...[
        option('Избранное в ряду', home.columns, [3, 4, 5, 6],
            (v) => p.setInt('columns', v)),
        option('Высота плиток', (home.height * 100).round(), [14, 17, 19],
            (v) => p.setDouble('height', v / 100), '%'),
        option('Прозрачность', ((1 - home.opacity) * 100).round(),
            [0, 15, 30, 45], (v) => p.setDouble('opacity', 1 - v / 100), '%'),
        option('Скругление углов', p.getInt('corners') ?? 12,
            [0, 6, 12, 20, 28], (v) => p.setInt('corners', v)),
        item(
            'Подсказки на главном экране',
            () =>
                change(() => p.setBool('hints', !(p.getBool('hints') ?? true))),
            enabled: p.getBool('hints') ?? true),
        item('Звезда на главной плитке',
            () => change(() => p.setBool('star', !(p.getBool('star') ?? true))),
            enabled: p.getBool('star') ?? true),
      ],
      if (page == _Page.apps) ...[
        option('Приложений в ряду', p.getInt('gridColumns') ?? 5, [4, 5, 6],
            (v) => p.setInt('gridColumns', v)),
        item(
            'Избранное в начале',
            () => change(
                () => p.setBool('favFirst', !(p.getBool('favFirst') ?? false))),
            enabled: p.getBool('favFirst') ?? false),
        item(
            'Подписи под плитками',
            () => change(
                () => p.setBool('labels', !(p.getBool('labels') ?? true))),
            enabled: p.getBool('labels') ?? true),
      ],
      if (page == _Page.details) ...[
        for (final d in WeatherDetail.values)
          item(d.label, () {
            final off = home.hiddenDetails;
            if (!off.remove(d)) off.add(d);
            change(() => p
                .setStringList('weatherHidden', [for (final v in off) v.name]));
          },
              key: ValueKey('detail:${d.name}'),
              enabled: !home.hiddenDetails.contains(d)),
      ],
      if (page == _Page.weather) ...[
        link(_Page.details, Icons.tune),
        item(
            'Анимация осадков',
            () => change(() => p.setBool(
                'precipitation', !(p.getBool('precipitation') ?? true))),
            enabled: p.getBool('precipitation') ?? true),
        item(
            'Фон',
            () => change(() async {
                  final choice = await home.menu('Фон',
                      ['По погоде', 'Солнце', 'Облачно', 'Дождь', 'Снег']);
                  if (choice != null)
                    await p.setString('scene',
                        ['auto', 'sun', 'cloudy', 'rain', 'snow'][choice]);
                }),
            value: const {
              'auto': 'По погоде',
              'sun': 'Солнце',
              'cloudy': 'Облачно',
              'rain': 'Дождь',
              'snow': 'Снег'
            }[p.getString('scene') ?? 'auto']),
        item('Источник прогноза', () => change(editProvider),
            value: home.provider.label),
        item('Показывать прогноз',
            () => change(() => p.setBool('weather', !home.weather)),
            enabled: home.weather),
        item(
            'Город · ${home.city.first}',
            () => change(() async {
                  final result = await chooseCity(context);
                  if (result != null) await p.setStringList('city', result);
                })),
        option('Затемнение фона', (home.shade * 100).round(), [25, 40, 55, 70],
            (v) => p.setDouble('shade', v / 100), '%'),
        option('Затемнение часов и погоды', home.plate, [0, 20, 35, 50, 65, 80],
            (v) => p.setInt('plate', v), '%'),
      ],
      item('Назад', () => Navigator.pop(context), icon: Icons.arrow_back)
    ];
    return Align(
        alignment: Alignment.centerRight,
        child: Material(
            color: const Color(0xfa0c192a),
            child: SizedBox(
                width: MediaQuery.sizeOf(context).width * .45,
                height: double.infinity,
                child: SafeArea(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(titles[page]!,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 24)),
                              const SizedBox(height: 16),
                              Expanded(
                                  child: SingleChildScrollView(
                                      child: Column(children: children))),
                            ]))))));
  }
}
