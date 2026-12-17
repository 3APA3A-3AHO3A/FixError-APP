import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:yaml/yaml.dart';

import '../conn_tracker.dart';
import '../geo_db.dart';
import '../core.dart';
import '../desktop.dart';
import '../news.dart';
import '../offline.dart';
import '../policy.dart';
import '../subscription.dart';
import '../update.dart';
import 'widgets.dart' show bytes, daysWord;

/// Сколько секунд скорости держим для графиков.
const speedHistory = 60;

/// Состояние приложения: подписка, VPN, группы ядра, скорость.
class AppController extends ChangeNotifier {
  LocalState? local;
  String? logPath;
  SubscriptionInfo? info;
  String state = 'stopped';
  DateTime? since;
  bool busy = false;
  Map<String, ProxyNode> proxies = const {};

  /// Свежие замеры пинга по нажатию: имя → мс (null — недоступен).
  final Map<String, int?> pings = {};

  /// Что сейчас измеряется.
  final Set<String> pinging = {};
  OfflineConfig? _offline;
  ({int up, int down}) speed = (up: 0, down: 0);
  int sessionUp = 0;
  int sessionDown = 0;

  /// Скорость за последнюю минуту для графиков, байт/с.
  final List<int> upHistory = [];
  final List<int> downHistory = [];

  /// Внешний адрес через VPN (если включено в «Общих»).
  ({String ip, String? country, String? city, String? code})? exitIp;
  bool exitIpLoading = false;

  /// Объявления: из заголовка и ленты провайдера.
  List<NewsItem> _feed = const [];
  String? error;

  final _errors = StreamController<String>.broadcast();
  Stream<String> get errors => _errors.stream;

  /// Ссылки на подписку из fixerror:// и clash:// — интерфейс спрашивает,
  /// добавить ли подписку.
  final _links = StreamController<String>.broadcast();
  Stream<String> get links => _links.stream;
  String? pendingLink;

  bool refreshing = false;

  /// Соединения и запросы доменов для «Инструментов».
  late final conns = ConnTracker(
    () => running ? api : null,
    geo: () => _geo ??= local == null ? null : GeoDb(local!.home),
  );
  GeoDb? _geo;

  StreamSubscription<({int up, int down})>? _trafficSub;
  Timer? _timer;
  int _tick = 0;
  String? _lastError;

  bool get running => state == 'running';
  bool get hasSubscription => (local?.subscriptionUrl ?? '').isNotEmpty;
  String get subscriptionUrl => local?.subscriptionUrl ?? '';
  CoreApi? get api =>
      local == null ? null : CoreApi(local!.apiSocket, local!.secret, testUrl: testUrl, timeoutMs: testTimeout * 1000);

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

  /// Уведомления провайдера в фоне (объявления, срок, трафик).
  bool get notify => (local?.prefs['notify'] as bool?) ?? true;

  void setNotify(bool v) {
    if (local == null) return;
    local!.prefs = {...local!.prefs, 'notify': v};
    notifyListeners();
  }

  /// Что проверять фоновой задаче Android: адрес активной подписки и
  /// заголовки запроса. Текущее объявление отмечаем как уже показанное.
  void _writeNotifyTarget() {
    final l = local;
    if (l == null) return;
    try {
      final target = File('${l.home}/notify-target.json');
      final p = l.active;
      if (p == null) {
        if (target.existsSync()) target.deleteSync();
        return;
      }
      target.writeAsStringSync(
        jsonEncode({
          'url': p.url,
          'title': info?.title ?? policy.brandName ?? '',
          'headers': requestHeaders(hwid: l.hwid, os: 'Android'),
        }),
      );
      final stateFile = File('${l.home}/notify-state.json');
      final state = stateFile.existsSync()
          ? Map<String, Object?>.from(jsonDecode(stateFile.readAsStringSync()) as Map)
          : <String, Object?>{};
      state['announce'] = info?.announce ?? '';
      stateFile.writeAsStringSync(jsonEncode(state));
    } on Object {
      // фоновая проверка просто пропустит раз
    }
  }

  /// Раскрытые группы на вкладке «Серверы»: по умолчанию все свёрнуты,
  /// выбор человека запоминается.
  Set<String> get openGroups => {for (final g in (local?.prefs['openGroups'] as List? ?? const [])) '$g'};

  void toggleGroup(String name) {
    final l = local;
    if (l == null) return;
    final open = openGroups;
    if (!open.remove(name)) open.add(name);
    l.prefs = {...l.prefs, 'openGroups': open.toList()};
    notifyListeners();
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

  // ───────── Обновление приложения ─────────

  /// Новая версия приложения, если вышла.
  UpdateInfo? appUpdate;

  /// Доля скачанного APK; null — не качаем.
  double? updateProgress;

  /// Подсказка под кнопкой «Обновить» (нужно разрешение, ошибка).
  String? updateNote;
  bool updateChecking = false;
  List<String> _abis = const [];
  DateTime? _updateTriedAt;

  /// Сама обновляется только сборка из CI (Android и Windows).
  bool get canSelfUpdate => (Platform.isAndroid || Platform.isWindows) && appBuild > 0;

  /// Расширение файла обновления: APK на Android, установщик на Windows.
  static String get _updExt => Platform.isWindows ? 'exe' : 'apk';

  void _autoCheckAppUpdate() {
    if (!canSelfUpdate || updateChecking || updateProgress != null) return;
    final now = DateTime.now();
    final last = DateTime.fromMillisecondsSinceEpoch((_pref<num>('updateCheckedAt') ?? 0).toInt());
    // При запуске, дальше раз в сутки; после неудачи — не чаще раза в час.
    if (_updateTriedAt != null && now.difference(last) < const Duration(hours: 24)) return;
    if (_updateTriedAt != null && now.difference(_updateTriedAt!) < const Duration(hours: 1)) return;
    unawaited(checkAppUpdate());
  }

  /// Узнать о новой версии; возвращает текст для пользователя.
  Future<String> checkAppUpdate() async {
    if (!canSelfUpdate) return 'Эта сборка не обновляется сама';
    if (updateChecking) return 'Уже проверяем';
    updateChecking = true;
    _updateTriedAt = DateTime.now();
    notifyListeners();
    try {
      if (_abis.isEmpty) _abis = await CoreChannel.abis();
      final u = await fetchUpdate(appChannel);
      if (u == null) return 'Не удалось узнать о новой версии';
      _setPref('updateCheckedAt', DateTime.now().millisecondsSinceEpoch);
      appUpdate = u.build > appBuild && u.pick(_abis) != null ? u : null;
      return appUpdate == null ? 'У вас последняя версия' : 'Доступна ${updateTitle(appUpdate!)}';
    } on NoReleaseYet {
      _setPref('updateCheckedAt', DateTime.now().millisecondsSinceEpoch);
      appUpdate = null;
      return 'У вас последняя версия';
    } catch (e) {
      return 'Не удалось проверить обновления: ${netReason(e)}';
    } finally {
      updateChecking = false;
      notifyListeners();
    }
  }

  static String updateTitle(UpdateInfo u) =>
      u.version.isEmpty ? 'сборка ${u.build}' : 'версия ${u.version} (сборка ${u.build})';

  /// Скачать APK своей архитектуры и открыть системный установщик.
  Future<void> installAppUpdate() async {
    var u = appUpdate;
    final l = local;
    if (u == null || l == null || updateProgress != null) return;
    updateNote = null;
    updateProgress = 0;
    notifyListeners();
    // Тестовая сборка перезаливается под тем же именем файла: сведения,
    // полученные часы назад, могут описывать уже заменённый файл (другая
    // контрольная сумма). Перед скачиванием перечитываем update.json.
    try {
      final fresh = await fetchUpdate(appChannel);
      if (fresh != null && fresh.build > appBuild && fresh.pick(_abis) != null) u = appUpdate = fresh;
    } on Object {
      // нет связи — пробуем по прежним сведениям
    }
    final apk = u!.pick(_abis);
    if (apk == null) {
      updateProgress = null;
      notifyListeners();
      return;
    }
    final f = File('${l.home}/update/FixError-${u.build}.$_updExt');
    try {
      if (!f.existsSync()) {
        var shown = 0.0;
        await downloadApk(apk, f, (p) {
          updateProgress = p;
          if (p - shown >= 0.01) {
            shown = p;
            notifyListeners();
          }
        });
      }
      updateProgress = 1;
      notifyListeners();
      final r = await CoreChannel.installApk(f.path, apk.sha256);
      switch (r) {
        case 'ok':
          break;
        case 'permission':
          updateNote = 'Разрешите установку из FixError и нажмите «Установить» ещё раз';
        case 'hash':
          if (f.existsSync()) f.deleteSync();
          updateNote = 'Файл скачался с ошибкой, попробуйте ещё раз';
        default:
          _cleanUpdates();
          updateNote = 'Не удалось установить: $r';
      }
    } catch (e) {
      updateNote = 'Не удалось скачать: ${netReason(e)}';
    } finally {
      updateProgress = null;
      notifyListeners();
    }
  }

  void _onInstall(String status, String message) {
    // Отменили или не встало — скачанный файл не храним; при следующей попытке скачаем заново.
    if (status == 'cancel' || status == 'fail') _cleanUpdates();
    updateNote = switch (status) {
      'cancel' => 'Установка отменена',
      'fail' => 'Не удалось установить: $message',
      _ => null,
    };
    notifyListeners();
  }

  /// Удалить скачанные APK: после установки, отмены или ошибки они не нужны.
  void _cleanUpdates() {
    final l = local;
    if (l == null) return;
    try {
      final dir = Directory('${l.home}/update');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (_) {}
  }

  // ───────── Оформление ─────────

  T? _pref<T>(String k) => local?.prefs[k] as T?;

  void _setPref(String k, Object? v) {
    if (local == null) return;
    local!.prefs = {...local!.prefs, k: v};
    notifyListeners();
  }

  /// Объявление провайдера свёрнуто: запоминаем, какой текст свернули,
  /// новое объявление снова показывается целиком.
  bool announceFolded(String text) => _pref<String>('announceFolded') == _announceKey(text);
  void toggleAnnounce(String text) => _setPref('announceFolded', announceFolded(text) ? null : _announceKey(text));
  static String _announceKey(String t) {
    // FNV-1a: стабилен между запусками (String.hashCode — нет).
    var h = 0x811c9dc5;
    for (final u in t.codeUnits) {
      h = ((h ^ u) * 0x01000193) & 0xffffffff;
    }
    return '${t.length}:$h';
  }

  /// system, light, dark.
  String get themeMode => _pref<String>('theme') ?? 'dark';
  void setThemeMode(String v) => _setPref('theme', v);

  /// Чисто чёрный фон в тёмной теме.
  bool get oled => _pref<bool>('oled') ?? false;
  void setOled(bool v) => _setPref('oled', v);

  /// Свой акцент пользователя (ARGB), null — по умолчанию.
  int? get accent => (_pref<num>('accent'))?.toInt();
  void setAccent(int? v) => _setPref('accent', v);

  /// Использовать цвет провайдера, если он задан.
  bool get providerColor => _pref<bool>('providerColor') ?? true;
  void setProviderColor(bool v) => _setPref('providerColor', v);

  bool get animations => _pref<bool>('animations') ?? true;
  void setAnimations(bool v) => _setPref('animations', v);

  // ───────── Ядро («Общие», «Ресурсы») ─────────

  /// rule, global, direct.
  String get mode => can('mode') ? (_pref<String>('mode') ?? 'rule') : 'rule';
  Future<void> setMode(String v) async {
    if (!can('mode')) return;
    _setPref('mode', v);
    if (running) {
      try {
        await api?.patchConfigs({'mode': v});
      } on Exception {
        // применится при следующем подключении
      }
    }
    await _rebuildConfig(reload: false);
  }

  bool get sniffer => _pref<bool>('sniffer') ?? true;
  Future<void> setSniffer(bool v) => _setCore('sniffer', v);

  /// gvisor, system, mixed.
  /// На Android только gVisor (system и mixed там не пропускают трафик, см. настройки).
  String get stack => Platform.isAndroid ? 'gvisor' : _pref<String>('stack') ?? 'gvisor';
  Future<void> setStack(String v) => _setCore('stack', v);

  /// Только Windows: tun — весь трафик компьютера, proxy — системный прокси
  /// (без TUN; через него идут браузеры и программы, которые его учитывают).
  String get winMode => _pref<String>('winMode') ?? 'tun';
  Future<void> setWinMode(String v) async {
    if (v == winMode) return;
    final was = running || state == 'starting';
    _setPref('winMode', v);
    if (was) {
      // TUN и системный прокси на ходу не переключаются: переподключаемся.
      await CoreChannel.stop();
      await connect();
    } else {
      await _rebuildConfig(reload: false);
    }
  }

  /// Только Windows: запускать вместе с Windows (задача Планировщика).
  bool autostart = false;
  Future<void> setAutostart(bool v) async {
    if (!Platform.isWindows) return;
    final ok = await DesktopCore.setAutostart(v);
    autostart = await DesktopCore.autostart();
    if (!ok) _fail(v ? 'Не удалось включить автозапуск' : 'Не удалось выключить автозапуск');
    notifyListeners();
  }

  bool get ipv6 => _pref<bool>('ipv6') ?? false;
  Future<void> setIpv6(bool v) => _setCore('ipv6', v);

  /// provider или имя из dnsPresets.
  String get dns => can('dns') ? (_pref<String>('dns') ?? 'provider') : 'provider';
  Future<void> setDns(String v) => can('dns') ? _setCore('dns', v) : Future.value();

  bool get lan => can('lan') && (_pref<bool>('lan') ?? false);

  /// Логин:пароль прокси для локальной сети (без пароля через него любое
  /// приложение на телефоне узнало бы адрес сервера VPN).
  String? get lanAuth => local?.lanAuth;
  Future<void> setLan(bool v) => can('lan') ? _setCore('lan', v) : Future.value();

  /// Адрес проверки пинга: свой, иначе провайдера, иначе стандартный.
  String get testUrl {
    final own = can('ping-url') ? _pref<String>('testUrl') : null;
    return own ?? policy.pingUrl ?? 'https://www.gstatic.com/generate_204';
  }

  void setTestUrl(String? v) {
    if (!can('ping-url')) return;
    final u = v == null ? null : Uri.tryParse(v.trim());
    _setPref('testUrl', u != null && (u.isScheme('https') || u.isScheme('http')) && u.host.isNotEmpty ? '$u' : null);
  }

  /// Тайм-аут проверки, секунды.
  int get testTimeout => (_pref<num>('testTimeout') ?? 5).toInt();
  void setTestTimeout(int v) => _setPref('testTimeout', v);

  /// Показывать внешний IP (запрос к стороннему сервису через VPN).
  bool get showExitIp => _pref<bool>('exitIp') ?? false;

  /// Служебный прокси для этого есть в ядре, только пока тумблер включён:
  /// открытый порт на телефоне — лишний признак VPN для других приложений.
  Future<void> setShowExitIp(bool v) async {
    _setPref('exitIp', v);
    exitIp = null;
    notifyListeners();
    await _rebuildConfig();
    if (v && running) unawaited(checkExitIp());
  }

  bool get geoAuto => _pref<bool>('geoAuto') ?? true;
  Future<void> setGeoAuto(bool v) => _setCore('geoAuto', v);

  int get geoHours => (_pref<num>('geoHours') ?? 24).toInt();
  Future<void> setGeoHours(int v) => _setCore('geoHours', v);

  /// Вернуть настройки ядра к тому, что задал провайдер.
  Future<void> resetCore() async {
    final l = local;
    if (l == null) return;
    const keys = ['mode', 'sniffer', 'stack', 'ipv6', 'dns', 'lan', 'testUrl', 'testTimeout', 'geoAuto', 'geoHours'];
    l.prefs = {...l.prefs}..removeWhere((k, _) => keys.contains(k));
    notifyListeners();
    if (running) unawaited(api?.patchConfigs({'mode': 'rule'}).catchError((_) => false));
    await _rebuildConfig();
  }

  /// Сбросить все настройки приложения (подписки остаются).
  Future<void> resetAll() async {
    final l = local;
    if (l == null) return;
    l.prefs = {};
    l.userSplit = null;
    _applySplit();
    notifyListeners();
    await _rebuildConfig();
  }

  Future<void> _setCore(String k, Object? v) async {
    _setPref(k, v);
    await _rebuildConfig();
  }

  String get _proxyAuth => local?.proxyAuth ?? 'fx:';
  int get _proxyPort => local?.proxyPort ?? 0;

  /// Настроить клиент на служебный прокси ядра (127.0.0.1, с паролем).
  void _viaAppProxy(HttpClient c) {
    final port = _proxyPort;
    final auth = _proxyAuth;
    final i = auth.indexOf(':');
    c.findProxy = (_) => 'PROXY 127.0.0.1:$port';
    c.addProxyCredentials(
      '127.0.0.1',
      port,
      '',
      HttpClientBasicCredentials(auth.substring(0, i), auth.substring(i + 1)),
    );
  }

  CoreOptions get coreOptions => CoreOptions(
    mode: mode,
    ipv6: ipv6,
    stack: stack,
    sniffer: sniffer,
    dns: dnsPresets[dns],
    lan: lan,
    lanAuth: local?.lanAuth,
    localProxyPort: showExitIp ? _proxyPort : null,
    localProxyAuth: showExitIp ? _proxyAuth : null,
    geoAutoUpdate: geoAuto,
    geoUpdateHours: geoHours,
    exitProxy: policy.mainGroup,
    tunV4: local?.tunNet.v4,
    tunV6: local?.tunNet.v6,
    desktop: Platform.isWindows ? winMode : null,
    sysProxyPort: Platform.isWindows && winMode == 'proxy' ? local?.sysProxyPort : null,
  );

  /// То же в фоновом изоляте: разбор большой подписки (YAML) занимает сотни
  /// миллисекунд, в основном потоке это заметные подвисания анимаций.
  Future<String> _buildAsync(String body) {
    final secret = local!.secret;
    final options = coreOptions;
    return _buildInIsolate(body, apiSocketName, secret, options);
  }

  /// Пересобрать конфиг ядра из сохранённой подписки (после смены настроек).
  Future<void> _rebuildConfig({bool reload = true}) async {
    final l = local;
    final id = l?.activeId;
    if (l == null || id == null) return;
    final cached = File(l.profileConfig(id));
    if (!cached.existsSync()) return;
    try {
      final path = '${l.home}/config.yaml';
      File(path).writeAsStringSync(await _buildAsync(cached.readAsStringSync()));
      if (running && reload) {
        await api?.reload(path);
        await loadProxies();
      }
    } on Exception catch (e) {
      _fail('Не удалось применить настройки: $e');
    }
  }

  /// geo-файлы ядра в рабочей папке: имя → (размер, дата).
  List<({String name, String file, int size, DateTime? at})> get geoFiles {
    final home = local?.home;
    const files = [
      ('GeoSite', 'GeoSite.dat'),
      ('GeoIP', 'geoip.metadb'),
      ('ASN', 'ASN.mmdb'),
      ('MMDB', 'Country.mmdb'),
    ];
    return [
      for (final (name, file) in files)
        () {
          final f = File('$home/$file');
          final ok = home != null && f.existsSync();
          return (name: name, file: file, size: ok ? f.lengthSync() : 0, at: ok ? f.lastModifiedSync() : null);
        }(),
    ];
  }

  bool geoUpdating = false;

  /// Адреса geo-файлов: из geox-url подписки, иначе как у ядра по умолчанию.
  Map<String, String> get _geoUrls {
    const def = {
      'GeoSite.dat': 'https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/geosite.dat',
      'geoip.metadb': 'https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/geoip.metadb',
      'ASN.mmdb': 'https://github.com/xishang0128/geoip/releases/download/latest/GeoLite2-ASN.mmdb',
      'Country.mmdb': 'https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/country.mmdb',
    };
    final out = Map<String, String>.of(def);
    try {
      final l = local;
      final id = l?.activeId;
      if (l == null || id == null) return out;
      final doc = loadYaml(File(l.profileConfig(id)).readAsStringSync());
      final g = doc is Map ? doc['geox-url'] : null;
      if (g is Map) {
        for (final (key, file) in const [
          ('geosite', 'GeoSite.dat'),
          ('geoip', 'geoip.metadb'),
          ('asn', 'ASN.mmdb'),
          ('mmdb', 'Country.mmdb'),
        ]) {
          final v = g[key];
          if (v is String && v.startsWith('https://')) out[file] = v;
        }
      }
    } on Object {
      // нет конфига или он испорчен — адреса по умолчанию
    }
    return out;
  }

  /// Скачать geo-файлы заново. С VPN — через служебный прокси ядра (как
  /// остальной трафик), без VPN — напрямую. Возвращает текст для человека.
  Future<String> updateGeo() async {
    final home = local?.home;
    if (home == null || geoUpdating) return 'Обновление уже идёт';
    geoUpdating = true;
    notifyListeners();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    // Служебный прокси есть только при включённом «Внешний IP»; иначе напрямую
    // (само приложение в туннель не входит).
    if (running && showExitIp) _viaAppProxy(c);
    var ok = 0;
    final failed = <String>[];
    try {
      for (final MapEntry(key: file, value: url) in _geoUrls.entries) {
        final tmp = File('$home/$file.part');
        try {
          final req = await c.getUrl(Uri.parse(url));
          final res = await req.close().timeout(const Duration(seconds: 30));
          if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
          final sink = tmp.openWrite();
          await res.pipe(sink).timeout(const Duration(minutes: 3));
          if (tmp.lengthSync() < 1024) throw const FormatException('пустой файл');
          tmp.renameSync('$home/$file');
          ok++;
        } on Object {
          failed.add(file);
          if (tmp.existsSync()) tmp.deleteSync();
        }
      }
      if (ok > 0 && running) await _rebuildConfig();
    } finally {
      c.close(force: true);
      geoUpdating = false;
      notifyListeners();
    }
    if (failed.isEmpty) return 'Geo-файлы обновлены';
    if (ok == 0) return 'Не удалось скачать geo-файлы. Проверьте интернет и попробуйте ещё раз';
    return 'Обновлено $ok из ${ok + failed.length}, не скачались: ${failed.join(', ')}';
  }

  // ───────── Внешний IP ─────────

  /// Сервер главной группы, для которого показан внешний IP.
  String? _ipLeaf;

  String? _mainLeaf() {
    final g = mainGroup;
    if (g == null) return null;
    final path = resolvePath(proxies, g.name);
    return path.isEmpty ? null : path.last;
  }

  /// Узнать внешний адрес через служебный прокси ядра: сначала ipwho.is
  /// (страна и город), если не ответил — api.ipify.org (только адрес).
  Future<void> checkExitIp() async {
    if (!running || !showExitIp || exitIpLoading) return;
    exitIpLoading = true;
    _ipLeaf = _mainLeaf();
    notifyListeners();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    _viaAppProxy(c);
    Future<Map?> get(String url) async {
      try {
        final req = await c.getUrl(Uri.parse(url));
        final res = await req.close().timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) return null;
        final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
        final v = jsonDecode(body);
        return v is Map ? v : null;
      } on Object {
        return null;
      }
    }

    try {
      // Сразу после подключения ядро ещё выбирает сервер (fallback проверяет
      // узлы), первый запрос может не пройти — несколько попыток с паузой.
      for (var attempt = 0; attempt < 4 && running && exitIp == null; attempt++) {
        if (attempt > 0) await Future<void>.delayed(Duration(seconds: 2 * attempt));
        // Сначала IPv4: api.ipify.org отвечает только по IPv4. Иначе узел, который
        // выходит в интернет через IPv6 (WARP), показывал бы IPv6-адрес.
        final v4 = await get('https://api.ipify.org?format=json');
        final ip = v4?['ip'] is String ? v4!['ip'] as String : null;
        final who = await get('https://ipwho.is/${ip ?? ''}?lang=ru&fields=ip,success,country,country_code,city');
        final ok = who != null && who['success'] != false && who['ip'] is String;
        final shown = ip ?? (ok ? who['ip'] as String : null);
        if (shown == null) continue;
        exitIp = (
          ip: shown,
          country: ok ? who['country'] as String? : null,
          city: ok ? who['city'] as String? : null,
          code: ok ? (who['country_code'] as String?)?.toLowerCase() : null,
        );
      }
    } finally {
      c.close(force: true);
      exitIpLoading = false;
      notifyListeners();
    }
  }

  // ───────── Объявления ─────────

  /// Объявления, которые человек не закрыл: сначала новые.
  List<NewsItem> get news {
    final id = local?.activeId;
    final seen = <String>{};
    final all = [
      for (final n in [...policy.news, ..._feed])
        if (seen.add(n.id)) n,
    ];
    if (id == null) return all;
    final gone = NewsState(local!.home).dismissed(id);
    final list = all.where((n) => !gone.contains(n.id)).toList();
    list.sort((a, b) => (b.date ?? DateTime(2000)).compareTo(a.date ?? DateTime(2000)));
    return list;
  }

  Set<String> get _readNews {
    final id = local?.activeId;
    return id == null ? const {} : NewsState(local!.home).read(id);
  }

  bool isUnread(NewsItem n) => !_readNews.contains(n.id);
  int get unreadNews => news.where(isUnread).length;

  void markNewsRead([Iterable<NewsItem>? items]) {
    final id = local?.activeId;
    if (id == null) return;
    NewsState(local!.home).markRead(id, [for (final n in items ?? news) n.id]);
    notifyListeners();
  }

  void dismissNews(NewsItem n) {
    final id = local?.activeId;
    if (id == null) return;
    NewsState(local!.home).dismiss(id, n.id);
    notifyListeners();
  }

  void _loadFeed() {
    final l = local;
    final id = l?.activeId;
    _feed = l == null || id == null ? const [] : NewsState(l.home).loadFeed(id);
  }

  Future<void> _fetchFeed(StoredProfile p, SubscriptionInfo i) async {
    final l = local;
    final url = i.policy.newsUrl;
    if (l == null) return;
    if (url == null) {
      NewsState(l.home).saveFeed(p.id, const []);
    } else {
      // HWID — только своему провайдеру: лента на чужом хосте его не получает.
      final headers = requestHeaders(hwid: l.hwid, os: 'Android');
      if (Uri.tryParse(url)?.host != Uri.tryParse(p.url)?.host) headers.remove('x-hwid');
      final items = await fetchNews(url, headers);
      NewsState(l.home).saveFeed(p.id, items);
    }
    if (p.id == l.activeId) _loadFeed();
  }

  // ───────── Подписка: срок и кнопки ─────────

  /// Сколько дней осталось (null — бессрочно).
  int? get daysLeft => daysUntil(info?.expire);

  /// Один подсчёт для главной и списка подписок.
  static int? daysUntil(DateTime? exp) {
    if (exp == null) return null;
    // Целые оставшиеся сутки, как считает панель («Осталось 4 дн.» при 4,5 суток);
    // последние часы считаем за день, чтобы не написать «истекла» раньше времени.
    final left = exp.difference(DateTime.now().toUtc());
    if (left.isNegative) return 0;
    return left.inHours < 24 ? 1 : left.inDays;
  }

  /// Окно «скоро закончится»: подписка (fixerror-topup-days, по умолчанию 3 дня)
  /// или трафик (fixerror-traffic-left, по умолчанию 10 %). Пороги задаёт провайдер,
  /// 0 выключает. Без ссылки на оплату окна нет.
  ({String title, String text, String button, String url, bool traffic})? get renewAlert {
    final p = policy;
    final i = info;
    final payUrl = p.topupUrl ?? p.renewUrl;
    final left = daysLeft;
    final days = p.topupDays ?? 3;
    final byDays = payUrl != null && left != null && days > 0 && left <= days;
    final total = i?.total ?? 0;
    final rest = total > 0 ? (total - (i?.used ?? 0)).clamp(0, total) : null;
    final thr = total > 0 ? trafficThreshold(p.trafficLeft ?? '10%', total) : null;
    final trafficUrl = p.trafficUrl ?? payUrl;
    final byTraffic = trafficUrl != null && rest != null && thr != null && thr > 0 && rest <= thr;
    ({String title, String text, String button, String url, bool traffic}) daysAlert() => (
      title: left! <= 0 ? 'Подписка закончилась' : 'Подписка скоро закончится',
      text: left <= 0 ? 'Продлите её, чтобы VPN снова работал.' : 'Осталось ${daysWord(left)}.',
      button: p.topupText ?? 'Пополнить баланс',
      url: payUrl!,
      traffic: false,
    );
    ({String title, String text, String button, String url, bool traffic}) trafficAlert() => (
      title: rest! <= 0 ? 'Трафик закончился' : 'Заканчивается трафик',
      text: 'Осталось ${bytes(rest)} из ${bytes(total)}.',
      button: p.trafficText ?? 'Купить трафик',
      url: trafficUrl!,
      traffic: true,
    );
    if (byDays && left <= 0) return daysAlert();
    if (byTraffic && rest <= 0) return trafficAlert();
    if (byDays) return daysAlert();
    if (byTraffic) return trafficAlert();
    return null;
  }

  /// Запуск запрошен, а служба ещё не отчиталась: без этого между «Подключение»
  /// и «Подключено» на секунду мелькало «Не подключено».
  DateTime? _startAsked;

  bool get _awaitingStart =>
      _startAsked != null && DateTime.now().difference(_startAsked!) < const Duration(seconds: 20);

  /// off, connecting, on
  String get power {
    if (running) return 'on';
    if (busy || state == 'starting' || _awaitingStart) return 'connecting';
    return 'off';
  }

  Future<void> init() async {
    final p = await CoreChannel.paths();
    local = LocalState(p.home, deviceId: p.device);
    logPath = p.log;
    final saved = local!.subscriptionInfo; // заодно переносит старую подписку в профили
    if (saved != null) info = SubscriptionInfo.fromJson(saved);
    _loadOffline();
    _loadFeed();
    _writeNotifyTarget();
    notifyListeners();
    CoreChannel.onEvents(link: _onLink, install: _onInstall);
    _cleanUpdates();
    if (Platform.isWindows) autostart = await DesktopCore.autostart();
    final first = await CoreChannel.takeLink();
    if (first != null) _onLink(first);
    _watchLifecycle();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    await _poll();
    // Первый замер, когда загрузится список серверов (с VPN или из сохранённого конфига).
    unawaited(Future<void>.delayed(const Duration(seconds: 2), autoPing));
    if (autoConnect && hasSubscription && state == 'stopped') unawaited(connect());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    unawaited(_stopProbe());
    _trafficSub?.cancel();
    _errors.close();
    _links.close();
    super.dispose();
  }

  Future<void> _poll() async {
    final tick = _tick++;
    final s = await CoreChannel.status();
    final wasRunning = running;
    // Начало заново считается от «сколько работает» на каждом опросе и
    // дрожит на миллисекунды: перемену видим только при сдвиге больше 2 с.
    final moved =
        (s.since == null) != (since == null) ||
        (s.since != null && since != null && s.since!.difference(since!).abs() > const Duration(seconds: 2));
    final changed = s.state != state || moved;
    state = s.state;
    if (moved) since = s.since;
    if (state == 'running' || state == 'starting' || state.startsWith('error')) _startAsked = null;
    if (running) {
      if (!wasRunning) {
        conns.startSession(since);
        _runningAt = DateTime.now();
        proxies = const {};
        // Старые пинги остаются на экране, пока не придут новые замеры.
        unawaited(
          _applySelections().then((_) {
            unawaited(checkExitIp());
            autoPing(force: true);
          }),
        );
      } else if (proxies.isEmpty || tick % 10 == 0) {
        loadProxies();
      }
      if (_trafficSub == null) _watchTraffic();
    } else if (wasRunning) {
      conns.endSession();
      _trafficSub?.cancel();
      _trafficSub = null;
      _loadOffline();
      // Без VPN серверы перемеряются через пробное ядро; список уже из сохранённого конфига.
      unawaited(Future<void>.delayed(const Duration(seconds: 2), () => autoPing(force: true)));
      speed = (up: 0, down: 0);
      upHistory.clear();
      downHistory.clear();
      exitIp = null;
    }
    if (s.state.startsWith('error')) _fail(s.state.substring(6).trim());
    // Первая проверка сразу после запуска, дальше раз в минуту (и без VPN тоже).
    if (tick % 60 == 0) {
      _autoUpdate();
      _autoCheckAppUpdate();
    }
    // Пинги сами перемеряются раз в 3 минуты, но только пока приложение на экране.
    if (tick > 0 && tick % 180 == 0) autoPing();
    // Без VPN и без перемен не перестраиваем весь интерфейс каждую секунду.
    if (running || changed || wasRunning || _awaitingStart) notifyListeners();
  }

  /// Подписка из ссылки: fixerror://install-config?url=… (и clash://, clashmeta://),
  /// или просто https-ссылка в параметре.
  static String? subscriptionFromLink(String link) {
    final u = Uri.tryParse(link);
    if (u == null) return null;
    final v = u.queryParameters['url'];
    if (v == null || v.isEmpty) return null;
    final target = Uri.tryParse(v);
    if (target == null || !subscriptionSchemeOk(target)) return null;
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
    // Окно «скоро закончится» по старым данным могло бы висеть зря (подписку
    // уже продлили): тогда сверяемся с провайдером чаще, раз в 15 минут.
    final every = renewAlert != null ? const Duration(minutes: 15) : Duration(hours: hours);
    if (at != null && DateTime.now().difference(at) < every) return;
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
      if (!quiet) _fail('Не удалось обновить подписку: ${netReason(e)}');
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
    final config = await _buildAsync(sub.body);
    File(l.profileConfig(p.id)).writeAsStringSync(sub.body);
    l.setProfileInfo(p.id, sub.info.toJson());
    if (!running && p.id == l.activeId) _loadOffline();
    unawaited(_fetchFeed(p, sub.info).then((_) => notifyListeners()));
    if (!apply) return;
    final path = '${l.home}/config.yaml';
    File(path).writeAsStringSync(config);
    info = sub.info;
    _applySplit();
    _writeNotifyTarget();
    if (running) {
      await api?.reload(path);
      await loadProxies();
      // После перезагрузки конфига ядро ставит в группах первый сервер — возвращаем выбор.
      await _applySelections();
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
      _fail('Не удалось обновить подписку: ${netReason(e)}');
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
    _loadOffline();
    _loadFeed();
    _writeNotifyTarget();
    notifyListeners();
    final cached = File(l.profileConfig(id));
    if (cached.existsSync() && running) {
      try {
        final path = '${l.home}/config.yaml';
        File(path).writeAsStringSync(await _buildAsync(cached.readAsStringSync()));
        _applySplit();
        await api?.reload(path);
        await loadProxies();
      } on Exception {
        // ниже обновим из сети
      }
    }
    await refresh();
  }

  /// Вставили ссылку (поле, буфер, ссылка fixerror://): подписка добавляется
  /// и скачивается. Подключение только по кнопке или если провайдер включил
  /// fixerror-auto-connect.
  Future<bool> importSubscription(String url) async {
    if (busy) return false;
    busy = true;
    notifyListeners();
    try {
      final ok = await addProfile(url);
      if (ok && !running && state != 'starting' && autoConnect) unawaited(connect());
      return ok;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Добавить подписку. Новая становится активной.
  Future<bool> addProfile(String url) async {
    final l = local;
    final u = Uri.tryParse(url.trim());
    if (l == null || u == null || !subscriptionSchemeOk(u) || u.host.isEmpty) {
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
    Selections(l.home).remove(id);
    _writeNotifyTarget();
    if (wasActive) {
      final p = l.active;
      info = p?.info == null ? null : SubscriptionInfo.fromJson(p!.info!);
      _loadOffline();
      _loadFeed();
    }
    notifyListeners();
  }

  /// Понятная пользователю причина сетевой ошибки вместо сырого текста исключения.
  static String netReason(Object e) {
    final t = e.toString();
    if (RegExp(r'Failed host lookup|Network is unreachable|No address associated').hasMatch(t)) {
      return 'нет сети или сервер провайдера не найден';
    }
    if (RegExp(r'timed out|TimeoutException', caseSensitive: false).hasMatch(t)) return 'сервер не ответил вовремя';
    if (RegExp(r'Connection refused|Connection reset|Connection closed').hasMatch(t)) {
      return 'сервер провайдера недоступен';
    }
    if (RegExp(r'Handshake|CERTIFICATE', caseSensitive: false).hasMatch(t)) return 'ошибка защищённого соединения';
    return t;
  }

  void _fail(String raw) {
    // Адрес подписки — секрет (по нему подписку может забрать кто угодно):
    // в тексте ошибки его не показываем.
    final msg = raw.replaceAll(RegExp(r'''(https?|wss?)://[^\s'",)]+'''), 'адрес подписки');
    if (_lastError == msg) return;
    _lastError = msg;
    error = msg;
    _errors.add(msg);
  }

  Future<void> loadProxies() async {
    try {
      proxies = await api!.proxies();
      _rememberAuto();
      // «Авто» сменило сервер — внешний IP прежнего уже неверен.
      final leaf = _mainLeaf();
      if (showExitIp && _ipLeaf != null && leaf != null && leaf != _ipLeaf && !exitIpLoading) {
        exitIp = null;
        unawaited(checkExitIp());
      }
      notifyListeners();
    } on Exception {
      // ядро ещё запускается
    }
  }

  static const _autoTypes = {'URLTest', 'Fallback', 'LoadBalance'};

  void _rememberAuto() {
    final l = local;
    final id = l?.activeId;
    if (l == null || id == null) return;
    final m = <String, String>{
      for (final p in proxies.values)
        if (_autoTypes.contains(p.type) && p.now != null && p.now!.isNotEmpty) p.name: p.now!,
    };
    try {
      Selections(l.home).saveLast(id, m);
    } on Object {
      // не удалось сохранить — после отключения покажем первый сервер группы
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
        upHistory.add(v.up);
        downHistory.add(v.down);
        if (upHistory.length > speedHistory) upHistory.removeAt(0);
        if (downHistory.length > speedHistory) downHistory.removeAt(0);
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
      try {
        await _fetch(l.active!, apply: true);
      } on Exception catch (e) {
        // Провайдер недоступен, но подписка уже скачивалась — подключаемся по
        // сохранённой копии, как другие клиенты, а не отказываем совсем.
        if (!await _applySaved(l.active!)) rethrow;
        _fail('Подписка не обновилась (${netReason(e)}), подключаюсь по сохранённой');
      }
      if (!await CoreChannel.prepare()) {
        _fail(
          Platform.isWindows
              ? 'Не найдено ядро prizrak.exe рядом с приложением, переустановите FixError'
              : 'Без разрешения на VPN подключиться нельзя',
        );
        return;
      }
      await _stopProbe();
      _startAsked = DateTime.now();
      if (Platform.isWindows) DesktopCore.sysProxyPort = winMode == 'proxy' ? l.sysProxyPort : null;
      await CoreChannel.start();
    } on Exception catch (e) {
      _fail(e is SubscriptionException ? '$e' : 'Не удалось подключиться: ${netReason(e)}');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Собрать config.yaml из сохранённой копии подписки. false — копии нет или она битая.
  Future<bool> _applySaved(StoredProfile p) async {
    final l = local!;
    final f = File(l.profileConfig(p.id));
    if (!f.existsSync()) return false;
    try {
      final config = await _buildAsync(f.readAsStringSync());
      File('${l.home}/config.yaml').writeAsStringSync(config);
    } on Object {
      return false;
    }
    _applySplit();
    _writeNotifyTarget();
    return true;
  }

  Future<void> toggle() async {
    if (busy) return;
    if (running || state == 'starting' || _awaitingStart) {
      _startAsked = null;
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
      await importSubscription(u);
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

  /// Выбрать вариант в группе. Без VPN выбор запоминается и применяется
  /// при подключении.
  Future<void> select(String group, String name) async {
    final l = local;
    if (!can('servers') || l == null) return;
    final id = l.activeId;
    if (id != null) Selections(l.home).save(id, group, name);
    if (running) {
      await api?.select(group, name);
      await loadProxies();
      if (showExitIp) {
        exitIp = null;
        unawaited(checkExitIp());
      }
    } else {
      _loadOffline();
      notifyListeners();
    }
  }

  /// Группы и серверы из сохранённого конфига активной подписки (VPN выключен).
  int _offlineGen = 0;

  @visibleForTesting
  void reloadOfflineForTest() => _loadOffline();

  void _loadOffline() {
    final l = local;
    final id = l?.activeId;
    final gen = ++_offlineGen;
    if (l == null || id == null) {
      _offline = null;
      proxies = const {};
      return;
    }
    final f = File(l.profileConfig(id));
    if (!f.existsSync()) {
      _offline = null;
      proxies = const {};
      return;
    }
    // Разбор в фоновом изоляте, чтобы не подвисал интерфейс.
    unawaited(() async {
      try {
        final text = f.readAsStringSync();
        final sel = Selections(l.home);
        final selected = sel.read(id);
        final last = sel.readLast(id);
        final o = await _parseOfflineInIsolate(text, selected, last);
        if (gen != _offlineGen || running) return;
        _offline = o;
        proxies = o.proxies;
      } on Object {
        if (gen != _offlineGen || running) return;
        // повреждённый конфиг: серверы появятся после обновления подписки
        _offline = null;
        proxies = const {};
      }
      notifyListeners();
    }());
  }

  /// После запуска ядра: выбрать серверы, отмеченные до подключения.
  Future<void> _applySelections() async {
    final l = local;
    final id = l?.activeId;
    for (var i = 0; i < 20 && running && proxies.isEmpty; i++) {
      await loadProxies();
      if (proxies.isEmpty) await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    final a = api;
    if (l == null || id == null || a == null || !can('servers')) return;
    var changed = false;
    for (final e in Selections(l.home).read(id).entries) {
      final g = proxies[e.key];
      if (g == null || !g.isSelector || !g.all.contains(e.value) || g.now == e.value) continue;
      try {
        await a.select(e.key, e.value);
        changed = true;
      } on Exception {
        // группа могла исчезнуть из новой версии подписки
      }
    }
    if (changed) await loadProxies();
  }

  /// Пинг варианта: свежий замер, иначе последний от ядра. У группы — пинг
  /// её текущего сервера.
  int? delay(String name) {
    if (pings.containsKey(name)) return pings[name];
    // Цепочка выбора: группа → вложенная группа → сервер. Берём самый глубокий
    // узел, у которого есть замер: без VPN выбор во вложенной группе бывает
    // неизвестен, а сама она измерена как вариант другой группы.
    final path = resolvePath(proxies, name);
    for (final n in path.reversed) {
      if (pings.containsKey(n)) return pings[n];
    }
    return delayOf(proxies, name);
  }

  bool isPinging(String name) {
    if (pinging.contains(name)) return true;
    return resolvePath(proxies, name).any(pinging.contains);
  }

  /// Перемерить пинг одного варианта. С VPN — через ядро (адрес проверки
  /// задаёт провайдер), без VPN — временем TCP-соединения с сервером.
  Future<void> ping(String name) async {
    if (pinging.contains(name)) return;
    pinging.add(name);
    notifyListeners();
    try {
      pings[name] = await _measure(name);
    } finally {
      pinging.remove(name);
      notifyListeners();
    }
  }

  DateTime? _runningAt;

  Future<int?> _measure(String name) async {
    if (running) {
      // Сразу после подключения ядро ещё разрешает адреса серверов и первый
      // замер теряется (на главной оставался «–»): в первые 20 секунд повторяем.
      for (var attempt = 0; ; attempt++) {
        int? d;
        try {
          d = await api!.delay(name);
        } on Exception {
          d = null;
        }
        if (d != null && d > 0) return d;
        final fresh = _runningAt != null && DateTime.now().difference(_runningAt!) < const Duration(seconds: 20);
        if (attempt >= 1 || !fresh || !running) return null;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    // Без VPN — тем же замером через отдельное ядро без TUN (так делают и
    // клиенты на mihomo с встроенным ядром). У группы меряем выбранный в ней
    // сервер: в этом ядре выбор групп по умолчанию.
    final path = resolvePath(proxies, name);
    final leaf = path.isEmpty ? name : path.last;
    final probe = await _probeApi();
    if (probe != null) {
      // Только что поднятое ядро ещё разрешает адреса серверов: первые замеры
      // теряются, поэтому в первые 15 секунд неудачный замер повторяем.
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final d = await probe.delay(leaf);
          if (d != null && d > 0) return d;
        } on Exception {
          // ниже — повтор или «нет ответа»
        }
        final at = _probeAt;
        if (at == null || DateTime.now().difference(at) > const Duration(seconds: 15)) break;
      }
      return null;
    }
    // Ядро не запустилось: хотя бы время TCP-соединения с сервером.
    final e = _offline?.endpoints[leaf];
    if (e == null) return null;
    return OfflineConfig.tcpPing(e.host, e.port);
  }

  CoreApi? _probe;
  DateTime? _probeAt;
  Future<CoreApi?>? _probeStarting;
  Timer? _probeIdle;

  /// Ядро для пинга без VPN: запускается при первом замере, гаснет через
  /// полторы минуты без замеров и при включении VPN.
  Future<CoreApi?> _probeApi() async {
    _probeIdle?.cancel();
    _probeIdle = Timer(const Duration(seconds: 90), () => unawaited(_stopProbe()));
    final ready = _probe;
    if (ready != null && await ready.version() != null) return ready;
    _probe = null;
    return _probeStarting ??= _startProbe().whenComplete(() => _probeStarting = null);
  }

  Future<CoreApi?> _startProbe() async {
    final l = local;
    final id = l?.activeId;
    if (l == null || id == null) return null;
    final cached = File(l.profileConfig(id));
    if (!cached.existsSync()) return null;
    try {
      final dir = '${l.home}/probe';
      Directory(dir).createSync(recursive: true);
      final config = await _probeConfigInIsolate(await _buildAsync(cached.readAsStringSync()), apiSocketName);
      File('$dir/config.yaml').writeAsStringSync(config);
      await CoreChannel.probeStop();
      if (await CoreChannel.probeStart(dir, '$dir/config.yaml') <= 0) return null;
      final a = CoreApi('$dir/$apiSocketName', l.secret, testUrl: testUrl, timeoutMs: testTimeout * 1000);
      for (var i = 0; i < 60; i++) {
        if (running) break;
        if (await a.version() != null) {
          _probeAt = DateTime.now();
          return _probe = a;
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    } on Object {
      // ниже — остановка и запасной замер
    }
    await _stopProbe();
    return null;
  }

  Future<void> _stopProbe() async {
    _probeIdle?.cancel();
    _probeIdle = null;
    _probe = null;
    try {
      await CoreChannel.probeStop();
    } on Object {
      // платформа без ядра для пинга (тесты)
    }
  }

  /// Перемерить пинг всех вариантов группы. Тем же замером, что и один
  /// сервер, и не больше четырёх одновременно. Раньше с VPN группа мерилась одним
  /// запросом ядра (/group/…/delay): он проверяет все серверы разом, десятки
  /// TLS-рукопожатий одновременно, и пинг выходил в разы больше, чем при
  /// замере одного сервера (200–300 мс против 10–20).
  Future<void> pingGroup(String group) => pingAll([group]);

  /// Пинг всех вариантов нескольких групп: общий сервер меряется один раз.
  /// Приложение на экране: автозамеры пинга только тогда (в фоне — ни одного, ради батареи).
  bool _visible = true;
  AppLifecycleListener? _lifecycle;
  DateTime? _autoPingAt;

  void _watchLifecycle() {
    _lifecycle = AppLifecycleListener(
      onStateChange: (s) {
        final v = s == AppLifecycleState.resumed;
        if (v == _visible) return;
        _visible = v;
        if (v) autoPing();
      },
    );
  }

  /// Перемерить пинг всех видимых групп, как FlClashX: при открытии приложения
  /// и вкладки «Серверы», после подключения и отключения и раз в 3 минуты.
  /// Без [force] — не чаще раза в минуту. Только пока приложение на экране.
  void autoPing({bool force = false}) {
    if (!_visible || proxies.isEmpty || pinging.isNotEmpty) return;
    final now = DateTime.now();
    if (!force && _autoPingAt != null && now.difference(_autoPingAt!) < const Duration(minutes: 1)) return;
    final groups = [for (final g in visibleGroups(proxies)) g.name];
    if (groups.isEmpty) return;
    _autoPingAt = now;
    unawaited(pingAll(groups));
  }

  Future<void> pingAll(Iterable<String> groups) async {
    final todo = <String>{
      for (final group in groups)
        for (final m in proxies[group]?.all ?? const <String>[])
          if (!pinging.contains(m)) m,
    }.toList();
    if (todo.isEmpty) return;
    pinging.addAll(todo);
    notifyListeners();
    var next = 0;
    Future<void> worker() async {
      while (next < todo.length) {
        final m = todo[next++];
        try {
          pings[m] = await _measure(m);
        } finally {
          pinging.remove(m);
          notifyListeners();
        }
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
  }

  /// Главная группа выбора сервера: первая видимая в шаблоне.
  ProxyNode? get mainGroup {
    final want = policy.mainGroup;
    if (want != null && proxies[want]?.isGroup == true) return proxies[want];
    final g = visibleGroups(proxies);
    return g.isEmpty ? null : g.first;
  }
}

Future<String> _probeConfigInIsolate(String built, String socket) => Isolate.run(() => probeCoreConfig(built, socket));

// Верхнего уровня, а не внутри методов контроллера: замыкание для Isolate.run
// не должно захватывать контроллер (его нельзя передать в другой изолят).
Future<String> _buildInIsolate(String body, String socket, String secret, CoreOptions options) =>
    Isolate.run(() => buildCoreConfig(body, controllerSocket: socket, secret: secret, options: options));

Future<OfflineConfig> _parseOfflineInIsolate(String text, Map<String, String> selected, Map<String, String> last) =>
    Isolate.run(() => OfflineConfig.parse(text, selected: selected, last: last));
