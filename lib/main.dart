import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'src/core.dart';
import 'src/subscription.dart';

void main() => runApp(const FixErrorApp());

class FixErrorApp extends StatelessWidget {
  const FixErrorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FixError',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: Colors.indigo, brightness: Brightness.dark, useMaterial3: true),
      home: Platform.isAndroid ? const HomePage() : const _NotYet(),
    );
  }
}

class _NotYet extends StatelessWidget {
  const _NotYet();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('Прототип пока работает только на Android.')));
}

/// Порт управления ядром на 127.0.0.1.
const controllerPort = 19090;

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _url = TextEditingController();
  LocalState? _local;
  String? _logPath;
  SubscriptionInfo? _info;
  String _state = 'stopped';
  String? _coreVersion;
  String? _message;
  bool _busy = false;
  List<({String name, String now, List<String> all})> _groups = const [];
  String _log = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final p = await CoreChannel.paths();
    final local = LocalState(p.home);
    setState(() {
      _local = local;
      _logPath = p.log;
      _url.text = local.subscriptionUrl ?? '';
    });
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _url.dispose();
    super.dispose();
  }

  CoreApi? get _api => _local == null ? null : CoreApi(controllerPort, _local!.secret);

  Future<void> _poll() async {
    final s = await CoreChannel.status();
    String? version;
    var groups = _groups;
    if (s.state == 'running') {
      version = await _api?.version();
      if (version != null && groups.isEmpty) {
        try {
          groups = await _api!.selectors();
        } on Exception {
          groups = const [];
        }
      }
    } else {
      groups = const [];
    }
    final logFile = _logPath == null ? null : File(_logPath!);
    final log = logFile != null && logFile.existsSync() ? _tail(logFile.readAsStringSync(), 60) : '';
    if (!mounted) return;
    setState(() {
      _state = s.state;
      _coreVersion = version;
      _groups = groups;
      _log = log;
    });
  }

  static String _tail(String s, int lines) {
    final l = s.trimRight().split('\n');
    return l.length <= lines ? l.join('\n') : l.sublist(l.length - lines).join('\n');
  }

  Future<void> _connect() async {
    final local = _local;
    final url = Uri.tryParse(_url.text.trim());
    if (local == null || url == null || !url.hasScheme) {
      setState(() => _message = 'Вставьте ссылку на подписку.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      local.subscriptionUrl = url.toString();
      final sub = await fetchSubscription(url, hwid: local.hwid, os: 'Android');
      final config = buildCoreConfig(sub.body, controllerPort: controllerPort, secret: local.secret);
      File('${local.home}/config.yaml').writeAsStringSync(config);
      setState(() => _info = sub.info);
      if (!await CoreChannel.prepare()) {
        setState(() => _message = 'Без разрешения на VPN подключиться нельзя.');
        return;
      }
      await CoreChannel.start();
    } on Exception catch (e) {
      setState(() => _message = 'Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final running = _state == 'running';
    final t = Theme.of(context).textTheme;
    final info = _info;
    return Scaffold(
      appBar: AppBar(title: const Text('FixError · прототип')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _url,
            enabled: !running,
            decoration: const InputDecoration(
                labelText: 'Ссылка на подписку', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy
                ? null
                : running
                    ? CoreChannel.stop
                    : _connect,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: Text(running ? 'Отключить' : 'Подключить'),
          ),
          const SizedBox(height: 8),
          Text('Состояние: $_state${_coreVersion != null ? ' · ядро $_coreVersion' : ''}'),
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (info != null) ...[
            const SizedBox(height: 16),
            Text(info.title ?? 'Подписка', style: t.titleMedium),
            if (info.total > 0) Text('Трафик: ${_gb(info.used)} из ${_gb(info.total)} ГБ'),
            if (info.expire != null)
              Text('Действует до ${info.expire!.toLocal().toString().substring(0, 16)}'),
            if (info.announce != null) Text(info.announce!),
          ],
          for (final g in _groups) ...[
            const SizedBox(height: 16),
            Text(g.name, style: t.titleSmall),
            DropdownButton<String>(
              isExpanded: true,
              value: g.all.contains(g.now) ? g.now : null,
              items: [for (final p in g.all) DropdownMenuItem(value: p, child: Text(p))],
              onChanged: (p) async {
                if (p == null) return;
                await _api?.select(g.name, p);
                setState(() => _groups = const []);
                _poll();
              },
            ),
          ],
          const SizedBox(height: 16),
          ExpansionTile(
            title: const Text('Журнал ядра'),
            children: [
              SelectableText(_log.isEmpty ? 'пусто' : _log,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  static String _gb(int bytes) => (bytes / (1 << 30)).toStringAsFixed(1);
}
