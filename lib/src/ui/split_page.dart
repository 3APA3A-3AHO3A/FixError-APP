import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core.dart';
import '../ru_direct.dart';
import 'controller.dart';
import 'icons.dart';
import 'theme.dart';
import 'tools_pages.dart';
import 'widgets.dart';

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

  /// Установленные приложения из готового списка российских банков и магазинов.
  Set<String> get _presetInstalled => {
    for (final a in _apps ?? const <AppEntry>[])
      if (ruDirectPreset.contains(a.package)) a.package,
  };

  bool get _presetOn {
    final p = _presetInstalled;
    return _split.mode == 'exclude' && p.isNotEmpty && _picked.containsAll(p);
  }

  /// Одной кнопкой: отметить их все и включить режим «Кроме» или снять отметки.
  void _setPreset(bool on) {
    HapticFeedback.selectionClick();
    final p = _presetInstalled;
    if (on) {
      _picked.addAll(p);
      _split = SplitTunnel('exclude', _split.apps);
    } else {
      _picked.removeAll(p);
      if (_picked.isEmpty && _split.mode == 'exclude') _split = SplitTunnel('off', _split.apps);
    }
    _save();
  }

  void _toggle(String pkg) {
    HapticFeedback.selectionClick();
    _picked.contains(pkg) ? _picked.remove(pkg) : _picked.add(pkg);
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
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
    return SubPage(
      title: 'Раздельный туннель',
      actions: [
        CircleBtn(
          icon: _system ? Lu.smartphone : Lu.layoutGrid,
          tooltip: _system ? 'Скрыть системные' : 'Показать системные',
          onTap: () => setState(() => _system = !_system),
        ),
      ],
      children: [
        Segmented<String>(
          items: const [('off', 'Все через VPN'), ('exclude', 'Кроме'), ('only', 'Только')],
          value: _split.mode,
          onChanged: _locked ? null : _mode,
        ),
        const SizedBox(height: Sp.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
          child: Text(switch (_split.mode) {
            'exclude' =>
              'Отмеченные приложения работают напрямую, остальные — через VPN. Удобно для банков и госуслуг.',
            'only' => 'Через VPN идут только отмеченные приложения, остальные — напрямую.',
            _ => 'Все приложения идут через VPN. Выберите «Кроме» или «Только», чтобы настроить список.',
          }, style: Tx.sub.copyWith(color: c.muted)),
        ),
        if (_locked || (providerHas && widget.app.splitIsProvider)) ...[
          const SizedBox(height: Sp.md),
          Row(
            children: [
              const SizedBox(width: Sp.xs),
              Icon(Lu.lock, size: 13, color: c.faint),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _locked
                      ? 'Список задал провайдер, изменить его нельзя.'
                      : 'Сейчас действует список провайдера. Можно изменить его под себя.',
                  style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ] else if (providerHas) ...[
          const SizedBox(height: Sp.md),
          Btn('Вернуть список провайдера', icon: Lu.undo2, onTap: _reset),
        ],
        if (_dirty) ...[
          const SizedBox(height: Sp.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
            child: Text('Изменения применятся при следующем подключении.', style: Tx.sub.copyWith(color: c.warn)),
          ),
        ],
        if (!_locked && _apps != null && _split.mode != 'only') ...[
          const SizedBox(height: Sp.lg),
          Group(
            children: [
              Row2(
                'Российские банки и магазины напрямую',
                icon: Lu.shieldOff,
                subtitle: _presetInstalled.isEmpty
                    ? 'На телефоне нет приложений из списка'
                    : 'Сбер, Т-Банк, ВТБ, Ozon, Wildberries, Госуслуги и другие — мимо VPN '
                          '(найдено: ${_presetInstalled.length}). Они перестанут видеть подключение '
                          'и получат российский адрес. Полностью скрыть VPN нельзя: часть приложений видит его по сетевому интерфейсу.',
                chevron: false,
                trailing: Toggle(value: _presetOn, onChanged: _presetInstalled.isEmpty ? null : _setPreset),
              ),
            ],
          ),
        ],
        const SizedBox(height: Sp.lg),
        SearchField(hint: 'Поиск приложения', onChanged: (v) => setState(() => _query = v.trim())),
        const SizedBox(height: Sp.md),
        if (_apps == null)
          const Padding(
            padding: EdgeInsets.all(Sp.xxl),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else
          AnimatedOpacity(
            duration: Dur.base,
            opacity: off ? 0.45 : 1,
            child: Group(
              children: [
                for (final a in list)
                  Row2(
                    a.label,
                    subtitle: a.package,
                    chevron: false,
                    onTap: off ? null : () => _toggle(a.package),
                    trailing: _Check(on: _picked.contains(a.package)),
                    leading: AppIcon(a.package),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return AnimatedContainer(
      duration: Dur.fast,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: on ? c.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: on ? c.accent : c.faint, width: 1.4),
      ),
      child: AnimatedScale(
        scale: on ? 1 : 0,
        duration: Dur.fast,
        child: Icon(Lu.check, size: 14, color: c.onAccent),
      ),
    );
  }
}

/// Иконка приложения из системы (кэшируется).
class AppIcon extends StatefulWidget {
  const AppIcon(this.package, {super.key});
  final String package;
  static final _cache = <String, Uint8List?>{};

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  Uint8List? _png;

  @override
  void initState() {
    super.initState();
    final c = AppIcon._cache;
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
    width: 36,
    height: 36,
    child: _png == null
        ? IconBox(Lu.smartphone, size: 36)
        : ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_png!)),
  );
}
