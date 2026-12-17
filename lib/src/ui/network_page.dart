import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core.dart';
import '../net_stats.dart';
import 'controller.dart';
import 'icons.dart';
import 'theme.dart';
import 'tools_pages.dart';
import 'widgets.dart';
import 'world_map.dart';

void _open(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Название выхода для людей: DIRECT → «Напрямую», без флага в начале.
String exitLabel(String exit) => isDirectExit(exit)
    ? 'Напрямую'
    : isBlockExit(exit)
    ? 'Заблокировано'
    : withoutFlag(exit);

int _sum(List<CountryStat> l) => l.fold(0, (a, x) => a + x.bytes);

// ───────────────────────── Сеть ─────────────────────────

/// Сводка сеанса VPN: трафик, карта стран, через VPN и напрямую, сайты.
class NetworkPage extends StatefulWidget {
  const NetworkPage({super.key, required this.app});
  final AppController app;

  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> with Tracked {
  @override
  AppController get trackedApp => widget.app;
  World? _world = World.cached;
  bool? _geoReady;

  @override
  void initState() {
    super.initState();
    World.load().then((w) {
      if (mounted) setState(() => _world = w);
    });
    final geo = widget.app.conns.geo?.call();
    if (geo != null) {
      geo.open().then((db) {
        if (mounted) setState(() => _geoReady = db != null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final app = widget.app;
    final st = tracker.stats;
    final top = st.top(limit: 6);
    final countries = st.countries();
    final split = st.vpnBytes + st.directBytes;
    final vpnShare = split == 0 ? 0.0 : st.vpnBytes / split;
    final vpnExit = top.where((s) => s.viaVpn).map((s) => s.exit).firstOrNull;
    final hasData = st.sites.isNotEmpty;
    final since = st.since?.toLocal();
    return SubPage(
      title: 'Сеть',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
          child: Text(
            since == null
                ? 'Сводка копится, пока VPN включён'
                : app.running
                ? 'С подключения в ${_hhmm(since)}'
                : 'Последний сеанс, с ${_hhmm(since)}',
            style: Tx.sub.copyWith(color: c.muted),
          ),
        ),
        _CheckField(onTap: app.running ? () => showSiteCheck(context, app) : null),
        const SizedBox(height: Sp.md),
        if (!app.running && !hasData)
          const EmptyNote(icon: Lu.globe, text: 'Сводка появится, когда VPN включён')
        else ...[
          FxCard(
            padding: const EdgeInsets.all(Sp.sm),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _Stat('Получено', bytes(tracker.totalDown), Lu.arrowDown)),
                    const SizedBox(width: Sp.sm),
                    Expanded(child: _Stat('Отдано', bytes(tracker.totalUp), Lu.arrowUp)),
                  ],
                ),
                const SizedBox(height: Sp.sm),
                Row(
                  children: [
                    Expanded(child: _Stat('Соединения', '${tracker.active.length}', Lu.cable)),
                    const SizedBox(width: Sp.sm),
                    Expanded(child: _Stat('Сайты', '${st.sites.length}', Lu.globe)),
                  ],
                ),
              ],
            ),
          ),
          if (_world != null) ...[
            const SectionLabel('Куда идёт трафик на карте'),
            FxCard(
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.lg, Sp.md, Sp.lg),
              child: Column(
                children: [
                  WorldMap(
                    shapes: _world!.shapes,
                    values: {for (final x in countries) x.code: x.bytes / countries.first.bytes},
                    onCountry: (cc) {
                      final x = countries.where((e) => e.code == cc).firstOrNull;
                      if (x != null) showCountry(context, x, _world!);
                    },
                  ),
                  const SizedBox(height: Sp.lg),
                  if (countries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
                      child: Text(switch (_geoReady) {
                        null => 'Загружаем базу стран…',
                        false => 'Не удалось загрузить базу стран, попробуем позже',
                        true => 'Определяем страны сайтов…',
                      }, style: Tx.sub.copyWith(color: c.muted)),
                    ),
                  for (final x in countries.take(4))
                    _CountryRow(x, _world!, share: x.bytes / countries.first.bytes, total: _sum(countries)),
                  if (countries.length > 4)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Press(
                        onTap: () => _open(context, CountriesPage(app: app, world: _world!)),
                        radius: Rad.small,
                        child: Padding(
                          padding: const EdgeInsets.all(Sp.xs),
                          child: Text(
                            'Все страны ${countries.length}',
                            style: Tx.sub.copyWith(color: c.accent, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, 0),
              child: Text(
                'Где стоят серверы сайтов, которые вы открывали. IP Geolocation by DB-IP.',
                style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
              ),
            ),
          ],
          const SectionLabel('Через VPN и напрямую'),
          FxCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Split(share: vpnShare, empty: split == 0),
                const SizedBox(height: Sp.lg),
                _Legend(
                  color: c.accent,
                  lead: vpnExit == null
                      ? Icon(Lu.shield, size: 18, color: c.muted)
                      : ServerMark(name: vpnExit, size: 20),
                  title: 'Через VPN',
                  sub: vpnExit == null ? 'Сервер VPN' : withoutFlag(vpnExit),
                  value: bytes(st.vpnBytes),
                  pct: vpnShare,
                ),
                const SizedBox(height: Sp.md),
                _Legend(
                  color: c.good,
                  lead: Icon(Lu.arrowRight, size: 18, color: c.muted),
                  title: 'Напрямую',
                  sub: 'По правилам провайдера, мимо VPN',
                  value: bytes(st.directBytes),
                  pct: split == 0 ? 0 : 1 - vpnShare,
                ),
              ],
            ),
          ),
          SectionLabel(
            'Куда уходит трафик',
            action: st.sites.length > top.length ? 'Все ${st.sites.length}' : null,
            onAction: () => _open(context, SitesPage(app: app)),
          ),
          if (top.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Sp.lg),
              child: Text('Пока пусто', style: Tx.sub.copyWith(color: c.muted)),
            )
          else
            FxCard(
              padding: const EdgeInsets.symmetric(vertical: Sp.xs),
              child: Column(
                children: [
                  for (var i = 0; i < top.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: Sp.lg, endIndent: Sp.lg, color: c.line),
                    _SiteRow(top[i], share: top[i].bytes / top.first.bytes, world: _world),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, 0),
            child: Text(
              'Сводка считается только на телефоне и никуда не отправляется.',
              style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }
}

class _CheckField extends StatelessWidget {
  const _CheckField({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Press(
      onTap: onTap,
      radius: Rad.pill,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Rad.pill)),
        child: Row(
          children: [
            Icon(Lu.search, size: 18, color: c.muted),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Text(
                onTap == null ? 'Проверить сайт — когда VPN включён' : 'Проверить сайт',
                style: Tx.body.copyWith(color: c.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon);
  final String label, value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Tile(
      padding: const EdgeInsets.all(Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: c.muted),
              const SizedBox(width: 6),
              Text(label, style: Tx.sub.copyWith(color: c.muted)),
            ],
          ),
          const SizedBox(height: Sp.sm),
          Text(value, style: Tx.headline.copyWith(color: c.text, fontSize: 20)),
        ],
      ),
    );
  }
}

/// Полоса из двух частей: VPN (акцент) и напрямую.
class _Split extends StatelessWidget {
  const _Split({required this.share, this.empty = false});
  final double share;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final a = (share * 1000).round(), b = 1000 - a;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: empty
            ? Container(color: c.line)
            : Row(
                children: [
                  if (a > 0)
                    Expanded(
                      flex: a,
                      child: Container(color: c.accent),
                    ),
                  if (a > 0 && b > 0) const SizedBox(width: 3),
                  if (b > 0)
                    Expanded(
                      flex: b,
                      child: Container(color: c.good),
                    ),
                ],
              ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.lead,
    required this.title,
    required this.sub,
    required this.value,
    required this.pct,
  });
  final Color color;
  final Widget lead;
  final String title, sub, value;
  final double pct;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: Sp.md),
        lead,
        const SizedBox(width: Sp.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Tx.body.copyWith(color: c.text)),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Tx.sub.copyWith(color: c.muted),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(value, style: Tx.num.copyWith(color: c.text, fontSize: 14)),
            Text('${(pct * 100).round()} %', style: Tx.sub.copyWith(color: c.muted)),
          ],
        ),
      ],
    );
  }
}

class _SiteRow extends StatelessWidget {
  const _SiteRow(this.s, {required this.share, this.world});
  final SiteStat s;
  final double share;
  final World? world;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Press(
      onTap: () => showSite(context, s, world),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: Sp.sm),
                Text(bytes(s.bytes), style: Tx.num.copyWith(color: c.text)),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Flexible(child: RouteChip(s.exit)),
                const SizedBox(width: Sp.sm),
                const Spacer(),
                Text('${s.conns} соед.', style: Tx.sub.copyWith(color: c.faint, fontSize: 12)),
              ],
            ),
            const SizedBox(height: Sp.sm),
            Bar(value: share, height: 3, color: s.viaVpn ? c.accent : c.good),
          ],
        ),
      ),
    );
  }
}

/// Куда ушло: флаг и сервер, «Напрямую» или «Заблокировано».
class RouteChip extends StatelessWidget {
  const RouteChip(this.exit, {super.key});
  final String exit;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final direct = isDirectExit(exit), block = isBlockExit(exit);
    final color = direct ? c.good : (block ? c.bad : c.muted);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (direct)
          Icon(Lu.arrowRight, size: 13, color: c.good)
        else if (block)
          Icon(Lu.ban, size: 13, color: c.bad)
        else
          ServerMark(name: exit, size: 14),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            exitLabel(exit),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tx.sub.copyWith(color: color, fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _CountryRow extends StatelessWidget {
  const _CountryRow(this.x, this.world, {required this.share, required this.total});
  final CountryStat x;
  final World world;
  final int total;
  final double share;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Press(
      onTap: () => showCountry(context, x, world),
      radius: Rad.small,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sp.xs, vertical: 6),
        child: Row(
          children: [
            Flag(x.code, size: 22),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(world.name(x.code), style: Tx.body.copyWith(color: c.text, fontSize: 14)),
                      ),
                      Text(bytes(x.bytes), style: Tx.num.copyWith(color: c.text)),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${total == 0 ? 0 : (x.bytes * 100 / total).round()} %',
                          textAlign: TextAlign.right,
                          style: Tx.sub.copyWith(color: c.muted),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Bar(value: share, height: 3),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Листы ─────────────────────────

void showSite(BuildContext context, SiteStat s, World? world) =>
    fxSheet<void>(context, builder: (ctx) => SiteDetailsView(s, world: world));

/// Подробности о сайте за сеанс.
class SiteDetailsView extends StatelessWidget {
  const SiteDetailsView(this.s, {super.key, this.world});
  final SiteStat s;
  final World? world;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(k, style: Tx.sub.copyWith(color: c.muted)),
          ),
          Expanded(
            child: SelectableText(v, style: Tx.sub.copyWith(color: c.text)),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.host, style: Tx.headline.copyWith(color: c.text)),
          const SizedBox(height: Sp.xs),
          RouteChip(s.exit),
          const SizedBox(height: Sp.md),
          row('За сеанс', '${bytes(s.bytes)}  (↓ ${bytes(s.down)}  ↑ ${bytes(s.up)})'),
          row('Соединения', '${s.conns}'),
          if (s.country != null && world != null) row('Страна сервера', world!.name(s.country!)),
          if (s.rule.isNotEmpty) row('Правило', s.rule),
          if (s.path.isNotEmpty) row('Путь', s.path.map(exitLabel).join(' → ')),
          if (s.ips.isNotEmpty) row('Адреса', s.ips.take(6).join(', ')),
        ],
      ),
    );
  }
}

void showCountry(BuildContext context, CountryStat x, World world) =>
    fxSheet<void>(context, builder: (ctx) => CountryDetailsView(x, world: world));

/// Страна: сколько трафика, доля через VPN и какие сайты.
class CountryDetailsView extends StatelessWidget {
  const CountryDetailsView(this.x, {super.key, required this.world});
  final CountryStat x;
  final World world;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final vpn = x.bytes == 0 ? 0.0 : x.vpnBytes / x.bytes;
    final sites = x.sites.take(8).toList();
    final max = sites.isEmpty || sites.first.bytes == 0 ? 1 : sites.first.bytes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flag(x.code, size: 32),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(world.name(x.code), style: Tx.headline.copyWith(color: c.text)),
                    Text('${bytes(x.bytes)} · ${x.conns} соед.', style: Tx.sub.copyWith(color: c.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          _Split(share: vpn, empty: x.bytes == 0),
          const SizedBox(height: Sp.sm),
          Row(
            children: [
              Text('Через VPN ${(vpn * 100).round()} %', style: Tx.sub.copyWith(color: c.muted)),
              const Spacer(),
              Text('Напрямую ${((1 - vpn) * 100).round()} %', style: Tx.sub.copyWith(color: c.muted)),
            ],
          ),
          const SizedBox(height: Sp.lg),
          Text('САЙТЫ', style: Tx.label.copyWith(color: c.muted)),
          const SizedBox(height: Sp.sm),
          for (final s in sites) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.body.copyWith(color: c.text, fontSize: 14),
                  ),
                ),
                Flexible(child: RouteChip(s.exit)),
                SizedBox(
                  width: 72,
                  child: Text(
                    bytes(s.bytes),
                    textAlign: TextAlign.right,
                    style: Tx.num.copyWith(color: c.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Bar(value: s.bytes / max, height: 3, color: s.viaVpn ? c.accent : c.good),
            const SizedBox(height: Sp.md),
          ],
        ],
      ),
    );
  }
}

void showSiteCheck(BuildContext context, AppController app) =>
    fxSheet<void>(context, builder: (ctx) => SiteCheckView(app: app));

/// «Проверить сайт»: куда пойдёт соединение и по какому правилу.
class SiteCheckView extends StatefulWidget {
  const SiteCheckView({super.key, required this.app, this.initial, this.result});
  final AppController app;

  /// Для превью: адрес и готовый ответ.
  final String? initial;
  final RuleMatch? result;

  @override
  State<SiteCheckView> createState() => _SiteCheckViewState();
}

class _SiteCheckViewState extends State<SiteCheckView> {
  late final _ctl = TextEditingController(text: widget.initial);
  late RuleMatch? _res = widget.result;
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  /// Из «https://www.example.com/path» — «www.example.com».
  static String host(String s) {
    final t = s.trim().toLowerCase();
    if (t.isEmpty) return t;
    final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
    return u != null && u.host.isNotEmpty ? u.host : t;
  }

  Future<void> _check() async {
    final h = host(_ctl.text);
    if (h.isEmpty) return;
    final api = widget.app.api;
    setState(() {
      _busy = true;
      _err = null;
      _res = null;
    });
    try {
      final r = api == null ? null : await api.matchRule(h);
      if (!mounted) return;
      setState(() {
        _res = r;
        if (r == null) _err = api == null ? 'Включите VPN' : 'Ядро не умеет проверять сайты. Обновите приложение.';
      });
      if (r != null && !isDirectExit(r.exit) && !isBlockExit(r.exit) && widget.app.delay(r.exit) == null) {
        unawaited(widget.app.ping(r.exit).then((_) => mounted ? setState(() {}) : null));
      }
    } on Object catch (e) {
      if (mounted) setState(() => _err = 'Не удалось проверить: ${AppController.netReason(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final r = _res;
    final exit = r?.exit ?? '';
    final block = isBlockExit(exit);
    final vpn = r != null && !isDirectExit(exit) && !block;
    return Padding(
      padding: EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Проверить сайт', style: Tx.headline.copyWith(color: c.text)),
          const SizedBox(height: Sp.md),
          TextField(
            controller: _ctl,
            autofocus: widget.initial == null,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.search,
            autocorrect: false,
            onSubmitted: (_) => _check(),
            style: Tx.body.copyWith(color: c.text),
            decoration: InputDecoration(
              hintText: 'например, instagram.com',
              hintStyle: Tx.body.copyWith(color: c.faint),
              filled: true,
              fillColor: c.surface,
              prefixIcon: Icon(Lu.search, size: 18, color: c.muted),
              suffixIcon: _busy
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: Spin(child: Icon(Lu.loaderCircle, size: 18)),
                    )
                  : IconButton(
                      icon: Icon(Lu.arrowRight, size: 18, color: c.accent),
                      tooltip: 'Проверить',
                      onPressed: _check,
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Rad.pill), borderSide: BorderSide.none),
            ),
          ),
          if (_err != null) ...[const SizedBox(height: Sp.md), Text(_err!, style: Tx.sub.copyWith(color: c.muted))],
          if (r != null) ...[
            const SizedBox(height: Sp.lg),
            Tile(
              padding: const EdgeInsets.all(Sp.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (vpn) ServerMark(name: exit, size: 32) else IconBox(block ? Lu.ban : Lu.arrowRight, size: 32),
                      const SizedBox(width: Sp.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              vpn
                                  ? 'Через VPN'
                                  : block
                                  ? 'Заблокировано'
                                  : 'Напрямую',
                              style: Tx.headline.copyWith(color: c.text),
                            ),
                            Text(
                              vpn
                                  ? '${withoutFlag(exit)} · сайт видит IP сервера'
                                  : block
                                  ? 'Доступ к адресу закрыт правилами'
                                  : 'Сайт видит ваш обычный IP',
                              style: Tx.sub.copyWith(color: c.muted),
                            ),
                          ],
                        ),
                      ),
                      if (vpn) PingBadge(ms: widget.app.delay(exit), testing: widget.app.isPinging(exit)),
                    ],
                  ),
                  const SizedBox(height: Sp.lg),
                  Text('ПОЧЕМУ', style: Tx.label.copyWith(color: c.muted)),
                  const SizedBox(height: Sp.sm),
                  Text(
                    r.rule == 'Match'
                        ? 'Ни одно правило не подошло, сработало правило по умолчанию'
                        : '${r.rule}: ${r.payload}',
                    style: Tx.body.copyWith(color: c.text, fontSize: 14),
                  ),
                  if (r.chains.length > 1) ...[
                    const SizedBox(height: Sp.md),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (var i = 0; i < r.chains.length; i++) ...[
                          Badge2(exitLabel(r.chains[i])),
                          if (i < r.chains.length - 1) Icon(Lu.chevronRight, size: 14, color: c.faint),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: Sp.md),
          Text(
            'Проверка идёт по правилам самого ядра: так же пойдёт браузер или приложение.',
            style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Все страны ─────────────────────────

class CountriesPage extends StatefulWidget {
  const CountriesPage({super.key, required this.app, required this.world});
  final AppController app;
  final World world;

  @override
  State<CountriesPage> createState() => _CountriesPageState();
}

class _CountriesPageState extends State<CountriesPage> with Tracked {
  @override
  AppController get trackedApp => widget.app;

  @override
  Widget build(BuildContext context) {
    final l = tracker.stats.countries();
    final total = _sum(l);
    return SubPage(
      title: 'Страны',
      back: 'Сеть',
      children: [
        FxCard(
          padding: const EdgeInsets.all(Sp.md),
          child: Column(
            children: [for (final x in l) _CountryRow(x, widget.world, share: x.bytes / l.first.bytes, total: total)],
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── Для продвинутых ─────────────────────────

/// Всё, что не нужно обычному пользователю: соединения, адреса, правила, журнал.
class AdvancedPage extends StatelessWidget {
  const AdvancedPage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => SubPage(
    title: 'Для продвинутых',
    children: [
      const SizedBox(height: Sp.sm),
      Group(
        children: [
          if (app.shows('connections')) ...[
            Row2(
              'Соединения',
              icon: Lu.cable,
              onTap: () => _open(context, ConnectionsPage(app: app)),
            ),
            Row2(
              'IP и домены',
              icon: Lu.globe,
              subtitle: 'Все сайты за сеанс, копирование списка',
              onTap: () => _open(context, SitesPage(app: app)),
            ),
            Row2(
              'Правила',
              icon: Lu.listTree,
              subtitle: 'Трафик по правилам, наборы правил',
              onTap: () => _open(context, RulesPage(app: app)),
            ),
            Row2(
              'DNS-запросы',
              icon: Lu.search,
              onTap: () => _open(context, DnsPage(app: app)),
            ),
          ],
          if (app.shows('log') && app.logPath != null)
            Row2(
              'Журнал ядра',
              icon: Lu.fileText,
              onTap: () => _open(context, LogPage(path: app.logPath!)),
            ),
        ],
      ),
    ],
  );
}

/// Все сайты и адреса за сеанс с поиском; список можно скопировать.
class SitesPage extends StatefulWidget {
  const SitesPage({super.key, required this.app});
  final AppController app;

  @override
  State<SitesPage> createState() => _SitesPageState();
}

class _SitesPageState extends State<SitesPage> with Tracked {
  @override
  AppController get trackedApp => widget.app;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final q = _q.toLowerCase();
    final all = tracker.stats.top();
    final l = q.isEmpty
        ? all
        : all
              .where((s) => s.host.contains(q) || s.exit.toLowerCase().contains(q) || s.ips.any((i) => i.contains(q)))
              .toList();
    return SubPage(
      title: 'IP и домены',
      back: 'Назад',
      children: [
        Row(
          children: [
            Expanded(
              child: SearchField(hint: 'Домен, IP или сервер', onChanged: (v) => setState(() => _q = v.trim())),
            ),
            const SizedBox(width: Sp.sm),
            CircleBtn(
              icon: Lu.copy,
              tooltip: 'Скопировать список',
              onTap: l.isEmpty
                  ? null
                  : () async {
                      final text = [for (final s in l) '${s.host}\t${s.ips.join(' ')}\t${exitLabel(s.exit)}'];
                      await Clipboard.setData(ClipboardData(text: text.join('\n')));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Скопировано: ${l.length}')));
                      }
                    },
            ),
          ],
        ),
        const SizedBox(height: Sp.md),
        if (all.isEmpty)
          const EmptyNote(icon: Lu.globe, text: 'Сайтов пока нет. Сводка копится, пока VPN включён.')
        else
          FxCard(
            padding: const EdgeInsets.symmetric(vertical: Sp.xs),
            child: Column(
              children: [
                for (var i = 0; i < l.length && i < 300; i++) ...[
                  if (i > 0) Divider(height: 1, indent: Sp.lg, endIndent: Sp.lg, color: c.line),
                  _SiteRow(l[i], share: l[i].bytes / all.first.bytes),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Трафик по правилам (из соединений сеанса) и наборы правил ядра.
class RulesPage extends StatefulWidget {
  const RulesPage({super.key, required this.app, this.tab = 0, this.sets});
  final AppController app;

  /// Для превью: вкладка и готовые наборы.
  final int tab;
  final List<RuleSet>? sets;

  @override
  State<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<RulesPage> with Tracked {
  @override
  AppController get trackedApp => widget.app;
  late int _tab = widget.tab;
  late List<RuleSet>? _sets = widget.sets;
  final Set<String> _updating = {};

  @override
  void initState() {
    super.initState();
    if (_sets == null) _loadSets();
  }

  Future<void> _loadSets() async {
    final api = widget.app.api;
    if (api == null || !widget.app.running) return;
    try {
      final s = await api.ruleSets();
      if (mounted) setState(() => _sets = s);
    } on Object {
      if (mounted) setState(() => _sets = const []);
    }
  }

  Future<void> _update(String name) async {
    setState(() => _updating.add(name));
    try {
      await widget.app.api?.updateRuleSet(name);
    } on Object {
      // не обновился — останется прежняя дата
    }
    _updating.remove(name);
    await _loadSets();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final byRule = <String, ({int bytes, int conns, String target})>{};
    for (final s in tracker.stats.sites.values) {
      final k = s.rule.isEmpty ? 'Без правила' : s.rule;
      final o = byRule[k];
      byRule[k] = (
        bytes: (o?.bytes ?? 0) + s.bytes,
        conns: (o?.conns ?? 0) + s.conns,
        target: o?.target ?? s.path.map(exitLabel).join(' → '),
      );
    }
    final rules = byRule.entries.where((e) => e.value.bytes > 0).toList()
      ..sort((a, b) => b.value.bytes.compareTo(a.value.bytes));
    final total = rules.fold<int>(0, (a, e) => a + e.value.bytes);
    return SubPage(
      title: 'Правила',
      back: 'Назад',
      children: [
        Segmented<int>(
          items: [(0, 'По трафику'), (1, _sets == null || _sets!.isEmpty ? 'Наборы' : 'Наборы ${_sets!.length}')],
          value: _tab,
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: Sp.md),
        if (_tab == 0) ...[
          if (rules.isEmpty)
            const EmptyNote(icon: Lu.listTree, text: 'Пока пусто. Трафик по правилам копится, пока VPN включён.')
          else
            FxCard(
              padding: const EdgeInsets.symmetric(vertical: Sp.xs),
              child: Column(
                children: [
                  for (var i = 0; i < rules.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: Sp.lg, endIndent: Sp.lg, color: c.line),
                    _RuleRow(
                      name: rules[i].key,
                      bytes: rules[i].value.bytes,
                      conns: rules[i].value.conns,
                      target: rules[i].value.target,
                      share: rules[i].value.bytes / rules.first.value.bytes,
                      pct: rules[i].value.bytes / total,
                    ),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, 0),
            child: Text(
              'Правила задаёт провайдер. Здесь видно, сколько трафика отправило каждое правило и куда.',
              style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
            ),
          ),
        ] else if (_sets == null && !widget.app.running)
          const EmptyNote(icon: Lu.listTree, text: 'Наборы правил видны, когда VPN включён')
        else if (_sets == null)
          const Padding(
            padding: EdgeInsets.all(Sp.xxl),
            child: Center(child: Spin(child: Icon(Lu.loaderCircle, size: 24))),
          )
        else if (_sets!.isEmpty)
          const EmptyNote(icon: Lu.listTree, text: 'В конфиге нет наборов правил')
        else
          for (final r in _sets!) ...[
            FxCard(
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.md),
              child: Row(
                children: [
                  IconBox(r.behavior.toLowerCase() == 'domain' ? Lu.globe : Lu.listTree, size: 32),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.name,
                          style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          [
                            switch (r.behavior.toLowerCase()) {
                              'domain' => 'Домены',
                              'ipcidr' => 'Диапазоны IP',
                              _ => 'Правила',
                            },
                            '${r.count}',
                            if (r.updated != null && r.updated!.year > 2000) 'обновлён ${agoShort(r.updated)}',
                          ].join(' · '),
                          style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  if (r.vehicle.toUpperCase() == 'HTTP')
                    _updating.contains(r.name)
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: Spin(child: Icon(Lu.loaderCircle, size: 18)),
                          )
                        : CircleBtn(
                            icon: Lu.refreshCw,
                            tooltip: 'Обновить',
                            onTap: widget.app.running ? () => _update(r.name) : null,
                          ),
                ],
              ),
            ),
            const SizedBox(height: Sp.sm),
          ],
      ],
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.name,
    required this.bytes,
    required this.conns,
    required this.target,
    required this.share,
    required this.pct,
  });
  final String name, target;
  final int bytes, conns;
  final double share, pct;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                ),
              ),
              Text(_bytes(bytes), style: Tx.num.copyWith(color: c.text)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Lu.arrowRight, size: 12, color: c.faint),
              const SizedBox(width: Sp.xs),
              Expanded(
                child: Text(
                  target,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                ),
              ),
              const SizedBox(width: Sp.sm),
              Text('${(pct * 100).round()} % · $conns соед.', style: Tx.sub.copyWith(color: c.faint, fontSize: 12)),
            ],
          ),
          const SizedBox(height: Sp.sm),
          Bar(value: share, height: 3),
        ],
      ),
    );
  }
}

String _bytes(int b) => bytes(b);
