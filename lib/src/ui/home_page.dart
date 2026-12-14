import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core.dart';
import '../subscription.dart';
import 'log_page.dart';
import 'servers_sheet.dart';
import 'theme.dart';
import 'widgets.dart';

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
  DateTime? _since;
  bool _busy = false;
  Map<String, ProxyNode> _proxies = const {};
  ({int up, int down})? _speed;
  StreamSubscription<({int up, int down})>? _trafficSub;
  Timer? _timer;
  int _tick = 0;

  bool get _running => _state == 'running';
  CoreApi? get _api => _local == null ? null : CoreApi(controllerPort, _local!.secret);

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final p = await CoreChannel.paths();
    final local = LocalState(p.home);
    final saved = local.subscriptionInfo;
    setState(() {
      _local = local;
      _logPath = p.log;
      _url.text = local.subscriptionUrl ?? '';
      if (saved != null) _info = SubscriptionInfo.fromJson(saved);
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _trafficSub?.cancel();
    _url.dispose();
    super.dispose();
  }

  Future<void> _poll() async {
    final s = await CoreChannel.status();
    if (!mounted) return;
    final wasRunning = _running;
    setState(() {
      _state = s.state;
      _since = s.since;
    });
    if (_running) {
      // Группы — сразу после подключения и раз в 10 секунд (задержки меняются).
      if (!wasRunning || _proxies.isEmpty || _tick++ % 10 == 0) _loadProxies();
      if (_trafficSub == null) _watchTraffic();
    } else if (wasRunning || _proxies.isNotEmpty) {
      _trafficSub?.cancel();
      _trafficSub = null;
      setState(() {
        _proxies = const {};
        _speed = null;
      });
    }
    if (s.state.startsWith('error')) _showError(s.state.substring(6).trim());
  }

  String? _shownError;
  void _showError(String msg) {
    if (_shownError == msg) return;
    _shownError = msg;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _loadProxies() async {
    try {
      final p = await _api!.proxies();
      if (mounted) setState(() => _proxies = p);
    } on Exception {
      // ядро ещё запускается
    }
  }

  void _watchTraffic() {
    _trafficSub = _api!.traffic().listen(
      (v) {
        if (mounted) setState(() => _speed = v);
      },
      onError: (_) => _trafficSub = null,
      onDone: () => _trafficSub = null,
      cancelOnError: true,
    );
  }

  Future<void> _connect() async {
    final local = _local;
    final url = Uri.tryParse(_url.text.trim());
    if (local == null || url == null || !url.hasScheme || url.host.isEmpty) {
      _showError('Вставьте ссылку на подписку');
      return;
    }
    setState(() {
      _busy = true;
      _shownError = null;
    });
    try {
      local.subscriptionUrl = url.toString();
      final sub = await fetchSubscription(url, hwid: local.hwid, os: 'Android');
      final config = buildCoreConfig(sub.body, controllerPort: controllerPort, secret: local.secret);
      File('${local.home}/config.yaml').writeAsStringSync(config);
      local.subscriptionInfo = sub.info.toJson();
      setState(() => _info = sub.info);
      if (!await CoreChannel.prepare()) {
        _showError('Без разрешения на VPN подключиться нельзя');
        return;
      }
      await CoreChannel.start();
    } on Exception catch (e) {
      _showError('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    if (_running || _state == 'starting') {
      await CoreChannel.stop();
    } else {
      await _connect();
    }
  }

  String get _powerState {
    if (_running) return 'on';
    if (_busy || _state == 'starting') return 'connecting';
    return 'off';
  }

  @override
  Widget build(BuildContext context) {
    final hasSub = (_local?.subscriptionUrl ?? '').isNotEmpty;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Fx.bgTop, Fx.bg],
          stops: [0, 0.55],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          titleSpacing: 20,
          title: const Text('FixError',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3)),
          actions: [
            if (hasSub)
              IconButton(
                tooltip: 'Подписка',
                icon: const Icon(Icons.link_rounded),
                onPressed: _editSubscription,
              ),
            IconButton(
              tooltip: 'Журнал',
              icon: const Icon(Icons.receipt_long_rounded),
              onPressed: _logPath == null
                  ? null
                  : () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => LogPage(path: _logPath!))),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: _local == null
            ? const Center(child: CircularProgressIndicator())
            : hasSub
                ? _main()
                : _onboarding(),
      ),
    );
  }

  Widget _onboarding() {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        const SizedBox(height: 24),
        const Center(child: GroupIcon(name: '🔐', size: 88)),
        const SizedBox(height: 24),
        Text('Добавьте подписку',
            textAlign: TextAlign.center,
            style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('Ссылку даёт ваш VPN-провайдер: в боте, личном кабинете или письме.',
            textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: Fx.muted)),
        const SizedBox(height: 28),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: 'https://…',
            prefixIcon: const Icon(Icons.link_rounded, color: Fx.muted),
            suffixIcon: IconButton(
              tooltip: 'Вставить',
              icon: const Icon(Icons.content_paste_rounded, color: Fx.accent),
              onPressed: _paste,
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _connect,
          child: _busy
              ? const SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
              : const Text('Подключить'),
        ),
      ],
    );
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final text = d?.text?.trim();
    if (text != null && text.isNotEmpty) setState(() => _url.text = text);
  }

  Widget _main() {
    final t = Theme.of(context).textTheme;
    final groups = visibleGroups(_proxies);
    final info = _info;
    return RefreshIndicator(
      onRefresh: _running ? _loadProxies : () async {},
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (info != null)
            SubscriptionCard(
              info: info,
              onSupport: info.supportUrl == null ? null : () => _open(info.supportUrl!),
            ),
          const SizedBox(height: 24),
          Center(child: PowerButton(state: _powerState, onTap: _busy ? null : _toggle)),
          const SizedBox(height: 8),
          Center(
            child: Text(_statusTitle(),
                style: t.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800, color: _running ? Fx.text : Fx.muted)),
          ),
          const SizedBox(height: 6),
          Center(child: _statusLine(t)),
          const SizedBox(height: 28),
          if (groups.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text('Маршруты',
                  style: t.titleSmall?.copyWith(color: Fx.muted, letterSpacing: 0.4)),
            ),
            for (final g in groups) ...[
              GroupTile(
                group: g,
                proxies: _proxies,
                onTap: () => _openGroup(g.name),
              ),
              const SizedBox(height: 10),
            ],
          ] else if (!_running)
            Text('После подключения здесь появятся серверы и маршруты.',
                textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: Fx.muted)),
        ],
      ),
    );
  }

  String _statusTitle() => switch (_powerState) {
        'on' => 'Подключено',
        'connecting' => 'Подключаемся…',
        _ => 'Не подключено',
      };

  Widget _statusLine(TextTheme t) {
    if (!_running) {
      return Text('Нажмите, чтобы подключиться', style: t.bodySmall?.copyWith(color: Fx.muted));
    }
    final since = _since;
    final d = since == null ? Duration.zero : DateTime.now().difference(since);
    String two(int n) => n.toString().padLeft(2, '0');
    final time = '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    final sp = _speed;
    return Wrap(
      spacing: 14,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(time, style: t.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        if (sp != null) ...[
          _speedText(Icons.south_rounded, sp.down, Fx.accent),
          _speedText(Icons.north_rounded, sp.up, Fx.primary),
        ],
      ],
    );
  }

  Widget _speedText(IconData icon, int v, Color c) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 2),
          Text(speed(v),
              style: const TextStyle(
                  fontSize: 13, color: Fx.muted, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      );

  Future<void> _openGroup(String name) async {
    final api = _api;
    if (api == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ServersSheet(api: api, group: name, proxies: _proxies),
    );
    _loadProxies();
  }

  Future<void> _editSubscription() async {
    final c = TextEditingController(text: _url.text);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Ссылка на подписку',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(controller: c, keyboardType: TextInputType.url, maxLines: 3, minLines: 1),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_running ? 'Сохранить и переподключить' : 'Сохранить'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _url.text = c.text.trim());
    if (_running) {
      await CoreChannel.stop();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await _connect();
    } else {
      _local?.subscriptionUrl = c.text.trim();
      setState(() {});
    }
  }

  Future<void> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }
}

class GroupTile extends StatelessWidget {
  const GroupTile({super.key, required this.group, required this.proxies, required this.onTap});
  final ProxyNode group;
  final Map<String, ProxyNode> proxies;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final path = resolvePath(proxies, group.name);
    final choice = path.isEmpty ? '—' : path.first;
    final leaf = path.length > 1 ? path.last : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              GroupIcon(name: group.name, url: group.icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(group.name,
                        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(
                      leaf == null || leaf == choice ? choice : '$choice · $leaf',
                      style: t.bodySmall?.copyWith(color: Fx.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DelayPill(ms: delayOf(proxies, group.name)),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: Fx.muted),
            ],
          ),
        ),
      ),
    );
  }
}
