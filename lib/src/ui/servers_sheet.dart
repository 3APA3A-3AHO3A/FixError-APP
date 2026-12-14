import 'package:material_ui/material_ui.dart';

import '../core.dart';
import 'theme.dart';
import 'widgets.dart';

/// Выбор варианта в группе: флаги, задержки, проверка одной кнопкой.
class ServersSheet extends StatefulWidget {
  const ServersSheet({super.key, required this.api, required this.group, required this.proxies});
  final CoreApi api;
  final String group;
  final Map<String, ProxyNode> proxies;

  @override
  State<ServersSheet> createState() => _ServersSheetState();
}

class _ServersSheetState extends State<ServersSheet> {
  late Map<String, ProxyNode> _proxies = widget.proxies;
  Map<String, int> _delays = {};
  bool _testing = false;

  ProxyNode? get _g => _proxies[widget.group];

  @override
  void initState() {
    super.initState();
    _test();
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      final d = await widget.api.groupDelay(widget.group);
      if (mounted) setState(() => _delays = d);
    } on Exception {
      // покажем прежние задержки
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _select(String name) async {
    await widget.api.select(widget.group, name);
    try {
      final p = await widget.api.proxies();
      if (mounted) setState(() => _proxies = p);
    } on Exception {
      // не страшно
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final g = _g;
    final items = g?.all ?? const <String>[];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.group,
                      style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                TextButton.icon(
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.speed_rounded, size: 18),
                  label: const Text('Пинг'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final name = items[i];
                final selected = g?.now == name;
                final node = _proxies[name];
                final sub = node != null && node.isGroup ? resolvePath(_proxies, name) : const [];
                final ms = _delays.containsKey(name)
                    ? (_delays[name] == 0 ? null : _delays[name])
                    : delayOf(_proxies, name);
                return Material(
                  color: selected ? Fx.primary.withValues(alpha: 0.16) : Fx.surfaceHi,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: selected ? Fx.primary : Colors.transparent),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _select(name),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 32,
                            child: Text(leadingSymbol(name),
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 22, color: Fx.accent)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(withoutFlag(name),
                                    style: t.bodyLarge?.copyWith(
                                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                if (sub.isNotEmpty)
                                  Text(sub.last,
                                      style: t.bodySmall?.copyWith(color: Fx.muted),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          DelayPill(ms: ms, testing: _testing && !_delays.containsKey(name)),
                          const SizedBox(width: 8),
                          Icon(
                            selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                            color: selected ? Fx.primary : Fx.line,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
