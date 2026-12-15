import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../subscription.dart';
import 'controller.dart';
import 'home_page.dart' show ProviderLogo;
import 'icons.dart';
import 'qr_scan.dart';
import 'theme.dart';
import 'tools_pages.dart';
import 'widgets.dart';

/// Все подписки: переключить, обновить, изменить, удалить.
class ProfilesPage extends StatelessWidget {
  const ProfilesPage({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final c = context.fx;
      final canManage = app.can('profiles');
      return SubPage(
        title: 'Подписки',
        actions: [
          CircleBtn(
            icon: Lu.refreshCw,
            tooltip: 'Обновить все',
            spin: app.refreshing,
            onTap: app.refreshing ? null : app.refreshAll,
          ),
          if (canManage) CircleBtn(icon: Lu.plus, tooltip: 'Добавить', onTap: () => addProfileSheet(context, app)),
        ],
        children: [
          if (!canManage)
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
              child: Row(
                children: [
                  Icon(Lu.lock, size: 13, color: c.faint),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Провайдер запретил добавлять и переключать подписки',
                      style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          for (final p in app.profiles) ...[
            ProfileCard(app: app, id: p.id, url: p.url, info: p.info, active: p.id == app.activeProfileId),
            const SizedBox(height: Sp.sm),
          ],
        ],
      );
    },
  );
}

/// Быстрый выбор подписки с главной («1 из 2»).
Future<void> profilesSheet(BuildContext context, AppController app) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (ctx) => ListenableBuilder(
    listenable: app,
    builder: (ctx, _) {
      final c = ctx.fx;
      return Padding(
        padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.md),
              child: Text('Подписки', style: Tx.headline.copyWith(color: c.text)),
            ),
            for (final p in app.profiles) ...[
              _PickRow(
                app: app,
                info: p.info,
                url: p.url,
                active: p.id == app.activeProfileId,
                onTap: p.id == app.activeProfileId || !app.can('profiles')
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(ctx);
                        app.switchProfile(p.id);
                      },
              ),
              const SizedBox(height: Sp.sm),
            ],
            if (app.can('profiles')) ...[
              const SizedBox(height: Sp.xs),
              Btn(
                'Добавить подписку',
                icon: Lu.plus,
                expand: true,
                onTap: () {
                  Navigator.pop(ctx);
                  addProfileSheet(context, app);
                },
              ),
            ],
          ],
        ),
      );
    },
  ),
);

class _PickRow extends StatelessWidget {
  const _PickRow({required this.app, required this.info, required this.url, required this.active, this.onTap});
  final AppController app;
  final SubscriptionInfo? info;
  final String url;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final host = Uri.tryParse(url)?.host ?? url;
    final name = info?.title ?? info?.policy.brandName ?? host;
    return Tile(
      selected: active,
      onTap: onTap,
      padding: const EdgeInsets.all(Sp.md),
      child: Row(
        children: [
          ProviderLogo(name: name, url: info?.policy.brandLogo, size: 40),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.body.copyWith(color: c.text),
                ),
                Text(
                  host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Tx.sub.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          if (active) Icon(Lu.check, size: 18, color: c.accent),
        ],
      ),
    );
  }
}

/// Окно добавления подписки: ссылка и вставка из буфера.
Future<void> addProfileSheet(BuildContext context, AppController app, {String? id, String? initial}) async {
  final ctl = TextEditingController(text: initial ?? '');
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final c = ctx.fx;
      return Padding(
        padding: EdgeInsets.fromLTRB(Sp.xl, 0, Sp.xl, Sp.xl + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(id == null ? 'Новая подписка' : 'Ссылка на подписку', style: Tx.headline.copyWith(color: c.text)),
            const SizedBox(height: Sp.xs),
            Text('Ссылку выдаёт провайдер — в боте или личном кабинете.', style: Tx.sub.copyWith(color: c.muted)),
            const SizedBox(height: Sp.lg),
            TextField(
              controller: ctl,
              autofocus: initial == null,
              keyboardType: TextInputType.url,
              maxLines: 3,
              minLines: 1,
              style: Tx.body.copyWith(color: c.text),
              decoration: InputDecoration(
                hintText: 'https://…',
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (canScanQr)
                      IconButton(
                        tooltip: 'Сканировать QR-код',
                        icon: Icon(Lu.qrCode, size: 18, color: c.text),
                        onPressed: () async {
                          final t = await scanQr(ctx);
                          if (t != null && t.isNotEmpty) ctl.text = t;
                        },
                      ),
                    IconButton(
                      tooltip: 'Вставить',
                      icon: Icon(Lu.clipboardPaste, size: 18, color: c.text),
                      onPressed: () async {
                        final d = await Clipboard.getData(Clipboard.kTextPlain);
                        final t = d?.text?.trim();
                        if (t != null && t.isNotEmpty) ctl.text = t;
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Sp.lg),
            Btn(
              id == null ? 'Добавить' : 'Сохранить',
              kind: BtnKind.primary,
              height: 52,
              expand: true,
              onTap: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      );
    },
  );
  if (ok != true || ctl.text.trim().isEmpty) return;
  if (id == null) {
    await app.addProfile(ctl.text);
  } else {
    await app.setProfileUrl(id, ctl.text);
  }
}

class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.app,
    required this.id,
    required this.url,
    required this.info,
    required this.active,
  });
  final AppController app;
  final String id;
  final String url;
  final SubscriptionInfo? info;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final i = info;
    final host = Uri.tryParse(url)?.host ?? url;
    final name = i?.title ?? i?.policy.brandName ?? host;
    final exp = i?.expire;
    final left = exp == null ? null : (exp.difference(DateTime.now().toUtc()).inHours / 24).ceil();
    final canManage = app.can('profiles');
    return FxCard(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.sm, Sp.lg),
      onTap: active || !canManage ? null : () => app.switchProfile(id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProviderLogo(name: name, url: i?.policy.brandLogo, size: 44),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Tx.body.copyWith(color: c.text, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: Sp.sm),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 2),
                            decoration: BoxDecoration(color: c.raised, borderRadius: BorderRadius.circular(Rad.pill)),
                            child: Text('активна', style: Tx.sub.copyWith(color: c.text, fontSize: 11.5)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      i?.updatedAt == null ? host : '$host · ${ago(i!.updatedAt)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Tx.sub.copyWith(color: c.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              _Menu(app: app, id: id, url: url, active: active),
            ],
          ),
          if (i != null) ...[
            const SizedBox(height: Sp.md),
            Padding(
              padding: const EdgeInsets.only(right: Sp.sm),
              child: Column(
                children: [
                  Bar(value: i.total > 0 ? i.used / i.total : 0),
                  const SizedBox(height: Sp.sm),
                  Row(
                    children: [
                      Text(
                        i.total > 0 ? '${bytes(i.used)} из ${bytes(i.total)}' : 'Безлимит',
                        style: Tx.num.copyWith(color: c.muted, fontSize: 12.5, fontWeight: FontWeight.w400),
                      ),
                      const Spacer(),
                      Text(
                        left == null ? 'бессрочно' : (left <= 0 ? 'истекла' : 'ещё ${daysWord(left)}'),
                        style: Tx.num.copyWith(
                          fontSize: 12.5,
                          color: left == null ? c.muted : (left <= 3 ? c.bad : (left <= 7 ? c.warn : c.muted)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.app, required this.id, required this.url, required this.active});
  final AppController app;
  final String id;
  final String url;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.fx;
    final canManage = app.can('profiles');
    final canEdit = active ? app.can('subscription') : canManage;
    PopupMenuItem<String> item(String v, IconData icon, String text, {bool danger = false}) => PopupMenuItem(
      value: v,
      height: 44,
      child: Row(
        children: [
          Icon(icon, size: 17, color: danger ? c.bad : c.muted),
          const SizedBox(width: Sp.md),
          Text(text, style: Tx.body.copyWith(color: danger ? c.bad : c.text, fontSize: 14.5)),
        ],
      ),
    );
    return PopupMenuButton<String>(
      icon: Icon(Lu.ellipsisVertical, size: 18, color: c.muted),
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
                title: const Text('Удалить подписку?'),
                content: Text(active ? 'Это активная подписка: VPN отключится.' : 'Её можно будет добавить снова.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('Удалить', style: TextStyle(color: c.bad)),
                  ),
                ],
              ),
            );
            if (ok == true) await app.removeProfile(id);
        }
      },
      itemBuilder: (_) => [
        if (!active && canManage) item('use', Lu.circleCheck, 'Сделать активной'),
        item('refresh', Lu.refreshCw, 'Обновить'),
        if (canEdit) item('edit', Lu.pencil, 'Изменить ссылку'),
        item('copy', Lu.copy, 'Скопировать ссылку'),
        if (canManage) item('delete', Lu.trash2, 'Удалить', danger: true),
      ],
    );
  }
}
