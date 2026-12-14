import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core.dart';
import 'controller.dart';
import 'theme.dart';
import 'widgets.dart';

/// Активные соединения ядра: куда, по какому правилу и через какой сервер.
class ConnectionsPage extends StatefulWidget {
  const ConnectionsPage({super.key, required this.app});
  final AppController app;

  @override
  State<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends State<ConnectionsPage> {
  List<Conn> _list = const [];
  Timer? _timer;
  String _query = '';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.app.api!.connections();
      l.sort((a, b) => (b.start ?? DateTime(0)).compareTo(a.start ?? DateTime(0)));
      if (mounted) setState(() => (_list = l, _loaded = true));
    } on Exception {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final list = q.isEmpty
        ? _list
        : _list
              .where(
                (c) =>
                    c.host.toLowerCase().contains(q) ||
                    c.chains.any((x) => x.toLowerCase().contains(q)) ||
                    c.rule.toLowerCase().contains(q),
              )
              .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('Соединения · ${_list.length}'),
        actions: [
          IconButton(
            tooltip: 'Закрыть все',
            icon: const Icon(Icons.clear_all_rounded),
            onPressed: _list.isEmpty
                ? null
                : () async {
                    await widget.app.api?.closeAll();
                    await _load();
                  },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Домен, сервер или правило',
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 12),
          if (!_loaded)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('Соединений нет', style: TextStyle(color: Fx.muted)),
              ),
            ),
          for (final c in list) ...[
            _ConnTile(
              c,
              onClose: () async {
                await widget.app.api?.closeConnection(c.id);
                await _load();
              },
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _ConnTile extends StatelessWidget {
  const _ConnTile(this.c, {required this.onClose});
  final Conn c;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final via = c.chains.isEmpty ? '' : c.chains.first;
    final direct = via == 'DIRECT' || via.isEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(color: Fx.surface, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${c.network} · ${direct ? 'напрямую' : via} · ${c.rule}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: direct ? Fx.muted : Fx.accent, fontSize: 12.5),
                ),
                const SizedBox(height: 2),
                Text('↑ ${bytes(c.up)}   ↓ ${bytes(c.down)}', style: const TextStyle(color: Fx.muted, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Закрыть',
            icon: const Icon(Icons.close_rounded, color: Fx.muted),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
