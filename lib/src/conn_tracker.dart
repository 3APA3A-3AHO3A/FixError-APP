import 'dart:async';

import 'core.dart';
import 'geo_db.dart';
import 'net_stats.dart';

/// Запись журнала DNS: домен, куда разрешился, сколько раз и когда.
class DnsEntry {
  DnsEntry(this.domain, this.ip, this.first, this.group);
  final String domain;
  String ip;
  final DateTime first;
  DateTime last = DateTime.now();
  int count = 1;
  String group;
}

/// Следит за соединениями ядра, пока открыта страница инструментов:
/// активные, недавно закрытые и запросы доменов (из сведений о соединениях).
class ConnTracker {
  ConnTracker(this._api, {this.geo});
  final CoreApi? Function() _api;

  /// База стран для карты (null — без карты).
  final GeoDb? Function()? geo;

  /// Сводка сеанса VPN для страницы «Сеть».
  final stats = NetStats();

  /// Счётчики ядра с подключения.
  int totalDown = 0, totalUp = 0;

  /// Пока VPN включён, сводка копится и без открытой страницы, но редко:
  /// раз в 10 секунд (страница — раз в секунду).
  bool _session = false;
  final Set<String> _geoAsked = {};
  int _dnsBusy = 0;

  List<Conn> active = const [];
  final List<Conn> recent = [];
  final Map<String, DnsEntry> dns = {};
  bool loaded = false;

  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  Timer? _timer;
  Duration? _every;
  int _users = 0;
  bool get watched => _users > 0;

  /// Страница открылась: опрашиваем раз в секунду.
  void attach() {
    if (_users++ == 0) {
      _tick();
      _schedule();
    }
  }

  void detach() {
    if (--_users <= 0) {
      _users = 0;
      _schedule();
    }
  }

  /// VPN включился: новая сводка; выключился — сводка остаётся до следующего.
  void startSession(DateTime? since) {
    stats.reset(since ?? DateTime.now());
    totalDown = totalUp = 0;
    _geoAsked.clear();
    _session = true;
    _schedule();
  }

  void endSession() {
    _session = false;
    _schedule();
  }

  void _schedule() {
    final every = _users > 0
        ? const Duration(seconds: 1)
        : _session
        ? const Duration(seconds: 10)
        : null;
    if (every == _every) return;
    _timer?.cancel();
    _timer = null;
    _every = every;
    if (every != null) _timer = Timer.periodic(every, (_) => _tick());
  }

  Future<void> _tick() async {
    final api = _api();
    if (api == null) return;
    try {
      final snap = await api.snapshot();
      final now = snap.conns;
      totalDown = snap.down;
      totalUp = snap.up;
      if (_session) stats.ingest(now);
      now.sort((a, b) => (b.start ?? DateTime(0)).compareTo(a.start ?? DateTime(0)));
      final ids = {for (final c in now) c.id};
      for (final c in active) {
        if (!ids.contains(c.id)) recent.insert(0, c);
      }
      if (recent.length > 200) recent.removeRange(200, recent.length);
      for (final c in now) {
        _noteDns(c);
      }
      active = now;
    } on Object {
      // ядро не отвечает: оставим что есть
    }
    loaded = true;
    if (_users > 0) unawaited(_countries(api));
    _changes.add(null);
  }

  /// Страны сайтов: по адресу из соединения, иначе по DNS ядра. Только пока
  /// открыта страница, понемногу за раз.
  Future<void> _countries(CoreApi api) async {
    final db = await geo?.call()?.open();
    if (db == null) return;
    var changed = false;
    for (final s in stats.top()) {
      if (s.country != null || _geoAsked.contains(s.host)) continue;
      final ip = s.ips.isEmpty ? null : s.ips.first;
      if (ip != null) {
        s.country = db.country(ip);
        _geoAsked.add(s.host);
        changed = changed || s.country != null;
        continue;
      }
      if (_dnsBusy >= 4 || RegExp(r'^[\d.]+$').hasMatch(s.host)) continue;
      _geoAsked.add(s.host);
      _dnsBusy++;
      unawaited(
        api
            .resolve(s.host)
            .then((ips) {
              final v4 = ips.where(isPublicV4).toList();
              if (v4.isNotEmpty) {
                s.country = db.country(v4.first);
                if (s.country != null) _changes.add(null);
              }
            }, onError: (Object _) {})
            .whenComplete(() => _dnsBusy--),
      );
    }
    if (changed) _changes.add(null);
  }

  void _noteDns(Conn c) {
    final d = c.domain;
    if (d.isEmpty || RegExp(r'^[\d.:\[\]a-f]+$').hasMatch(d)) return;
    final e = dns[d];
    if (e == null) {
      dns[d] = DnsEntry(d, c.ip, DateTime.now(), c.group);
      if (dns.length > 500) dns.remove(dns.keys.first);
    } else if (e.last.isBefore(DateTime.now().subtract(const Duration(seconds: 1)))) {
      e
        ..last = DateTime.now()
        ..count += 1
        ..ip = c.ip.isEmpty ? e.ip : c.ip
        ..group = c.group;
    }
  }

  Future<void> close(String id) async {
    await _api()?.closeConnection(id);
    await _tick();
  }

  Future<void> closeAll() async {
    await _api()?.closeAll();
    await _tick();
  }

  void clear() {
    recent.clear();
    dns.clear();
    stats.reset(stats.since);
    _geoAsked.clear();
    _changes.add(null);
  }
}
