import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/staff_widgets.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../state/alerts_provider.dart';
import '../state/auth_provider.dart';

/// Espace de l'ADMINISTRATEUR : son rôle est de TRAITER et de GÉRER.
/// Il mobilise le bon service sur les alertes déjà vérifiées par le service d'authenticité, suit
/// les interventions, clôture, et gère l'équipe. Il ne vérifie pas les alertes nouvelles.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AlertsProvider>().loadUsers();
    });
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _quick(CityAlert a, Future<String?> Function() call, String ok) async {
    final p = context.read<AlertsProvider>();
    setState(() => _busyId = a.id);
    final err = await call();
    if (!mounted) return;
    setState(() => _busyId = null);
    _toast(err ?? ok);
    p.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AlertsProvider>();
    final auth = context.watch<AuthProvider>();
    final toDo = p.toDispatch;
    final doing = p.inProgress;
    final tabs = ['À traiter (${toDo.length})', 'En cours (${doing.length})', 'Équipe', 'Stats'];

    final Widget body = switch (_tab) {
      0 => _alertList(
          toDo,
          "Alertes VÉRIFIÉES par le service d'authenticité. Choisissez le service à mobiliser (le conseillé est présélectionné).",
          (a) => [
                SoftButton('Examiner', const Color(0xFFECECF3), AppColors.ink,
                    () => context.push('/alert/${a.id}')),
                SoftButton('Dépêcher ${a.recommended.label.split(" ").first}', AppColors.coral, Colors.white,
                    () => _quick(a, () => p.dispatch(a.id, a.recommended),
                        '${a.recommended.label} mobilisé(e).'),
                    busy: _busyId == a.id),
              ]),
      1 => _alertList(
          doing,
          'Interventions en cours. Marquez « résolu » quand le service a terminé.',
          (a) => [
                SoftButton('Examiner', const Color(0xFFECECF3), AppColors.ink,
                    () => context.push('/alert/${a.id}')),
                SoftButton('Résolu ✓', AppColors.teal, Colors.white,
                    () => _quick(a, () => p.close(a.id, resolved: true), 'Alerte résolue.'),
                    busy: _busyId == a.id),
              ]),
      2 => const _TeamTab(),
      _ => const _StatsTab(),
    };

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
                StaffHeader(title: 'Administration', subtitle: '${auth.name} · ${auth.role.label}'),
                const SizedBox(height: 10),
                const ConnectionBanner(),
                const SizedBox(height: 14),
                Row(children: [
                  StatBox('${p.countStatus(AlertStatus.nouveau)}', 'En vérification', AppColors.blue),
                  const SizedBox(width: 9),
                  StatBox('${toDo.length}', 'À traiter', AppColors.coral),
                  const SizedBox(width: 9),
                  StatBox('${doing.length}', 'En cours', AppColors.amber),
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

  Widget _alertList(List<CityAlert> list, String hint, List<Widget> Function(CityAlert) actions) {
    return Column(children: [
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(hint, style: const TextStyle(fontSize: 11.5, height: 1.45, color: AppColors.muted)),
        ),
      ),
      if (list.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: Text('Rien à traiter ici 🎉', style: TextStyle(color: AppColors.muted, fontSize: 13))),
        ),
      for (final a in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: StaffAlertCard(alert: a, actions: actions(a)),
        ),
    ]);
  }
}

// ============================================================================================
//  ÉQUIPE
// ============================================================================================
class _TeamTab extends StatelessWidget {
  const _TeamTab();

  Future<void> _create(BuildContext context) async {
    final first = TextEditingController();
    final last = TextEditingController();
    final email = TextEditingController();
    final pwd = TextEditingController();
    var role = UserRole.authenticite;
    final p = context.read<AlertsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Nouveau compte du personnel',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: first, decoration: const InputDecoration(labelText: 'Prénom')),
              TextField(controller: last, decoration: const InputDecoration(labelText: 'Nom')),
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'E-mail')),
              TextField(
                  controller: pwd,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Mot de passe (8 car., 1 majuscule, 1 chiffre)')),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                AppChip("Service d'authenticité",
                    selected: role == UserRole.authenticite,
                    onTap: () => setLocal(() => role = UserRole.authenticite)),
                AppChip('Administrateur',
                    selected: role == UserRole.administrateur,
                    onTap: () => setLocal(() => role = UserRole.administrateur)),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
              child: const Text('Créer'),
            ),
          ],
        ),
      ),
    );
    final values = (first.text.trim(), last.text.trim(), email.text.trim(), pwd.text);
    first.dispose();
    last.dispose();
    email.dispose();
    pwd.dispose();
    if (ok != true) return;
    final err = await p.createStaff(
        firstName: values.$1, lastName: values.$2, email: values.$3, password: values.$4, role: role);
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Compte créé.')));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<AlertsProvider>();
    final staff = p.users.where((u) => u.role != UserRole.citoyen).toList();
    final citizens = p.users.where((u) => u.role == UserRole.citoyen).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Seul l'administrateur crée les comptes du personnel. Les citoyens s'inscrivent eux-mêmes.",
          style: TextStyle(fontSize: 11.5, height: 1.45, color: AppColors.muted),
        ),
        const SizedBox(height: 10),
        SoftButton('+ Créer un compte du personnel', AppColors.navy, Colors.white, () => _create(context)),
        const SectionLabel('Personnel'),
        for (final u in staff)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: UserTile(user: u, canChangeRole: true)),
        SectionLabel('Citoyens (${citizens.length})'),
        for (final u in citizens)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: UserTile(user: u)),
      ],
    );
  }
}

// ============================================================================================
//  STATISTIQUES
// ============================================================================================
class _StatsTab extends StatelessWidget {
  const _StatsTab();

  static int _i(Object? v) => v is num ? v.toInt() : 0;

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AlertsProvider>().stats;
    if (st.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: Text('Statistiques indisponibles.', style: TextStyle(color: AppColors.muted))),
      );
    }
    final alerts = Map<String, dynamic>.from(st['alerts'] as Map);
    final byStatus = Map<String, dynamic>.from(alerts['by_status'] as Map);
    final bySource = Map<String, dynamic>.from(alerts['by_source'] as Map);
    final ai = Map<String, dynamic>.from(st['camera_ai'] as Map);
    final users = Map<String, dynamic>.from(st['users'] as Map);
    final rate = ai['false_positive_rate'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          StatBox('${_i(alerts['total'])}', 'Alertes', AppColors.navy),
          const SizedBox(width: 9),
          StatBox('${_i(bySource['citoyen'])}', 'Citoyens', AppColors.blue),
          const SizedBox(width: 9),
          StatBox('${_i(bySource['camera'])}', 'Détections IA', AppColors.purple),
        ]),
        const SizedBox(height: 9),
        Row(children: [
          StatBox('${_i(byStatus['nouveau'])}', 'À vérifier', AppColors.blue),
          const SizedBox(width: 9),
          StatBox('${_i(byStatus['valide'])}', 'À traiter', AppColors.coral),
          const SizedBox(width: 9),
          StatBox('${_i(byStatus['enCours'])}', 'En cours', AppColors.amber),
          const SizedBox(width: 9),
          StatBox('${_i(byStatus['resolu'])}', 'Résolues', AppColors.teal),
        ]),
        const SectionLabel("Précision de l'IA (décisions du service d'authenticité)"),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_i(ai['detections'])} détections · ${_i(ai['confirmed'])} confirmées · ${_i(ai['false_positives'])} faux positifs',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
                rate is num
                    ? 'Taux de faux positifs : ${(rate * 100).round()} %'
                    : "Pas encore assez de décisions pour mesurer le taux de faux positifs.",
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
          ]),
        ),
        const SectionLabel('Comptes'),
        AppCard(
          child: Text(
              '${_i(users['citizens'])} citoyens · ${_i(users['staff'])} membres du personnel · ${_i(users['suspended'])} compte(s) suspendu(s)',
              style: const TextStyle(fontSize: 12.5, height: 1.6)),
        ),
      ],
    );
  }
}
