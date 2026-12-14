import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Карточка-секция: заголовок с иконкой, действия справа, содержимое.
class Section extends StatelessWidget {
  const Section({
    super.key,
    this.icon,
    this.title,
    this.actions = const [],
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(18, 16, 18, 18),
    this.onTap,
  });
  final IconData? icon;
  final String? title;
  final List<Widget> actions;
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Fx.surface,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null) ...[
                Row(
                  children: [
                    if (icon != null) ...[Icon(icon, size: 18, color: Fx.muted), const SizedBox(width: 8)],
                    Expanded(
                      child: Text(title!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                    ...actions,
                  ],
                ),
                const SizedBox(height: 14),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Круглая кнопка-иконка на подложке (как в шапках карточек).
class RoundIcon extends StatelessWidget {
  const RoundIcon({super.key, required this.icon, this.onTap, this.tooltip, this.size = 36});
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final b = Material(
      color: Fx.surfaceHi,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: size * 0.5, color: onTap == null ? Fx.line : Fx.text),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// Нижняя навигация-таблетка.
class PillNav extends StatelessWidget {
  const PillNav({super.key, required this.index, required this.onTap, required this.items});
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, String)> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF23272F),
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++)
            GestureDetector(
              onTap: () => onTap(i),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                width: 92,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: i == index ? Fx.primary.withValues(alpha: 0.16) : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(items[i].$1, size: 24, color: i == index ? Fx.accent : Fx.muted),
                    const SizedBox(height: 3),
                    Text(
                      items[i].$2,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: i == index ? Fx.accent : Fx.muted,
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

/// Широкая кнопка подключения внизу экрана.
class ConnectBar extends StatelessWidget {
  const ConnectBar({super.key, required this.state, required this.onTap, this.timer});

  /// off, connecting, on
  final String state;
  final VoidCallback? onTap;
  final String? timer;

  @override
  Widget build(BuildContext context) {
    final on = state == 'on';
    final busy = state == 'connecting';
    return Semantics(
      button: true,
      label: on ? 'Отключить' : 'Подключить',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 60,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: on || busy ? null : Fx.connected,
          color: on || busy ? Fx.primary.withValues(alpha: 0.10) : null,
          border: Border.all(color: on || busy ? Fx.accent : Colors.transparent, width: 1.5),
          boxShadow: on
              ? [BoxShadow(color: Fx.accent.withValues(alpha: 0.25), blurRadius: 24)]
              : (busy
                    ? const []
                    : [
                        BoxShadow(
                          color: Fx.primary.withValues(alpha: 0.35),
                          blurRadius: 24,
                          offset: const Offset(0, 6),
                        ),
                      ]),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Fx.accent),
                  )
                else if (on)
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(color: Fx.accent, borderRadius: BorderRadius.circular(4)),
                  )
                else
                  const Icon(Icons.power_settings_new_rounded, color: Colors.white, size: 24),
                const SizedBox(width: 12),
                Text(
                  busy ? 'Подключаемся…' : (on ? (timer ?? 'Подключено') : 'Подключить'),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: on || busy ? Fx.accent : Colors.white,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Задержка цветом: зелёный — быстро, жёлтый — терпимо, красный — плохо.
class Ping extends StatelessWidget {
  const Ping({super.key, this.ms, this.testing = false});
  final int? ms;
  final bool testing;

  @override
  Widget build(BuildContext context) {
    if (testing) {
      return const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: Fx.muted));
    }
    final v = ms;
    return Text(
      v == null ? '—' : '$v ms',
      style: TextStyle(
        color: Fx.delayColor(v),
        fontSize: 12,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Иконка группы: картинка провайдера (только с его адреса), флаг или буква.
class GroupIcon extends StatelessWidget {
  const GroupIcon({super.key, required this.name, this.url, this.size = 44});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sym = leadingSymbol(name);
    final fallback = Center(
      child: Text(
        sym,
        style: TextStyle(fontSize: size * (hasFlag(name) ? 0.48 : 0.4), color: Fx.accent, fontWeight: FontWeight.w800),
      ),
    );
    final u = url;
    Widget child = fallback;
    if (u != null && u.startsWith('https://')) {
      child = u.toLowerCase().endsWith('.svg')
          ? SvgPicture.network(
              u,
              width: size * 0.5,
              height: size * 0.5,
              colorFilter: const ColorFilter.mode(Fx.accent, BlendMode.srcIn),
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, _, _) => fallback,
            )
          : Image.network(u, width: size * 0.5, height: size * 0.5, errorBuilder: (_, _, _) => fallback);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF16323F),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: const Color(0xFF1F4656)),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

/// Флаг в начале названия («🇩🇪 Германия») или первая буква.
String leadingSymbol(String name) {
  final runes = name.runes.toList();
  if (runes.length >= 2 && _isRegional(runes[0]) && _isRegional(runes[1])) {
    return String.fromCharCodes(runes.sublist(0, 2));
  }
  final t = name.trim();
  return t.isEmpty ? '?' : String.fromCharCode(t.runes.first).toUpperCase();
}

bool _isRegional(int r) => r >= 0x1F1E6 && r <= 0x1F1FF;

/// Название без флага в начале.
String withoutFlag(String name) {
  final s = leadingSymbol(name);
  return s.runes.length == 2 && name.startsWith(s) ? name.substring(s.length).trim() : name;
}

/// Есть ли у названия флаг.
bool hasFlag(String name) => leadingSymbol(name).runes.length == 2;

/// Скорость: число и единица отдельно, как на крупных плитках.
(String, String) speedParts(int b) {
  if (b < 1024) return ('$b', 'B/s');
  if (b < 1024 * 1024) return ((b / 1024).toStringAsFixed(b < 10 * 1024 ? 1 : 0), 'KB/s');
  return ((b / 1024 / 1024).toStringAsFixed(1), 'MB/s');
}

/// Объём в читаемом виде.
String bytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1 << 30) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  final gb = b / (1 << 30);
  return gb >= 100 ? '${gb.round()} GB' : '${gb.toStringAsFixed(2)} GB';
}

/// «3 дня», «21 день».
String daysWord(int n) {
  final m10 = n % 10, m100 = n % 100;
  final w = m10 == 1 && m100 != 11 ? 'день' : (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) ? 'дня' : 'дней');
  return '$n $w';
}

String dateRu(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
