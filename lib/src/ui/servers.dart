import 'package:material_ui/material_ui.dart';

import '../core.dart';
import 'controller.dart';
import 'theme.dart';
import 'widgets.dart';

/// Группа выбора: шапка (иконка, название, текущий сервер, пинг, раскрыть)
/// и сетка вариантов в две колонки.
class GroupCard extends StatefulWidget {
  const GroupCard({super.key, required this.app, required this.group, this.initiallyOpen = false});
  final AppController app;
  final ProxyNode group;
  final bool initiallyOpen;

  @override
  State<GroupCard> createState() => GroupCardState();
}

class GroupCardState extends State<GroupCard> {
  late bool open = widget.initiallyOpen;
  Map<String, int> _delays = {};
  bool _testing = false;

  Future<void> test() async {
    final api = widget.app.api;
    if (api == null || !widget.app.running || _testing) return;
    setState(() => _testing = true);
    try {
      final d = await api.groupDelay(widget.group.name);
      if (mounted) setState(() => _delays = d);
    } on Exception {
      // оставим прежние задержки
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void setOpen(bool v) => setState(() => open = v);

  int? _ms(String name) =>
      _delays.containsKey(name) ? (_delays[name] == 0 ? null : _delays[name]) : delayOf(widget.app.proxies, name);

  @override
  Widget build(BuildContext context) {
    final proxies = widget.app.proxies;
    final g = proxies[widget.group.name] ?? widget.group;
    final path = resolvePath(proxies, g.name);
    final leaf = path.isEmpty ? '—' : path.last;
    return Material(
      color: Fx.surface,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => setOpen(!open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Row(
                children: [
                  GroupIcon(name: g.name, url: g.icon),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                g.name,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!widget.app.can('servers')) ...[
                              const SizedBox(width: 6),
                              const Tooltip(
                                message: 'Выбор задал провайдер',
                                child: Icon(Icons.lock_outline_rounded, size: 15, color: Fx.muted),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        ServerLabel(
                          leaf,
                          style: const TextStyle(color: Fx.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  RoundIcon(
                    icon: Icons.bolt_rounded,
                    tooltip: 'Проверить пинг',
                    onTap: widget.app.running && !_testing ? test : null,
                  ),
                  const SizedBox(width: 8),
                  RoundIcon(
                    icon: open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    onTap: () => setOpen(!open),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final w = (c.maxWidth - 10) / 2;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final name in g.all)
                              SizedBox(
                                width: w,
                                child: _ServerTile(
                                  name: name,
                                  isGroup: proxies[name]?.isGroup ?? false,
                                  locked: !widget.app.can('servers'),
                                  sub: _subtitle(proxies, name),
                                  ms: _ms(name),
                                  testing: _testing && !_delays.containsKey(name),
                                  selected: g.now == name,
                                  onTap: widget.app.can('servers') ? () => widget.app.select(g.name, name) : null,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  /// Подпись под вариантом: конечный сервер группы или тип соединения.
  static String _subtitle(Map<String, ProxyNode> proxies, String name) {
    final n = proxies[name];
    if (n == null) return '';
    if (n.isGroup) {
      final p = resolvePath(proxies, name);
      return p.isEmpty ? '' : p.last;
    }
    return switch (n.type) {
      'Direct' => 'DIRECT',
      'Reject' || 'RejectDrop' => 'Блокировать',
      _ => n.type,
    };
  }
}

class _ServerTile extends StatelessWidget {
  const _ServerTile({
    required this.name,
    required this.isGroup,
    required this.locked,
    required this.sub,
    required this.ms,
    required this.testing,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final bool isGroup;
  final bool locked;
  final String sub;
  final int? ms;
  final bool testing;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Color.alphaBlend(Fx.accent.withValues(alpha: 0.1), Fx.surfaceHi) : Fx.surfaceHi,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? Fx.accent : Colors.transparent, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ServerMark(name: name, isGroup: isGroup, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      withoutFlag(name),
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.25),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (selected) Icon(Icons.check_circle_rounded, color: Fx.accent, size: 20),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ServerLabel(
                      sub,
                      flagSize: 12,
                      style: const TextStyle(color: Fx.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Ping(ms: ms, testing: testing),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
