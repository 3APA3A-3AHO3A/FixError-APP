import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core.dart';
import '../subscription.dart';

/// Порт управления ядром на 127.0.0.1.
const controllerPort = 19090;

/// Состояние приложения: подписка, VPN, группы ядра, скорость.
class AppController extends ChangeNotifier {
  LocalState? local;
  String? logPath;
  SubscriptionInfo? info;
  String state = 'stopped';
  DateTime? since;
  bool busy = false;
  Map<String, ProxyNode> proxies = const {};
  ({int up, int down}) speed = (up: 0, down: 0);
  int sessionUp = 0;
  int sessionDown = 0;
  String? error;

  final _errors = StreamController<String>.broadcast();
  Stream<String> get errors => _errors.stream;

  /// Ссылки на подписку из fixerror:// и clash:// — интерфейс спрашивает,
  /// добавить ли подписку.
  final _links = StreamController<String>.broadcast();
  Stream<String> get links => _links.stream;
  String? pendingLink;

  bool refreshing = false;

  StreamSubscription<({int up, int down})>? _trafficSub;
  Timer? _timer;
  int _tick = 0;
  String? _lastError;

  bool get running => state == 'running';
  bool get hasSubscription => (local?.subscriptionUrl ?? '').isNotEmpty;
  String get subscriptionUrl => local?.subscriptionUrl ?? '';
  CoreApi? get api => local == null ? null : CoreApi(controllerPort, local!.secret);

  /// off, connecting, on
  String get power {
    if (running) return 'on';
    if (busy || state == 'starting') return 'connecting';
    return 'off';
  }

  Future<void> init() async {
    final p = await CoreChannel.paths();
    local = LocalState(p.home);
    logPath = p.log;
    final saved = local!.subscriptionInfo;
    if (saved != null) info = SubscriptionInfo.fromJson(saved);
    notifyListeners();
    CoreChannel.onLink(_onLink);
    final first = await CoreChannel.takeLink();
    if (first != null) _onLink(first);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _trafficSub?.cancel();
    _errors.close();
    _links.close();
    super.dispose();
  }

  Future<void> _poll() async {
    final s = await CoreChannel.status();
    final wasRunning = running;
    state = s.state;
    since = s.since;
    if (running) {
      if (!wasRunning || proxies.isEmpty || _tick++ % 10 == 0) loadProxies();
      if (_trafficSub == null) _watchTraffic();
    } else if (wasRunning || proxies.isNotEmpty) {
      _trafficSub?.cancel();
      _trafficSub = null;
      proxies = const {};
      speed = (up: 0, down: 0);
    }
    if (s.state.startsWith('error')) _fail(s.state.substring(6).trim());
    if (_tick % 60 == 0) _autoUpdate();
    notifyListeners();
  }

  /// Подписка из ссылки: fixerror://install-config?url=… (и clash://, clashmeta://),
  /// или просто https-ссылка в параметре.
  static String? subscriptionFromLink(String link) {
    final u = Uri.tryParse(link);
    if (u == null) return null;
    final v = u.queryParameters['url'];
    if (v == null || v.isEmpty) return null;
    final target = Uri.tryParse(v);
    if (target == null || !(target.isScheme('https') || target.isScheme('http'))) return null;
    return target.toString();
  }

  void _onLink(String link) {
    final sub = subscriptionFromLink(link);
    if (sub == null) {
      _fail('Ссылка не содержит подписку');
      return;
    }
    pendingLink = sub;
    _links.add(sub);
  }

  /// Обновлять подписку по интервалу провайдера (profile-update-interval), иначе раз в 12 часов.
  void _autoUpdate() {
    final i = info;
    if (!hasSubscription || busy || refreshing || i == null) return;
    final hours = (i.updateHours ?? 12).clamp(1, 168);
    final at = i.updatedAt;
    if (at != null && DateTime.now().difference(at) < Duration(hours: hours)) return;
    refresh(quiet: true);
  }

  /// Получить подписку заново. Если VPN работает, ядро перечитывает конфиг без разрыва.
  Future<bool> refresh({bool quiet = false}) async {
    final l = local;
    final u = Uri.tryParse(subscriptionUrl);
    if (l == null || u == null || refreshing) return false;
    refreshing = true;
    notifyListeners();
    try {
      final sub = await fetchSubscription(u, hwid: l.hwid, os: 'Android');
      final path = '${l.home}/config.yaml';
      File(path).writeAsStringSync(buildCoreConfig(sub.body, controllerPort: controllerPort, secret: l.secret));
      l.subscriptionInfo = sub.info.toJson();
      info = sub.info;
      if (running) {
        await api?.reload(path);
        await loadProxies();
      }
      return true;
    } on Exception catch (e) {
      if (!quiet) _fail('Не удалось обновить подписку: $e');
      return false;
    } finally {
      refreshing = false;
      notifyListeners();
    }
  }

  void _fail(String msg) {
    if (_lastError == msg) return;
    _lastError = msg;
    error = msg;
    _errors.add(msg);
  }

  Future<void> loadProxies() async {
    try {
      proxies = await api!.proxies();
      notifyListeners();
    } on Exception {
      // ядро ещё запускается
    }
  }

  void _watchTraffic() {
    sessionUp = 0;
    sessionDown = 0;
    _trafficSub = api!.traffic().listen(
      (v) {
        speed = v;
        sessionUp += v.up;
        sessionDown += v.down;
        notifyListeners();
      },
      onError: (_) => _trafficSub = null,
      onDone: () => _trafficSub = null,
      cancelOnError: true,
    );
  }

  Future<void> connect([String? url]) async {
    final l = local;
    final raw = (url ?? subscriptionUrl).trim();
    final u = Uri.tryParse(raw);
    if (l == null || u == null || !u.hasScheme || u.host.isEmpty) {
      _fail('Вставьте ссылку на подписку');
      return;
    }
    busy = true;
    _lastError = null;
    error = null;
    notifyListeners();
    try {
      l.subscriptionUrl = u.toString();
      final sub = await fetchSubscription(u, hwid: l.hwid, os: 'Android');
      final config = buildCoreConfig(sub.body, controllerPort: controllerPort, secret: l.secret);
      File('${l.home}/config.yaml').writeAsStringSync(config);
      l.subscriptionInfo = sub.info.toJson();
      info = sub.info;
      if (!await CoreChannel.prepare()) {
        _fail('Без разрешения на VPN подключиться нельзя');
        return;
      }
      await CoreChannel.start();
    } on Exception catch (e) {
      _fail('$e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> toggle() async {
    if (busy) return;
    if (running || state == 'starting') {
      await CoreChannel.stop();
    } else {
      await connect();
    }
  }

  Future<void> setSubscription(String url) async {
    final u = url.trim();
    if (running) {
      await CoreChannel.stop();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await connect(u);
    } else {
      local?.subscriptionUrl = u;
      notifyListeners();
    }
  }

  Future<void> select(String group, String name) async {
    await api?.select(group, name);
    await loadProxies();
  }

  /// Главная группа выбора сервера: первая видимая в шаблоне.
  ProxyNode? get mainGroup {
    final g = visibleGroups(proxies);
    return g.isEmpty ? null : g.first;
  }
}
