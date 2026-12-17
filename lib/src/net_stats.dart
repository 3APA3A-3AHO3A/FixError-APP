import 'core.dart';

/// Сайт за сеанс VPN: сумма по всем его соединениям.
class SiteStat {
  SiteStat(this.host);
  final String host;
  int up = 0, down = 0;
  final Set<String> ids = {};

  /// Конечный выход последнего соединения: сервер VPN, DIRECT или REJECT.
  String exit = '';

  /// Правило и цепочка от правила к выходу у последнего соединения.
  String rule = '';
  List<String> path = const [];
  final Set<String> ips = {};
  String? country;
  bool viaVpn = false;

  int get bytes => up + down;
  int get conns => ids.length;
}

/// Страна за сеанс.
class CountryStat {
  CountryStat(this.code);
  final String code;
  int bytes = 0, vpnBytes = 0, conns = 0;
  final List<SiteStat> sites = [];
}

bool isDirectExit(String name) => name == 'DIRECT' || name.isEmpty;
bool isBlockExit(String name) => name.startsWith('REJECT');

/// Сайт по имени узла: последние две метки домена, три — у доменов вроде
/// co.uk, com.ru, msk.ru. Адреса IP остаются как есть.
String siteOf(String host) {
  final h = host.toLowerCase();
  if (h.isEmpty || RegExp(r'^[\d.]+$').hasMatch(h) || h.contains(':')) return h;
  final p = h.split('.');
  if (p.length <= 2) return h;
  const second = {'co', 'com', 'net', 'org', 'gov', 'edu', 'ac', 'msk', 'spb', 'gen', 'ne', 'or'};
  final n = second.contains(p[p.length - 2]) && p.last.length == 2 ? 3 : 2;
  return p.sublist(p.length - n).join('.');
}

/// Адрес, по которому имеет смысл искать страну: не частный, не fake-ip.
bool isPublicV4(String ip) {
  final p = ip.split('.');
  if (p.length != 4) return false;
  final a = int.tryParse(p[0]) ?? -1, b = int.tryParse(p[1]) ?? -1;
  if (a <= 0 || a == 10 || a == 127 || a >= 224) return false;
  if (a == 172 && b >= 16 && b < 32) return false;
  if (a == 192 && b == 168) return false;
  if (a == 169 && b == 254) return false;
  if (a == 100 && b >= 64 && b < 128) return false;
  if (a == 198 && (b == 18 || b == 19)) return false; // fake-ip
  return true;
}

/// Сводка сеанса: копится из снимков /connections по разнице байтов.
class NetStats {
  DateTime? since;
  int vpnBytes = 0, directBytes = 0, blocked = 0;
  final Map<String, SiteStat> sites = {};
  final Map<String, (int, int)> _seen = {};

  void reset(DateTime? start) {
    since = start;
    vpnBytes = directBytes = blocked = 0;
    sites.clear();
    _seen.clear();
  }

  void ingest(List<Conn> now) {
    final alive = <String>{};
    for (final c in now) {
      alive.add(c.id);
      final last = _seen[c.id] ?? (0, 0);
      final du = c.up - last.$1, dd = c.down - last.$2;
      _seen[c.id] = (c.up, c.down);
      final host = c.domain.isNotEmpty ? c.domain : c.ip;
      if (host.isEmpty) continue;
      final s = sites.putIfAbsent(siteOf(host), () => SiteStat(siteOf(host)));
      s.ids.add(c.id);
      final exit = c.chains.isEmpty ? 'DIRECT' : c.chains.first;
      s
        ..exit = exit
        ..viaVpn = !isDirectExit(exit) && !isBlockExit(exit)
        ..rule = c.payload.isEmpty ? c.ruleName : c.payload
        ..path = c.route;
      if (isPublicV4(c.ip)) {
        s.ips.add(c.ip);
      } else if (!s.viaVpn && isPublicV4(c.remote)) {
        s.ips.add(c.remote);
      }
      if (du > 0 || dd > 0) {
        s
          ..up += du > 0 ? du : 0
          ..down += dd > 0 ? dd : 0;
        final d = (du > 0 ? du : 0) + (dd > 0 ? dd : 0);
        if (isBlockExit(exit)) {
          blocked += d;
        } else if (s.viaVpn) {
          vpnBytes += d;
        } else {
          directBytes += d;
        }
      }
    }
    _seen.removeWhere((id, _) => !alive.contains(id));
    if (sites.length > 2000) {
      final small = sites.values.toList()..sort((a, b) => a.bytes.compareTo(b.bytes));
      for (final s in small.take(sites.length - 1500)) {
        sites.remove(s.host);
      }
    }
  }

  List<SiteStat> top({int? limit}) {
    final l = sites.values.where((s) => s.bytes > 0).toList()..sort((a, b) => b.bytes.compareTo(a.bytes));
    return limit == null || l.length <= limit ? l : l.sublist(0, limit);
  }

  /// Страны по сайтам, у которых страна известна, по убыванию трафика.
  List<CountryStat> countries() {
    final m = <String, CountryStat>{};
    for (final s in sites.values) {
      final cc = s.country;
      if (cc == null || s.bytes == 0) continue;
      final c = m.putIfAbsent(cc, () => CountryStat(cc));
      c
        ..bytes += s.bytes
        ..vpnBytes += s.viaVpn ? s.bytes : 0
        ..conns += s.conns
        ..sites.add(s);
    }
    final l = m.values.toList()..sort((a, b) => b.bytes.compareTo(a.bytes));
    for (final c in l) {
      c.sites.sort((a, b) => b.bytes.compareTo(a.bytes));
    }
    return l;
  }
}
