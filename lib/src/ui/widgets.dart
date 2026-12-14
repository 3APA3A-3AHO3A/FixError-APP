import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../subscription.dart';
import 'theme.dart';

/// Большая кнопка подключения.
class PowerButton extends StatefulWidget {
  const PowerButton({super.key, required this.state, required this.onTap});

  /// off, connecting, on
  final String state;
  final VoidCallback? onTap;

  @override
  State<PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<PowerButton> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(seconds: 2))
    ..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.state == 'on';
    final busy = widget.state == 'connecting';
    return Semantics(
      button: true,
      label: on ? 'Отключить' : 'Подключить',
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) {
            final pulse = on ? (math.sin(_anim.value * 2 * math.pi) + 1) / 2 : 0.0;
            return SizedBox(
              width: 220,
              height: 220,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (on)
                    Container(
                      width: 200 + 16 * pulse,
                      height: 200 + 16 * pulse,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Fx.accent.withValues(alpha: 0.08 + 0.06 * (1 - pulse)),
                      ),
                    ),
                  if (busy)
                    SizedBox(
                      width: 196,
                      height: 196,
                      child: Transform.rotate(
                        angle: _anim.value * 2 * math.pi,
                        child: const CircularProgressIndicator(
                          value: 0.25,
                          strokeWidth: 3,
                          color: Fx.accent,
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                    ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    width: 172,
                    height: 172,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: on ? Fx.connected : null,
                      color: on ? null : Fx.surfaceHi,
                      border: Border.all(color: on ? Colors.transparent : Fx.line, width: 2),
                      boxShadow: on
                          ? [
                              BoxShadow(
                                color: Fx.accent.withValues(alpha: 0.35),
                                blurRadius: 40,
                                spreadRadius: 2,
                              ),
                            ]
                          : const [],
                    ),
                    child: Icon(
                      Icons.power_settings_new_rounded,
                      size: 72,
                      color: on ? Colors.white : (busy ? Fx.accent : Fx.muted),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Пилюля с задержкой.
class DelayPill extends StatelessWidget {
  const DelayPill({super.key, this.ms, this.testing = false});
  final int? ms;
  final bool testing;

  @override
  Widget build(BuildContext context) {
    final c = Fx.delayColor(ms);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: testing
          ? const SizedBox(
              width: 28,
              height: 14,
              child: Center(
                child: SizedBox(
                    width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            )
          : Text(
              ms == null ? '—' : '$ms мс',
              style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600),
            ),
    );
  }
}

/// Иконка группы: картинка провайдера (только с его адреса) или буква.
class GroupIcon extends StatelessWidget {
  const GroupIcon({super.key, required this.name, this.url, this.size = 40});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        leadingSymbol(name),
        style: TextStyle(fontSize: size * 0.45, color: Fx.accent, fontWeight: FontWeight.w700),
      ),
    );
    final u = url;
    Widget child = fallback;
    if (u != null && u.startsWith('https://')) {
      child = u.toLowerCase().endsWith('.svg')
          ? SvgPicture.network(u,
              width: size * 0.6,
              height: size * 0.6,
              placeholderBuilder: (_) => fallback,
              errorBuilder: (_, _, _) => fallback)
          : Image.network(u,
              width: size * 0.6, height: size * 0.6, errorBuilder: (_, _, _) => fallback);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Fx.surfaceHi,
        borderRadius: BorderRadius.circular(size * 0.3),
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
  return name.startsWith(s) && s.runes.length == 2 ? name.substring(s.length).trim() : name;
}

/// Карточка подписки: название, трафик, срок, объявление.
class SubscriptionCard extends StatelessWidget {
  const SubscriptionCard({super.key, required this.info, this.onSupport});
  final SubscriptionInfo info;
  final VoidCallback? onSupport;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final exp = info.expire;
    final left = exp == null ? null : (exp.difference(DateTime.now().toUtc()).inHours / 24).ceil();
    final daysColor = left == null ? Fx.good : (left <= 3 ? Fx.bad : (left <= 7 ? Fx.warn : Fx.good));
    final share = info.total > 0 ? (info.used / info.total).clamp(0.0, 1.0) : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(info.title ?? 'Подписка',
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                if (left != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: daysColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      left <= 0 ? 'истекла' : 'ещё ${_days(left)}',
                      style: TextStyle(color: daysColor, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                if (onSupport != null)
                  IconButton(
                    tooltip: 'Поддержка',
                    onPressed: onSupport,
                    icon: const Icon(Icons.support_agent_rounded, color: Fx.muted),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(_gb(info.used), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                Text(info.total > 0 ? ' из ${_gb(info.total)}' : ' · безлимит',
                    style: t.bodyMedium?.copyWith(color: Fx.muted)),
                const Spacer(),
                if (exp != null)
                  Text('до ${_date(exp.toLocal())}', style: t.bodySmall?.copyWith(color: Fx.muted)),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: share ?? 1,
                minHeight: 6,
                backgroundColor: Fx.surfaceHi,
                color: share == null ? Fx.good.withValues(alpha: 0.5) : Fx.primary,
              ),
            ),
            if (info.announce != null && info.announce!.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Fx.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(info.announce!.trim(), style: t.bodySmall?.copyWith(height: 1.4)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _gb(int bytes) {
    final gb = bytes / (1 << 30);
    return gb >= 100 ? '${gb.round()} ГБ' : '${gb.toStringAsFixed(1)} ГБ';
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  static String _days(int n) {
    final m10 = n % 10, m100 = n % 100;
    final w = m10 == 1 && m100 != 11
        ? 'день'
        : (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) ? 'дня' : 'дней');
    return '$n $w';
  }
}

/// Скорость в читаемом виде.
String speed(int bytesPerSec) {
  if (bytesPerSec < 1024) return '$bytesPerSec Б/с';
  if (bytesPerSec < 1024 * 1024) return '${(bytesPerSec / 1024).toStringAsFixed(0)} КБ/с';
  return '${(bytesPerSec / 1024 / 1024).toStringAsFixed(1)} МБ/с';
}
