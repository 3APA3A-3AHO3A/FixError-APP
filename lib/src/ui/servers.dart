import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core.dart';
import 'controller.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

/// Вкладка «Серверы»: карточки групп, раскрываются в сетку из двух колонок.
class ServersTab extends StatefulWidget {
  const ServersTab({super.key, required this.app});
  final AppController app;

  @override
  State<ServersTab> createState() => _ServersTabState();
}

class _ServersTabState extends State<ServersTab> {
  final _open = <String>{};
  bool _byPing = false;
  bool _init = false;

  AppController get app => widget.app;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final groups = visibleGroups(app.proxies);
    if (!_init && groups.isNotEmpty) {
      _open.add(groups.first.name);
      _init = true;
    }
    final testing = groups.any((g) => g.all.any(app.isPinging));
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.page, 0, Sp.page, 120),
      children: [
        PageHeader(
          'Серверы',
          actions: [
            _SortPill(byPing: _byPing, onTap: () => setState(() => _byPing = !_byPing)),
            const SizedBox(width: Sp.xs),
            CircleBtn(
              icon: Lu.zap,
              tooltip: 'Проверить пинг всех',
              onTap: groups.isEmpty || testing
                  ? null
                  : () {
                      HapticFeedback.lightImpact();
                      for (final g in groups) {
                        app.pingGroup(g.name);
                      }
                    },
            ),
          ],
        ),
        if (groups.isNotEmpty && !app.running)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
            child: Text(
              app.can('servers')
                  ? 'VPN выключен: выбор сохранится и применится при подключении. Пинг без VPN — время соединения с сервером.'
                  : 'VPN выключен. Пинг без VPN — время соединения с сервером.',
              style: Tx.sub.copyWith(color: c.muted),
            ),
          ),
        if (groups.isEmpty) _Empty(app: app),
        for (final (i, g) in groups.indexed) ...[
          Appear(
            index: i.clamp(0, 6),
            enabled: app.animations,
            child: GroupCard(
              app: app,
              group: g,
              open: _open.contains(g.name),
              byPing: _byPing,
              onToggle: () => setState(() => _open.contains(g.name) ? _open.remove(g.name) : _open.add(g.name)),
            ),
          ),
          const SizedBox(height: Sp.sm),
        ],
      ],
    );
  }
}

class _SortPill extends StatelessWidget {
  const _SortPill({required this.byPing, required this.onTap});
  final bool byPing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Rad.pill),
        boxShadow: c.cardShadow,
      ),
      child: Press(
        onTap: onTap,
        radius: Rad.pill,
        scale: 0.95,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Lu.arrowUpDown, size: 15, color: c.muted),
              const SizedBox(width: 6),
              AnimatedSwitcher(
                duration: Dur.fast,
                child: Text(
                  byPing ? 'По пингу' : 'По порядку',
                  key: ValueKey(byPing),
                  style: Tx.sub.copyWith(color: c.text, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Padding(
      padding: const EdgeInsets.only(top: 96),
      child: Column(
        children: [
          IconBox(Lu.globe, size: 64, color: c.faint),
          const SizedBox(height: Sp.lg),
          Text(
            app.running ? 'Загружаем серверы…' : 'Обновите подписку, чтобы увидеть серверы',
            textAlign: TextAlign.center,
            style: Tx.para.copyWith(color: c.muted),
          ),
          if (!app.running) ...[
            const SizedBox(height: Sp.lg),
            Btn('Обновить', icon: Lu.refreshCw, busy: app.refreshing, onTap: app.refresh),
          ],
        ],
      ),
    );
  }
}

/// Группа выбора: шапка (иконка, название, текущий сервер, пинг) и сетка
/// вариантов. Поле карточки 8 → плитки скруглены на 16.
class GroupCard extends StatelessWidget {
  const GroupCard({
    super.key,
    required this.app,
    required this.group,
    required this.open,
    required this.onToggle,
    this.byPing = false,
  });
  final AppController app;
  final ProxyNode group;
  final bool open;
  final VoidCallback onToggle;
  final bool byPing;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final proxies = app.proxies;
    final g = proxies[group.name] ?? group;
    final path = resolvePath(proxies, g.name);
    final leaf = path.isEmpty ? '—' : path.last;
    final locked = !app.can('servers');
    final testing = g.all.any(app.isPinging);
    var members = g.all;
    if (byPing) {
      members = [...g.all]..sort((a, b) => (app.delay(a) ?? 1 << 30).compareTo(app.delay(b) ?? 1 << 30));
    }
    return FxCard(
      padding: const EdgeInsets.all(Sp.sm),
      child: Column(
        children: [
          Press(
            onTap: onToggle,
            radius: Rad.tile,
            scale: 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm, Sp.xs, Sp.sm),
              child: Row(
                children: [
                  GroupIcon(name: g.name, url: g.icon),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                g.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (locked) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: 'Выбор задал провайдер',
                                child: Icon(Lu.lock, size: 13, color: c.faint),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        AnimatedSwitcher(
                          duration: Dur.base,
                          layoutBuilder: (cur, prev) =>
                              Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
                          child: ServerLabel(
                            leaf,
                            key: ValueKey(leaf),
                            flagSize: 13,
                            style: Tx.sub.copyWith(color: c.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  PingBadge(ms: app.delay(g.name), testing: app.isPinging(g.name)),
                  const SizedBox(width: Sp.xs),
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: Press(
                      onTap: testing ? null : () => app.pingGroup(g.name),
                      radius: Rad.small,
                      scale: 0.9,
                      semantics: 'Проверить пинг группы',
                      child: Icon(Lu.zap, size: 17, color: testing ? c.faint : c.muted),
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: Dur.base,
                    curve: Dur.out,
                    child: Icon(Lu.chevronDown, size: 18, color: c.muted),
                  ),
                  const SizedBox(width: Sp.xs),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: Dur.base,
            curve: Dur.out,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(top: Sp.xs),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final w = (box.maxWidth - Sp.sm) / 2;
                        return Wrap(
                          spacing: Sp.sm,
                          runSpacing: Sp.sm,
                          children: [
                            for (final name in members)
                              SizedBox(
                                width: w,
                                child: ServerTile(
                                  name: name,
                                  isGroup: proxies[name]?.isGroup ?? false,
                                  sub: _subtitle(proxies, name),
                                  ms: app.delay(name),
                                  testing: app.isPinging(name),
                                  onPing: () => app.ping(name),
                                  selected: g.now == name,
                                  onTap: locked || g.now == name
                                      ? null
                                      : () {
                                          HapticFeedback.selectionClick();
                                          app.select(g.name, name);
                                        },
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

  /// Подпись под вариантом: конечный сервер группы или протокол.
  static String _subtitle(Map<String, ProxyNode> proxies, String name) {
    final n = proxies[name];
    if (n == null) return '';
    if (n.isGroup) {
      final p = resolvePath(proxies, name);
      return p.isEmpty ? n.type.toUpperCase() : withoutFlag(p.last);
    }
    return switch (n.type) {
      'Direct' => 'НАПРЯМУЮ',
      'Reject' || 'RejectDrop' => 'БЛОК',
      'Hysteria2' => 'HYSTERIA 2',
      _ => n.type.toUpperCase(),
    };
  }
}

/// Вариант в сетке: флаг, название, протокол, пинг; выбранный — с галочкой.
class ServerTile extends StatelessWidget {
  const ServerTile({
    super.key,
    required this.name,
    required this.isGroup,
    required this.sub,
    required this.ms,
    required this.testing,
    required this.selected,
    required this.onTap,
    required this.onPing,
  });
  final String name;
  final bool isGroup;
  final String sub;
  final int? ms;
  final bool testing;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback onPing;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Tile(
      selected: selected,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.xs, Sp.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ServerMark(name: name, isGroup: isGroup, size: 22),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  withoutFlag(name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.body.copyWith(color: c.text, fontSize: 14.5),
                ),
              ),
              AnimatedScale(
                scale: selected ? 1 : 0,
                duration: Dur.base,
                curve: Curves.easeOutBack,
                child: Padding(
                  padding: const EdgeInsets.only(right: Sp.sm),
                  child: Icon(Lu.check, size: 16, color: c.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: Sp.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.label.copyWith(
                    color: c.muted,
                    fontSize: 10.5,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              PingBadge(ms: ms, testing: testing, onTap: onPing, compact: true),
            ],
          ),
        ],
      ),
    );
  }
}
