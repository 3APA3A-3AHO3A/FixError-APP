import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../conn_tracker.dart';
import '../core.dart';
import 'controller.dart';
import 'icons.dart';
import 'theme.dart';
import 'widgets.dart';

/// Подстраница настроек: «‹ Настройки» и крупный заголовок, ниже содержимое.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.children,
    this.actions = const [],
    this.back = 'Настройки',
  });
  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final String back;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(Sp.page, 0, Sp.page, Sp.xxl),
        children: [
          PageHeader(title, back: back, actions: actions),
          ...children,
        ],
      ),
    ),
  );
}

/// Пусто, загрузка или VPN выключен.
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(
        children: [
          IconBox(icon, size: 56, color: c.faint),
          const SizedBox(height: Sp.lg),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Tx.para.copyWith(color: c.muted),
          ),
        ],
      ),
    );
  }
}

/// Поиск-пилюля.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return SizedBox(
      height: 44,
      child: TextField(
        onChanged: onChanged,
        style: Tx.body.copyWith(color: c.text, fontSize: 14.5),
        decoration: InputDecoration(
          hintText: hint,
          fillColor: c.surface,
          prefixIcon: const Icon(Lu.search, size: 17),
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(Rad.pill), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Rad.pill),
            borderSide: BorderSide(color: c.accent.withValues(alpha: 0.5)),
          ),
        ),
      ),
    );
  }
}

/// Метка правила или группы в соединении.
class Badge2 extends StatelessWidget {
  const Badge2(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 3),
      decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Tx.sub.copyWith(color: c.muted, fontSize: 11.5, fontWeight: FontWeight.w500),
      ),
    );
  }
}

/// Куда ушло соединение: цветом — напрямую или заблокировано.
class RouteText extends StatelessWidget {
  const RouteText(this.route, {super.key});
  final List<String> route;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final last = route.isEmpty ? 'DIRECT' : route.last;
    final color = switch (last) {
      'DIRECT' => c.good,
      'REJECT' || 'REJECT-DROP' => c.bad,
      _ => c.text,
    };
    final shown = route.length > 1 ? route.sublist(1) : route;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Lu.arrowRight, size: 12, color: c.faint),
        const SizedBox(width: Sp.xs),
        Flexible(
          child: Text(
            shown.isEmpty ? 'DIRECT' : shown.join(' → '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tx.sub.copyWith(color: color, fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

mixin Tracked<T extends StatefulWidget> on State<T> {
  AppController get trackedApp;
  StreamSubscription<void>? _sub;
  ConnTracker get tracker => trackedApp.conns;

  @override
  void initState() {
    super.initState();
    tracker.attach();
    _sub = tracker.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    tracker.detach();
    super.dispose();
  }
}

// ───────────────────────── Соединения ─────────────────────────

class ConnectionsPage extends StatefulWidget {
  const ConnectionsPage({super.key, required this.app});
  final AppController app;

  @override
  State<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends State<ConnectionsPage> with Tracked {
  @override
  AppController get trackedApp => widget.app;
  String _q = '';
  bool _recent = false;

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final src = _recent ? tracker.recent : tracker.active;
    final list = q.isEmpty
        ? src
        : src
              .where(
                (c) =>
                    c.host.toLowerCase().contains(q) ||
                    c.chains.any((x) => x.toLowerCase().contains(q)) ||
                    c.rule.toLowerCase().contains(q) ||
                    (c.process?.toLowerCase().contains(q) ?? false),
              )
              .toList();
    return SubPage(
      title: 'Соединения',
      back: 'Назад',
      actions: [
        if (!_recent && tracker.active.isNotEmpty)
          CircleBtn(icon: Lu.x, tooltip: 'Закрыть все', onTap: tracker.closeAll),
      ],
      children: [
        Row(
          children: [
            Expanded(
              child: SearchField(hint: 'Поиск', onChanged: (v) => setState(() => _q = v.trim())),
            ),
            const SizedBox(width: Sp.sm),
            SizedBox(
              width: 176,
              child: Segmented<bool>(
                items: [(false, 'Активные ${tracker.active.length}'), (true, 'Недавние')],
                value: _recent,
                onChanged: (v) => setState(() => _recent = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: Sp.md),
        if (!widget.app.running)
          const EmptyNote(icon: Lu.cable, text: 'Соединения видны, когда VPN включён')
        else if (!tracker.loaded)
          const Padding(
            padding: EdgeInsets.all(Sp.xxl),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (list.isEmpty)
          EmptyNote(icon: Lu.cable, text: _recent ? 'Закрытых соединений пока нет' : 'Соединений нет'),
        for (final c in list) ...[
          _ConnCard(c, onClose: _recent ? null : () => tracker.close(c.id)),
          const SizedBox(height: Sp.sm),
        ],
      ],
    );
  }
}

class _ConnCard extends StatelessWidget {
  const _ConnCard(this.c, {this.onClose});
  final Conn c;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final x = context.fx;
    return FxCard(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.md),
      onTap: () => _details(context),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.host,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tx.body.copyWith(color: x.text, fontSize: 14.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(bytes(c.up + c.down), style: Tx.num.copyWith(color: x.muted, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    // Служебные соединения ядра (DNS и т. п.) идут без правила — пустой чип не рисуем.
                    if ((c.payload.isEmpty ? c.ruleName : c.payload).isNotEmpty) ...[
                      Flexible(child: Badge2(c.payload.isEmpty ? c.ruleName : c.payload)),
                      const SizedBox(width: Sp.sm),
                    ],
                    Flexible(flex: 2, child: RouteText(c.route)),
                  ],
                ),
                if (c.process != null) ...[
                  const SizedBox(height: 4),
                  Text(c.process!, style: Tx.sub.copyWith(color: x.faint, fontSize: 12)),
                ],
              ],
            ),
          ),
          if (onClose != null)
            SizedBox(
              width: 40,
              height: 40,
              child: Press(
                onTap: onClose,
                radius: Rad.small,
                scale: 0.9,
                semantics: 'Закрыть соединение',
                child: Icon(Lu.x, size: 16, color: x.faint),
              ),
            ),
        ],
      ),
    );
  }

  void _details(BuildContext context) {
    fxSheet<void>(
      context,
      builder: (ctx) {
        final x = ctx.fx;
        Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Text(k, style: Tx.sub.copyWith(color: x.muted)),
              ),
              Expanded(
                child: SelectableText(v, style: Tx.sub.copyWith(color: x.text)),
              ),
            ],
          ),
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.host, style: Tx.headline.copyWith(color: x.text)),
              const SizedBox(height: Sp.md),
              row('Сеть', c.network),
              row('Адрес', c.ip),
              row('Правило', c.rule),
              row('Маршрут', c.route.join(' → ')),
              row('Отдано / получено', '${bytes(c.up)} / ${bytes(c.down)}'),
              if (c.process != null) row('Приложение', c.process!),
              if (c.start != null) row('Начато', ago(c.start!.toLocal())),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── DNS-запросы ─────────────────────────

class DnsPage extends StatefulWidget {
  const DnsPage({super.key, required this.app});
  final AppController app;

  @override
  State<DnsPage> createState() => _DnsPageState();
}

class _DnsPageState extends State<DnsPage> with Tracked {
  @override
  AppController get trackedApp => widget.app;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final q = _q.toLowerCase();
    final list = tracker.dns.values.where((e) => q.isEmpty || e.domain.contains(q) || e.ip.contains(q)).toList()
      ..sort((a, b) => b.last.compareTo(a.last));
    return SubPage(
      title: 'DNS-запросы',
      back: 'Назад',
      actions: [if (tracker.dns.isNotEmpty) CircleBtn(icon: Lu.trash2, tooltip: 'Очистить', onTap: tracker.clear)],
      children: [
        SearchField(hint: 'Домен или адрес', onChanged: (v) => setState(() => _q = v.trim())),
        const SizedBox(height: Sp.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
          child: Text(
            'Домены, к которым обращались приложения, пока открыт этот экран или «Соединения».',
            style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
          ),
        ),
        const SizedBox(height: Sp.md),
        if (!widget.app.running)
          const EmptyNote(icon: Lu.globeLock, text: 'Запросы видны, когда VPN включён')
        else if (list.isEmpty)
          const EmptyNote(icon: Lu.globeLock, text: 'Запросов пока нет')
        else
          Group(
            children: [
              for (final e in list.take(200))
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.domain,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Tx.body.copyWith(color: c.text, fontSize: 14.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [if (e.ip.isNotEmpty) e.ip, if (e.group.isNotEmpty) e.group].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Tx.num.copyWith(color: c.muted, fontSize: 12, fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Sp.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(agoShort(e.last), style: Tx.num.copyWith(color: c.faint, fontSize: 12)),
                          if (e.count > 1) Text('×${e.count}', style: Tx.num.copyWith(color: c.faint, fontSize: 12)),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

// ───────────────────────── Журнал ─────────────────────────

class LogPage extends StatefulWidget {
  const LogPage({super.key, required this.path});
  final String path;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  List<(String, String, String)> _lines = const [];
  String _raw = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _read();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _read());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _read() {
    final f = File(widget.path);
    final s = f.existsSync() ? f.readAsStringSync() : '';
    final all = s.trimRight().split('\n').where((l) => l.trim().isNotEmpty).toList();
    final tail = all.length <= 300 ? all : all.sublist(all.length - 300);
    if (!mounted) return;
    setState(() {
      _raw = tail.join('\n');
      _lines = [for (final l in tail.reversed) _parse(l)];
    });
  }

  /// time="2026-12-14T19:53:10.18+05:00" level=info msg="…" → (19:53:10, info, …)
  static (String, String, String) _parse(String line) {
    final m = RegExp(r'time="[^T]*T(\d\d:\d\d:\d\d)[^"]*"\s+level=(\w+)\s+msg="(.*)"$').firstMatch(line);
    if (m == null) return ('', '', line);
    return (m.group(1)!, m.group(2)!, m.group(3)!.replaceAll(r'\"', '"'));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return SubPage(
      title: 'Журнал',
      back: 'Назад',
      actions: [
        CircleBtn(
          icon: Lu.copy,
          tooltip: 'Скопировать',
          onTap: _raw.isEmpty
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: _raw));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
                  }
                },
        ),
      ],
      children: [
        if (_lines.isEmpty)
          const EmptyNote(icon: Lu.scrollText, text: 'Журнал пуст')
        else
          FxCard(
            padding: const EdgeInsets.symmetric(vertical: Sp.sm),
            child: Column(
              children: [
                for (final (t, level, msg) in _lines.take(200))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 58,
                          child: Text(t, style: Tx.num.copyWith(color: c.faint, fontSize: 11.5)),
                        ),
                        Container(
                          margin: const EdgeInsets.only(top: 5, right: Sp.sm),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: switch (level) {
                              'error' || 'fatal' => c.bad,
                              'warning' || 'warn' => c.warn,
                              _ => c.high,
                            },
                          ),
                        ),
                        Expanded(
                          child: SelectableText(
                            msg,
                            style: Tx.sub.copyWith(color: c.text, fontSize: 12.5, fontFamily: 'monospace', height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
