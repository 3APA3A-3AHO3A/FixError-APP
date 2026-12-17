import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../subscription.dart';
import '../update.dart' show appBuild;
import 'controller.dart';
import 'home_page.dart' show openUrl;
import 'icons.dart';
import 'network_page.dart';
import 'profiles_page.dart';
import 'split_page.dart';
import 'theme.dart';
import 'tools_pages.dart';
import 'widgets.dart';

void _open(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

/// Подстраница, которая перестраивается вместе с состоянием приложения.
Widget _live(AppController app, Widget Function() build) =>
    ListenableBuilder(listenable: app, builder: (_, _) => build());

/// Выбор из списка в нижнем листе.
Future<T?> pickSheet<T>(BuildContext context, String title, List<(T, String)> items, T current) {
  return fxSheet<T>(
    context,
    builder: (ctx) {
      final c = ctx.fx;
      return Padding(
        padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
              child: Text(title, style: Tx.headline.copyWith(color: c.text)),
            ),
            Group(
              children: [
                for (final (v, label) in items)
                  Row2(
                    label,
                    chevron: false,
                    onTap: () => Navigator.pop(ctx, v),
                    trailing: v == current ? Icon(Lu.check, size: 18, color: c.accent) : null,
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

String hoursLabel(int h) => h <= 0 ? 'Выкл.' : (h % 24 == 0 ? '${h ~/ 24} сут' : '$h ч');

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final p = app.policy;
    final split = app.split;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.page, 0, Sp.page, 120),
      children: [
        const PageHeader('Настройки'),
        if (app.shows('profiles') || app.shows('subscription')) ...[
          const SectionLabel('Подписка', padding: EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, Sp.sm)),
          Group(
            children: [
              Row2(
                'Подписки',
                icon: Lu.layers,
                value: '${app.profiles.length}',
                locked: !app.can('profiles'),
                onTap: () => _open(context, ProfilesPage(app: app)),
              ),
              Row2(
                'Обновить сейчас',
                icon: Lu.refreshCw,
                value: app.refreshing ? 'обновляем…' : ago(app.info?.updatedAt),
                chevron: false,
                onTap: app.busy || app.refreshing ? null : app.refresh,
              ),
            ],
          ),
        ],
        const SectionLabel('Подключение'),
        Group(
          children: [
            Row2(
              'Подключаться при запуске',
              icon: Lu.zap,
              locked: !app.can('auto-connect'),
              trailing: Toggle(value: app.autoConnect, onChanged: app.can('auto-connect') ? app.setAutoConnect : null),
            ),
            if (Platform.isWindows) ...[
              Row2(
                'Запускать вместе с Windows',
                icon: Lu.monitor,
                subtitle: 'Сразу в трей, без окна',
                trailing: Toggle(value: app.autostart, onChanged: app.setAutostart),
              ),
              Row2(
                'Способ подключения',
                icon: Lu.network,
                value: app.winMode == 'proxy' ? 'Системный прокси' : 'Весь компьютер',
                onTap: () async {
                  final v = await pickSheet(context, 'Способ подключения', const [
                    ('tun', 'Весь компьютер (TUN)'),
                    ('proxy', 'Системный прокси'),
                  ], app.winMode);
                  if (v != null) await app.setWinMode(v);
                },
              ),
            ],
            // На Windows приложения для раздельного туннеля не выбираются (только Android).
            if (app.shows('split') && !Platform.isWindows)
              Row2(
                'Раздельный туннель',
                icon: Lu.split,
                value: split.mode == 'off' || split.apps.isEmpty
                    ? 'Выкл.'
                    : (split.mode == 'only' ? 'Только ${split.apps.length}' : 'Кроме ${split.apps.length}'),
                locked: !app.can('split'),
                onTap: () => _open(context, SplitPage(app: app)),
              ),
            if (app.shows('update'))
              Row2(
                'Автообновление',
                icon: Lu.refreshCw,
                value: hoursLabel(app.updateHours),
                locked: !app.can('update'),
                onTap: !app.can('update')
                    ? null
                    : () async {
                        final v = await pickSheet(context, 'Обновлять подписку', [
                          for (final h in const [1, 3, 6, 12, 24, 0])
                            (h, h == 0 ? 'Не обновлять' : 'Раз в ${hoursLabel(h)}'),
                        ], app.updateHours);
                        if (v != null) app.setUpdateHours(v);
                      },
              ),
            // Фоновая проверка уведомлений провайдера пока есть только на Android.
            if (!Platform.isWindows)
              Row2(
                'Уведомления провайдера',
                icon: Lu.bell,
                trailing: Toggle(value: app.notify, onChanged: app.setNotify),
              ),
          ],
        ),
        if (app.shows('network') || app.shows('connections') || app.shows('log')) ...[
          const SectionLabel('Инструменты'),
          Group(
            children: [
              if (app.shows('network'))
                Row2(
                  'Сеть',
                  icon: Lu.globe,
                  subtitle: 'Куда идёт трафик: страны, сайты, VPN или напрямую',
                  onTap: () => _open(context, NetworkPage(app: app)),
                ),
              if (app.shows('connections') || app.shows('log'))
                Row2(
                  'Для продвинутых',
                  icon: Lu.listTree,
                  subtitle: 'Соединения, правила, DNS, журнал',
                  onTap: () => _open(context, AdvancedPage(app: app)),
                ),
            ],
          ),
        ],
        const SectionLabel('Приложение'),
        Group(
          children: [
            Row2(
              'Тема',
              icon: Lu.palette,
              value: switch (app.themeMode) {
                'light' => 'Светлая',
                'system' => 'Как в системе',
                _ => 'Тёмная',
              },
              onTap: () => _open(context, ThemePage(app: app)),
            ),
            Row2(
              'Ресурсы',
              icon: Lu.database,
              value: 'geo-файлы',
              onTap: () => _open(context, ResourcesPage(app: app)),
            ),
            Row2(
              'Общие',
              icon: Lu.slidersHorizontal,
              onTap: () => _open(context, GeneralPage(app: app)),
            ),
            Row2('О программе', icon: Lu.info, value: appVersion, onTap: () => _about(context)),
          ],
        ),
        if (p.lock.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.md, Sp.xs, 0),
            child: Row(
              children: [
                Icon(Lu.lock, size: 13, color: context.fx.faint),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Значком замка отмечено то, что задал провайдер',
                    style: Tx.sub.copyWith(color: context.fx.muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static const docsUrl = 'https://fixerror-app.gitbook.io/docs';

  void _about(BuildContext context) {
    fxSheet<void>(
      context,
      builder: (ctx) {
        final c = ctx.fx;
        return Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(c.dark ? 'assets/brand/logo.svg' : 'assets/brand/logo-light.svg', width: 64, height: 64),
              const SizedBox(height: Sp.md),
              Text('FixError', style: Tx.headline.copyWith(color: c.text)),
              const SizedBox(height: 2),
              Text(
                'Версия $appVersion${appBuild > 0 ? ' ($appBuild)' : ''} · ядро Prizrak-Core $coreVersion',
                style: Tx.sub.copyWith(color: c.muted),
              ),
              const SizedBox(height: Sp.lg),
              Text(
                'Приложение подключается только к вашему провайдеру. Ядро Prizrak-Core распространяется по GPL-3.0.',
                textAlign: TextAlign.center,
                style: Tx.para.copyWith(color: c.muted),
              ),
              const SizedBox(height: Sp.xl),
              if (app.canSelfUpdate) ...[_UpdateCheck(app: app), const SizedBox(height: Sp.sm)],
              Btn('Документация', icon: Lu.circleHelp, expand: true, onTap: () => openUrl(docsUrl)),
              const SizedBox(height: Sp.sm),
              Btn(
                'Лицензии',
                icon: Lu.fileText,
                expand: true,
                onTap: () => showLicensePage(context: ctx, applicationName: 'FixError', applicationVersion: appVersion),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── Тема ─────────────────────────

class ThemePage extends StatelessWidget {
  const ThemePage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => _live(app, () {
    final c = context.fx;
    final brand = app.policy.brandColor;
    Widget check(bool on) => AnimatedScale(
      scale: on ? 1 : 0,
      duration: Dur.base,
      curve: Curves.easeOutBack,
      child: Icon(Lu.check, size: 18, color: c.accent),
    );
    return SubPage(
      title: 'Тема',
      children: [
        const SectionLabel('Оформление', padding: EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, Sp.sm)),
        Group(
          children: [
            for (final (v, label, icon) in const [
              ('system', 'Как в системе', Lu.monitor),
              ('light', 'Светлая', Lu.sun),
              ('dark', 'Тёмная', Lu.moon),
            ])
              Row2(
                label,
                icon: icon,
                chevron: false,
                onTap: () => app.setThemeMode(v),
                trailing: check(app.themeMode == v),
              ),
          ],
        ),
        const SectionLabel('Тёмная тема'),
        Group(
          children: [
            Row2('Графит', chevron: false, onTap: () => app.setOled(false), trailing: check(!app.oled)),
            Row2('Чисто чёрная (OLED)', chevron: false, onTap: () => app.setOled(true), trailing: check(app.oled)),
          ],
        ),
        const SectionLabel('Акцент'),
        FxCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Sp.md,
                runSpacing: Sp.md,
                children: [
                  for (final (i, (dark, light)) in FxColors.accents.indexed)
                    _Swatch(
                      color: c.dark ? dark : light,
                      selected: app.accent == null
                          ? (i == 0 && (brand == null || !app.providerColor))
                          : app.accent == dark.toARGB32(),
                      onTap: () => app.setAccent(i == 0 ? null : dark.toARGB32()),
                    ),
                ],
              ),
              if (brand != null) ...[
                const SizedBox(height: Sp.lg),
                Row(
                  children: [
                    Icon(Lu.lock, size: 13, color: c.faint),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Цвет провайдера', style: Tx.sub.copyWith(color: c.muted)),
                    ),
                    Toggle(
                      value: app.providerColor && app.accent == null,
                      onChanged: (v) {
                        app.setProviderColor(v);
                        if (v) app.setAccent(null);
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SectionLabel('Движение'),
        Group(
          children: [
            Row2(
              'Анимации',
              icon: Lu.activity,
              subtitle: 'Появление блоков и переходы',
              trailing: Toggle(value: app.animations, onChanged: app.setAnimations),
            ),
          ],
        ),
      ],
    );
  });
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.onTap});
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: Dur.base,
        curve: Dur.out,
        width: 40,
        height: 40,
        padding: EdgeInsets.all(selected ? 4 : 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? c.text : Colors.transparent, width: 1.5),
        ),
        child: Container(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

// ───────────────────────── Общие ─────────────────────────

class GeneralPage extends StatelessWidget {
  const GeneralPage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => _live(app, () {
    final c = context.fx;
    return SubPage(
      title: 'Общие',
      children: [
        const SectionLabel('Маршрутизация', padding: EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, Sp.sm)),
        Group(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const IconBox(Lu.route),
                      const SizedBox(width: Sp.md + 4),
                      Expanded(
                        child: Text('Режим', style: Tx.body.copyWith(color: c.text)),
                      ),
                      if (!app.can('mode')) Icon(Lu.lock, size: 15, color: c.faint),
                    ],
                  ),
                  const SizedBox(height: Sp.md),
                  Segmented<String>(
                    items: const [('rule', 'По правилам'), ('global', 'Всё через VPN'), ('direct', 'Напрямую')],
                    value: app.mode,
                    onChanged: app.can('mode') ? app.setMode : null,
                  ),
                  const SizedBox(height: Sp.sm),
                  Text(switch (app.mode) {
                    'global' => 'Весь трафик идёт через выбранный сервер, правила провайдера не действуют.',
                    'direct' => 'VPN включён, но трафик идёт напрямую. Для проверки.',
                    _ => 'Правила провайдера решают, что идёт через VPN, а что напрямую.',
                  }, style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Row2(
              'DNS',
              icon: Lu.globeLock,
              value: app.dns == 'provider' ? 'Провайдер' : app.dns,
              locked: !app.can('dns'),
              onTap: !app.can('dns')
                  ? null
                  : () async {
                      final v = await pickSheet(context, 'DNS-серверы', [
                        ('provider', 'Как у провайдера'),
                        for (final k in dnsPresets.keys) (k, '$k (DoH)'),
                      ], app.dns);
                      if (v != null) await app.setDns(v);
                    },
            ),
            Row2(
              'Сниффер доменов',
              icon: Lu.scanSearch,
              subtitle: 'Определять сайт по трафику',
              trailing: Toggle(value: app.sniffer, onChanged: app.setSniffer),
            ),
          ],
        ),
        const SectionLabel('Сеть'),
        Group(
          children: [
            // На Android работает только gVisor: ядро — отдельный процесс, исключённый
            // из VPN, и стеки system/mixed не поднимают свой слушатель на адресе TUN.
            if (!Platform.isAndroid && app.winMode != 'proxy')
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
                child: Row(
                  children: [
                    const IconBox(Lu.network),
                    const SizedBox(width: Sp.md + 4),
                    Expanded(
                      child: Text('Стек TUN', style: Tx.body.copyWith(color: c.text)),
                    ),
                    SizedBox(
                      width: 186,
                      child: Segmented<String>(
                        dense: true,
                        items: const [('gvisor', 'gVisor'), ('system', 'System'), ('mixed', 'Mixed')],
                        value: app.stack,
                        onChanged: app.setStack,
                      ),
                    ),
                  ],
                ),
              ),
            Row2(
              'IPv6',
              icon: Lu.cable,
              trailing: Toggle(value: app.ipv6, onChanged: app.setIpv6),
            ),
            Row2(
              'Доступ из локальной сети',
              icon: Lu.wifi,
              subtitle: app.lan ? 'Прокси на порту 7890 для других устройств' : null,
              locked: !app.can('lan'),
              trailing: Toggle(value: app.lan, onChanged: app.can('lan') ? app.setLan : null),
            ),
            if (app.lan && app.lanAuth != null)
              Row2(
                'Логин и пароль прокси',
                icon: Lu.lock,
                subtitle: app.lanAuth!.replaceFirst(':', ' · '),
                chevron: false,
                trailing: Icon(Lu.copy, size: 18, color: context.fx.muted),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: app.lanAuth!));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('Логин:пароль скопированы')));
                  }
                },
              ),
          ],
        ),
        const SectionLabel('Проверка'),
        Group(
          children: [
            Row2(
              'Адрес проверки пинга',
              icon: Lu.link,
              value: Uri.tryParse(app.testUrl)?.host ?? app.testUrl,
              locked: !app.can('ping-url'),
              onTap: !app.can('ping-url') ? null : () => _editTestUrl(context),
            ),
            Row2(
              'Тайм-аут',
              icon: Lu.timer,
              value: '${app.testTimeout} с',
              onTap: () async {
                final v = await pickSheet(context, 'Тайм-аут проверки', [
                  for (final s in const [2, 3, 5, 8, 10]) (s, '$s с'),
                ], app.testTimeout);
                if (v != null) app.setTestTimeout(v);
              },
            ),
            Row2(
              'Внешний IP',
              icon: Lu.globe,
              subtitle: 'Через VPN, сервис ipwho.is',
              trailing: Toggle(value: app.showExitIp, onChanged: app.setShowExitIp),
            ),
          ],
        ),
        const SizedBox(height: Sp.xl),
        Row(
          children: [
            Expanded(
              child: Btn(
                'Как у провайдера',
                icon: Lu.undo2,
                expand: true,
                onTap: () => _confirmReset(context, all: false),
              ),
            ),
            const SizedBox(width: Sp.sm),
            Expanded(
              child: Btn(
                'Сбросить всё',
                icon: Lu.trash2,
                kind: BtnKind.danger,
                expand: true,
                onTap: () => _confirmReset(context, all: true),
              ),
            ),
          ],
        ),
        if (app.running) ...[
          const SizedBox(height: Sp.md),
          Text(
            'Режим меняется сразу, остальное — через перезагрузку конфига без разрыва.',
            textAlign: TextAlign.center,
            style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
          ),
        ],
      ],
    );
  });

  Future<void> _editTestUrl(BuildContext context) async {
    final ctl = TextEditingController(text: app.testUrl);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final c = ctx.fx;
        return Padding(
          padding: EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Адрес проверки пинга', style: Tx.headline.copyWith(color: c.text)),
              const SizedBox(height: Sp.md),
              TextField(
                controller: ctl,
                keyboardType: TextInputType.url,
                style: Tx.body.copyWith(color: c.text),
              ),
              const SizedBox(height: Sp.lg),
              Btn('Сохранить', kind: BtnKind.primary, expand: true, height: 48, onTap: () => Navigator.pop(ctx, true)),
              const SizedBox(height: Sp.sm),
              Btn(
                'Как у провайдера',
                kind: BtnKind.ghost,
                expand: true,
                onTap: () {
                  ctl.text = '';
                  Navigator.pop(ctx, true);
                },
              ),
            ],
          ),
        );
      },
    );
    if (ok == true) app.setTestUrl(ctl.text.trim().isEmpty ? null : ctl.text);
  }

  Future<void> _confirmReset(BuildContext context, {required bool all}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(all ? 'Сбросить все настройки?' : 'Вернуть настройки провайдера?'),
        content: Text(
          all
              ? 'Тема, раздельный туннель и настройки ядра вернутся к начальным. Подписки останутся.'
              : 'Режим, DNS, сниффер, стек, IPv6 и проверка вернутся к тому, что задал провайдер.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(all ? 'Сбросить' : 'Вернуть')),
        ],
      ),
    );
    if (ok != true) return;
    all ? await app.resetAll() : await app.resetCore();
  }
}

// ───────────────────────── Ресурсы ─────────────────────────

class ResourcesPage extends StatelessWidget {
  const ResourcesPage({super.key, required this.app});
  final AppController app;

  Future<void> _updateGeo(BuildContext context) async {
    final m = await app.updateGeo();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 5)));
    }
  }

  @override
  Widget build(BuildContext context) => _live(app, () {
    final c = context.fx;
    final files = app.geoFiles;
    return SubPage(
      title: 'Ресурсы',
      children: [
        const SectionLabel('Обновление', padding: EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, Sp.sm)),
        Group(
          children: [
            Row2(
              'Автообновление',
              icon: Lu.refreshCw,
              trailing: Toggle(value: app.geoAuto, onChanged: app.setGeoAuto),
            ),
            Row2(
              'Интервал',
              icon: Lu.timer,
              value: hoursLabel(app.geoHours),
              onTap: !app.geoAuto
                  ? null
                  : () async {
                      final v = await pickSheet(context, 'Обновлять geo-файлы', [
                        for (final h in const [12, 24, 72, 168]) (h, 'Раз в ${hoursLabel(h)}'),
                      ], app.geoHours);
                      if (v != null) await app.setGeoHours(v);
                    },
            ),
          ],
        ),
        SectionLabel(
          'Geo-файлы',
          action: app.geoUpdating ? 'Обновляем…' : 'Обновить все',
          onAction: app.geoUpdating ? null : () => _updateGeo(context),
        ),
        Group(
          children: [
            for (final f in files)
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.md, Sp.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.name, style: Tx.body.copyWith(color: c.text)),
                          const SizedBox(height: 2),
                          Text(
                            f.at == null ? 'не скачан' : ago(f.at),
                            style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    if (f.size > 0) Text(bytes(f.size), style: Tx.num.copyWith(color: c.muted)),
                    const SizedBox(width: Sp.sm),
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: Container(
                        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(Rad.small)),
                        child: Press(
                          onTap: app.geoUpdating ? null : () => _updateGeo(context),
                          radius: Rad.small,
                          scale: 0.9,
                          semantics: 'Обновить',
                          child: app.geoUpdating
                              ? Spin(child: Icon(Lu.refreshCw, size: 15, color: c.muted))
                              : Icon(Lu.refreshCw, size: 15, color: c.muted),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: Sp.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
          child: Text(
            'Базы доменов и адресов для правил вида GEOSITE и GEOIP. Ядро скачивает их само, когда правила подписки их используют; кнопкой можно скачать заранее.',
            style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
          ),
        ),
      ],
    );
  });
}

/// «Проверить обновления» в окне «О программе»: итог пишется прямо под кнопкой
/// (снэкбар прятался под шторкой).
class _UpdateCheck extends StatefulWidget {
  const _UpdateCheck({required this.app});
  final AppController app;

  @override
  State<_UpdateCheck> createState() => _UpdateCheckState();
}

class _UpdateCheckState extends State<_UpdateCheck> {
  String? _result;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final app = widget.app;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final u = app.appUpdate;
        final p = app.updateProgress;
        // Нашлась новая версия — вместо проверки сразу предлагаем поставить.
        final String? line = u == null ? _result : (app.updateNote ?? 'Доступна ${AppController.updateTitle(u)}');
        return Column(
          children: [
            AnimatedSwitcher(
              duration: Dur.base,
              child: u != null
                  ? Btn(
                      p == null ? 'Установить обновление' : 'Скачивание ${(p * 100).round()}%',
                      key: const ValueKey('install'),
                      icon: Lu.hardDriveDownload,
                      kind: BtnKind.primary,
                      expand: true,
                      busy: p != null,
                      onTap: p == null ? app.installAppUpdate : null,
                    )
                  : Btn(
                      'Проверить обновления',
                      key: const ValueKey('check'),
                      icon: Lu.refreshCw,
                      expand: true,
                      busy: _busy || app.updateChecking,
                      onTap: _busy || app.updateChecking
                          ? null
                          : () async {
                              setState(() => _busy = true);
                              final m = await app.checkAppUpdate();
                              if (mounted) {
                                setState(() {
                                  _busy = false;
                                  _result = m;
                                });
                              }
                            },
                    ),
            ),
            if (line != null) ...[
              const SizedBox(height: Sp.xs),
              Text(
                line,
                textAlign: TextAlign.center,
                style: Tx.sub.copyWith(color: c.muted),
              ),
            ],
          ],
        );
      },
    );
  }
}
