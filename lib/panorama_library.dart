part of 'panorama_home.dart';

class _Library extends StatefulWidget {
  const _Library(this.home);
  final _HomeState home;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  @override
  Widget build(BuildContext context) {
    final service = context.watch<AppsService>();
    final home = widget.home, p = home.p;
    final list = service.applications
        .where((a) => !a.hidden && a.packageName != 'ru.panorama.tvhome')
        .toList();
    final favorites = home.favorites;
    if (p.getBool('favFirst') ?? false) {
      int rank(App app) {
        final index = favorites.indexOf(app.packageName);
        return index < 0 ? favorites.length : index;
      }

      list.sort((a, b) {
        final diff = rank(a) - rank(b);
        return diff != 0
            ? diff
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    final h = MediaQuery.sizeOf(context).height;
    final count = p.getInt('gridColumns') ?? 5;
    final labels = p.getBool('labels') ?? true;
    return Scaffold(
        body: Container(
            decoration: const BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xff183756), Color(0xff07101c)])),
            child: SafeArea(
                child: Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: h * .08, vertical: h * .04),
                    child: Column(children: [
                      Row(children: [
                        IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back),
                            tooltip: 'На главную'),
                        SizedBox(width: h * .02),
                        Text('Все приложения',
                            style: TextStyle(
                                fontSize: h * .045,
                                fontWeight: FontWeight.w600)),
                        const Spacer(),
                        Text('Удерживай OK для настройки избранного',
                            style: TextStyle(
                                fontSize: h * .022, color: Colors.white70))
                      ]),
                      SizedBox(height: h * .025),
                      if (list.isEmpty)
                        const Text('Приложения пока недоступны'),
                      Expanded(child: LayoutBuilder(builder: (_, box) {
                        final gap = h * .03;
                        final width =
                            (box.maxWidth - 20 - (count - 1) * gap) / count;
                        return SingleChildScrollView(
                            padding: const EdgeInsets.all(9),
                            child:
                                Wrap(spacing: gap, runSpacing: gap, children: [
                              for (final app in list)
                                SizedBox(
                                    key: ValueKey('grid:${app.packageName}'),
                                    width: width,
                                    child: Column(children: [
                                      SizedBox(
                                          height: width * 9 / 16,
                                          child: _Target(
                                              auto: app == list.first,
                                              radius:
                                                  (p.getInt('corners') ?? 12)
                                                      .toDouble(),
                                              tap: () async {
                                                try {
                                                  await service.launchApp(app);
                                                } catch (_) {
                                                  if (context.mounted)
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                            const SnackBar(
                                                                content: Text(
                                                                    'Не удалось открыть приложение')));
                                                }
                                              },
                                              hold: () async {
                                                await home.edit(app);
                                                if (mounted) setState(() {});
                                              },
                                              child: _Banner(
                                                  app,
                                                  h,
                                                  favorites.contains(
                                                      app.packageName)))),
                                      if (labels)
                                        Padding(
                                            padding:
                                                EdgeInsets.only(top: h * .014),
                                            child: Text(app.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: h * .024)))
                                    ]))
                            ]));
                      }))
                    ])))));
  }
}
