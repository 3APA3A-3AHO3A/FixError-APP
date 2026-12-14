import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../subscription.dart';
import 'controller.dart';
import 'theme.dart';
import 'widgets.dart';

/// Подписки: список, добавить, обновить одну или все, переключить, удалить.
class ProfilesTab extends StatelessWidget {
  const ProfilesTab({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final items = app.profiles;
    final canManage = app.can('profiles');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 0, 18),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Подписки',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                ),
              ),
              RoundIcon(
                icon: Icons.sync_rounded,
                tooltip: 'Обновить все',
                size: 44,
                onTap: app.refreshing || items.isEmpty ? null : app.refreshAll,
              ),
              if (canManage) ...[
                const SizedBox(width: 10),
                RoundIcon(
                  icon: Icons.add_rounded,
                  tooltip: 'Добавить подписку',
                  size: 44,
                  onTap: () => addProfileSheet(context, app),
                ),
              ],
            ],
          ),
        ),
        if (!canManage)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 14, color: Fx.muted),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Провайдер запретил добавлять и переключать подписки',
                    style: TextStyle(color: Fx.muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        for (final p in items) ...[
          _ProfileCard(
            app: app,
            id: p.id,
            url: p.url,
            info: p.info,
            active: p.id == app.activeProfileId,
            canManage: canManage,
          ),
          const SizedBox(height: 12),
        ],
        if (canManage)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              side: const BorderSide(color: Fx.line),
              foregroundColor: Fx.text,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () => addProfileSheet(context, app),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Добавить подписку', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }
}

/// Окно добавления подписки: ссылка, вставка из буфера.
Future<void> addProfileSheet(BuildContext context, AppController app, {String? id, String? initial}) async {
  final c = TextEditingController(text: initial ?? '');
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            id == null ? 'Новая подписка' : 'Ссылка на подписку',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Ссылку выдаёт провайдер — в боте или личном кабинете.',
            style: TextStyle(color: Fx.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: c,
            autofocus: initial == null,
            keyboardType: TextInputType.url,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(
              hintText: 'https://…',
              suffixIcon: IconButton(
                tooltip: 'Вставить',
                icon: Icon(Icons.content_paste_rounded, color: Fx.accent),
                onPressed: () async {
                  final d = await Clipboard.getData(Clipboard.kTextPlain);
                  final t = d?.text?.trim();
                  if (t != null && t.isNotEmpty) c.text = t;
                },
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(id == null ? 'Добавить' : 'Сохранить')),
        ],
      ),
    ),
  );
  if (ok != true || c.text.trim().isEmpty) return;
  if (id == null) {
    await app.addProfile(c.text);
  } else {
    await app.setProfileUrl(id, c.text);
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.app,
    required this.id,
    required this.url,
    required this.info,
    required this.active,
    required this.canManage,
  });
  final AppController app;
  final String id;
  final String url;
  final SubscriptionInfo? info;
  final bool active;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final i = info;
    final host = Uri.tryParse(url)?.host ?? url;
    final exp = i?.expire;
    final left = exp == null ? null : (exp.difference(DateTime.now().toUtc()).inHours / 24).ceil();
    final share = i != null && i.total > 0 ? (i.used / i.total).clamp(0.0, 1.0) : null;
    final logo = i?.policy.brandLogo;
    return Material(
      color: active ? Color.alphaBlend(Fx.accent.withValues(alpha: 0.07), Fx.surface) : Fx.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: active ? Fx.accent.withValues(alpha: 0.7) : Colors.transparent, width: 1.3),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: active || !canManage ? null : () => app.switchProfile(id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 6, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Fx.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: logo == null
                        ? Icon(Icons.layers_rounded, color: Fx.accent, size: 22)
                        : GroupIcon(name: host, url: logo, size: 44),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          i?.title ?? host,
                          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$host · ${_ago(i?.updatedAt)}',
                          style: const TextStyle(color: Fx.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (active)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Fx.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        'Активна',
                        style: TextStyle(color: Fx.accent, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  _Menu(app: app, id: id, url: url, active: active, canManage: canManage),
                ],
              ),
              if (i != null) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          i.total > 0
                              ? '${bytes((i.total - i.used).clamp(0, i.total))} из ${bytes(i.total)}'
                              : 'Безлимит',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        left == null ? 'Бессрочно' : (left <= 0 ? 'Истекла' : 'ещё ${daysWord(left)}'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: left == null ? Fx.muted : (left <= 3 ? Fx.bad : (left <= 7 ? Fx.warn : Fx.muted)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: share ?? 0,
                      minHeight: 5,
                      backgroundColor: Fx.surfaceHi,
                      color: (share ?? 0) > 0.9 ? Fx.bad : Fx.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _ago(DateTime? t) {
    if (t == null) return 'не обновлялась';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'обновлена только что';
    if (d.inHours < 1) return 'обновлена ${d.inMinutes} мин назад';
    if (d.inDays < 1) return 'обновлена ${d.inHours} ч назад';
    return 'обновлена ${d.inDays} дн назад';
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.app, required this.id, required this.url, required this.active, required this.canManage});
  final AppController app;
  final String id;
  final String url;
  final bool active;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final canEdit = active ? app.can('subscription') : canManage;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded, color: Fx.muted),
      color: Fx.surfaceHi,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      onSelected: (v) async {
        switch (v) {
          case 'use':
            await app.switchProfile(id);
          case 'refresh':
            await app.refreshProfile(id);
          case 'edit':
            if (context.mounted) await addProfileSheet(context, app, id: id, initial: url);
          case 'copy':
            await Clipboard.setData(ClipboardData(text: url));
          case 'delete':
            if (!context.mounted) return;
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: Fx.surface,
                title: const Text('Удалить подписку?'),
                content: Text(active ? 'Это активная подписка: VPN отключится.' : 'Её можно будет добавить снова.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Удалить', style: TextStyle(color: Fx.bad)),
                  ),
                ],
              ),
            );
            if (ok == true) await app.removeProfile(id);
        }
      },
      itemBuilder: (_) => [
        if (!active && canManage) _item('use', Icons.check_circle_outline_rounded, 'Сделать активной'),
        _item('refresh', Icons.refresh_rounded, 'Обновить'),
        if (canEdit) _item('edit', Icons.edit_outlined, 'Изменить ссылку'),
        _item('copy', Icons.content_copy_rounded, 'Скопировать ссылку'),
        if (canManage) _item('delete', Icons.delete_outline_rounded, 'Удалить', color: Fx.bad),
      ],
    );
  }

  static PopupMenuItem<String> _item(String v, IconData icon, String text, {Color? color}) => PopupMenuItem(
    value: v,
    child: Row(
      children: [
        Icon(icon, size: 20, color: color ?? Fx.muted),
        const SizedBox(width: 12),
        Text(text, style: TextStyle(color: color)),
      ],
    ),
  );
}
