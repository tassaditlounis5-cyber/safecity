import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/alert_models.dart';
import '../state/alerts_provider.dart';
import '../state/auth_provider.dart';
import 'utils.dart';
import '../services/api_client.dart';
import 'theme.dart';
import 'widgets.dart';

/// Image du serveur (photo d'une alerte / capture d'une caméra) : demande le jeton de connexion.
class NetImage extends StatelessWidget {
  const NetImage(this.path, {super.key, this.fit = BoxFit.cover, required this.placeholder});
  final String path;
  final BoxFit fit;
  final Widget placeholder;

  @override
  Widget build(BuildContext context) => Image.network(
        ApiClient.instance.absolute(path),
        headers: ApiClient.instance.authHeaders,
        fit: fit,
        errorBuilder: (_, __, ___) => placeholder,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : Stack(fit: StackFit.expand, children: [
              placeholder,
              const Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
            ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: color.withOpacity(.18), borderRadius: BorderRadius.circular(20)),
        child: Text(text,
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color)),
      );
}

/// Petit bouton d'action des espaces du personnel (désactivé pendant l'envoi).
class SoftButton extends StatelessWidget {
  const SoftButton(this.label, this.bg, this.fg, this.onTap, {super.key, this.busy = false});
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : .5,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
          child: busy
              ? SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg))
              : Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ),
      ),
    );
  }
}

class StatBox extends StatelessWidget {
  const StatBox(this.value, this.label, this.color, {super.key});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: AppColors.navy.withOpacity(.08), blurRadius: 14, offset: const Offset(0, 5)),
            ],
          ),
          child: Column(children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 9.5, color: AppColors.muted)),
          ]),
        ),
      );
}

/// Affiche une clé secrète UNE seule fois (le serveur n'en garde que l'empreinte).
Future<void> showKeyDialog(BuildContext context, {required String title, required String apiKey}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Clé secrète de la caméra. Elle ne sera plus jamais affichée : copiez-la maintenant '
            "et donnez-la au programme d'IA (option --api-key).",
            style: TextStyle(fontSize: 12, height: 1.45),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: const Color(0xFFF1F0F8), borderRadius: BorderRadius.circular(12)),
            child: SelectableText(apiKey,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: apiKey));
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Clé copiée.')));
            }
          },
          child: const Text('Copier'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
          child: const Text("J'ai copié la clé"),
        ),
      ],
    ),
  );
}

/// En-tête des espaces du personnel : titre, accès à la carte, aux notifications, déconnexion.
class StaffHeader extends StatelessWidget {
  const StaffHeader({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<AlertsProvider>().unread;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.navy)),
              Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Carte',
          onPressed: () => context.go('/map'),
          icon: const Icon(Icons.map_outlined, color: AppColors.navy),
        ),
        IconButton(
          tooltip: 'Notifications',
          onPressed: () => context.go('/notifications'),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            child: const Icon(Icons.notifications_none_rounded, color: AppColors.navy),
          ),
        ),
        IconButton(
          tooltip: 'Se déconnecter',
          onPressed: () => context.read<AuthProvider>().logout(),
          icon: const Icon(Icons.logout_rounded, color: AppColors.coral),
        ),
      ],
    );
  }
}

/// Bandeau affiché quand le serveur est injoignable.
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final error = context.watch<AlertsProvider>().error;
    if (error == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: AppColors.coral.withOpacity(.14), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(Icons.cloud_off_rounded, size: 18, color: AppColors.coral),
        const SizedBox(width: 8),
        Expanded(child: Text(error, style: const TextStyle(fontSize: 11.5, height: 1.4))),
        TextButton(
          onPressed: () => context.read<AlertsProvider>().refresh(),
          child: const Text('Réessayer'),
        ),
      ]),
    );
  }
}

/// Carte d'alerte des espaces du personnel : un tap ouvre le détail, les actions rapides sont en bas.
class StaffAlertCard extends StatelessWidget {
  const StaffAlertCard({super.key, required this.alert, this.actions = const [], this.showStatus = false});
  final CityAlert alert;
  final List<Widget> actions;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      borderColor: alert.flagged ? const Color(0xFFFFD0D8) : null,
      onTap: () => context.push('/alert/${alert.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryBox(alert.category, size: 52),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(alert.title,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        Pill(alert.urgency.label, alert.urgency.color),
                        if (alert.isCamera)
                          Pill('IA ${((alert.confidence ?? 0) * 100).round()} %', AppColors.purple),
                        if (alert.imageUrl != null) const Pill('Photo', AppColors.blue),
                        if (showStatus) StatusBadge(alert.status),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                        '${alert.address} · ${timeAgo(alert.createdAt)} · '
                        '${alert.isCamera ? "détection IA" : "par ${alert.authorName}"}'
                        '${alert.confirmations > 0 ? " · ${alert.confirmations} confirmations" : ""}',
                        style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
                    if (alert.assignedTo != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text('Service : ${alert.assignedTo!.label}',
                            style: const TextStyle(
                                fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.amber)),
                      ),
                    if (alert.flagged)
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Text('⚠ Doublon possible d\'une autre alerte',
                            style: TextStyle(
                                fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.coral)),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: actions[i]),
              ],
            ]),
          ],
        ],
      ),
    );
  }
}

/// Tuile d'un compte (liste des comptes citoyens ou de l'équipe).
class UserTile extends StatefulWidget {
  const UserTile({super.key, required this.user, this.canChangeRole = false});
  final AppUser user;
  final bool canChangeRole;

  @override
  State<UserTile> createState() => _UserTileState();
}

class _UserTileState extends State<UserTile> {
  bool _busy = false;

  Future<void> _toggle() async {
    final messenger = ScaffoldMessenger.of(context);
    final p = context.read<AlertsProvider>();
    setState(() => _busy = true);
    final err = await p.setUserSuspended(widget.user.id, !widget.user.suspended);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final p = context.read<AlertsProvider>();
    final name = widget.user.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Supprimer ce compte ?',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Text('Le compte de $name sera définitivement supprimé. Cette action est irréversible.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final err = await p.deleteUser(widget.user.id);
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Compte supprimé.')));
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final isMe = context.read<AuthProvider>().user?.id == u.id;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: AppColors.navy.withOpacity(.1), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(u.name,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  Pill(u.role.label, u.role == UserRole.citoyen ? AppColors.blue : AppColors.purple),
                  if (u.suspended) const Pill('Suspendu', AppColors.coral),
                ]),
                const SizedBox(height: 2),
                Text(u.email ?? u.phone ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
                if (u.role == UserRole.citoyen)
                  Text(
                      '${u.reports} signalement${u.reports > 1 ? "s" : ""} · ${u.verified} vérifié${u.verified > 1 ? "s" : ""} · ${u.rejected} rejeté${u.rejected > 1 ? "s" : ""}',
                      style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!isMe && (u.role == UserRole.citoyen || widget.canChangeRole))
            SizedBox(
              width: 92,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SoftButton(
                    u.suspended ? 'Réactiver' : 'Suspendre',
                    u.suspended ? AppColors.teal : const Color(0xFFE4E4F0),
                    u.suspended ? Colors.white : AppColors.ink,
                    _toggle,
                    busy: _busy,
                  ),
                  const SizedBox(height: 6),
                  SoftButton('Supprimer', AppColors.coral, Colors.white, _delete, busy: _busy),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
