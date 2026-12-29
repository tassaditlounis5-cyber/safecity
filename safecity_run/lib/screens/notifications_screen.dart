import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../state/alerts_provider.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // Marque tout comme lu après l'affichage (le badge de la barre disparaît).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AlertsProvider>().markAllRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = context.watch<AlertsProvider>().notifications;
    final now = DateTime.now();
    final today = all.where((n) => now.difference(n.date).inHours < 24).toList();
    final older = all.where((n) => now.difference(n.date).inHours >= 24).toList();

    return GradientBackground(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(22, 16, 22, navInset(context) + 8),
          children: [
            const Text('Notifications',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.navy)),
            if (today.isNotEmpty) const SectionLabel("Aujourd'hui"),
            for (final n in today) _tile(context, n),
            if (older.isNotEmpty) const SectionLabel('Plus ancien'),
            for (final n in older) _tile(context, n),
            if (all.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                    child: Text('Aucune notification pour le moment.',
                        style: TextStyle(color: AppColors.muted))),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, AppNotification n) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          accent: n.color,
          onTap: n.alertId == null ? null : () => context.push('/alert/${n.alertId}'),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: n.color.withOpacity(.16), shape: BoxShape.circle),
                child: Icon(n.icon, color: n.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.title,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(n.body, style: const TextStyle(fontSize: 11.5, height: 1.4)),
                    const SizedBox(height: 3),
                    Text(timeAgo(n.date),
                        style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
