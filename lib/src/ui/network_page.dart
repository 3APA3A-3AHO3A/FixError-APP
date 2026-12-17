import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'theme.dart';
import 'tools_pages.dart';
import 'widgets.dart';

// ПРОТОТИП для согласования с владельцем: только вёрстка на демо-данных.
// Данные позже — из ConnTracker (активные + закрытые за сеанс соединения).

/// Сайт за сеанс: сумма по всем его соединениям.
class NetSite {
  const NetSite(this.host, this.bytes, this.conns, {this.server, this.rule = '', this.chain = const []});
  final String host;
  final int bytes;
  final int conns;

  /// Сервер VPN (с флагом в названии) или null — напрямую.
  final String? server;
  final String rule;
  final List<String> chain;
  bool get viaVpn => server != null;
}

class NetSummary {
  const NetSummary({
    required this.since,
    required this.down,
    required this.up,
    required this.conns,
    required this.sites,
    required this.vpnBytes,
    required this.directBytes,
    required this.server,
    required this.top,
    this.countries = const [],
  });
  final String since;
  final int down, up, conns, sites, vpnBytes, directBytes;
  final String server;
  final List<NetSite> top;

  /// Код страны, название, объём. Пусто — без базы GeoIP.
  final List<(String, String, int)> countries;
}

class NetworkPage extends StatelessWidget {
  const NetworkPage({super.key, required this.data, this.world});
  final NetSummary data;
  final WorldShapes? world;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final d = data;
    final total = d.vpnBytes + d.directBytes;
    final vpnShare = total == 0 ? 0.0 : d.vpnBytes / total;
    final maxSite = d.top.isEmpty ? 1 : d.top.first.bytes;
    final countryTotal = d.countries.fold<int>(0, (a, x) => a + x.$3);
    return SubPage(
      title: 'Сеть',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
          child: Text('С подключения в ${d.since}', style: Tx.sub.copyWith(color: c.muted)),
        ),
        _CheckField(onTap: () => showSiteCheck(context, demoCheck)),
        const SizedBox(height: Sp.md),
        FxCard(
          padding: const EdgeInsets.all(Sp.sm),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: _Stat('Получено', bytes(d.down), Lu.arrowDown)),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: _Stat('Отдано', bytes(d.up), Lu.arrowUp)),
                ],
              ),
              const SizedBox(height: Sp.sm),
              Row(
                children: [
                  Expanded(child: _Stat('Соединения', '${d.conns}', Lu.cable)),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: _Stat('Сайты', '${d.sites}', Lu.globe)),
                ],
              ),
            ],
          ),
        ),
        if (world != null && d.countries.isNotEmpty) ...[
          const SectionLabel('Куда идёт трафик на карте'),
          FxCard(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.lg, Sp.md, Sp.lg),
            child: Column(
              children: [
                WorldMap(shapes: world!, values: {for (final (cc, _, b) in d.countries) cc: b / d.countries.first.$3}),
                const SizedBox(height: Sp.lg),
                for (final (cc, name, b) in d.countries.take(4)) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
                    child: _CountryRow(cc, name, b, share: b / d.countries.first.$3, total: countryTotal),
                  ),
                  const SizedBox(height: Sp.md),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
                    child: Text(
                      'Все страны ${d.countries.length}',
                      style: Tx.sub.copyWith(color: c.accent, fontWeight: FontWeight.w500),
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
              _Split(share: vpnShare),
              const SizedBox(height: Sp.lg),
              _Legend(
                color: c.accent,
                lead: ServerMark(name: d.server, size: 20),
                title: 'Через VPN',
                sub: withoutFlag(d.server),
                value: bytes(d.vpnBytes),
                pct: vpnShare,
              ),
              const SizedBox(height: Sp.md),
              _Legend(
                color: c.good,
                lead: Icon(Lu.arrowRight, size: 18, color: c.muted),
                title: 'Напрямую',
                sub: 'Российские сайты и локальная сеть',
                value: bytes(d.directBytes),
                pct: 1 - vpnShare,
              ),
            ],
          ),
        ),
        SectionLabel('Куда уходит трафик', action: 'Все ${d.sites}', onAction: () {}),
        FxCard(
          padding: const EdgeInsets.symmetric(vertical: Sp.xs),
          child: Column(
            children: [
              for (var i = 0; i < d.top.length; i++) ...[
                if (i > 0) Divider(height: 1, indent: Sp.lg, endIndent: Sp.lg, color: c.line),
                _SiteRow(d.top[i], share: d.top[i].bytes / maxSite),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CheckField extends StatelessWidget {
  const _CheckField({required this.onTap});
  final VoidCallback onTap;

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
              child: Text('Проверить сайт', style: Tx.body.copyWith(color: c.muted)),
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
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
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
  const _Split({required this.share});
  final double share;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: Row(
          children: [
            Expanded(
              flex: (share * 1000).round(),
              child: Container(color: c.accent),
            ),
            const SizedBox(width: 3),
            Expanded(
              flex: ((1 - share) * 1000).round(),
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
  const _SiteRow(this.s, {required this.share});
  final NetSite s;
  final double share;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Press(
      onTap: () => showSiteDetails(context, s),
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
                _RouteChip(s.server),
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

class _RouteChip extends StatelessWidget {
  const _RouteChip(this.server);
  final String? server;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final s = server;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s != null) ServerMark(name: s, size: 14) else Icon(Lu.arrowRight, size: 13, color: c.good),
        const SizedBox(width: 6),
        Text(
          s == null ? 'Напрямую' : withoutFlag(s),
          style: Tx.sub.copyWith(color: s == null ? c.good : c.muted, fontSize: 12.5, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}

class _CountryRow extends StatelessWidget {
  const _CountryRow(this.cc, this.name, this.b, {required this.share, required this.total});
  final String cc, name;
  final int b, total;
  final double share;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Row(
      children: [
        Flag(cc, size: 22),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(name, style: Tx.body.copyWith(color: c.text, fontSize: 14)),
                  ),
                  Text(bytes(b), style: Tx.num.copyWith(color: c.text)),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${(b * 100 / total).round()} %',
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
    );
  }
}

/// Результат проверки сайта: куда ушло бы соединение и по какому правилу.
class SiteCheck {
  const SiteCheck(this.host, {this.server, required this.rule, required this.chain, this.ping});
  final String host;
  final String? server;
  final String rule;
  final List<String> chain;
  final int? ping;
}

const demoCheck = SiteCheck(
  'instagram.com',
  server: '🇩🇪 Германия 1',
  rule: 'Список «Заблокированные в РФ»',
  chain: ['Прочие сайты', 'Сервер VPN', 'Авто', '🇩🇪 Германия 1'],
  ping: 64,
);

void showSiteCheck(BuildContext context, SiteCheck r) => fxSheet<void>(context, builder: (ctx) => SiteCheckView(r));

/// Содержимое листа «Проверить сайт» (отдельно — для превью).
class SiteCheckView extends StatelessWidget {
  const SiteCheckView(this.r, {super.key});
  final SiteCheck r;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final vpn = r.server != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Проверить сайт', style: Tx.headline.copyWith(color: c.text)),
          const SizedBox(height: Sp.md),
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
            decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(Rad.pill)),
            child: Row(
              children: [
                Icon(Lu.search, size: 18, color: c.muted),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Text(r.host, style: Tx.body.copyWith(color: c.text)),
                ),
                Icon(Lu.x, size: 16, color: c.faint),
              ],
            ),
          ),
          const SizedBox(height: Sp.lg),
          Tile(
            padding: const EdgeInsets.all(Sp.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (vpn) ServerMark(name: r.server!, size: 32) else IconBox(Lu.arrowRight, size: 32),
                    const SizedBox(width: Sp.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(vpn ? 'Через VPN' : 'Напрямую', style: Tx.headline.copyWith(color: c.text)),
                          Text(
                            vpn ? '${withoutFlag(r.server!)} · сайт видит IP сервера' : 'Сайт видит ваш обычный IP',
                            style: Tx.sub.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    if (r.ping != null) PingBadge(ms: r.ping),
                  ],
                ),
                const SizedBox(height: Sp.lg),
                Text('ПОЧЕМУ', style: Tx.label.copyWith(color: c.muted)),
                const SizedBox(height: Sp.sm),
                Text(r.rule, style: Tx.body.copyWith(color: c.text, fontSize: 14)),
                const SizedBox(height: Sp.md),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var i = 0; i < r.chain.length; i++) ...[
                      Badge2(withoutFlag(r.chain[i])),
                      if (i < r.chain.length - 1) Icon(Lu.chevronRight, size: 14, color: c.faint),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Sp.md),
          Text(
            'Проверка идёт через само ядро: так же, как пойдёт ваш браузер или приложение.',
            style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

void showSiteDetails(BuildContext context, NetSite s) => fxSheet<void>(context, builder: (ctx) => SiteDetailsView(s));

class SiteDetailsView extends StatelessWidget {
  const SiteDetailsView(this.s, {super.key});
  final NetSite s;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(k, style: Tx.sub.copyWith(color: c.muted)),
          ),
          Expanded(
            child: Text(v, style: Tx.sub.copyWith(color: c.text)),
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
          _RouteChip(s.server),
          const SizedBox(height: Sp.md),
          row('За сеанс', bytes(s.bytes)),
          row('Соединения', '${s.conns}'),
          row('Правило', s.rule),
          row('Путь', s.chain.map(withoutFlag).join(' → ')),
          const SizedBox(height: Sp.md),
          Btn('Показать соединения', icon: Lu.cable, expand: true, onTap: () {}),
        ],
      ),
    );
  }
}

// ───────────────────────── Для продвинутых: правила ─────────────────────────

class RuleStat {
  const RuleStat(this.rule, this.target, this.bytes, this.conns);
  final String rule, target;
  final int bytes, conns;
}

class RuleSetInfo {
  const RuleSetInfo(this.name, this.kind, this.count, this.updated);
  final String name, kind, updated;
  final int count;
}

class RulesPage extends StatelessWidget {
  const RulesPage({super.key, required this.stats, required this.sets, this.tab = 0});
  final List<RuleStat> stats;
  final List<RuleSetInfo> sets;
  final int tab;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final total = stats.fold<int>(0, (a, r) => a + r.bytes);
    return SubPage(
      title: 'Правила',
      back: 'Для продвинутых',
      children: [
        Segmented<int>(items: [(0, 'По трафику'), (1, 'Наборы ${sets.length}')], value: tab, onChanged: (_) {}),
        const SizedBox(height: Sp.md),
        if (tab == 0) ...[
          FxCard(
            padding: const EdgeInsets.symmetric(vertical: Sp.xs),
            child: Column(
              children: [
                for (var i = 0; i < stats.length; i++) ...[
                  if (i > 0) Divider(height: 1, indent: Sp.lg, endIndent: Sp.lg, color: c.line),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                stats[i].rule,
                                style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text(bytes(stats[i].bytes), style: Tx.num.copyWith(color: c.text)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Lu.arrowRight, size: 12, color: c.faint),
                            const SizedBox(width: Sp.xs),
                            Expanded(
                              child: Text(stats[i].target, style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5)),
                            ),
                            Text(
                              '${(stats[i].bytes * 100 / total).round()} % · ${stats[i].conns} соед.',
                              style: Tx.sub.copyWith(color: c.faint, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: Sp.sm),
                        Bar(value: stats[i].bytes / stats.first.bytes, height: 3),
                      ],
                    ),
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
        ] else
          for (final r in sets) ...[
            FxCard(
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.md),
              child: Row(
                children: [
                  IconBox(r.kind == 'Домены' ? Lu.globe : Lu.listTree, size: 32),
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
                          '${r.kind} · ${r.count} · обновлён ${r.updated}',
                          style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  CircleBtn(icon: Lu.refreshCw, tooltip: 'Обновить', onTap: () {}),
                ],
              ),
            ),
            const SizedBox(height: Sp.sm),
          ],
      ],
    );
  }
}

/// Раздел «Для продвинутых»: всё, что не нужно обычному пользователю.
class AdvancedPage extends StatelessWidget {
  const AdvancedPage({super.key});

  @override
  Widget build(BuildContext context) => SubPage(
    title: 'Для продвинутых',
    children: [
      const SizedBox(height: Sp.sm),
      Group(
        children: [
          Row2('Соединения', icon: Lu.cable, value: '46', onTap: () {}),
          Row2('IP и домены', icon: Lu.globe, subtitle: 'Все адреса за сеанс, выгрузка списка', onTap: () {}),
          Row2('Правила', icon: Lu.listTree, subtitle: 'Трафик по правилам, наборы правил', onTap: () {}),
          Row2('DNS-запросы', icon: Lu.search, onTap: () {}),
          Row2('Журнал ядра', icon: Lu.fileText, onTap: () {}),
        ],
      ),
    ],
  );
}

// ───────────────────────── Карта ─────────────────────────

/// Контуры стран (Natural Earth 1:110m, общественное достояние):
/// код страны → кольца [lon, lat, lon, lat …].
typedef WorldShapes = Map<String, List<List<double>>>;

WorldShapes parseWorld(Map<String, dynamic> j) => {
  for (final e in j.entries)
    e.key: [
      for (final r in e.value as List) [for (final v in r as List) (v as num).toDouble()],
    ],
};

/// Проекция Equal Earth: равновеликая, без раздутых полярных областей.
Offset _equalEarth(double lon, double lat) {
  const a1 = 1.340264, a2 = -0.081106, a3 = 0.000893, a4 = 0.003796, m = 0.8660254037844386;
  final th = math.asin(m * math.sin(lat * math.pi / 180));
  final t2 = th * th, t6 = t2 * t2 * t2;
  final x = (lon * math.pi / 180) * math.cos(th) / (m * (a1 + 3 * a2 * t2 + t6 * (7 * a3 + 9 * a4 * t2)));
  final y = th * (a1 + a2 * t2 + t6 * (a3 + a4 * t2));
  return Offset(x, -y);
}

class WorldMap extends StatelessWidget {
  const WorldMap({super.key, required this.shapes, required this.values, this.selected});
  final WorldShapes shapes;

  /// Доля трафика страны 0…1.
  final Map<String, double> values;
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return AspectRatio(
      aspectRatio: 1.45,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Rad.tile),
        child: CustomPaint(
          painter: _MapPainter(shapes, values, selected, land: c.high, accent: c.accent, sea: c.surface),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.shapes, this.values, this.selected, {required this.land, required this.accent, required this.sea});
  final WorldShapes shapes;
  final Map<String, double> values;
  final String? selected;
  final Color land, accent, sea;

  // Без Антарктиды: от −58° до 84° широты.
  static final _top = _equalEarth(0, 84).dy, _bottom = _equalEarth(0, -58).dy, _half = _equalEarth(180, 0).dx;

  /// Область показа: страны с заметной долей трафика (у России — только
  /// европейская часть), с полями; иначе весь мир.
  Rect _view() {
    Rect? r;
    for (final e in values.entries) {
      if (e.value < 0.05) continue;
      for (final ring in shapes[e.key] ?? const <List<double>>[]) {
        for (var i = 0; i + 1 < ring.length; i += 2) {
          final lon = ring[i], lat = ring[i + 1];
          if (e.key == 'ru' && (lon > 60 || lon < 19)) continue;
          final p = _equalEarth(lon, lat);
          r = r == null ? Rect.fromPoints(p, p) : r.expandToInclude(Rect.fromPoints(p, p));
        }
      }
    }
    final world = Rect.fromLTRB(-_half, _top, _half, _bottom);
    if (r == null) return world;
    final pad = math.max(r.width, r.height) * 0.25;
    return r.inflate(pad).intersect(world);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = _view();
    final s = math.min(size.width / v.width, size.height / v.height);
    final dx = (size.width - v.width * s) / 2 - v.left * s, dy = (size.height - v.height * s) / 2 - v.top * s;
    canvas.clipRect(Offset.zero & size);
    final fill = Paint()..isAntiAlias = true;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = sea;
    final dots = <(Offset, double)>[];
    for (final e in shapes.entries) {
      if (e.key == 'aq') continue;
      final val = values[e.key];
      fill.color = val == null ? land : Color.lerp(accent.withValues(alpha: 0.35), accent, val.clamp(0, 1))!;
      final path = Path();
      Rect? biggest;
      for (final r in e.value) {
        Rect? rb;
        for (var i = 0; i + 1 < r.length; i += 2) {
          final p = _equalEarth(r[i], r[i + 1]);
          final o = Offset(dx + p.dx * s, dy + p.dy * s);
          i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
          if (!(e.key == 'ru' && (r[i] > 60 || r[i] < 19))) {
            rb = rb == null ? Rect.fromPoints(o, o) : rb.expandToInclude(Rect.fromPoints(o, o));
          }
        }
        path.close();
        if (rb != null && (biggest == null || rb.width * rb.height > biggest.width * biggest.height)) biggest = rb;
      }
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edge);
      if (e.key == selected) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = accent,
        );
      }
      if (val != null && biggest != null) dots.add((biggest.center, val));
    }
    // Точки поверх: размер — доля трафика.
    for (final (o, val) in dots) {
      final r = 4 + 8 * math.sqrt(val);
      canvas.drawCircle(o, r + 3, Paint()..color = sea.withValues(alpha: 0.55));
      canvas.drawCircle(o, r, Paint()..color = accent);
      canvas.drawCircle(o, r * 0.4, Paint()..color = sea);
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.values != values || o.selected != selected || o.accent != accent;
}

/// Подробности по стране: сколько трафика, через что ушёл и какие сайты.
class CountryDetailsView extends StatelessWidget {
  const CountryDetailsView({
    super.key,
    required this.cc,
    required this.name,
    required this.total,
    required this.vpnShare,
    required this.conns,
    required this.sites,
  });
  final String cc, name;
  final int total, conns;
  final double vpnShare;
  final List<NetSite> sites;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final max = sites.isEmpty ? 1 : sites.first.bytes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flag(cc, size: 32),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Tx.headline.copyWith(color: c.text)),
                    Text('${bytes(total)} · $conns соед.', style: Tx.sub.copyWith(color: c.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          _Split(share: vpnShare),
          const SizedBox(height: Sp.sm),
          Row(
            children: [
              Text('Через VPN ${(vpnShare * 100).round()} %', style: Tx.sub.copyWith(color: c.muted)),
              const Spacer(),
              Text('Напрямую ${((1 - vpnShare) * 100).round()} %', style: Tx.sub.copyWith(color: c.muted)),
            ],
          ),
          const SizedBox(height: Sp.lg),
          Text('САЙТЫ', style: Tx.label.copyWith(color: c.muted)),
          const SizedBox(height: Sp.sm),
          for (final s in sites) ...[
            Row(
              children: [
                Expanded(
                  child: Text(s.host, style: Tx.body.copyWith(color: c.text, fontSize: 14)),
                ),
                _RouteChip(s.server),
                const SizedBox(width: Sp.md),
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
