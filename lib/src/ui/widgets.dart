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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = ((c.maxWidth - 12) / items.length).clamp(60.0, 92.0);
      return _bar(w);
    },
  );

  Widget _bar(double itemWidth) {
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
                width: itemWidth,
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
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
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
          color: on || busy ? Color.alphaBlend(Fx.primary.withValues(alpha: 0.14), Fx.bgTop) : null,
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
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Fx.accent))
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
  const Ping({super.key, this.ms, this.testing = false, this.onTap});
  final int? ms;
  final bool testing;

  /// Нажатие перемеряет пинг.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v = ms;
    final Widget body = testing
        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: Fx.muted))
        : Text(
            v == null ? '—' : '$v ms',
            style: TextStyle(
              color: Fx.delayColor(v),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
    if (onTap == null) return body;
    return Tooltip(
      message: 'Проверить пинг',
      child: InkWell(
        onTap: testing ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 32),
          child: Center(
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: body),
          ),
        ),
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
    final cc = countryCode(name);
    final fallback = cc != null
        ? Flag(cc, size: size * 0.56)
        : Icon(groupIconFor(name), size: size * 0.5, color: Fx.accent);
    final u = url;
    Widget child = fallback;
    if (u != null && u.startsWith('https://')) {
      child = u.toLowerCase().endsWith('.svg')
          ? SvgPicture.network(
              u,
              width: size * 0.5,
              height: size * 0.5,
              colorFilter: ColorFilter.mode(Fx.accent, BlendMode.srcIn),
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, _, _) => fallback,
            )
          : Image.network(u, width: size * 0.5, height: size * 0.5, errorBuilder: (_, _, _) => fallback);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Fx.accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: Fx.accent.withValues(alpha: 0.18)),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

/// Код страны по флагу в начале названия: «🇩🇪 Германия» → de.
String? countryCode(String name) {
  final r = name.runes.take(2).toList();
  if (r.length < 2 || !_isRegional(r[0]) || !_isRegional(r[1])) return null;
  return String.fromCharCodes([r[0] - 0x1F1E6 + 0x61, r[1] - 0x1F1E6 + 0x61]);
}

/// Круглый флаг страны (SVG из набора circle-flags) вместо эмодзи.
class Flag extends StatelessWidget {
  const Flag(this.code, {super.key, this.size = 24, this.fallback});
  final String code;
  final double size;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: SvgPicture.asset(
      'assets/flags/$code.svg',
      width: size,
      height: size,
      errorBuilder: (_, _, _) => fallback ?? Icon(Icons.public_rounded, size: size * 0.8, color: Fx.muted),
    ),
  );
}

/// Значок сервера: флаг, если он есть в названии, иначе нейтральная иконка.
class ServerMark extends StatelessWidget {
  const ServerMark({super.key, required this.name, this.size = 24, this.isGroup = false});
  final String name;
  final double size;
  final bool isGroup;

  @override
  Widget build(BuildContext context) {
    final cc = countryCode(name);
    if (cc != null) return Flag(cc, size: size);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: Fx.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(isGroup ? Icons.auto_awesome_rounded : Icons.dns_rounded, size: size * 0.58, color: Fx.accent),
    );
  }
}

/// Название сервера: флаг рисуется SVG-кружком, а не эмодзи.
class ServerLabel extends StatelessWidget {
  const ServerLabel(this.name, {super.key, required this.style, this.flagSize = 14, this.maxLines = 1});
  final String name;
  final TextStyle style;
  final double flagSize;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final cc = countryCode(name);
    final text = Text(withoutFlag(name), style: style, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    if (cc == null) return text;
    return Row(
      children: [
        Flag(cc, size: flagSize),
        SizedBox(width: flagSize * 0.4),
        Flexible(child: text),
      ],
    );
  }
}

/// Иконка группы по смыслу названия, если провайдер не задал свою.
IconData groupIconFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  if (has(['youtube', 'видео', 'video'])) return Icons.smart_display_rounded;
  if (has(['telegram', 'телеграм', 'мессендж', 'whatsapp'])) return Icons.send_rounded;
  if (has(['нейросет', ' ии', 'ai', 'gpt', 'openai', 'chatgpt'])) return Icons.psychology_rounded;
  if (has(['игр', 'game', 'steam', 'магазин'])) return Icons.sports_esports_rounded;
  if (has(['торрент', 'torrent', 'p2p'])) return Icons.downloading_rounded;
  if (has(['росси', 'рф', 'russia', 'ru '])) return Icons.home_rounded;
  if (has(['реклам', 'ads', 'блок', 'block'])) return Icons.block_rounded;
  if (has(['стрим', 'music', 'музык', 'spotify', 'netflix'])) return Icons.headphones_rounded;
  if (has(['соц', 'social', 'instagram', 'facebook', 'twitter', 'tiktok'])) return Icons.forum_rounded;
  if (has(['прочи', 'остальн', 'other', 'final', 'match'])) return Icons.language_rounded;
  if (has(['авто', 'auto', 'fallback', 'быстр'])) return Icons.auto_awesome_rounded;
  return Icons.shield_rounded;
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
