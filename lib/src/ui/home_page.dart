import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core.dart';
import '../subscription.dart';
import 'connections_page.dart';
import 'controller.dart';
import 'log_page.dart';
import 'servers.dart';
import 'split_page.dart';
import 'theme.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.app, this.initialTab = 0});

  /// Для предпросмотра можно передать готовое состояние.
  final AppController? app;
  final int initialTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final AppController app = widget.app ?? (AppController()..init());
  StreamSubscription<String>? _errSub;
  StreamSubscription<String>? _linkSub;
  late int _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    _errSub = app.errors.listen((m) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    });
    _linkSub = app.links.listen(_askLink);
    final p = app.pendingLink;
    if (p != null) WidgetsBinding.instance.addPostFrameCallback((_) => _askLink(p));
  }

  /// Провайдер открыл fixerror://install-config?url=…: спросить и подключить.
  Future<void> _askLink(String url) async {
    if (!mounted || app.pendingLink == null) return;
    app.pendingLink = null;
    final host = Uri.tryParse(url)?.host ?? url;
    final same = url == app.subscriptionUrl;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.add_link_rounded, size: 40, color: Fx.accent),
            const SizedBox(height: 12),
            Text(
              same ? 'Эта подписка уже добавлена' : 'Добавить подписку?',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              app.hasSubscription && !same ? 'Подписка от $host заменит текущую.' : 'Подписка от $host.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Fx.muted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(same ? 'Обновить и подключить' : 'Добавить и подключить'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (app.running) {
      await app.setSubscription(url);
    } else {
      await app.connect(url);
    }
  }

  @override
  void dispose() {
    _errSub?.cancel();
    _linkSub?.cancel();
    if (widget.app == null) app.dispose();
    super.dispose();
  }

  String? _timer() {
    final s = app.since;
    if (s == null) return null;
    final d = DateTime.now().difference(s);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.local == null && widget.app == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (!app.hasSubscription) return OnboardingPage(app: app);
        final pages = [
          HomeTab(app: app, onOpenServers: () => setState(() => _tab = 1)),
          ServersTab(app: app),
          SettingsTab(app: app),
        ];
        return Scaffold(
          body: Stack(
            children: [
              SafeArea(
                bottom: false,
                child: IndexedStack(index: _tab, children: pages),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    height: 170,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Fx.bg.withValues(alpha: 0), Fx.bg],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 16 + MediaQuery.of(context).padding.bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_tab == 0) ...[
                      ConnectBar(state: app.power, timer: _timer(), onTap: app.busy ? null : app.toggle),
                      const SizedBox(height: 14),
                    ],
                    PillNav(
                      index: _tab,
                      onTap: (i) => setState(() => _tab = i),
                      items: const [
                        (Icons.space_dashboard_rounded, 'Главная'),
                        (Icons.public_rounded, 'Серверы'),
                        (Icons.settings_rounded, 'Настройки'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PageTitle extends StatelessWidget {
  const _PageTitle(this.title, {this.actions = const []});
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 0, 18),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        ),
        ...actions,
      ],
    ),
  );
}

// ───────────────────────────── Главная ─────────────────────────────

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.app, required this.onOpenServers});
  final AppController app;
  final VoidCallback onOpenServers;

  @override
  Widget build(BuildContext context) {
    final info = app.info;
    final announce = info?.announce?.trim() ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 190),
      children: [
        _PageTitle(
          'FixError',
          actions: [
            RoundIcon(
              icon: Icons.receipt_long_rounded,
              tooltip: 'Журнал',
              size: 44,
              onTap: app.logPath == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LogPage(path: app.logPath!))),
            ),
          ],
        ),
        if (info != null) ...[_SubscriptionCard(app: app, info: info), const SizedBox(height: 12)],
        _ServerCard(app: app, onTap: onOpenServers),
        if (announce.isNotEmpty) ...[
          const SizedBox(height: 12),
          Section(
            icon: Icons.info_outline_rounded,
            title: 'Объявление',
            child: Text(announce, style: const TextStyle(fontSize: 14.5, height: 1.45)),
          ),
        ],
        const SizedBox(height: 12),
        Section(
          icon: Icons.speed_rounded,
          title: 'Скорость',
          child: Row(
            children: [
              Expanded(
                child: _SpeedTile(
                  icon: Icons.arrow_upward_rounded,
                  color: Fx.primary,
                  label: 'Отдача',
                  value: app.running ? app.speed.up : 0,
                  total: app.sessionUp,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SpeedTile(
                  icon: Icons.arrow_downward_rounded,
                  color: Fx.accent,
                  label: 'Загрузка',
                  value: app.running ? app.speed.down : 0,
                  total: app.sessionDown,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.app, required this.info});
  final AppController app;
  final SubscriptionInfo info;

  @override
  Widget build(BuildContext context) {
    final exp = info.expire;
    final left = exp == null ? null : (exp.difference(DateTime.now().toUtc()).inHours / 24).ceil();
    final share = info.total > 0 ? (info.used / info.total).clamp(0.0, 1.0) : null;
    final remain = info.total > 0 ? (info.total - info.used).clamp(0, info.total) : null;
    final daysColor = left == null ? Fx.good : (left <= 3 ? Fx.bad : (left <= 7 ? Fx.warn : Fx.text));
    return Section(
      icon: Icons.badge_outlined,
      title: 'Подписка',
      actions: [
        if (info.supportUrl != null) ...[
          RoundIcon(
            icon: Icons.headset_mic_rounded,
            tooltip: 'Поддержка',
            onTap: () => launchUrl(Uri.parse(info.supportUrl!), mode: LaunchMode.externalApplication),
          ),
          const SizedBox(width: 8),
        ],
        RoundIcon(
          icon: Icons.refresh_rounded,
          tooltip: 'Обновить',
          onTap: app.busy || app.refreshing ? null : app.refresh,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            info.title ?? 'Подписка',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      left == null ? 'Бессрочно' : (left <= 0 ? 'Истекла' : 'Ещё ${daysWord(left)}'),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: daysColor),
                    ),
                    if (exp != null)
                      Text(
                        'до ${dateRu(exp.toLocal())}',
                        style: const TextStyle(color: Fx.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    remain == null ? '∞' : bytes(remain),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    remain == null ? 'безлимитный трафик' : 'осталось из ${bytes(info.total)}',
                    style: const TextStyle(color: Fx.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: share ?? 0,
              minHeight: 6,
              backgroundColor: Fx.surfaceHi,
              color: (share ?? 0) > 0.9 ? Fx.bad : Fx.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.app, required this.onTap});
  final AppController app;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = app.mainGroup;
    var title = app.running ? 'Загружаем серверы…' : 'Выберите после подключения';
    var sub = '';
    var flagFrom = '';
    int? ms;
    if (g != null) {
      final path = resolvePath(app.proxies, g.name);
      final choice = path.isEmpty ? '' : path.first;
      final leaf = path.isEmpty ? '' : path.last;
      title = choice;
      sub = leaf == choice ? '' : leaf;
      flagFrom = hasFlag(leaf) ? leaf : choice;
      ms = delayOf(app.proxies, g.name);
    }
    return Section(
      icon: Icons.public_rounded,
      title: g?.name ?? 'Сервер',
      onTap: onTap,
      actions: const [Icon(Icons.chevron_right_rounded, color: Fx.muted)],
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: Fx.surfaceHi, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: hasFlag(flagFrom)
                ? Text(leadingSymbol(flagFrom), style: const TextStyle(fontSize: 26))
                : const Icon(Icons.auto_awesome_rounded, color: Fx.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (sub.isNotEmpty)
                  Text(
                    sub,
                    style: const TextStyle(color: Fx.muted, fontSize: 13, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (g != null) Ping(ms: ms),
        ],
      ),
    );
  }
}

class _SpeedTile extends StatelessWidget {
  const _SpeedTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.total,
  });
  final IconData icon;
  final Color color;
  final String label;
  final int value;
  final int total;

  @override
  Widget build(BuildContext context) {
    final (n, unit) = speedParts(value);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: Fx.surfaceHi, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(color: Fx.muted, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                n,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: const TextStyle(color: Fx.muted, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          Text('Всего ${bytes(total)}', style: const TextStyle(color: Fx.muted, fontSize: 11.5)),
        ],
      ),
    );
  }
}

// ───────────────────────────── Серверы ─────────────────────────────

class ServersTab extends StatefulWidget {
  const ServersTab({super.key, required this.app});
  final AppController app;

  @override
  State<ServersTab> createState() => _ServersTabState();
}

class _ServersTabState extends State<ServersTab> {
  final _keys = <String, GlobalKey<GroupCardState>>{};
  bool _allOpen = false;

  @override
  Widget build(BuildContext context) {
    final groups = visibleGroups(widget.app.proxies);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        _PageTitle(
          'Серверы',
          actions: [
            RoundIcon(
              icon: Icons.bolt_rounded,
              tooltip: 'Проверить пинг',
              size: 44,
              onTap: widget.app.running
                  ? () {
                      for (final k in _keys.values) {
                        k.currentState?.test();
                      }
                    }
                  : null,
            ),
            const SizedBox(width: 8),
            RoundIcon(
              icon: _allOpen ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
              tooltip: _allOpen ? 'Свернуть все' : 'Развернуть все',
              size: 44,
              onTap: groups.isEmpty
                  ? null
                  : () {
                      setState(() => _allOpen = !_allOpen);
                      for (final k in _keys.values) {
                        k.currentState?.setOpen(_allOpen);
                      }
                    },
            ),
          ],
        ),
        if (groups.isEmpty) ...[
          const SizedBox(height: 90),
          const Icon(Icons.public_rounded, size: 56, color: Fx.line),
          const SizedBox(height: 12),
          Text(
            widget.app.running ? 'Загружаем серверы…' : 'Подключитесь, чтобы выбрать сервер',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Fx.muted),
          ),
        ],
        for (var i = 0; i < groups.length; i++) ...[
          GroupCard(
            key: _keys.putIfAbsent(groups[i].name, GlobalKey<GroupCardState>.new),
            app: widget.app,
            group: groups[i],
            initiallyOpen: i == 0,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

// ───────────────────────────── Настройки ─────────────────────────────

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final info = app.info;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        const _PageTitle('Настройки'),
        _Group(
          children: [
            _Item(
              Icons.link_rounded,
              'Подписка',
              value: _hostOf(app.subscriptionUrl),
              onTap: () => _editSubscription(context),
            ),
            _Item(
              Icons.refresh_rounded,
              'Обновить подписку',
              value: app.refreshing ? 'обновляем…' : _ago(info?.updatedAt),
              onTap: app.busy || app.refreshing ? null : app.refresh,
            ),
            if (info?.webPage != null)
              _Item(
                Icons.account_circle_outlined,
                'Личный кабинет',
                onTap: () => launchUrl(Uri.parse(info!.webPage!), mode: LaunchMode.externalApplication),
              ),
            if (info?.supportUrl != null)
              _Item(
                Icons.headset_mic_rounded,
                'Поддержка провайдера',
                onTap: () => launchUrl(Uri.parse(info!.supportUrl!), mode: LaunchMode.externalApplication),
              ),
          ],
        ),
        const _Caption('Подключение'),
        _Group(
          children: [
            _Item(
              Icons.call_split_rounded,
              'Раздельное туннелирование',
              value: _splitLabel(app.local?.split),
              onTap: app.local == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SplitPage(app: app))),
            ),
            _Item(
              Icons.swap_vert_rounded,
              'Соединения',
              value: app.running ? null : 'VPN выключен',
              onTap: app.running
                  ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ConnectionsPage(app: app)))
                  : null,
            ),
          ],
        ),
        const _Caption('Другое'),
        _Group(
          children: [
            _Item(
              Icons.receipt_long_rounded,
              'Журнал ядра',
              onTap: app.logPath == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LogPage(path: app.logPath!))),
            ),
            _Item(
              Icons.info_outline_rounded,
              'О программе',
              value: appVersion,
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'FixError',
                applicationVersion: appVersion,
                applicationLegalese: 'Ядро Prizrak-Core (GPL-3.0). Приложение подключается только к вашему провайдеру.',
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String? _splitLabel(SplitTunnel? s) {
    if (s == null || s.mode == 'off' || s.apps.isEmpty) return 'Выкл.';
    return s.mode == 'only' ? 'Только ${s.apps.length}' : 'Кроме ${s.apps.length}';
  }

  static String? _ago(DateTime? t) {
    if (t == null) return null;
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'только что';
    if (d.inHours < 1) return '${d.inMinutes} мин назад';
    if (d.inDays < 1) return '${d.inHours} ч назад';
    return '${d.inDays} дн назад';
  }

  static String? _hostOf(String url) {
    final u = Uri.tryParse(url);
    return u == null || u.host.isEmpty ? null : u.host;
  }

  Future<void> _editSubscription(BuildContext context) async {
    final c = TextEditingController(text: app.subscriptionUrl);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Ссылка на подписку', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextField(controller: c, keyboardType: TextInputType.url, maxLines: 3, minLines: 1),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(app.running ? 'Сохранить и переподключить' : 'Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await app.setSubscription(c.text);
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
    child: Text(
      text,
      style: const TextStyle(color: Fx.muted, fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: Fx.surface,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 56, endIndent: 16, color: Fx.line),
          children[i],
        ],
      ],
    ),
  );
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.title, {this.value, this.onTap});
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 17, 14, 17),
      child: Row(
        children: [
          Icon(icon, size: 21, color: Fx.muted),
          const SizedBox(width: 18),
          Expanded(
            child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          if (value != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                value!,
                style: const TextStyle(color: Fx.muted, fontSize: 14),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, color: Fx.muted),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Первый запуск ─────────────────────────────

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.app});
  final AppController app;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final text = d?.text?.trim();
    if (text != null && text.isNotEmpty) setState(() => _url.text = text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
          children: [
            Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  gradient: Fx.connected,
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [BoxShadow(color: Fx.primary.withValues(alpha: 0.4), blurRadius: 40)],
                ),
                child: const Icon(Icons.shield_rounded, size: 52, color: Colors.white),
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'FixError',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            const Text(
              'Вставьте ссылку на подписку от вашего VPN-провайдера. Её дают в боте, личном кабинете или письме.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Fx.muted, fontSize: 15, height: 1.45),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                hintText: 'https://…',
                prefixIcon: const Icon(Icons.link_rounded, color: Fx.muted),
                suffixIcon: IconButton(
                  tooltip: 'Вставить',
                  icon: const Icon(Icons.content_paste_rounded, color: Fx.accent),
                  onPressed: _paste,
                ),
              ),
            ),
            const SizedBox(height: 16),
            ListenableBuilder(
              listenable: widget.app,
              builder: (context, _) => ConnectBar(
                state: widget.app.busy ? 'connecting' : 'off',
                onTap: widget.app.busy ? null : () => widget.app.connect(_url.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
