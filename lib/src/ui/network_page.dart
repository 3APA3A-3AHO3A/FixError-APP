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
  const NetworkPage({super.key, required this.data});
  final NetSummary data;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final d = data;
    final total = d.vpnBytes + d.directBytes;
    final vpnShare = total == 0 ? 0.0 : d.vpnBytes / total;
    final maxSite = d.top.isEmpty ? 1 : d.top.first.bytes;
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
        if (d.countries.isNotEmpty) ...[
          const SectionLabel('Страны сайтов'),
          FxCard(
            child: Column(
              children: [
                for (final (cc, name, b) in d.countries) ...[
                  _CountryRow(cc, name, b, share: b / d.countries.first.$3),
                  if ((cc, name, b) != d.countries.last) const SizedBox(height: Sp.md),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, 0),
            child: Text(
              'Страна — по адресу сайта (IP Geolocation by DB-IP). Через VPN сайт видит страну сервера.',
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
  const _CountryRow(this.cc, this.name, this.b, {required this.share});
  final String cc, name;
  final int b;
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
                  Text(bytes(b), style: Tx.num.copyWith(color: c.muted)),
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
