import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core.dart';
import '../news.dart';
import 'controller.dart';
import 'icons.dart';
import 'qr_scan.dart';
import 'profiles_page.dart';
import 'servers.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openUrl(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.app, this.initialTab = 0});
  final AppController app;
  final int initialTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  AppController get app => widget.app;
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
      builder: (ctx) {
        final c = ctx.fx;
        return Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: IconBox(Lu.link, size: 56, color: c.text)),
              const SizedBox(height: Sp.lg),
              Text(
                same ? 'Эта подписка уже добавлена' : 'Добавить подписку?',
                textAlign: TextAlign.center,
                style: Tx.headline.copyWith(color: c.text),
              ),
              const SizedBox(height: Sp.sm),
              Text(
                app.hasSubscription && !same ? 'Подписка от $host появится в списке.' : 'Подписка от $host.',
                textAlign: TextAlign.center,
                style: Tx.para.copyWith(color: c.muted),
              ),
              const SizedBox(height: Sp.xl),
              Btn(
                same ? 'Обновить и подключить' : 'Добавить и подключить',
                kind: BtnKind.primary,
                height: 52,
                expand: true,
                onTap: () => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: Sp.sm),
              Btn('Отмена', kind: BtnKind.ghost, expand: true, onTap: () => Navigator.pop(ctx, false)),
            ],
          ),
        );
      },
    );
    if (ok != true) return;
    await app.importSubscription(url);
  }

  @override
  void dispose() {
    _errSub?.cancel();
    _linkSub?.cancel();
    super.dispose();
  }

  void _go(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.local == null) return Scaffold(backgroundColor: context.fx.bg);
        if (!app.hasSubscription) return OnboardingPage(app: app);
        return _shell(context);
      },
    );
  }

  Widget _shell(BuildContext context) {
    final c = context.fx;
    final withServers = app.shows('servers');
    final pages = <Widget>[
      HomeTab(app: app, onOpenServers: withServers ? () => _go(1) : null),
      if (withServers) ServersTab(app: app),
      SettingsTab(app: app),
    ];
    final items = <(IconData, String)>[
      (Lu.house, 'Главная'),
      if (withServers) (Lu.globe, 'Серверы'),
      (Lu.settings, 'Настройки'),
    ];
    if (_tab >= pages.length) _tab = 0;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: Stack(
        children: [
          // Вкладки живут постоянно (прокрутка не сбрасывается), смена — плавным проявлением.
          for (var i = 0; i < pages.length; i++)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: i != _tab,
                // Анимация проявления снаружи TickerMode: иначе у уходящей вкладки
                // она замирает на полпути и вкладка остаётся видна под новой.
                // Смена «через затухание»: уходящая гаснет за 120 мс, новая проявляется
                // только после этого, поэтому две вкладки никогда не видны одновременно.
                child: AnimatedOpacity(
                  opacity: i == _tab ? 1 : 0,
                  duration: i == _tab ? const Duration(milliseconds: 320) : Dur.press,
                  curve: i == _tab ? const Interval(0.4, 1, curve: Curves.easeOutCubic) : Curves.easeIn,
                  child: AnimatedSlide(
                    offset: i == _tab ? Offset.zero : const Offset(0, 0.015),
                    duration: Dur.base,
                    curve: Dur.out,
                    child: TickerMode(
                      enabled: i == _tab,
                      child: SafeArea(bottom: false, child: pages[i]),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                height: 120 + bottom,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [c.bg.withValues(alpha: 0), c.bg.withValues(alpha: 0.92), c.bg],
                    stops: const [0, 0.55, 1],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: Sp.page,
            right: Sp.page,
            bottom: Sp.md + bottom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: Dur.base,
                  curve: Dur.out,
                  // На Главной и на Серверах: выбрал сервер — сразу подключился.
                  child: _tab == 0 || (withServers && _tab == 1)
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: Sp.md),
                          // Проявляется вместе с Главной, а не поверх уходящей вкладки.
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 320),
                            curve: const Interval(0.4, 1, curve: Curves.easeOutCubic),
                            builder: (_, v, child) => Opacity(opacity: v, child: child),
                            child: ConnectButton(app: app),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                NavBar(index: _tab, items: items, onTap: _go),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Нижняя навигация-таблетка: подложка выбранного пункта переезжает.
class NavBar extends StatelessWidget {
  const NavBar({super.key, required this.index, required this.items, required this.onTap});
  final int index;
  final List<(IconData, String)> items;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Container(
      height: 60,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Rad.pill),
        boxShadow: [
          BoxShadow(
            color: c.dark ? const Color(0x66000000) : const Color(0x0F000000),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: Dur.base,
                curve: Dur.out,
                left: w * index,
                width: w,
                top: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    color: c.accent.withValues(alpha: c.dark ? 0.14 : 0.12),
                    borderRadius: BorderRadius.circular(Rad.pill),
                  ),
                ),
              ),
              Positioned.fill(
                child: Row(
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Expanded(
                        child: Semantics(
                          selected: i == index,
                          button: true,
                          label: items[i].$2,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onTap(i),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(items[i].$1, size: 19, color: i == index ? c.accent : c.muted),
                                const SizedBox(width: Sp.sm),
                                Flexible(
                                  child: AnimatedDefaultTextStyle(
                                    duration: Dur.fast,
                                    style: Tx.sub.copyWith(
                                      color: i == index ? c.accent : c.muted,
                                      fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                                    ),
                                    child: Text(items[i].$2, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Большая кнопка подключения: акцентная, когда выключено; спокойная, когда включено.
class ConnectButton extends StatelessWidget {
  const ConnectButton({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final state = app.power;
    final on = state == 'on';
    final busy = state == 'connecting';
    final bg = on || busy ? c.surface : c.accent;
    final fg = on || busy ? c.text : c.onAccent;
    return Semantics(
      button: true,
      label: on ? 'Отключить' : 'Подключить',
      child: AnimatedContainer(
        duration: Dur.base,
        curve: Dur.out,
        height: 56,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Rad.pill), boxShadow: c.cardShadow),
        child: Press(
          radius: Rad.pill,
          scale: 0.97,
          onTap: app.busy
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  app.toggle();
                },
          child: Center(
            child: AnimatedSwitcher(
              duration: Dur.base,
              switchInCurve: Dur.out,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(a), child: child),
              ),
              child: Row(
                key: ValueKey(state),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 1.8, color: fg))
                  else
                    Icon(Lu.power, size: 20, color: on ? c.muted : fg),
                  const SizedBox(width: Sp.md),
                  Text(
                    busy ? 'Подключение…' : (on ? 'Отключить' : 'Подключить'),
                    style: Tx.body.copyWith(color: fg, fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── Главная ─────────────────────────────

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.app, this.onOpenServers});
  final AppController app;
  final VoidCallback? onOpenServers;

  @override
  Widget build(BuildContext context) {
    final news = app.shows('news') ? app.news : const <NewsItem>[];
    final unread = news.where(app.isUnread).length;
    final anim = app.animations;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.page, Sp.sm, Sp.page, 172),
      children: [
        _TopBar(app: app, unread: unread, hasNews: news.isNotEmpty),
        const SizedBox(height: Sp.md),
        Appear(
          enabled: anim,
          child: ProviderPanel(app: app),
        ),
        if (app.renewAlert != null) ...[
          const SizedBox(height: Sp.md),
          Appear(
            enabled: anim,
            child: RenewCard(app: app),
          ),
        ],
        if (app.showAppUpdate) ...[
          const SizedBox(height: Sp.md),
          Appear(
            enabled: anim,
            child: UpdateCard(app: app),
          ),
        ],
        const SizedBox(height: Sp.md),
        Appear(
          index: 1,
          enabled: anim,
          child: LocationCard(app: app, onTap: onOpenServers),
        ),
        if (news.isNotEmpty) ...[
          SectionLabel(
            unread > 0 ? 'Объявления · $unread ${_newWord(unread)}' : 'Объявления',
            action: news.length > 2 ? 'Все' : null,
            onAction: () => showNews(context, app),
          ),
          for (final (i, n) in news.take(2).indexed) ...[
            if (i > 0) const SizedBox(height: Sp.sm),
            Appear(
              index: 2 + i,
              enabled: anim,
              child: NewsCard(app: app, item: n),
            ),
          ],
        ],
      ],
    );
  }

  static String _newWord(int n) => n % 10 == 1 && n % 100 != 11 ? 'новое' : 'новых';
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.app, required this.unread, required this.hasNews});
  final AppController app;
  final int unread;
  final bool hasNews;

  String _timer() {
    final s = app.since;
    if (s == null) return '';
    // Часы телефона могут перевести назад (синхронизация времени): не уходим в минус.
    var d = DateTime.now().difference(s);
    if (d.isNegative) d = Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    return ' · ${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final p = app.power;
    final (String text, Color color) = switch (p) {
      'on' => ('Подключено${_timer()}', FxColors.brandGreen),
      'connecting' => ('Подключение', c.warn),
      _ => ('Не подключено', c.faint),
    };
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: Dur.base,
                height: 36,
                padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.md + 2, 0),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Rad.pill),
                  boxShadow: c.cardShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Пульсирует только во время подключения: постоянная анимация
                    // заставляла перерисовывать экран 60 раз в секунду и тратила батарею.
                    RepaintBoundary(
                      child: Pulse(color: color, active: p == 'connecting', size: 7),
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: Dur.fast,
                        child: Text(
                          text,
                          key: ValueKey(p),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Tx.num.copyWith(
                            color: p == 'off' ? c.muted : c.text,
                            fontWeight: FontWeight.w500,
                            fontFeatures: Tx.tabular,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (hasNews)
            CircleBtn(icon: Lu.bell, tooltip: 'Объявления', dot: unread > 0, onTap: () => showNews(context, app)),
          if (app.shows('profiles') && app.can('profiles'))
            CircleBtn(icon: Lu.plus, tooltip: 'Добавить подписку', onTap: () => addProfileSheet(context, app)),
        ],
      ),
    );
  }
}

// ───────────────────────────── Панель провайдера ─────────────────────────────

/// Логотип провайдера: картинка по https, иначе первая буква названия.
class ProviderLogo extends StatelessWidget {
  const ProviderLogo({super.key, required this.name, this.url, this.size = 52});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final letter = Center(
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
        style: Tx.headline.copyWith(color: c.text, fontSize: size * 0.4),
      ),
    );
    final u = url;
    final svg = u != null && u.toLowerCase().endsWith('.svg');
    Widget child = letter;
    if (u != null) {
      child = svg
          ? SvgPicture.network(
              u,
              fit: BoxFit.contain,
              placeholderBuilder: (_) => letter,
              errorBuilder: (_, _, _) => letter,
            )
          : Image.network(u, fit: BoxFit.cover, errorBuilder: (_, _, _) => letter);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(size * 0.3)),
      clipBehavior: Clip.antiAlias,
      padding: svg ? EdgeInsets.all(size * 0.18) : EdgeInsets.zero,
      child: child,
    );
  }
}

class ProviderPanel extends StatelessWidget {
  const ProviderPanel({super.key, required this.app});
  final AppController app;

  /// Сколько кнопок помещается в ряд вместе с «Ещё»: больше трёх ссылок — две и «Ещё».
  static const _visible = 3;

  /// Кнопки провайдера: главная (пополнить или продлить) выделена, одна ссылка —
  /// одна кнопка, лишнее уходит в «Ещё».
  static List<Widget> _chips(BuildContext context, AppController app) {
    final info = app.info;
    final p = app.policy;
    final alert = app.renewAlert;
    final all = <ProviderLink>[
      if (info?.webPage != null) ProviderLink('Кабинет', info!.webPage!, Lu.circleUserRound),
      if (info?.supportUrl != null) ProviderLink('Поддержка', info!.supportUrl!, Lu.headphones),
      for (final b in p.buttons) ProviderLink(b.text, b.url, b.icon == null ? linkIcon(b.url) : buttonIcon(b.icon)),
    ];
    // Ссылка оплаты уже есть в окне «скоро закончится» — второй такой кнопки не нужно.
    final links = dedupeLinks([if (alert != null) ProviderLink(alert.button, alert.url, Lu.wallet), ...all])
        .skip(alert != null ? 1 : 0)
        .toList();
    final shown = links.length <= _visible ? links : links.take(_visible - 1).toList();
    final rest = links.skip(shown.length).toList();
    return [
      for (final l in shown) ChipBtn(l.text, icon: l.icon, primary: l.primary, onTap: () => openUrl(l.url)),
      if (rest.isNotEmpty) ChipBtn('Ещё', icon: Lu.ellipsis, onTap: () => _more(context, rest)),
    ];
  }

  static Future<void> _more(BuildContext context, List<ProviderLink> links) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.xl),
      child: Group(
        children: [
          for (final l in links)
            Row2(
              l.text,
              icon: l.icon,
              onTap: () {
                Navigator.pop(ctx);
                openUrl(l.url);
              },
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final info = app.info;
    final p = app.policy;
    // Заголовок — profile-title подписки целиком, как в FlClashX и Happ: это и
    // есть название сервиса. brand-name/servicename — только запасной вариант.
    final name = info?.title ?? p.brandName ?? 'Подписка';
    final left = app.daysLeft;
    final total = info?.total ?? 0;
    final used = info?.used ?? 0;
    final share = total > 0 ? used / total : 0.0;
    final announce = (info?.announce?.trim().isNotEmpty ?? false) ? info!.announce!.trim() : p.description;
    final profiles = app.profiles;
    final active = profiles.indexWhere((e) => e.id == app.activeProfileId);
    final daysColor = c.muted;
    final chips = _chips(context, app);
    final meta = [
      if (info?.expire != null) 'до ${dateRu(info!.expire!.toLocal()).substring(0, 5)}',
      if (info?.updatedAt != null) ago(info!.updatedAt),
    ].join(' · ');
    return FxCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProviderLogo(name: name, url: p.brandLogo),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tx.headline.copyWith(color: c.text),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: left == null
                                ? 'бессрочно'
                                : (left <= 0 ? 'подписка истекла' : 'ещё ${daysWord(left)}'),
                            style: TextStyle(color: daysColor),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tx.sub.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ),
              if (profiles.length > 1 && app.shows('profiles'))
                _ProfileSwitch(label: '${active + 1} из ${profiles.length}', onTap: () => profilesSheet(context, app))
              else
                CircleBtn(
                  icon: Lu.refreshCw,
                  tooltip: 'Обновить подписку',
                  size: 36,
                  spin: app.refreshing,
                  onTap: app.refreshing || app.busy ? null : app.refresh,
                ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          Bar(value: total > 0 ? share : 0, color: share > 0.9 ? c.bad : c.accent),
          const SizedBox(height: Sp.sm),
          Row(
            children: [
              Text(
                total > 0 ? '${bytes(used)} из ${bytes(total)}' : 'Безлимитный трафик',
                style: Tx.num.copyWith(color: c.muted, fontSize: 12.5, fontWeight: FontWeight.w400),
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  meta,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.num.copyWith(color: c.muted, fontSize: 12.5, fontWeight: FontWeight.w400),
                ),
              ),
            ],
          ),
          if (announce != null && announce.isNotEmpty) ...[
            const SizedBox(height: Sp.lg),
            _Announce(text: announce, level: p.announceColor, button: p.announceButtonText, url: p.announceButtonUrl),
          ],
          if (chips.isNotEmpty) ...[
            const SizedBox(height: Sp.md),
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: chips),
          ],
        ],
      ),
    );
  }
}

class _ProfileSwitch extends StatelessWidget {
  const _ProfileSwitch({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Container(
      height: 32,
      decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(Rad.pill)),
      child: Press(
        onTap: onTap,
        radius: Rad.pill,
        scale: 0.95,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.sm, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Tx.num.copyWith(color: c.text)),
              const SizedBox(width: Sp.xs),
              Icon(Lu.chevronsUpDown, size: 14, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Постоянное объявление провайдера (announce) или описание.
class _Announce extends StatelessWidget {
  const _Announce({required this.text, this.level, this.button, this.url});
  final String text;
  final String? level;
  final String? button;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final (Color tint, IconData icon) = switch (level) {
      'success' => (c.good, Lu.circleCheck),
      'warning' => (c.warn, Lu.triangleAlert),
      'danger' => (c.bad, Lu.circleAlert),
      _ => (c.muted, Lu.megaphone),
    };
    final plain = level == null || level == 'info';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.md),
      decoration: BoxDecoration(
        color: plain ? c.raised : Color.alphaBlend(tint.withValues(alpha: 0.10), c.raised),
        borderRadius: BorderRadius.circular(Rad.tile),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: tint),
          ),
          const SizedBox(width: Sp.md - 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: Tx.para.copyWith(color: c.text, height: 1.4)),
                if (url != null) ...[
                  const SizedBox(height: Sp.sm),
                  GestureDetector(
                    onTap: () => openUrl(url!),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          button ?? 'Подробнее',
                          style: Tx.sub.copyWith(color: c.text, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 2),
                        Icon(Lu.chevronRight, size: 15, color: c.text),
                      ],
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

// ───────────────────────────── Где я сейчас ─────────────────────────────

class LocationCard extends StatelessWidget {
  const LocationCard({super.key, required this.app, this.onTap});
  final AppController app;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final g = app.mainGroup;
    final path = g == null ? const <String>[] : resolvePath(app.proxies, g.name);
    final leaf = path.isEmpty ? '' : path.last;
    final choice = path.isEmpty ? '' : path.first;
    final ip = app.exitIp;
    final node = app.proxies[leaf];
    var title = app.running ? 'Загружаем серверы…' : 'Серверы появятся после обновления';
    var sub = '';
    String? cc;
    if (g != null) {
      title = withoutFlag(leaf.isEmpty ? choice : leaf);
      cc = countryCode(leaf) ?? countryCode(choice);
      final proto = node == null ? '' : _proto(node.type);
      if (app.running && ip != null) {
        // Название сервера остаётся заголовком, внешний адрес и его страна — строкой ниже.
        sub = ['IP ${ip.ip}', if (ip.country != null) ip.country!].join(' · ');
      } else {
        sub = [g.name, if (proto.isNotEmpty) proto].join(' · ');
      }
    }
    final running = app.running;
    return FxCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Press(
            onTap: onTap,
            radius: Rad.card,
            scale: 0.99,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.md, Sp.lg),
              child: Row(
                children: [
                  AnimatedSwitcher(
                    duration: Dur.base,
                    transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                    child: cc != null
                        ? Flag(cc, key: ValueKey(cc), size: 40)
                        : ServerMark(key: const ValueKey('none'), name: '', size: 40, isGroup: true),
                  ),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedSwitcher(
                          duration: Dur.base,
                          layoutBuilder: (cur, prev) =>
                              Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
                          child: Text(
                            title,
                            key: ValueKey(title),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Tx.body.copyWith(color: c.text, fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (sub.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Tx.num.copyWith(color: c.muted, fontWeight: FontWeight.w400),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (g != null)
                    PingBadge(ms: app.delay(g.name), testing: app.isPinging(g.name), onTap: () => app.ping(g.name)),
                  if (onTap != null) Icon(Lu.chevronRight, size: 18, color: c.faint),
                ],
              ),
            ),
          ),
          // Раскрытие графиков зависит только от «подключено». AnimatedSize здесь
          // перезапускал анимацию на каждом обновлении скорости (раз в секунду)
          // и держал экран в постоянной перерисовке.
          ClipRect(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: running ? 1 : 0),
              duration: Dur.slow,
              curve: Dur.out,
              builder: (context, v, child) => v == 0
                  ? const SizedBox(width: double.infinity)
                  : Align(alignment: Alignment.topCenter, heightFactor: v, child: child),
              child: RepaintBoundary(
                child: Column(
                  children: [
                    Divider(height: 1, color: c.line),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _SpeedPane(
                              label: 'Загрузка',
                              icon: Lu.arrowDown,
                              value: app.speed.down,
                              total: app.sessionDown,
                              history: app.downHistory,
                              color: c.chartDown,
                              left: true,
                            ),
                          ),
                          VerticalDivider(width: 1, color: c.line),
                          Expanded(
                            child: _SpeedPane(
                              label: 'Отдача',
                              icon: Lu.arrowUp,
                              value: app.speed.up,
                              total: app.sessionUp,
                              history: app.upHistory,
                              color: c.chartUp,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _proto(String type) => switch (type.toLowerCase()) {
    'vless' => 'VLESS',
    'vmess' => 'VMess',
    'trojan' => 'Trojan',
    'hysteria2' => 'Hysteria 2',
    'hysteria' => 'Hysteria',
    'tuic' => 'TUIC',
    'shadowsocks' || 'ss' => 'Shadowsocks',
    'wireguard' => 'WireGuard',
    'anytls' => 'AnyTLS',
    'direct' => 'Напрямую',
    _ => type,
  };
}

class _SpeedPane extends StatelessWidget {
  const _SpeedPane({
    required this.label,
    required this.icon,
    required this.value,
    required this.total,
    required this.history,
    required this.color,
    this.left = false,
  });
  final String label;
  final IconData icon;
  final int value;
  final int total;
  final List<int> history;
  final Color color;
  final bool left;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final (n, unit) = speedParts(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md + 2, Sp.lg, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 13, color: c.muted),
                  const SizedBox(width: Sp.xs),
                  Text(label.toUpperCase(), style: Tx.label.copyWith(color: c.muted, fontSize: 10.5)),
                ],
              ),
              const SizedBox(height: Sp.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(n, style: Tx.display.copyWith(color: c.text, fontSize: 26)),
                  const SizedBox(width: Sp.xs),
                  Text(unit, style: Tx.sub.copyWith(color: c.muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'всего ${bytes(total)}',
                style: Tx.num.copyWith(color: c.muted, fontSize: 12, fontWeight: FontWeight.w400),
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.sm),
        ClipRRect(
          borderRadius: BorderRadius.only(
            bottomLeft: Radius.circular(left ? Rad.card : 0),
            bottomRight: Radius.circular(left ? 0 : Rad.card),
          ),
          child: Sparkline(values: history, color: color, height: 44),
        ),
      ],
    );
  }
}

// ───────────────────────────── Объявления ─────────────────────────────

class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.app, required this.item, this.inSheet = false});
  final AppController app;
  final NewsItem item;
  final bool inSheet;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final unread = app.isUnread(item);
    final tint = switch (item.level) {
      'success' => c.good,
      'warning' => c.warn,
      'danger' => c.bad,
      _ => c.accent,
    };
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: Dur.base,
              margin: EdgeInsets.only(top: 7, right: unread ? Sp.sm : 0),
              width: unread ? 6 : 0,
              height: 6,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            ),
            Expanded(
              child: Text(
                item.title,
                style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
              ),
            ),
            if (item.date != null) ...[
              const SizedBox(width: Sp.sm),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(agoShort(item.date), style: Tx.num.copyWith(color: c.faint, fontSize: 12)),
              ),
            ],
            const SizedBox(width: Sp.xs),
            SizedBox(
              width: 28,
              height: 24,
              child: Press(
                onTap: () {
                  HapticFeedback.lightImpact();
                  app.dismissNews(item);
                },
                radius: Rad.small,
                scale: 0.9,
                semantics: 'Скрыть',
                child: Icon(Lu.x, size: 15, color: c.faint),
              ),
            ),
          ],
        ),
        if (item.text.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(item.text, style: Tx.para.copyWith(color: c.muted)),
        ],
        if (item.url != null) ...[
          const SizedBox(height: Sp.md),
          Btn(
            item.button ?? 'Подробнее',
            height: 36,
            icon: Lu.externalLink,
            onTap: () {
              app.markNewsRead([item]);
              openUrl(item.url!);
            },
          ),
        ],
      ],
    );
    return Dismissible(
      key: ValueKey('news-${item.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => app.dismissNews(item),
      background: const SizedBox(),
      child: inSheet
          ? Tile(padding: const EdgeInsets.all(Sp.lg), onTap: () => app.markNewsRead([item]), child: body)
          : FxCard(onTap: () => app.markNewsRead([item]), child: body),
    );
  }
}

/// Все объявления: открытие отмечает их прочитанными.
Future<void> showNews(BuildContext context, AppController app) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => ListenableBuilder(
      listenable: app,
      builder: (ctx, _) {
        final c = ctx.fx;
        final items = app.news;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.xl),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
                child: Text('Объявления', style: Tx.headline.copyWith(color: c.text)),
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.xxl),
                  child: Text(
                    'Новых объявлений нет',
                    textAlign: TextAlign.center,
                    style: Tx.para.copyWith(color: c.muted),
                  ),
                ),
              for (final (i, n) in items.indexed) ...[
                if (i > 0) const SizedBox(height: Sp.sm),
                NewsCard(app: app, item: n, inSheet: true),
              ],
            ],
          ),
        );
      },
    ),
  );
  app.markNewsRead();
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

  Future<void> _scan() async {
    final text = await scanQr(context);
    if (text == null || !mounted) return;
    setState(() => _url.text = text);
    await widget.app.importSubscription(text);
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final text = d?.text?.trim();
    if (text == null || text.isEmpty) return;
    setState(() => _url.text = text);
    await widget.app.importSubscription(text);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final busy = widget.app.busy;
    final anim = widget.app.animations;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 3),
              Appear(
                enabled: anim,
                child: Center(
                  child: SvgPicture.asset(
                    c.dark ? 'assets/brand/logo.svg' : 'assets/brand/logo-light.svg',
                    width: 88,
                    height: 88,
                  ),
                ),
              ),
              const SizedBox(height: Sp.xl),
              Appear(
                index: 1,
                enabled: anim,
                child: Text(
                  'FixError',
                  textAlign: TextAlign.center,
                  style: Tx.title.copyWith(color: c.text, fontSize: 30),
                ),
              ),
              const SizedBox(height: Sp.sm),
              Appear(
                index: 2,
                enabled: anim,
                child: Text(
                  'Добавьте подписку от вашего VPN-провайдера. Ссылку дают в боте, личном кабинете или письме.',
                  textAlign: TextAlign.center,
                  style: Tx.para.copyWith(color: c.muted, fontSize: 15),
                ),
              ),
              const Spacer(flex: 2),
              Appear(
                index: 3,
                enabled: anim,
                child: Btn(
                  'Вставить из буфера',
                  icon: Lu.clipboardPaste,
                  kind: BtnKind.primary,
                  height: 56,
                  expand: true,
                  busy: busy,
                  onTap: _paste,
                ),
              ),
              if (canScanQr) ...[
                const SizedBox(height: Sp.sm),
                Appear(
                  index: 3,
                  enabled: anim,
                  child: Btn(
                    'Сканировать QR-код',
                    icon: Lu.qrCode,
                    kind: BtnKind.tonal,
                    height: 52,
                    expand: true,
                    onTap: busy ? null : _scan,
                  ),
                ),
              ],
              const SizedBox(height: Sp.md),
              Appear(
                index: 4,
                enabled: anim,
                child: TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (v) => widget.app.importSubscription(v),
                  style: Tx.body.copyWith(color: c.text),
                  decoration: InputDecoration(
                    hintText: 'или вставьте ссылку https://…',
                    prefixIcon: const Icon(Lu.link, size: 18),
                    suffixIcon: IconButton(
                      tooltip: 'Подключить',
                      icon: Icon(Lu.arrowRight, size: 18, color: c.text),
                      onPressed: busy ? null : () => widget.app.importSubscription(_url.text),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Rad.pill),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Rad.pill),
                      borderSide: BorderSide(color: c.accent.withValues(alpha: 0.5)),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: 18),
                  ),
                ),
              ),
              const SizedBox(height: Sp.lg),
              Text(
                'Приложение подключается только к вашему провайдеру',
                textAlign: TextAlign.center,
                style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Окно «скоро закончится»: срок подписки или трафик. Пороги задаёт провайдер.
class RenewCard extends StatelessWidget {
  const RenewCard({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final a = app.renewAlert;
    if (a == null) return const SizedBox.shrink();
    return FxCard(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(a.traffic ? Lu.activity : Lu.clock, size: 20, color: c.accent),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  a.title,
                  style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.xs),
          Text(a.text, style: Tx.sub.copyWith(color: c.muted)),
          const SizedBox(height: Sp.md),
          Btn(a.button, icon: Lu.wallet, kind: BtnKind.primary, expand: true, onTap: () => openUrl(a.url)),
        ],
      ),
    );
  }
}

/// Вышла новая версия приложения: скачать и установить.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final u = app.appUpdate;
    if (u == null) return const SizedBox.shrink();
    final p = app.updateProgress;
    final note = app.updateNote;
    final notes = u.notes.trim();
    return FxCard(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Lu.hardDriveDownload, size: 20, color: c.accent),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  'Доступно обновление',
                  style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.xs),
          Text(
            notes.isEmpty ? AppController.updateTitle(u) : '${AppController.updateTitle(u)}. $notes',
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: Tx.sub.copyWith(color: c.muted),
          ),
          if (p != null) ...[
            const SizedBox(height: Sp.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(Rad.pill),
              child: LinearProgressIndicator(
                value: p <= 0 ? null : p,
                minHeight: 6,
                color: c.accent,
                backgroundColor: c.raised,
              ),
            ),
          ],
          if (note != null) ...[const SizedBox(height: Sp.sm), Text(note, style: Tx.sub.copyWith(color: c.text))],
          const SizedBox(height: Sp.md),
          Row(
            children: [
              Expanded(
                child: Btn(
                  p == null ? 'Обновить' : (p >= 1 ? 'Устанавливаем…' : 'Скачиваем ${(p * 100).round()}%'),
                  icon: Lu.download,
                  kind: BtnKind.primary,
                  expand: true,
                  busy: p != null,
                  onTap: p == null ? app.installAppUpdate : null,
                ),
              ),
              const SizedBox(width: Sp.sm),
              Btn('Позже', kind: BtnKind.ghost, onTap: p == null ? app.skipAppUpdate : null),
            ],
          ),
        ],
      ),
    );
  }
}
