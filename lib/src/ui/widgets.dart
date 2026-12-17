import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'theme.dart';

// ───────────────────────── Нажатие ─────────────────────────

/// Нажимаемая область: лёгкое сжатие и подсветка, без сдвига соседей.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.radius = Rad.tile,
    this.scale = 0.98,
    this.semantics,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double radius;
  final double scale;
  final String? semantics;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(widget.radius);
    return Semantics(
      button: widget.onTap != null,
      label: widget.semantics,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Dur.press,
        curve: Dur.out,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: r,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: r,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            onHighlightChanged: _set,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Поверхности ─────────────────────────

/// Карточка первого уровня: тон поверхности, скругление 24, без рамки.
class FxCard extends StatelessWidget {
  const FxCard({super.key, required this.child, this.padding = const EdgeInsets.all(Sp.lg), this.onTap, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final body = Padding(padding: padding, child: child);
    return AnimatedContainer(
      duration: Dur.base,
      curve: Dur.out,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(Rad.card),
        boxShadow: c.cardShadow,
      ),
      child: onTap == null ? body : Press(onTap: onTap, radius: Rad.card, scale: 0.99, child: body),
    );
  }
}

/// Плитка внутри карточки: на тон выше, скругление 16.
class Tile extends StatelessWidget {
  const Tile({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Sp.md),
    this.onTap,
    this.selected = false,
    this.radius = Rad.tile,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final bool selected;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return AnimatedContainer(
      duration: Dur.base,
      curve: Dur.out,
      decoration: BoxDecoration(
        color: selected ? Color.alphaBlend(c.accent.withValues(alpha: c.dark ? 0.10 : 0.08), c.raised) : c.raised,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? c.accent.withValues(alpha: c.dark ? 0.55 : 0.6) : Colors.transparent,
          width: 1.2,
        ),
      ),
      child: Press(
        onTap: onTap,
        radius: radius,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Квадрат с иконкой: в строках настроек и в шапках.
class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.size = 36, this.color, this.bg, this.iconSize});
  final IconData icon;
  final double size;
  final Color? color;
  final Color? bg;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    // Без подложки: плашка внутри карточки выглядела «блоком в блоке».
    // Цвет — акцент темы, чтобы выбор акцента был виден по всему приложению.
    final box = bg;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: box == null
            ? const BoxDecoration()
            : BoxDecoration(color: box, borderRadius: BorderRadius.circular(size * 0.3)),
        child: Center(
          child: Icon(icon, size: iconSize ?? size * 0.6, color: color ?? c.accent),
        ),
      ),
    );
  }
}

// ───────────────────────── Кнопки ─────────────────────────

enum BtnKind { primary, tonal, ghost, danger }

/// Кнопка-пилюля. primary — акцент (одна на экран), tonal — на тоне
/// поверхности, ghost — только текст, danger — удаление.
class Btn extends StatelessWidget {
  const Btn(
    this.text, {
    super.key,
    this.icon,
    this.onTap,
    this.kind = BtnKind.tonal,
    this.height = 44,
    this.expand = false,
    this.busy = false,
  });
  final String text;
  final IconData? icon;
  final VoidCallback? onTap;
  final BtnKind kind;
  final double height;
  final bool expand;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final (Color bg, Color fg) = switch (kind) {
      BtnKind.primary => (c.accent, c.onAccent),
      BtnKind.tonal => (c.raised, c.text),
      BtnKind.ghost => (Colors.transparent, c.text),
      BtnKind.danger => (c.bad.withValues(alpha: c.dark ? 0.12 : 0.08), c.bad),
    };
    final disabled = onTap == null && !busy;
    final row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        AnimatedSwitcher(
          duration: Dur.fast,
          child: busy
              ? SizedBox(
                  key: const ValueKey('busy'),
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 1.6, color: fg),
                )
              : (icon == null
                    ? const SizedBox(key: ValueKey('none'))
                    : Icon(icon, key: ValueKey(icon), size: 18, color: fg)),
        ),
        if (icon != null || busy) const SizedBox(width: Sp.sm),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Tx.body.copyWith(color: fg, fontWeight: FontWeight.w600, fontSize: height >= 52 ? 16 : 14.5),
          ),
        ),
      ],
    );
    return AnimatedOpacity(
      duration: Dur.fast,
      opacity: disabled ? 0.45 : 1,
      child: AnimatedContainer(
        duration: Dur.base,
        curve: Dur.out,
        height: height,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Rad.pill)),
        child: Press(
          onTap: busy ? null : onTap,
          radius: Rad.pill,
          scale: 0.97,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: height >= 52 ? Sp.xl : Sp.lg),
            child: row,
          ),
        ),
      ),
    );
  }
}

/// Круглая кнопка-иконка 40 (касание 48).
class CircleBtn extends StatelessWidget {
  const CircleBtn({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.dot = false,
    this.size = 40,
    this.spin,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  /// Точка непрочитанного.
  final bool dot;
  final double size;

  /// Крутить иконку (обновление).
  final bool? spin;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    Widget ic = Icon(icon, size: size * 0.45, color: onTap == null ? c.faint : c.text);
    if (spin == true) ic = Spin(child: ic);
    final b = SizedBox(
      width: math.max(48, size),
      height: math.max(48, size),
      child: Center(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle, boxShadow: c.cardShadow),
          child: Press(
            onTap: onTap,
            radius: size,
            scale: 0.92,
            semantics: tooltip,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ic,
                Positioned(
                  right: size * 0.24,
                  top: size * 0.22,
                  child: AnimatedScale(
                    scale: dot ? 1 : 0,
                    duration: Dur.base,
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: c.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.surface, width: 1.5),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// Чип-кнопка провайдера («Кабинет», «Поддержка»…).
class ChipBtn extends StatelessWidget {
  const ChipBtn(this.text, {super.key, required this.icon, this.onTap, this.primary = false});
  final String text;
  final IconData icon;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final fg = primary ? c.onAccent : c.text;
    return AnimatedContainer(
      duration: Dur.base,
      height: 36,
      decoration: BoxDecoration(color: primary ? c.accent : c.raised, borderRadius: BorderRadius.circular(Rad.pill)),
      child: Press(
        onTap: onTap,
        radius: Rad.pill,
        scale: 0.95,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md + 2, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: primary ? fg : c.muted),
              const SizedBox(width: 6),
              Text(
                text,
                style: Tx.sub.copyWith(color: fg, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Бесконечное вращение (обновление, загрузка).
class Spin extends StatefulWidget {
  const Spin({super.key, required this.child});
  final Widget child;
  @override
  State<Spin> createState() => _SpinState();
}

class _SpinState extends State<Spin> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(turns: _c, child: widget.child);
}

// ───────────────────────── Текст и разделы ─────────────────────────

/// Надпись раздела: заглавные с разрядкой, справа — действие.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.action, this.onAction, this.padding});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(Sp.xs, Sp.xl, Sp.xs, Sp.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(text.toUpperCase(), style: Tx.label.copyWith(color: c.muted)),
          ),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Sp.xs),
                child: Text(
                  action!,
                  style: Tx.sub.copyWith(color: c.accent, fontWeight: FontWeight.w500),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Заголовок страницы с действиями справа.
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.actions = const [], this.back});
  final String title;
  final List<Widget> actions;

  /// Подпись «назад» над заголовком (подстраницы).
  final String? back;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Padding(
      padding: EdgeInsets.fromLTRB(Sp.xs, back == null ? Sp.lg : Sp.xs, 0, Sp.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (back != null)
            Press(
              onTap: () => Navigator.of(context).maybePop(),
              radius: Rad.small,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, Sp.sm, Sp.sm, Sp.sm),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Lu.chevronLeft, size: 18, color: c.muted),
                    const SizedBox(width: 2),
                    Text(
                      back!,
                      style: Tx.sub.copyWith(color: c.muted, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),
          SizedBox(
            height: 48,
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: Tx.title.copyWith(color: c.text)),
                ),
                ...actions,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Настройки ─────────────────────────

/// Группа строк в карточке: строки разделены тонкой линией от текста.
class Group extends StatelessWidget {
  const Group({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Rad.card - 4),
        boxShadow: c.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.symmetric(vertical: Sp.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 64, endIndent: Sp.lg, color: c.line),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Строка настройки: иконка, название (и подпись), значение, переключатель
/// или стрелка. Замок — провайдер запретил менять.
class Row2 extends StatelessWidget {
  const Row2(
    this.title, {
    super.key,
    this.icon,
    this.subtitle,
    this.value,
    this.onTap,
    this.trailing,
    this.locked = false,
    this.chevron = true,
    this.danger = false,
    this.leading,
  });
  final String title;
  final IconData? icon;

  /// Свой значок слева вместо иконки (например, иконка приложения).
  final Widget? leading;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool locked;
  final bool chevron;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Press(
      onTap: onTap,
      radius: 0,
      scale: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.lg, Sp.sm),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: Sp.md + 4),
              ] else if (icon != null) ...[
                IconBox(icon!, color: danger ? c.bad : null),
                const SizedBox(width: Sp.md + 4),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: Tx.body.copyWith(color: danger ? c.bad : c.text)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: Tx.sub.copyWith(color: c.muted)),
                    ],
                  ],
                ),
              ),
              if (locked) ...[
                const SizedBox(width: Sp.sm),
                Tooltip(
                  message: 'Задал провайдер',
                  child: Icon(Lu.lock, size: 15, color: c.faint),
                ),
              ],
              if (value != null) ...[
                const SizedBox(width: Sp.sm),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Tx.sub.copyWith(color: c.muted, fontSize: 14),
                  ),
                ),
              ],
              if (trailing != null) ...[
                const SizedBox(width: Sp.sm),
                trailing!,
              ] else if (chevron && onTap != null) ...[
                const SizedBox(width: Sp.xs),
                Icon(Lu.chevronRight, size: 18, color: c.faint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Переключатель в строке настроек.
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Transform.scale(
    scale: 0.86,
    child: Switch(value: value, onChanged: onChanged),
  );
}

/// Сегменты: выделение плавно переезжает к выбранному.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.value, this.onChanged, this.dense = false});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T>? onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final i = math.max(0, items.indexWhere((e) => e.$1 == value));
    final h = dense ? 32.0 : 36.0;
    return Opacity(
      opacity: onChanged == null ? 0.5 : 1,
      child: Container(
        height: h,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(Rad.pill)),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth / items.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: Dur.base,
                  curve: Dur.out,
                  left: w * i,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.dark ? c.high : c.surface,
                      borderRadius: BorderRadius.circular(Rad.pill),
                      boxShadow: c.dark
                          ? const []
                          : const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1))],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (v, label) in items)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onChanged == null ? null : () => onChanged!(v),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: Dur.fast,
                              style: Tx.sub.copyWith(
                                fontSize: dense ? 12.5 : 13,
                                fontWeight: v == value ? FontWeight.w600 : FontWeight.w500,
                                color: v == value ? c.text : c.muted,
                              ),
                              child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ───────────────────────── Индикаторы ─────────────────────────

/// Полоска прогресса: тонкая, значение переезжает плавно.
class Bar extends StatelessWidget {
  const Bar({super.key, required this.value, this.color, this.height = 4});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    return Container(
      height: height,
      decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(height)),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0, 1)),
        duration: Dur.slow,
        curve: Dur.out,
        builder: (context, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(color: color ?? c.accent, borderRadius: BorderRadius.circular(height)),
          ),
        ),
      ),
    );
  }
}

/// Пинг: три столбика силы сигнала и число. Нажатие перемеряет;
/// пока идёт замер, столбики «бегут».
class PingBadge extends StatelessWidget {
  const PingBadge({super.key, this.ms, this.testing = false, this.onTap, this.compact = false});
  final int? ms;
  final bool testing;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final color = c.delay(ms);
    final level = ms == null ? 0 : (ms! < 200 ? 3 : (ms! < 500 ? 2 : 1));
    final body = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        testing ? _Running(color: c.muted) : _Bars(level: level, color: color, off: c.high),
        const SizedBox(width: 6),
        AnimatedSwitcher(
          duration: Dur.fast,
          // Только новое значение: старое и новое числа не рисуются одно поверх другого.
          layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(a),
              child: child,
            ),
          ),
          child: Text(
            // Во время нового замера показываем прежнее значение, а не прочерк.
            ms == null ? (testing ? '···' : '—') : '$ms мс',
            key: ValueKey(ms ?? testing),
            style: Tx.num.copyWith(color: testing ? c.muted : (ms == null ? c.faint : c.text), fontSize: 12.5),
          ),
        ),
      ],
    );
    if (onTap == null) return body;
    return Tooltip(
      message: 'Проверить пинг',
      child: Press(
        onTap: testing ? null : onTap,
        radius: Rad.pill,
        scale: 0.94,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 4 : Sp.sm, vertical: 6),
          child: body,
        ),
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.level, required this.color, required this.off});
  final int level;
  final Color color;
  final Color off;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 2),
        AnimatedContainer(
          duration: Dur.base,
          width: 3,
          height: 5.0 + i * 3,
          decoration: BoxDecoration(color: i < level ? color : off, borderRadius: BorderRadius.circular(1.5)),
        ),
      ],
    ],
  );
}

class _Running extends StatefulWidget {
  const _Running({required this.color});
  final Color color;
  @override
  State<_Running> createState() => _RunningState();
}

class _RunningState extends State<_Running> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Container(
            width: 3,
            height: 5.0 + i * 3,
            decoration: BoxDecoration(
              color: widget.color.withValues(
                alpha: (0.25 + 0.75 * (0.5 + 0.5 * math.sin((_c.value - i / 3) * 2 * math.pi))).clamp(0, 1),
              ),
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Пульсирующая точка статуса.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.color, this.active = true, this.size = 8});
  final Color color;
  final bool active;
  final double size;
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat();
    if (!widget.active) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox.square(
      dimension: s * 2.2,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            if (widget.active)
              Container(
                width: s * (1 + 1.2 * _c.value),
                height: s * (1 + 1.2 * _c.value),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.35 * (1 - _c.value)),
                ),
              ),
            AnimatedContainer(
              duration: Dur.base,
              width: s,
              height: s,
              decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
            ),
          ],
        ),
      ),
    );
  }
}

/// График скорости: плавная кривая с заливкой, при появлении растёт снизу.
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color, this.height = 56});
  final List<int> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Dur.slow,
      curve: Dur.out,
      builder: (context, t, _) => CustomPaint(painter: _SparkPainter(List.of(values), color, t)),
    ),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color, this.t);
  final List<int> values;
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 40;
    final v = values.length >= n
        ? values.sublist(values.length - n)
        : [...List.filled(n - values.length, 0), ...values];
    final peak = math.max(1, v.reduce(math.max)).toDouble();
    final pts = [
      for (var i = 0; i < n; i++)
        Offset(size.width * i / (n - 1), size.height - 2 - (size.height - 6) * (v[i] / peak) * t),
    ];
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final p0 = pts[i - 1], p1 = pts[i];
      final mx = (p0.dx + p1.dx) / 2;
      line.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }
    final fill = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => true;
}

/// Появление блока: проявление и сдвиг снизу, с задержкой по порядку.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.index = 0, this.enabled = true});
  final Widget child;
  final int index;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final total = Dur.slow + Duration(milliseconds: 50 * index);
    final start = (50 * index) / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (context, v, c) {
        final t = Dur.out.transform(((v - start) / (1 - start)).clamp(0, 1));
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: c),
        );
      },
      child: child,
    );
  }
}

// ───────────────────────── Флаги и значки ─────────────────────────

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
      errorBuilder: (_, _, _) => fallback ?? Icon(Lu.globe, size: size * 0.8, color: context.fx.muted),
    ),
  );
}

/// Значок сервера: флаг, если он есть в названии, иначе иконка в кружке.
class ServerMark extends StatelessWidget {
  const ServerMark({super.key, required this.name, this.size = 24, this.isGroup = false, this.icon});
  final String name;
  final double size;
  final bool isGroup;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final cc = countryCode(name);
    if (cc != null) return Flag(cc, size: size);
    final c = context.fx;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.high, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(icon ?? (isGroup ? Lu.sparkles : Lu.server), size: size * 0.55, color: c.muted),
    );
  }
}

/// Иконка группы: картинка провайдера (только https), флаг или иконка по смыслу.
class GroupIcon extends StatelessWidget {
  const GroupIcon({super.key, required this.name, this.url, this.size = 40});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final cc = countryCode(name);
    final fallback = cc != null
        ? Flag(cc, size: size * 0.8)
        : Icon(groupIconFor(name), size: size * 0.75, color: c.accent);
    final u = url;
    Widget child = fallback;
    if (u != null && u.startsWith('https://')) {
      child = u.toLowerCase().endsWith('.svg')
          ? FutureBuilder<String?>(
              future: _svg(u),
              builder: (context, snap) {
                final text = snap.data;
                if (text == null) return fallback;
                // Одноцветную иконку красим в цвет текста (видна в обеих темах),
                // цветную (флаг, логотип) оставляем как есть: иначе она заливается
                // одним цветом и превращается в сплошной прямоугольник.
                return SvgPicture.string(
                  text,
                  width: size * 0.8,
                  height: size * 0.8,
                  colorFilter: svgIsMono(text) ? ColorFilter.mode(c.accent, BlendMode.srcIn) : null,
                  errorBuilder: (_, _, _) => fallback,
                );
              },
            )
          : Image.network(u, width: size * 0.8, height: size * 0.8, errorBuilder: (_, _, _) => fallback);
    }
    // Без подложки внутри карточки: иконка или флаг прямо на поверхности.
    return SizedBox(
      width: size,
      height: size,
      child: Center(child: child),
    );
  }
}

final _svgCache = <String, Future<String?>>{};

Future<String?> _svg(String url) => _svgCache.putIfAbsent(url, () async {
  try {
    final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200 || !r.body.contains('<svg')) return null;
    return svgStripBackdrop(r.body);
  } on Object {
    _svgCache.remove(url);
    return null;
  }
});

/// Убирает у значка провайдера собственную подложку: первый `<rect>` на весь
/// viewBox (часто полупрозрачный квадрат со скруглением). В карточке он
/// давал «плашку в плашке», а сам значок занимал лишь середину. Если рисунок
/// сдвинут внутрь через `translate(a b)`, поля обрезаются, и значок
/// заполняет отведённое место целиком.
String svgStripBackdrop(String svg) {
  final vb = RegExp(r'''viewBox\s*=\s*["']\s*([-\d.]+)[\s,]+([-\d.]+)[\s,]+([\d.]+)[\s,]+([\d.]+)\s*["']''')
      .firstMatch(svg);
  if (vb == null) return svg;
  final x0 = double.parse(vb.group(1)!), y0 = double.parse(vb.group(2)!);
  final w = double.parse(vb.group(3)!), h = double.parse(vb.group(4)!);
  final open = RegExp(r'<svg\b[^>]*>').firstMatch(svg);
  if (open == null) return svg;
  final rest = svg.substring(open.end);
  final rect = RegExp(r'^\s*<rect\b([^>]*?)/?>(\s*</rect>)?').firstMatch(rest);
  if (rect == null) return svg;
  double? attr(String a) {
    final m = RegExp('\\b$a\\s*=\\s*["\']\\s*([-\\d.]+)(%?)').firstMatch(rect.group(1)!);
    if (m == null) return null;
    final v = double.parse(m.group(1)!);
    return m.group(2) == '%' ? v / 100 * (a == 'width' || a == 'x' ? w : h) : v;
  }

  final rw = attr('width'), rh = attr('height');
  if (rw == null || rh == null || (rw - w).abs() > w * 0.02 || (rh - h).abs() > h * 0.02) return svg;
  if (((attr('x') ?? x0) - x0).abs() > 0.5 || ((attr('y') ?? y0) - y0).abs() > 0.5) return svg;
  var body = rest.substring(rect.end);
  var head = open.group(0)!;
  final tr = RegExp(r'''^\s*<g\b[^>]*transform\s*=\s*["']\s*translate\(\s*([\d.]+)[\s,]+([\d.]+)\s*\)''')
      .firstMatch(body);
  if (tr != null) {
    final a = double.parse(tr.group(1)!), b = double.parse(tr.group(2)!);
    if (a > 0 && b > 0 && a * 2 < w && b * 2 < h) {
      String n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
      head = head.replaceFirst(vb.group(0)!, 'viewBox="${n(x0 + a)} ${n(y0 + b)} ${n(w - 2 * a)} ${n(h - 2 * b)}"');
    }
  }
  return '${svg.substring(0, open.start)}$head$body';
}

/// Одноцветная ли SVG: не больше одного явного цвета заливки и обводки
/// (none, currentColor и прозрачные не в счёт).
bool svgIsMono(String svg) {
  final colors = <String>{};
  final re = RegExp(r'''(?:fill|stroke|stop-color)\s*[=:]\s*["']?\s*(#[0-9a-fA-F]{3,8}|rgba?\([^)]*\)|[a-zA-Z]+)''');
  for (final m in re.allMatches(svg)) {
    final v = m.group(1)!.toLowerCase();
    if (v == 'none' || v == 'currentcolor' || v == 'transparent' || v == 'inherit') continue;
    colors.add(v);
    if (colors.length > 1) return false;
  }
  return true;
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
        SizedBox(width: flagSize * 0.45),
        Flexible(child: text),
      ],
    );
  }
}

/// Иконка группы по смыслу названия, если провайдер не задал свою.
IconData groupIconFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  if (has(['youtube', 'видео', 'video'])) return Lu.play;
  if (has(['telegram', 'телеграм', 'мессендж', 'whatsapp'])) return Lu.send;
  if (has(['нейросет', ' ии', 'ai', 'gpt', 'openai', 'chatgpt'])) return Lu.brain;
  if (has(['игр', 'game', 'steam'])) return Lu.gamepad2;
  if (has(['магазин', 'shop', 'market'])) return Lu.shoppingBag;
  if (has(['торрент', 'torrent', 'p2p'])) return Lu.download;
  if (has(['росси', 'рф', 'russia', 'ru '])) return Lu.house;
  if (has(['банк', 'bank'])) return Lu.landmark;
  if (has(['реклам', 'ads', 'блок', 'block'])) return Lu.ban;
  if (has(['стрим', 'music', 'музык', 'spotify'])) return Lu.music;
  if (has(['netflix', 'кино', 'фильм', 'tv'])) return Lu.film;
  if (has(['соц', 'social', 'instagram', 'facebook', 'twitter', 'tiktok'])) return Lu.messageCircle;
  if (has(['прочи', 'остальн', 'other', 'final', 'match'])) return Lu.globe;
  if (has(['авто', 'auto', 'fallback', 'быстр'])) return Lu.sparkles;
  return Lu.shield;
}

/// Иконка своей кнопки провайдера по имени из заголовка.
/// Кнопка провайдера: текст, ссылка, иконка.
class ProviderLink {
  const ProviderLink(this.text, this.url, this.icon, {this.primary = false});
  final String text;
  final String url;
  final IconData icon;
  final bool primary;
}

/// Убрать повторы: одна ссылка (без учёта схемы, регистра и «/» в конце) или
/// одно название — одна кнопка. Остаётся первая, порядок сохраняется.
List<ProviderLink> dedupeLinks(List<ProviderLink> links) {
  String key(String u) =>
      u.trim().toLowerCase().replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/+$'), '');
  final urls = <String>{};
  final names = <String>{};
  return [
    for (final l in links)
      if (urls.add(key(l.url)) & names.add(l.text.trim().toLowerCase())) l,
  ];
}

/// Иконка по адресу, если провайдер её не задал.
IconData linkIcon(String url) {
  final u = url.toLowerCase();
  if (u.startsWith('mailto:')) return Lu.mail;
  if (u.contains('t.me/') || u.startsWith('tg:')) return Lu.send;
  return Lu.externalLink;
}

IconData buttonIcon(String? name) => switch (name?.toLowerCase()) {
  'chat' || 'support' => Lu.messageCircle,
  'send' || 'telegram' || 'channel' => Lu.send,
  'globe' || 'site' || 'web' => Lu.globe,
  'gift' => Lu.gift,
  'star' => Lu.star,
  'help' || 'faq' => Lu.circleHelp,
  'user' || 'account' => Lu.userRound,
  'wallet' || 'pay' => Lu.wallet,
  'card' => Lu.creditCard,
  'news' => Lu.newspaper,
  'radio' => Lu.radioTower,
  'mail' => Lu.mail,
  'percent' || 'sale' => Lu.badgePercent,
  'heart' => Lu.heart,
  _ => Lu.link,
};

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
  switch (name) {
    case 'DIRECT':
      return 'Напрямую';
    case 'REJECT' || 'REJECT-DROP':
      return 'Блокировать';
  }
  final s = leadingSymbol(name);
  return s.runes.length == 2 && name.startsWith(s) ? name.substring(s.length).trim() : name;
}

/// Есть ли у названия флаг.
bool hasFlag(String name) => leadingSymbol(name).runes.length == 2;

/// Скорость: число и единица отдельно, как на крупных плитках.
(String, String) speedParts(int b) {
  if (b < 1024) return ('$b', 'Б/с');
  if (b < 1024 * 1024) return ((b / 1024).toStringAsFixed(b < 10 * 1024 ? 1 : 0), 'КБ/с');
  return ((b / 1024 / 1024).toStringAsFixed(1), 'МБ/с');
}

/// Объём в читаемом виде.
String bytes(int b) {
  if (b < 1024) return '$b Б';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} КБ';
  if (b < 1 << 30) return '${(b / 1024 / 1024).toStringAsFixed(1)} МБ';
  final gb = b / (1 << 30);
  return gb >= 100 ? '${gb.round()} ГБ' : '${gb.toStringAsFixed(1)} ГБ';
}

/// «3 дня», «21 день».
String daysWord(int n) {
  final m10 = n % 10, m100 = n % 100;
  final w = m10 == 1 && m100 != 11 ? 'день' : (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) ? 'дня' : 'дней');
  return '$n $w';
}

String dateRu(DateTime d) => '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

/// «только что», «5 мин назад», «2 ч назад», «3 дн назад».
String ago(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'только что';
  if (d.inHours < 1) return '${d.inMinutes} мин назад';
  if (d.inDays < 1) return '${d.inHours} ч назад';
  return '${d.inDays} дн назад';
}

/// Короткое «2 ч», «3 дн» для ленты.
String agoShort(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'сейчас';
  if (d.inHours < 1) return '${d.inMinutes} мин';
  if (d.inDays < 1) return '${d.inHours} ч';
  return '${d.inDays} дн';
}

/// Нижний лист по высоте содержимого: на маленьких экранах не обрезается снизу
/// (обычный лист ограничен 9/16 экрана), а прокручивается.
Future<T?> fxSheet<T>(BuildContext context, {required WidgetBuilder builder}) => showModalBottomSheet<T>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (ctx) => SafeArea(top: false, child: SingleChildScrollView(child: builder(ctx))),
);
