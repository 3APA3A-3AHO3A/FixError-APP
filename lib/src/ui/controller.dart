import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core.dart';
import '../policy.dart';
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
  CoreApi? get api => local == null ? null : CoreApi(controllerPort, local!.secret, testUrl: policy.pingUrl);

  // ───────── Настройки провайдера и пользователя ─────────

  ProviderPolicy get policy => info?.policy ?? const ProviderPolicy();

  /// Можно ли пользователю менять настройку (не запрещено провайдером).
  bool can(String key) => !policy.locked(key);

  /// Показывать ли раздел (не скрыт провайдером).
  bool shows(String key) => !policy.hidden(key);

  SplitTunnel get _providerSplit {
    final m = policy.splitMode;
    if (m == null) return const SplitTunnel('off', {});
    return SplitTunnel(m == 'all' ? 'off' : m, {...policy.splitApps});
  }

  /// Действующее разделение: запрет провайдера, иначе выбор пользователя,
  /// иначе настройка провайдера.
  SplitTunnel get split {
    if (!can('split')) return _providerSplit;
    return local?.userSplit ?? _providerSplit;
  }

  bool get splitIsProvider => !can('split') || local?.userSplit == null;

  void setSplit(SplitTunnel? v) {
    if (!can('split')) return;
    local?.userSplit = v;
    _applySplit();
    notifyListeners();
  }

  void _applySplit() => local?.effectiveSplit = split;

  bool get autoConnect {
    if (!can('auto-connect')) return policy.autoConnect ?? false;
    return (local?.prefs['autoConnect'] as bool?) ?? policy.autoConnect ?? false;
  }

  void setAutoConnect(bool v) {
    if (!can('auto-connect') || local == null) return;
    local!.prefs = {...local!.prefs, 'autoConnect': v};
    notifyListeners();
  }

  /// Интервал автообновления, часы; 0 — выключено.
  int get updateHours {
    final p = (info?.updateHours ?? 12).clamp(1, 168);
    if (!can('update')) return p;
    return (local?.prefs['updateHours'] as num?)?.toInt() ?? p;
  }

  void setUpdateHours(int v) {
    if (!can('update') || local == null) return;
    local!.prefs = {...local!.prefs, 'updateHours': v};
    notifyListeners();
  }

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
    final saved = local!.subscriptionInfo; // заодно переносит старую подписку в профили
    if (saved != null) info = SubscriptionInfo.fromJson(saved);
    notifyListeners();
    CoreChannel.onLink(_onLink);
    final first = await CoreChannel.takeLink();
    if (first != null) _onLink(first);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    await _poll();
    if (autoConnect && hasSubscription && state == 'stopped') unawaited(connect());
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
    if (hasSubscription && !can('profiles') && sub != subscriptionUrl) {
      _fail('Провайдер запретил добавлять подписки');
      return;
    }
    pendingLink = sub;
    _links.add(sub);
  }

  /// Обновлять подписку по интервалу провайдера (profile-update-interval), иначе раз в 12 часов.
  void _autoUpdate() {
    final i = info;
    if (!hasSubscription || busy || refreshing || i == null) return;
    final hours = updateHours;
    if (hours <= 0) return;
    final at = i.updatedAt;
    if (at != null && DateTime.now().difference(at) < Duration(hours: hours)) return;
    refresh(quiet: true);
  }

  /// Получить активную подписку заново. Если VPN работает, ядро перечитывает
  /// конфиг без разрыва.
  Future<bool> refresh({bool quiet = false}) async {
    final p = local?.active;
    if (p == null || refreshing) return false;
    refreshing = true;
    notifyListeners();
    try {
      await _fetch(p, apply: true);
      return true;
    } on Exception catch (e) {
      if (!quiet) _fail('Не удалось обновить подписку: $e');
      return false;
    } finally {
      refreshing = false;
      notifyListeners();
    }
  }

  /// Обновить все подписки; активная применяется без разрыва VPN.
  Future<void> refreshAll() async {
    final l = local;
    if (l == null || refreshing) return;
    refreshing = true;
    notifyListeners();
    var failed = 0;
    try {
      for (final p in l.profiles) {
        try {
          await _fetch(p, apply: p.id == l.activeId);
        } on Exception {
          failed++;
        }
        notifyListeners();
      }
    } finally {
      refreshing = false;
      notifyListeners();
    }
    if (failed > 0) _fail('Не удалось обновить подписок: $failed');
  }

  /// Скачать подписку, сохранить её сведения и конфиг. apply — сделать
  /// конфигом ядра (и перечитать, если VPN работает).
  Future<void> _fetch(StoredProfile p, {required bool apply}) async {
    final l = local!;
    final sub = await fetchSubscription(Uri.parse(p.url), hwid: l.hwid, os: 'Android');
    // Проверяем, что конфиг собирается, до того как сохранить.
    final config = buildCoreConfig(sub.body, controllerPort: controllerPort, secret: l.secret);
    File(l.profileConfig(p.id)).writeAsStringSync(sub.body);
    l.setProfileInfo(p.id, sub.info.toJson());
    if (!apply) return;
    final path = '${l.home}/config.yaml';
    File(path).writeAsStringSync(config);
    info = sub.info;
    _applySplit();
    if (running) {
      await api?.reload(path);
      await loadProxies();
    }
  }

  /// Обновить одну подписку (активную — с применением).
  Future<void> refreshProfile(String id) async {
    final l = local;
    if (l == null) return;
    if (id == l.activeId) {
      await refresh();
      return;
    }
    final p = l.profiles.where((e) => e.id == id).firstOrNull;
    if (p == null) return;
    try {
      await _fetch(p, apply: false);
    } on Exception catch (e) {
      _fail('Не удалось обновить подписку: $e');
    }
    notifyListeners();
  }

  /// Изменить ссылку подписки.
  Future<void> setProfileUrl(String id, String url) async {
    final l = local;
    if (l == null) return;
    if (id == l.activeId) return setSubscription(url);
    if (!can('profiles')) return;
    l.setProfileUrl(id, url.trim());
    await refreshProfile(id);
  }

  /// Все подписки с их последними сведениями.
  List<({String id, String url, SubscriptionInfo? info})> get profiles => [
    for (final p in local?.profiles ?? const <StoredProfile>[])
      (id: p.id, url: p.url, info: p.info == null ? null : SubscriptionInfo.fromJson(p.info!)),
  ];

  String? get activeProfileId => local?.activeId;

  /// Сделать подписку активной. Если VPN работает, ядро переключается без
  /// разрыва: сначала из сохранённого конфига, затем подписка обновляется.
  Future<void> switchProfile(String id) async {
    final l = local;
    if (l == null || id == l.activeId || busy) return;
    if (!can('profiles')) {
      _fail('Провайдер запретил переключать подписки');
      return;
    }
    l.activeId = id;
    final p = l.active!;
    info = p.info == null ? null : SubscriptionInfo.fromJson(p.info!);
    proxies = const {};
    notifyListeners();
    final cached = File(l.profileConfig(id));
    if (cached.existsSync() && running) {
      try {
        final path = '${l.home}/config.yaml';
        File(path).writeAsStringSync(
          buildCoreConfig(cached.readAsStringSync(), controllerPort: controllerPort, secret: l.secret),
        );
        _applySplit();
        await api?.reload(path);
        await loadProxies();
      } on Exception {
        // ниже обновим из сети
      }
    }
    await refresh();
  }

  /// Добавить подписку. Новая становится активной.
  Future<bool> addProfile(String url) async {
    final l = local;
    final u = Uri.tryParse(url.trim());
    if (l == null || u == null || !(u.isScheme('https') || u.isScheme('http')) || u.host.isEmpty) {
      _fail('Это не похоже на ссылку подписки');
      return false;
    }
    if (hasSubscription && !can('profiles')) {
      _fail('Провайдер запретил добавлять подписки');
      return false;
    }
    final id = l.addProfile(u.toString());
    if (running) {
      await switchProfile(id);
    } else {
      l.activeId = id;
      info = null;
      notifyListeners();
      if (!await refresh()) return false;
    }
    return true;
  }

  Future<void> removeProfile(String id) async {
    final l = local;
    if (l == null) return;
    if (!can('profiles')) {
      _fail('Провайдер запретил удалять подписки');
      return;
    }
    final wasActive = id == l.activeId;
    if (wasActive && (running || state == 'starting')) await CoreChannel.stop();
    l.removeProfile(id);
    if (wasActive) {
      final p = l.active;
      info = p?.info == null ? null : SubscriptionInfo.fromJson(p!.info!);
      proxies = const {};
    }
    notifyListeners();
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
      if (u.toString() != subscriptionUrl) {
        if (hasSubscription && !can('profiles')) {
          _fail('Провайдер запретил добавлять подписки');
          return;
        }
        l.activeId = l.addProfile(u.toString());
      }
      await _fetch(l.active!, apply: true);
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

  /// Изменить ссылку активной подписки.
  Future<void> setSubscription(String url) async {
    final u = url.trim();
    final l = local;
    if (l == null) return;
    if (!hasSubscription) {
      await connect(u);
      return;
    }
    if (!can('subscription') && u != subscriptionUrl) {
      _fail('Провайдер запретил менять подписку');
      return;
    }
    l.setProfileUrl(l.activeId!, u);
    notifyListeners();
    await refresh();
  }

  Future<void> select(String group, String name) async {
    if (!can('servers')) return;
    await api?.select(group, name);
    await loadProxies();
  }

  /// Главная группа выбора сервера: первая видимая в шаблоне.
  ProxyNode? get mainGroup {
    final want = policy.mainGroup;
    if (want != null && proxies[want]?.isGroup == true) return proxies[want];
    final g = visibleGroups(proxies);
    return g.isEmpty ? null : g.first;
  }
}
