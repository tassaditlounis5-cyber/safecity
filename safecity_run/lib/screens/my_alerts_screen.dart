import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../state/alerts_provider.dart';

class MyAlertsScreen extends StatefulWidget {
  const MyAlertsScreen({super.key});

  @override
  State<MyAlertsScreen> createState() => _MyAlertsScreenState();
}

class _MyAlertsScreenState extends State<MyAlertsScreen> {
  int _tab = 0;
  static const _tabs = ['Toutes', 'En cours', 'Résolues', 'Rejetées'];

  bool _match(CityAlert a) => switch (_tab) {
        1 => a.status == AlertStatus.nouveau ||
            a.status == AlertStatus.valide ||
            a.status == AlertStatus.enCours,
        2 => a.status == AlertStatus.resolu,
        3 => a.status == AlertStatus.rejete,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final mine = context.watch<AlertsProvider>().mine;
    final list = mine.where(_match).toList();
    final inProgress = mine
        .where((a) => a.status == AlertStatus.valide || a.status == AlertStatus.enCours)
        .length;
    final resolved = mine.where((a) => a.status == AlertStatus.resolu).length;

    return GradientBackground(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(22, 16, 22, navInset(context) + 8),
          children: [
            const Text('Mes signalements',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const SizedBox(height: 2),
            const Text('Suivez le traitement de vos alertes',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
            const SizedBox(height: 16),
            Row(
              children: [
                _Stat('${mine.length}', 'Envoyées', AppColors.navy),
                const SizedBox(width: 10),
                _Stat('$inProgress', 'En cours', AppColors.amber),
                const SizedBox(width: 10),
                _Stat('$resolved', 'Résolues', AppColors.teal),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (var i = 0; i < _tabs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppChip(_tabs[i],
                          selected: _tab == i, onTap: () => setState(() => _tab = i)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text('Aucun signalement dans cette catégorie.',
                      style: TextStyle(color: AppColors.muted, fontSize: 13)),
                ),
              ),
            for (final a in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AlertTile(alert: a, onTap: () => context.push('/alert/${a.id}')),
              ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.color);
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Text(value,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
              Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            ],
          ),
        ),
      );
}
