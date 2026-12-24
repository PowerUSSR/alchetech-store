// АлХиТех Приложения — магазин программ компании.
// Экраны сделаны по макету «АлХиТех Приложения — магазин».

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';
import 'native.dart';

const _green = Color(0xFF1F7A38);
const _ground = Color(0xFFF3FAF0);
const _line = Color(0xFFD6E6D2);
const _muted = Color(0xFF556457);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StoreRoot());
}

class StoreRoot extends StatelessWidget {
  const StoreRoot({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'АлХиТех Приложения',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _green),
        scaffoldBackgroundColor: _ground,
        useMaterial3: true,
      ),
      home: const _Start(),
    );
  }
}

/// Первый запуск — экран разрешений, потом — магазин.
class _Start extends StatefulWidget {
  const _Start();

  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  bool? _setupDone;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _setupDone = p.getBool('setup_done') ?? false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _setupDone;
    if (done == null) return const Scaffold();
    if (!done) {
      return SetupPage(
        onDone: () async {
          final p = await SharedPreferences.getInstance();
          await p.setBool('setup_done', true);
          if (mounted) setState(() => _setupDone = true);
        },
      );
    }
    return const HomePage();
  }
}

Widget appIcon(StoreApp app, double size) => ClipRRect(
  borderRadius: BorderRadius.circular(size / 4),
  child: Image.asset(
    app.iconAsset,
    width: size,
    height: size,
    errorBuilder: (_, __, ___) => Container(
      width: size,
      height: size,
      color: const Color(0xFFE7EFE5),
      child: Icon(Icons.inventory_2_outlined, size: size / 2),
    ),
  ),
);

Widget card({required Widget child, EdgeInsets? padding}) => Container(
  padding: padding ?? const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _line),
  ),
  child: child,
);

// ===================== Первый запуск =====================

class SetupPage extends StatefulWidget {
  final VoidCallback onDone;
  const SetupPage({required this.onDone, super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> with WidgetsBindingObserver {
  bool _canInstall = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    Native.requestNotifications();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final ok = await Native.canInstall();
    if (mounted) setState(() => _canInstall = ok);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset('assets/icons/store.png', width: 96, height: 96),
              ),
              const SizedBox(height: 24),
              const Text(
                'АлХиТех Приложения',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 10),
              const Text(
                'Через этот магазин программы компании ставятся и обновляются '
                'сами — без файлов и ссылок.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, height: 1.45),
              ),
              const SizedBox(height: 32),
              _step(
                1,
                _canInstall,
                'Разрешите установку приложений',
                'Android спросит один раз. Включите переключатель и вернитесь назад.',
              ),
              const SizedBox(height: 12),
              _step(
                2,
                false,
                'Подтвердите обновление чата',
                'Только в первый раз. Дальше обновления ставятся молча.',
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _canInstall
                      ? widget.onDone
                      : Native.openInstallSettings,
                  child: Text(_canInstall ? 'Продолжить' : 'Разрешить установку'),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Магазин ставит только программы АлХиТех с нашего сервера '
                'chatcoop.a-vago.ru',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _step(int n, bool done, String title, String text) => card(
    child: Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: done ? _green : const Color(0xFFD6E6D2),
          foregroundColor: done ? Colors.white : const Color(0xFF2E3B30),
          child: done
              ? const Icon(Icons.check, size: 18)
              : Text('$n', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              Text(text, style: const TextStyle(fontSize: 13, color: _muted)),
            ],
          ),
        ),
      ],
    ),
  );
}

// ===================== Главный экран с вкладками =====================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int tab = 0;
  List<StoreApp> apps = [];
  Map<String, int> installed = {};
  Map<String, dynamic> native = {};
  String channel = 'stable';
  String? error;
  bool loading = true;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Native.schedule();
    refresh();
    _askBackground();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _pollState());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    channel = prefs.getString('channel') ?? 'stable';
    try {
      final list = await Catalog.fetch();
      final inst = await Native.installedBuilds([
        for (final a in list)
          if (a.package.isNotEmpty) a.package,
      ]);
      if (!mounted) return;
      setState(() {
        apps = list;
        installed = inst;
        error = null;
        loading = false;
      });
      StoreReport.sendIfDue(list);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Нет связи с сервером. Проверьте интернет.';
        loading = false;
      });
    }
  }

  /// Без «Работы в фоне» Android будит магазин раз в 4–20 часов вместо часа,
  /// и обновления приходят с большим опозданием. Просим один раз.
  Future<void> _askBackground() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('battery_asked') ?? false) return;
    if (await Native.isIgnoringBattery()) return;
    await prefs.setBool('battery_asked', true);
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Чтобы программы обновлялись сами'),
        content: const Text(
          'Разрешите магазину работать в фоне. Он проверяет обновления раз в '
          'час и ставит их, когда телефон не используется.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Позже'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Разрешить'),
          ),
        ],
      ),
    );
    if (ok == true) await Native.requestIgnoreBattery();
  }

  Future<void> _pollState() async {
    final s = await Native.state();
    if (!mounted) return;
    final changed = jsonEncode(s) != jsonEncode(native);
    if (!changed) return;
    final wasBusy = busyPackages().isNotEmpty;
    setState(() => native = s);
    // Установка закончилась — перечитываем версии.
    if (wasBusy && busyPackages().isEmpty) refresh();
  }

  Map<String, dynamic>? appState(String pkg) {
    final a = native['apps'];
    if (a is Map && a[pkg] is Map) return Map<String, dynamic>.from(a[pkg] as Map);
    return null;
  }

  List<String> busyPackages() {
    final a = native['apps'];
    if (a is! Map) return [];
    return [
      for (final e in a.entries)
        if (e.value is Map &&
            ['downloading', 'installing'].contains((e.value as Map)['status']))
          e.key.toString(),
    ];
  }

  /// Программы, для которых есть новая версия.
  List<StoreApp> outdated() => [
    for (final a in apps)
      if (!a.comingSoon &&
          (installed[a.package] ?? -1) >= 0 &&
          (a.release(channel)?.build ?? 0) > (installed[a.package] ?? 0))
        a,
  ];

  void openApp(StoreApp app) => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => AppPage(home: this, app: app)),
  );

  @override
  Widget build(BuildContext context) {
    final pages = [
      AppsTab(home: this),
      UpdatesTab(home: this),
      SettingsTab(home: this),
    ];
    return Scaffold(
      body: SafeArea(child: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: 'Приложения',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: outdated().isNotEmpty,
              label: Text('${outdated().length}'),
              child: const Icon(Icons.refresh),
            ),
            label: 'Обновления',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Настройки',
          ),
        ],
      ),
    );
  }
}

// ===================== Вкладка «Приложения» =====================

class AppsTab extends StatelessWidget {
  final HomePageState home;
  const AppsTab({required this.home, super.key});

  @override
  Widget build(BuildContext context) {
    final outdated = home.outdated();
    final busy = home.busyPackages();
    return RefreshIndicator(
      onRefresh: home.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset('assets/icons/store.png', width: 40, height: 40),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('АлХиТех Приложения',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
                  Text('Программы компании для сотрудников',
                      style: TextStyle(fontSize: 13, color: _muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (home.error != null && home.apps.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Text('Не удалось проверить сервер, попробуем позже',
                  style: TextStyle(fontSize: 13, color: _muted)),
            )
          else if (home.error != null)
            _banner(Icons.wifi_off, const Color(0xFFFBE3E1), home.error!, '')
          else if (home.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (busy.isNotEmpty)
            _banner(Icons.downloading, const Color(0xFFDDF3D8),
                'Идёт обновление', 'Прогресс — во вкладке «Обновления»')
          else if (outdated.isEmpty)
            _banner(Icons.check, const Color(0xFFDDF3D8),
                'Все приложения обновлены', 'Обновления ставятся сами')
          else
            _banner(Icons.system_update, const Color(0xFFFFF4DE),
                'Доступно обновлений: ${outdated.length}',
                'Установятся сами, или нажмите «Обновить»'),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('Наши приложения',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          ),
          if (home.apps.isNotEmpty)
            card(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, a) in home.apps.where((a) => a.package != storePackage).indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
                    _AppRow(home: home, app: a),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 16),
          card(
            child: const Text(
              'Новые программы компании будут появляться здесь. Устанавливать '
              'их можно одним нажатием, без APK-файлов и ссылок.',
              style: TextStyle(fontSize: 13, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _banner(IconData icon, Color bg, String title, String text) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: _green,
          foregroundColor: Colors.white,
          child: Icon(icon, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              if (text.isNotEmpty) Text(text, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AppRow extends StatelessWidget {
  final HomePageState home;
  final StoreApp app;
  const _AppRow({required this.home, required this.app});

  @override
  Widget build(BuildContext context) {
    final rel = app.release(home.channel);
    final inst = home.installed[app.package] ?? -1;
    final st = home.appState(app.package);
    String sub;
    if (app.comingSoon) {
      sub = '';
    } else if (inst < 0) {
      sub = 'Не установлено';
    } else if ((rel?.build ?? 0) > inst) {
      sub = 'Есть обновление: сборка ${rel!.build}';
    } else {
      sub = 'Установлена последняя версия';
    }
    if (st != null && home.busyPackages().contains(app.package)) {
      sub = st['message']?.toString() ?? sub;
    }
    return InkWell(
      onTap: app.comingSoon ? null : () => home.openApp(app),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            appIcon(app, 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  Text(
                    [app.summary, if (rel != null && rel.sizeText.isNotEmpty) rel.sizeText]
                        .join(' · '),
                    style: const TextStyle(fontSize: 13, color: _muted),
                  ),
                  if (sub.isNotEmpty)
                    Text(sub, style: const TextStyle(fontSize: 12, color: _green)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (app.comingSoon)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4DE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text('Скоро',
                    style: TextStyle(fontSize: 13, color: Color(0xFF6A4500), fontWeight: FontWeight.w500)),
              )
            else
              ActionButton(home: home, app: app, compact: true),
          ],
        ),
      ),
    );
  }
}

/// Кнопка «Установить / Обновить / Открыть».
class ActionButton extends StatelessWidget {
  final HomePageState home;
  final StoreApp app;
  final bool compact;
  const ActionButton({required this.home, required this.app, this.compact = false, super.key});

  @override
  Widget build(BuildContext context) {
    final rel = app.release(home.channel);
    final inst = home.installed[app.package] ?? -1;
    final busy = home.busyPackages().contains(app.package);
    final st = home.appState(app.package);
    if (busy && st?['status'] != 'pending_user') {
      return compact
          ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3))
          : const SizedBox.shrink();
    }
    final String label;
    final VoidCallback? onTap;
    final bool primary;
    if (inst < 0) {
      label = 'Установить';
      primary = true;
      onTap = () => Native.runNow(pkg: app.package);
    } else if ((rel?.build ?? 0) > inst || st?['status'] == 'pending_user') {
      label = 'Обновить';
      primary = true;
      onTap = () => Native.runNow(pkg: app.package);
    } else {
      label = 'Открыть';
      primary = false;
      onTap = app.package == storePackage ? null : () => Native.launch(app.package);
    }
    final style = compact
        ? const ButtonStyle(visualDensity: VisualDensity.compact)
        : ButtonStyle(minimumSize: WidgetStateProperty.all(const Size.fromHeight(48)));
    return primary
        ? FilledButton(style: style, onPressed: onTap, child: Text(label))
        : OutlinedButton(style: style, onPressed: onTap, child: Text(label));
  }
}

// ===================== Страница программы =====================

class AppPage extends StatefulWidget {
  final HomePageState home;
  final StoreApp app;
  const AppPage({required this.home, required this.app, super.key});

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    // Перерисовываем страницу вместе с прогрессом на главном экране.
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.home;
    final app = widget.app;
    final rel = app.release(home.channel);
    final st = home.appState(app.package);
    final busy = home.busyPackages().contains(app.package);
    return Scaffold(
      appBar: AppBar(backgroundColor: _ground),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Row(
            children: [
              appIcon(app, 76),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
                    const Text('ООО НПП «АлХиТех»', style: TextStyle(fontSize: 14, color: _green)),
                    if (app.description.isNotEmpty)
                      Text(app.description, style: const TextStyle(fontSize: 13, color: _muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                _stat('${rel?.build ?? '—'}', 'сборка'),
                _stat(rel?.sizeText.isNotEmpty == true ? rel!.sizeText : '—', 'размер'),
                _stat(rel?.version.isNotEmpty == true ? rel!.version : '—', 'версия'),
              ],
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 16),
          if (busy && st != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    st['status'] == 'installing' ? 'Устанавливается…' : 'Обновляется…',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
                Text(st['message']?.toString() ?? '', style: const TextStyle(fontSize: 13, color: _muted)),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (st['progress'] as num?)?.toDouble(),
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 16),
          ],
          if (st?['status'] == 'error')
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(st!['message'].toString(), style: const TextStyle(color: Color(0xFFA8241C))),
            ),
          ActionButton(home: home, app: app),
          const SizedBox(height: 16),
          if (rel != null && rel.notes.isNotEmpty)
            card(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Что нового в сборке ${rel.build}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  for (final n in rel.notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 7, right: 10),
                            child: CircleAvatar(radius: 3, backgroundColor: _green),
                          ),
                          Expanded(child: Text(n, style: const TextStyle(fontSize: 14))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (app.history.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Прошлые версии', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            for (final h in app.history)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${h['build']}${(h['notes'] ?? '').toString().isEmpty ? '' : ' · ${h['notes']}'}',
                        style: const TextStyle(fontSize: 13, color: _muted),
                      ),
                    ),
                    Text('${h['date'] ?? ''}', style: const TextStyle(fontSize: 13, color: _muted)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String value, String label) => Expanded(
    child: Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        Text(label, style: const TextStyle(fontSize: 12, color: _muted)),
      ],
    ),
  );
}

// ===================== Вкладка «Обновления» =====================

class UpdatesTab extends StatelessWidget {
  final HomePageState home;
  const UpdatesTab({required this.home, super.key});

  String _name(String pkg) {
    for (final a in home.apps) {
      if (a.package == pkg) return a.name;
    }
    return pkg;
  }

  @override
  Widget build(BuildContext context) {
    final busy = home.busyPackages();
    final outdated = home.outdated();
    final history = [
      for (final h in (home.native['history'] as List? ?? []))
        if (h is Map) Map<String, dynamic>.from(h),
    ];
    return RefreshIndicator(
      onRefresh: home.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 12),
            child: Text('Обновления', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
          ),
          if (busy.isNotEmpty || outdated.isNotEmpty)
            card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(busy.isNotEmpty ? 'Сейчас устанавливается' : 'Доступны обновления',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 10),
                  for (final a in home.apps.where((x) =>
                      outdated.contains(x) || busy.contains(x.package)))
                    _progressRow(a),
                ],
              ),
            )
          else
            card(child: const Text('Все приложения обновлены', style: TextStyle(fontSize: 15))),
          const SizedBox(height: 12),
          card(
            padding: EdgeInsets.zero,
            child: ListTile(
              title: const Text('Автообновление'),
              subtitle: const Text('Включается и выключается в разделе «Настройки»'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => home.setState(() => home.tab = 2),
            ),
          ),
          const SizedBox(height: 12),
          card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('История', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                if (history.isEmpty)
                  const Text('Пока пусто', style: TextStyle(fontSize: 13, color: _muted)),
                for (final h in history.take(10))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check, size: 18, color: _green),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${_name(h['package'].toString())} обновлён до ${h['build']}',
                                  style: const TextStyle(fontSize: 14)),
                              Text(
                                '${h['at']}${h['silent'] == true ? ' · без вашего участия' : ''}',
                                style: const TextStyle(fontSize: 12, color: _muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            style: ButtonStyle(minimumSize: WidgetStateProperty.all(const Size.fromHeight(48))),
            onPressed: () async {
              await Native.runNow();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Проверяем обновления…')),
                );
              }
              await home.refresh();
            },
            child: const Text('Проверить обновления сейчас'),
          ),
          if (home.native['lastCheck'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Последняя проверка: ${home.native['lastCheck']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: _muted)),
            ),
        ],
      ),
    );
  }

  Widget _progressRow(StoreApp a) {
    final st = home.appState(a.package);
    final rel = a.release(home.channel);
    final inst = home.installed[a.package] ?? -1;
    final busy = home.busyPackages().contains(a.package);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          appIcon(a, 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(a.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500))),
                    Text('${inst < 0 ? '—' : inst} → ${rel?.build ?? '?'}',
                        style: const TextStyle(fontSize: 13, color: _muted)),
                  ],
                ),
                const SizedBox(height: 6),
                if (busy)
                  LinearProgressIndicator(
                    value: (st?['progress'] as num?)?.toDouble(),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                  ),
                if (st != null && busy)
                  Text(st['message']?.toString() ?? '', style: const TextStyle(fontSize: 12, color: _muted))
                else ...[
                  if (st != null && (st['status'] == 'waiting' || st['status'] == 'error' || st['status'] == 'pending_user'))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(st['message']?.toString() ?? '',
                          style: const TextStyle(fontSize: 12, color: _muted)),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      onPressed: () => Native.runNow(pkg: a.package),
                      child: const Text('Обновить сейчас'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== Вкладка «Настройки» =====================

class SettingsTab extends StatefulWidget {
  final HomePageState home;
  const SettingsTab({required this.home, super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  SharedPreferences? _p;
  bool _canInstall = true;
  bool _battery = true;
  int _downloads = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final ci = await Native.canInstall();
    final b = await Native.isIgnoringBattery();
    final d = await Native.downloadsSize();
    if (mounted) {
      setState(() {
        _p = p;
        _canInstall = ci;
        _battery = b;
        _downloads = d;
      });
    }
  }

  bool _get(String k, bool def) => _p?.getBool(k) ?? def;

  Future<void> _set(String k, bool v) async {
    await _p?.setBool(k, v);
    await Native.schedule();
    setState(() {});
  }

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
    child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: _green)),
  );

  @override
  Widget build(BuildContext context) {
    final home = widget.home;
    final storeBuild = home.installed[storePackage];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Text('Настройки', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
        ),
        _section('Обновления'),
        card(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Обновлять автоматически'),
                subtitle: const Text('Скачивать и ставить новые версии'),
                value: _get('auto_update', true),
                onChanged: (v) => _set('auto_update', v),
              ),
              SwitchListTile(
                title: const Text('Скачивать только по Wi-Fi'),
                subtitle: const Text('Чтобы не тратить мобильный трафик'),
                value: _get('wifi_only', false),
                onChanged: (v) => _set('wifi_only', v),
              ),
              SwitchListTile(
                title: const Text('Ставить ночью'),
                subtitle: const Text('С 2:00 до 5:00, если не идёт звонок'),
                value: _get('night_only', false),
                onChanged: (v) => _set('night_only', v),
              ),
              ListTile(
                title: const Text('Канал обновлений'),
                subtitle: const Text('«Тестовый» — новые версии раньше всех'),
                trailing: DropdownButton<String>(
                  value: _p?.getString('channel') ?? 'stable',
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 'stable', child: Text('Стабильный')),
                    DropdownMenuItem(value: 'test', child: Text('Тестовый')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    await _p?.setString('channel', v);
                    home.channel = v;
                    home.refresh();
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
        ),
        _section('Разрешения телефона'),
        card(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              ListTile(
                title: const Text('Установка приложений'),
                trailing: _canInstall
                    ? const Text('Разрешено', style: TextStyle(color: _green, fontWeight: FontWeight.w500))
                    : FilledButton(onPressed: Native.openInstallSettings, child: const Text('Включить')),
              ),
              ListTile(
                title: const Text('Работа в фоне'),
                subtitle: const Text('Чтобы проверять обновления по ночам'),
                trailing: _battery
                    ? const Text('Разрешено', style: TextStyle(color: _green, fontWeight: FontWeight.w500))
                    : FilledButton(
                        onPressed: () async {
                          await Native.requestIgnoreBattery();
                          await Future.delayed(const Duration(seconds: 2));
                          _load();
                        },
                        child: const Text('Включить'),
                      ),
              ),
            ],
          ),
        ),
        _section('Прочее'),
        card(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              ListTile(
                title: const Text('Скачанные файлы'),
                subtitle: const Text('Удаляются сами после установки'),
                trailing: OutlinedButton(
                  onPressed: () async {
                    await Native.clearDownloads();
                    _load();
                  },
                  child: Text('Очистить ${(_downloads / 1000000).toStringAsFixed(0)} МБ'),
                ),
              ),
              SwitchListTile(
                title: const Text('Отправлять технический отчёт'),
                subtitle: const Text(
                  'Модель, версии, ошибки установки — помогает настроить '
                  'программы. Без переписки и личных данных',
                ),
                value: _get('report_enabled', true),
                onChanged: (v) => _set('report_enabled', v),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _showReport(context),
                        child: const Text('Что отправляется'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          final ok = await StoreReport.send(home.apps, reason: 'manual');
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(ok ? 'Отчёт отправлен' : 'Не удалось отправить отчёт'),
                            ));
                          }
                        },
                        child: const Text('Отправить'),
                      ),
                    ),
                  ],
                ),
              ),
              ListTile(
                dense: true,
                title: Text(
                  'Магазин · сборка ${storeBuild ?? '—'} · сервер chatcoop.a-vago.ru',
                  style: const TextStyle(fontSize: 13, color: _muted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showReport(BuildContext context) async {
    final report = await StoreReport.collect(widget.home.apps);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Что отправляется'),
        content: SingleChildScrollView(
          child: SelectableText(
            const JsonEncoder.withIndent('  ').convert(report),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Закрыть')),
        ],
      ),
    );
  }
}
