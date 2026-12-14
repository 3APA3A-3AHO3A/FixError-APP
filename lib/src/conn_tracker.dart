import 'dart:async';

import 'core.dart';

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
  ConnTracker(this._api);
  final CoreApi? Function() _api;

  List<Conn> active = const [];
  final List<Conn> recent = [];
  final Map<String, DnsEntry> dns = {};
  bool loaded = false;

  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  Timer? _timer;
  int _users = 0;

  /// Страница открылась: опрашиваем раз в секунду.
  void attach() {
    if (_users++ == 0) {
      _tick();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  void detach() {
    if (--_users <= 0) {
      _users = 0;
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> _tick() async {
    final api = _api();
    if (api == null) return;
    try {
      final now = await api.connections();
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
    _changes.add(null);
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
    _changes.add(null);
  }
}
