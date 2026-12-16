import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Ядро на Windows: prizrak.exe рядом с fixerror.exe, дочерний процесс
/// приложения. TUN-адаптер (wintun), маршруты и фильтры от утечек DNS ядро
/// создаёт само, поэтому приложение работает с правами администратора
/// (windows/runner/runner.exe.manifest).
///
/// Здесь же то, что на Android делает Kotlin: ссылки fixerror://, установка
/// обновления, системный прокси, автозапуск.
class DesktopCore {
  DesktopCore._();

  static const _ch = MethodChannel('fixerror/desktop');

  static Process? _proc;
  static Process? _probe;
  static String _state = 'stopped';
  static DateTime? _since;
  static bool _stopping = false;
  static String? _pendingLink;

  /// Порт системного прокси, пока ядро работает в режиме «Системный прокси».
  static int? sysProxyPort;

  static String get home {
    final base = Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
    return '$base\\FixError';
  }

  static String get _dir => File(Platform.resolvedExecutable).parent.path;
  static String get coreExe => '$_dir\\prizrak.exe';
  static String get _pidFile => '$home\\core.pid';
  static String get _probePidFile => '$home\\probe\\core.pid';

  /// Аргументы запуска: ссылка, с которой открыли приложение.
  static void setArgs(List<String> args) {
    for (final a in args) {
      if (a.contains('://')) _pendingLink = a;
    }
  }

  static Future<({String home, String log, String? device})> paths() async {
    final h = home;
    Directory(h).createSync(recursive: true);
    // Прошлый запуск мог упасть, не остановив ядро и не убрав системный прокси.
    await _killStale(_pidFile);
    await _killStale(_probePidFile);
    await clearSystemProxy(onlyOurs: true);
    return (home: h, log: '$h\\core.log', device: await _machineId());
  }

  /// Права администратора нужны для TUN. `net session` без них завершается с ошибкой.
  static Future<bool> isAdmin() async {
    try {
      final r = await Process.run('net', ['session']);
      return r.exitCode == 0;
    } on Object {
      return false;
    }
  }

  static Future<bool> prepare() async {
    return File(coreExe).existsSync();
  }

  /// Запустить ядро с готовым конфигом (home/config.yaml).
  static Future<void> start() async {
    if (_proc != null) return;
    final h = home;
    _state = 'starting';
    _since = null;
    final log = File('$h\\core.log').openWrite();
    try {
      final p = await Process.start(coreExe, ['-d', h, '-f', '$h\\config.yaml'], workingDirectory: h);
      _proc = p;
      File(_pidFile).writeAsStringSync('${p.pid}');
      p.stdout.listen(log.add, onError: (_) {});
      p.stderr.listen(log.add, onError: (_) {});
      unawaited(
        p.exitCode.then((code) async {
          if (identical(_proc, p)) _proc = null;
          await log.flush();
          await log.close();
          _deleteQuiet(_pidFile);
          await clearSystemProxy();
          if (_stopping) {
            _state = 'stopped';
          } else {
            _state = 'error: ядро остановилось (код $code), подробности в журнале';
          }
          _stopping = false;
          _since = null;
        }),
      );
      unawaited(_waitReady(p));
    } on Object catch (e) {
      await log.close();
      _proc = null;
      _state = 'error: не удалось запустить ядро: $e';
    }
  }

  /// Ядро готово, когда отвечает его API; тогда же включаем системный прокси.
  static Future<void> _waitReady(Process p) async {
    final sock = '$home\\api.sock';
    for (var i = 0; i < 120 && identical(_proc, p); i++) {
      if (await _apiAlive(sock)) {
        final port = sysProxyPort;
        if (port != null) await setSystemProxy(port);
        _state = 'running';
        _since = DateTime.now();
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (identical(_proc, p)) {
      _state = 'error: ядро не ответило за 30 с, подробности в журнале';
      await stop();
      _state = 'error: ядро не ответило за 30 с, подробности в журнале';
    }
  }

  static Future<bool> _apiAlive(String sock) async {
    try {
      final s = await Socket.connect(
        InternetAddress(sock, type: InternetAddressType.unix),
        0,
        timeout: const Duration(seconds: 1),
      );
      s.destroy();
      return true;
    } on Object {
      return false;
    }
  }

  static Future<void> stop() async {
    final p = _proc;
    await clearSystemProxy();
    if (p == null) {
      _state = 'stopped';
      return;
    }
    _stopping = true;
    p.kill();
    try {
      await p.exitCode.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      await Process.run('taskkill', ['/F', '/PID', '${p.pid}']);
    }
    _proc = null;
    _state = 'stopped';
    _since = null;
  }

  static Future<({String state, int pid, DateTime? since})> status() async =>
      (state: _state, pid: _proc?.pid ?? 0, since: _since);

  // ───────── Ядро для пинга без VPN ─────────

  static Future<int> probeStart(String dir, String config) async {
    await probeStop();
    try {
      final p = await Process.start(coreExe, ['-d', dir, '-f', config], workingDirectory: dir);
      _probe = p;
      File(_probePidFile).writeAsStringSync('${p.pid}');
      p.stdout.drain<void>();
      p.stderr.drain<void>();
      unawaited(p.exitCode.then((_) => identical(_probe, p) ? _probe = null : null));
      return p.pid;
    } on Object {
      return 0;
    }
  }

  static Future<void> probeStop() async {
    final p = _probe;
    _probe = null;
    if (p == null) return;
    p.kill();
    try {
      await p.exitCode.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      await Process.run('taskkill', ['/F', '/PID', '${p.pid}']);
    }
    _deleteQuiet(_probePidFile);
  }

  /// Остановить ядро, оставшееся от упавшего запуска (только если это prizrak.exe).
  static Future<void> _killStale(String pidFile) async {
    final f = File(pidFile);
    if (!f.existsSync()) return;
    final pid = int.tryParse(f.readAsStringSync().trim());
    _deleteQuiet(pidFile);
    if (pid == null || pid <= 0) return;
    try {
      final r = await Process.run('tasklist', ['/FI', 'PID eq $pid', '/FO', 'CSV', '/NH']);
      if ('${r.stdout}'.toLowerCase().contains('"prizrak.exe"')) {
        await Process.run('taskkill', ['/F', '/PID', '$pid']);
      }
    } on Object {
      // нет tasklist — ничего не делаем
    }
  }

  static void _deleteQuiet(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } on Object {
      // занят или уже удалён
    }
  }

  // ───────── Ссылки fixerror:// ─────────

  static Future<String?> takeLink() async {
    final l = _pendingLink;
    _pendingLink = null;
    return l;
  }

  static void Function(String link)? _onLink;
  static void Function(String action)? _onTray;
  static bool _bound = false;

  /// Ссылку из второго запуска (браузер открыл fixerror://) runner передаёт
  /// сюда через WM_COPYDATA, а окно уже запущенного приложения выходит вперёд.
  static void onLink(void Function(String link) handler) {
    _onLink = handler;
    _bind();
  }

  /// Пункты меню трея: toggle — подключить/отключить, quit — выход.
  static void onTray(void Function(String action) handler) {
    _onTray = handler;
    _bind();
  }

  static void _bind() {
    if (_bound) return;
    _bound = true;
    _ch.setMethodCallHandler((call) async {
      final a = call.arguments;
      if (a is! String) return;
      if (call.method == 'link' && a.contains('://')) _onLink?.call(a);
      if (call.method == 'tray') _onTray?.call(a);
    });
  }

  // ───────── Окно и трей ─────────

  static String _trayKey = '';

  /// Значок и подсказка в трее, подпись пункта «Подключить/Отключить».
  static Future<void> setTray({required bool connected, required bool busy, required String tip}) async {
    final toggle = connected ? 'Отключить' : (busy ? 'Подключение…' : 'Подключить');
    final key = '$connected|$busy|$tip';
    if (key == _trayKey) return;
    _trayKey = key;
    try {
      await _ch.invokeMethod('tray', {'connected': connected, 'busy': busy, 'tip': tip, 'toggle': toggle});
    } on Object {
      // окна ещё нет
    }
  }

  static bool? _dark;

  /// Тёмный или светлый заголовок окна — по теме приложения.
  static Future<void> setDarkTitle(bool dark) async {
    if (_dark == dark) return;
    _dark = dark;
    try {
      await _ch.invokeMethod('theme', {'dark': dark});
    } on Object {
      // окна ещё нет
    }
  }

  /// Выход из приложения: остановить ядро, убрать прокси, закрыть окно.
  static Future<void> quit() async {
    await probeStop();
    await stop();
    try {
      await _ch.invokeMethod('quit');
    } on Object {
      exit(0);
    }
  }

  // ───────── Обновление ─────────

  /// Сверить SHA256 установщика, остановить ядро и запустить установщик тихо;
  /// приложение закрывается, установщик заменяет файлы и запускает новую версию.
  static Future<String> installUpdate(String path, String sha256hex) async {
    final f = File(path);
    if (!f.existsSync()) return 'файл не найден';
    final digest = await sha256.bind(f.openRead()).first;
    if ('$digest' != sha256hex.toLowerCase()) return 'hash';
    try {
      await stop();
      await Process.start(path, [
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/FXRUN',
      ], mode: ProcessStartMode.detached);
      // Освобождаем файлы для установщика; новую версию он запустит сам (/FXRUN).
      unawaited(Future<void>.delayed(const Duration(milliseconds: 300), quit));
      return 'ok';
    } on Object catch (e) {
      return '$e';
    }
  }

  // ───────── Системный прокси ─────────

  static const _inetKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  static const _bypass =
      'localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;'
      '172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>';

  static Future<void> setSystemProxy(int port) async {
    final server = '127.0.0.1:$port';
    await _reg(['add', _inetKey, '/v', 'ProxyServer', '/t', 'REG_SZ', '/d', server, '/f']);
    await _reg(['add', _inetKey, '/v', 'ProxyOverride', '/t', 'REG_SZ', '/d', _bypass, '/f']);
    await _reg(['add', _inetKey, '/v', 'ProxyEnable', '/t', 'REG_DWORD', '/d', '1', '/f']);
    File('$home\\sysproxy').writeAsStringSync(server);
    _notifyProxyChanged();
  }

  /// Убрать системный прокси, если его ставили мы (адрес совпадает с записанным).
  static Future<void> clearSystemProxy({bool onlyOurs = true}) async {
    final mark = File('$home\\sysproxy');
    if (!mark.existsSync()) return;
    final ours = mark.readAsStringSync().trim();
    final r = await _reg(['query', _inetKey, '/v', 'ProxyServer']);
    final now = RegExp(r'ProxyServer\s+REG_SZ\s+(\S+)').firstMatch('${r?.stdout ?? ''}')?.group(1);
    if (!onlyOurs || now == ours) {
      await _reg(['add', _inetKey, '/v', 'ProxyEnable', '/t', 'REG_DWORD', '/d', '0', '/f']);
      _notifyProxyChanged();
    }
    _deleteQuiet(mark.path);
  }

  static Future<ProcessResult?> _reg(List<String> args) async {
    try {
      return await Process.run('reg', args);
    } on Object {
      return null;
    }
  }

  /// Сообщить браузерам, что настройки прокси изменились (иначе подхватят не сразу).
  static void _notifyProxyChanged() {
    try {
      final wininet = DynamicLibrary.open('wininet.dll');
      final set = wininet
          .lookupFunction<
            Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, Uint32),
            int Function(Pointer<Void>, int, Pointer<Void>, int)
          >('InternetSetOptionW');
      const settingsChanged = 39, refresh = 37;
      set(nullptr, settingsChanged, nullptr, 0);
      set(nullptr, refresh, nullptr, 0);
    } on Object {
      // не критично: прокси применится при следующем запросе браузера
    }
  }

  // ───────── Автозапуск ─────────

  static const _task = 'FixError';

  /// Автозапуск через Планировщик задач: при входе в Windows и с наивысшими
  /// правами, поэтому окно UAC при этом не появляется.
  static Future<bool> autostart() async {
    try {
      final r = await Process.run('schtasks', ['/Query', '/TN', _task]);
      return r.exitCode == 0;
    } on Object {
      return false;
    }
  }

  static Future<bool> setAutostart(bool on) async {
    try {
      if (!on) {
        final r = await Process.run('schtasks', ['/Delete', '/TN', _task, '/F']);
        return r.exitCode == 0;
      }
      final user = '${Platform.environment['USERDOMAIN']}\\${Platform.environment['USERNAME']}';
      final xml = _taskXml(Platform.resolvedExecutable, user);
      final f = File('${Directory.systemTemp.path}\\fixerror-task.xml');
      // Планировщик читает XML задачи в UTF-16 LE с BOM.
      f.writeAsBytesSync([
        0xFF,
        0xFE,
        for (final u in xml.codeUnits) ...[u & 0xFF, u >> 8],
      ]);
      final r = await Process.run('schtasks', ['/Create', '/TN', _task, '/XML', f.path, '/F']);
      _deleteQuiet(f.path);
      return r.exitCode == 0;
    } on Object {
      return false;
    }
  }

  static String _xmlEsc(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  static String _taskXml(String exe, String user) =>
      '''
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>FixError: запуск при входе в Windows</Description></RegistrationInfo>
  <Triggers><LogonTrigger><Enabled>true</Enabled><UserId>${_xmlEsc(user)}</UserId></LogonTrigger></Triggers>
  <Principals><Principal id="Author"><UserId>${_xmlEsc(user)}</UserId><LogonType>InteractiveToken</LogonType><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>5</Priority>
  </Settings>
  <Actions Context="Author"><Exec><Command>${_xmlEsc(exe)}</Command><Arguments>--autostart</Arguments></Exec></Actions>
</Task>''';

  // ───────── HWID ─────────

  /// Постоянный id компьютера (MachineGuid из реестра), в виде хэша: сам
  /// MachineGuid провайдеру не уходит.
  static Future<String?> _machineId() async {
    final r = await _reg(['query', r'HKLM\SOFTWARE\Microsoft\Cryptography', '/v', 'MachineGuid', '/reg:64']);
    final g = RegExp(r'MachineGuid\s+REG_SZ\s+(\S+)').firstMatch('${r?.stdout ?? ''}')?.group(1);
    if (g == null || g.isEmpty) return null;
    return '${sha256.convert(utf8.encode('fixerror:$g'))}'.substring(0, 32);
  }
}
