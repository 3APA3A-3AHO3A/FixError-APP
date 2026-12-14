import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core.dart';
import 'controller.dart';
import 'theme.dart';

/// Раздельное туннелирование: какие приложения идут через VPN.
class SplitPage extends StatefulWidget {
  const SplitPage({super.key, required this.app});
  final AppController app;

  @override
  State<SplitPage> createState() => _SplitPageState();
}

class _SplitPageState extends State<SplitPage> {
  late SplitTunnel _split = widget.app.split;
  late final Set<String> _picked = {..._split.apps};
  bool get _locked => !widget.app.can('split');
  List<AppEntry>? _apps;
  String _query = '';
  bool _system = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    CoreChannel.apps().then((a) {
      if (mounted) setState(() => _apps = a);
    });
  }

  void _save() {
    if (_locked) return;
    _split = SplitTunnel(_split.mode, {..._picked});
    widget.app.setSplit(_split);
    _dirty = widget.app.running;
    setState(() {});
  }

  void _reset() {
    widget.app.setSplit(null);
    setState(() {
      _split = widget.app.split;
      _picked
        ..clear()
        ..addAll(_split.apps);
      _dirty = widget.app.running;
    });
  }

  void _mode(String m) {
    _split = SplitTunnel(m, _split.apps);
    _save();
  }

  void _toggle(String pkg) {
    _picked.contains(pkg) ? _picked.remove(pkg) : _picked.add(pkg);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final list =
        (_apps ?? const <AppEntry>[])
            .where((a) => _system || !a.system || _picked.contains(a.package))
            .where((a) => q.isEmpty || a.label.toLowerCase().contains(q) || a.package.contains(q))
            .toList()
          ..sort((a, b) {
            final pa = _picked.contains(a.package) ? 0 : 1;
            final pb = _picked.contains(b.package) ? 0 : 1;
            return pa != pb ? pa - pb : a.label.toLowerCase().compareTo(b.label.toLowerCase());
          });
    final off = _split.mode == 'off' || _locked;
    final providerHas = widget.app.policy.splitMode != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Раздельное туннелирование'),
        actions: [
          IconButton(
            tooltip: _system ? 'Скрыть системные' : 'Показать системные',
            icon: Icon(_system ? Icons.android_rounded : Icons.apps_rounded),
            onPressed: () => setState(() => _system = !_system),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'off', label: Text('Все')),
              ButtonSegment(value: 'exclude', label: Text('Кроме')),
              ButtonSegment(value: 'only', label: Text('Только')),
            ],
            selected: {_split.mode},
            onSelectionChanged: _locked ? null : (s) => _mode(s.first),
          ),
          if (_locked || (providerHas && widget.app.splitIsProvider)) ...[
            const SizedBox(height: 12),
            _Note(
              icon: Icons.lock_outline_rounded,
              text: _locked
                  ? 'Список задал провайдер, изменить его нельзя.'
                  : 'Сейчас действует список провайдера. Можно изменить его под себя.',
            ),
          ] else if (providerHas) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Вернуть настройки провайдера'),
            ),
          ],
          const SizedBox(height: 10),
          Text(switch (_split.mode) {
            'exclude' =>
              'Отмеченные приложения работают напрямую, остальные — через VPN. '
                  'Удобно для банков и госуслуг.',
            'only' => 'Через VPN идут только отмеченные приложения, остальные — напрямую.',
            _ =>
              'Все приложения идут через VPN. Выберите «Кроме» или «Только», '
                  'чтобы настроить список.',
          }, style: const TextStyle(color: Fx.muted, fontSize: 13.5)),
          if (_dirty) ...[
            const SizedBox(height: 10),
            const Text(
              'Изменения применятся при следующем подключении.',
              style: TextStyle(color: Fx.warn, fontSize: 13.5),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Поиск приложения'),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 10),
          if (_apps == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          Opacity(
            opacity: off ? 0.45 : 1,
            child: Material(
              color: Fx.surface,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final a in list)
                    CheckboxListTile(
                      value: _picked.contains(a.package),
                      onChanged: off ? null : (_) => _toggle(a.package),
                      secondary: _AppIcon(a.package),
                      title: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        a.package,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Fx.muted, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Fx.surface, borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        Icon(icon, size: 18, color: Fx.muted),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(color: Fx.muted, fontSize: 13.5)),
        ),
      ],
    ),
  );
}

class _AppIcon extends StatefulWidget {
  const _AppIcon(this.package);
  final String package;
  static final _cache = <String, Uint8List?>{};

  @override
  State<_AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<_AppIcon> {
  Uint8List? _png;

  @override
  void initState() {
    super.initState();
    final c = _AppIcon._cache;
    if (c.containsKey(widget.package)) {
      _png = c[widget.package];
    } else {
      CoreChannel.appIcon(widget.package).then((v) {
        c[widget.package] = v;
        if (mounted) setState(() => _png = v);
      });
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    height: 40,
    child: _png == null
        ? const Icon(Icons.android_rounded, color: Fx.muted)
        : ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_png!)),
  );
}
