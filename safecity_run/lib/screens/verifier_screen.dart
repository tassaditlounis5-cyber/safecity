import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/staff_widgets.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../state/alerts_provider.dart';
import '../state/auth_provider.dart';

/// Espace du SERVICE D'AUTHENTICITÉ : son rôle est de VÉRIFIER.
/// Une alerte (citoyenne ou détectée par une caméra IA) est-elle réelle ? Confirmer ou rejeter.
/// Il ne mobilise aucun service : c'est le rôle de l'administrateur, une fois l'alerte vérifiée.
class VerifierScreen extends StatefulWidget {
  const VerifierScreen({super.key});

  @override
  State<VerifierScreen> createState() => _VerifierScreenState();
}

class _VerifierScreenState extends State<VerifierScreen> {
  int _tab = 0;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AlertsProvider>().loadUsers();
    });
  }

  Future<void> _quickConfirm(CityAlert a) async {
    final messenger = ScaffoldMessenger.of(context);
    final p = context.read<AlertsProvider>();
    setState(() => _busyId = a.id);
    final err = await p.verify(a.id, confirm: true);
    if (!mounted) return;
    setState(() => _busyId = null);
    messenger.showSnackBar(SnackBar(
        content: Text(err ?? "Alerte vérifiée : l'administrateur peut la traiter.")));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AlertsProvider>();
    final auth = context.watch<AuthProvider>();

    final cameraPending = p.pendingVerification.where((a) => a.isCamera).toList();
    final citizenPending = p.pendingVerification.where((a) => !a.isCamera).toList();
    final dups = p.duplicates;
    final dynamic fpRaw = (p.stats['camera_ai'] is Map) ? (p.stats['camera_ai'] as Map)['false_positive_rate'] : null;
    final double? fp = fpRaw is num ? fpRaw.toDouble() : null;
    final tabs = [
      'Alertes IA (${cameraPending.length})',
      'Citoyens (${citizenPending.length})',
      'Doublons (${dups.length})',
      'Comptes',
    ];

    Widget body;
    if (_tab == 3) {
      final citizens = p.users.where((u) => u.role == UserRole.citoyen).toList();
      body = Column(children: [
        const _Hint('Suspendez, réactivez ou supprimez un compte citoyen.'),
        if (citizens.isEmpty)
          const _Empty('Aucun compte citoyen.')
        else
          for (final u in citizens)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: UserTile(user: u)),
      ]);
    } else {
      final list = switch (_tab) { 0 => cameraPending, 1 => citizenPending, _ => dups };
      body = Column(children: [
        _Hint(switch (_tab) {
          0 => "Détections de l'IA. Regardez la capture : vraie anomalie ou faux positif ? Votre décision sert aussi à mesurer la précision de l'IA.",
          1 => 'Signalements des citoyens. Vérifiez la photo, la description et l\'adresse.',
          _ => 'Signalements trop proches d\'une alerte existante (moins de 100 m, même catégorie). Fusionnez ou gardez séparés.',
        }),
        if (list.isEmpty) const _Empty('Rien à vérifier ici 🎉'),
        for (final a in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: StaffAlertCard(
              alert: a,
              actions: [
                SoftButton('Examiner', const Color(0xFFECECF3), AppColors.ink,
                    () => context.push('/alert/${a.id}')),
                SoftButton('Confirmer ✓', AppColors.teal, Colors.white,
                    a.flagged ? null : () => _quickConfirm(a),
                    busy: _busyId == a.id),
              ],
            ),
          ),
      ]);
    }

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              await p.refresh();
              await p.loadUsers();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
              children: [
                StaffHeader(title: 'Vérification', subtitle: '${auth.name} · ${auth.role.label}'),
                const SizedBox(height: 10),
                const ConnectionBanner(),
                const SizedBox(height: 14),
                Row(children: [
                  StatBox('${p.pendingVerification.length + p.duplicates.length}', 'À vérifier', AppColors.blue),
                  const SizedBox(width: 9),
                  StatBox('${dups.length}', 'Doublons', AppColors.coral),
                  const SizedBox(width: 9),
                  StatBox(fp == null ? '–' : '${(fp * 100).round()} %', 'Faux positifs IA', AppColors.purple),
                ]),
                const SizedBox(height: 14),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: AppChip(tabs[i], selected: _tab == i, onTap: () => setState(() => _tab = i)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                body,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: const TextStyle(fontSize: 11.5, height: 1.45, color: AppColors.muted)),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(child: Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
      );
}
