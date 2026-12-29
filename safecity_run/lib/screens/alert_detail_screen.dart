import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/staff_widgets.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../state/alerts_provider.dart';
import '../state/auth_provider.dart';

class AlertDetailScreen extends StatelessWidget {
  const AlertDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AlertsProvider>();
    final alert = provider.byId(id);
    final auth = context.watch<AuthProvider>();
    final bottomInset = MediaQuery.of(context).padding.bottom;

    if (alert == null) {
      return Scaffold(
        body: GradientBackground(
          child: SafeArea(
            child: Column(children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: BackBar(
                      label: 'Retour',
                      onTap: () => context.canPop() ? context.pop() : context.go(auth.homeRoute)),
                ),
              ),
              Expanded(
                child: Center(
                  child: Text(provider.loadedOnce ? 'Alerte introuvable.' : 'Chargement…'),
                ),
              ),
            ]),
          ),
        ),
      );
    }

    final isStaff = auth.isStaff;
    void goBack() => context.canPop() ? context.pop() : context.go(auth.homeRoute);

    // Mise en page simple et robuste : tout défile dans une seule liste (photo, puis contenu).
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              padding: EdgeInsets.only(bottom: 100 + bottomInset),
              children: [
                SizedBox(
                  height: 230,
                  child: Stack(fit: StackFit.expand, children: [
                    _Header(alert: alert),
                    Positioned(
                      top: 0,
                      left: 12,
                      child: SafeArea(
                        child: BackBar(label: 'Retour', color: Colors.white, onTap: goBack),
                      ),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        StatusBadge(alert.status),
                        Pill('Urgence ${alert.urgency.label.toLowerCase()}', alert.urgency.color),
                      ]),
                      const SizedBox(height: 10),
                      Text(alert.title,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.navy)),
                      const SizedBox(height: 6),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(Icons.location_on_outlined, size: 15, color: AppColors.muted),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                              '${alert.address} · ${timeAgo(alert.createdAt)} · par ${alert.authorName}',
                              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        ),
                      ]),
                      if (alert.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(alert.description, style: const TextStyle(fontSize: 13, height: 1.5)),
                      ],
                      if (alert.isCamera) ...[
                        const SizedBox(height: 12),
                        _DetectionCard(alert: alert, isStaff: isStaff),
                      ],
                      if (isStaff && alert.verification != null) ...[
                        const SizedBox(height: 12),
                        _VerificationCard(v: alert.verification!),
                      ],
                      const SectionLabel('Suivi'),
                      _Timeline(alert: alert),
                      if (alert.assignedTo != null || alert.notes.isNotEmpty) ...[
                        const SectionLabel('Interventions des autorités'),
                        _AuthoritySection(alert: alert, isStaff: isStaff),
                      ],
                      if (auth.isVerifier) ...[
                        const SectionLabel('Votre action · vérifier'),
                        _VerifierPanel(key: ValueKey('v${alert.id}${alert.status.name}'), alert: alert),
                      ],
                      if (auth.isAdmin) ...[
                        const SectionLabel('Votre action · traiter'),
                        _AdminPanel(key: ValueKey('a${alert.id}${alert.status.name}'), alert: alert),
                      ],
                      const SizedBox(height: 18),
                      Row(children: [
                        const Icon(Icons.groups_2_outlined, color: AppColors.navy, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                              '${alert.confirmations} voisin${alert.confirmations > 1 ? 's' : ''} confirme${alert.confirmations > 1 ? 'nt' : ''} ce problème',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy)),
                        ),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!isStaff && !alert.mine && alert.isOpen)
            Positioned(
              left: 24,
              right: 24,
              bottom: 18 + bottomInset,
              child: PrimaryButton(
                blue: true,
                label: alert.iConfirmed ? 'Merci, déjà confirmé ✓' : 'Je vois aussi ce problème',
                onPressed: alert.iConfirmed
                    ? null
                    : () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final err = await provider.confirm(alert.id);
                        if (err != null) messenger.showSnackBar(SnackBar(content: Text(err)));
                      },
              ),
            ),
        ],
      ),
    );
  }
}

/// Photo du signalement ou capture de la caméra (chargée depuis le serveur avec le jeton).
class _Header extends StatelessWidget {
  const _Header({required this.alert});
  final CityAlert alert;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.purple, alert.category.color],
        ),
      ),
      child: Center(
        child: Icon(alert.isCamera ? Icons.videocam_outlined : alert.category.icon,
            size: 70, color: Colors.white.withOpacity(.7)),
      ),
    );
    final url = alert.imageUrl;
    return url == null ? fallback : NetImage(url, placeholder: fallback);
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.alert});
  final CityAlert alert;

  @override
  Widget build(BuildContext context) {
    final rejected = alert.status == AlertStatus.rejete;
    final steps = rejected
        ? [AlertStatus.nouveau, AlertStatus.rejete]
        : [AlertStatus.nouveau, AlertStatus.valide, AlertStatus.enCours, AlertStatus.resolu];
    final current = steps.indexOf(alert.status);

    StatusEvent? eventFor(AlertStatus s) {
      for (final e in alert.history) {
        if (e.status == s) return e;
      }
      return null;
    }

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _row(
            steps[i],
            i,
            current,
            i == steps.length - 1,
            eventFor(steps[i]),
          ),
      ],
    );
  }

  Widget _row(AlertStatus s, int i, int current, bool last, StatusEvent? e) {
    final done = i < current || (i == current && s == AlertStatus.resolu);
    final isCurrent = i == current && !done;
    final reached = i <= current;

    Widget dot;
    if (done) {
      dot = _circle(AppColors.teal, const Icon(Icons.check_rounded, size: 14, color: Colors.white));
    } else if (isCurrent) {
      final c = s.color;
      dot = Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: c.withOpacity(.28), spreadRadius: 5)],
        ),
        child: s == AlertStatus.rejete
            ? const Icon(Icons.close_rounded, size: 14, color: Colors.white)
            : null,
      );
    } else {
      dot = _circle(const Color(0xFFE4E4F0), null);
    }

    final subtitle = e == null
        ? null
        : [fmtDate(e.date), if (e.note != null) e.note!].join(' · ');

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                dot,
                if (!last)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: i < current ? AppColors.teal : const Color(0xFFE4E4F0),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.label,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: reached ? AppColors.ink : AppColors.muted)),
                  if (subtitle != null)
                    Text(subtitle,
                        style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(Color c, Widget? child) => Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        child: child,
      );
}


/// Carte « Détection automatique » : confiance de l'IA et origine de l'alerte.
class _DetectionCard extends StatelessWidget {
  const _DetectionCard({required this.alert, required this.isStaff});
  final CityAlert alert;
  final bool isStaff;

  @override
  Widget build(BuildContext context) {
    final conf = alert.confidence ?? 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF1EEFF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppColors.purple, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isStaff
                      ? "Détection automatique par l'IA · caméra d'un téléphone"
                      : "Détectée automatiquement par l'IA",
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (isStaff) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: conf.clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: Colors.white,
                      color: conf >= .85 ? AppColors.teal : AppColors.amber,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text('${(conf * 100).round()} %',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              "Indice de confiance de l'IA · ${alert.detections} détection${alert.detections > 1 ? 's' : ''} regroupée${alert.detections > 1 ? 's' : ''}. "
              'À confirmer par le service d\'authenticité avant toute intervention.',
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({required this.v});
  final Verification v;

  @override
  Widget build(BuildContext context) {
    final color = v.confirmed ? AppColors.teal : AppColors.grey;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: color.withOpacity(.14), borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(v.confirmed ? Icons.verified_outlined : Icons.block_rounded, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    v.confirmed
                        ? 'Vérifiée par ${v.by ?? "le service d'authenticité"}'
                        : 'Rejetée par ${v.by ?? "le service d'authenticité"}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                if (v.reason != null)
                  Text('Motif : ${v.reason}', style: const TextStyle(fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Service mobilisé + notes des autorités. Les citoyens ne voient que les notes publiques.
class _AuthoritySection extends StatelessWidget {
  const _AuthoritySection({required this.alert, required this.isStaff});
  final CityAlert alert;
  final bool isStaff;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (alert.assignedTo != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.amber.withOpacity(.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(alert.assignedTo!.icon, color: const Color(0xFFB87800), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Pris en charge par ${alert.assignedTo!.label}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        for (final n in alert.notes)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F5FB),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('${n.author} · ${fmtDate(n.date)}',
                        style: const TextStyle(
                            fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.muted)),
                  ),
                  if (isStaff)
                    Pill(n.isPublic ? 'Visible des citoyens' : 'Interne', n.isPublic ? AppColors.teal : AppColors.grey),
                ]),
                const SizedBox(height: 3),
                Text(n.text, style: const TextStyle(fontSize: 12.5, height: 1.4)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Bandeau d'information quand l'étape n'est pas celle du rôle connecté.
class _Info extends StatelessWidget {
  const _Info(this.text, {this.icon = Icons.info_outline_rounded});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFFF6F5FB), borderRadius: BorderRadius.circular(14)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12, height: 1.45))),
          ],
        ),
      );
}

InputDecoration _fieldDeco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.muted),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );

// ============================================================================================
//  SERVICE D'AUTHENTICITÉ : vérifier
// ============================================================================================
class _VerifierPanel extends StatefulWidget {
  const _VerifierPanel({super.key, required this.alert});
  final CityAlert alert;

  @override
  State<_VerifierPanel> createState() => _VerifierPanelState();
}

class _VerifierPanelState extends State<_VerifierPanel> {
  static const _reasons = [
    'Fausse détection (faux positif)',
    'Doublon',
    'Informations insuffisantes',
    'Hors du périmètre de la commune',
  ];
  final _reason = TextEditingController();
  late Urgency _urgency = widget.alert.urgency;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() call, String okMessage) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final err = await call();
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(err ?? okMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;
    final p = context.read<AlertsProvider>();

    if (alert.status != AlertStatus.nouveau) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Info(
            alert.status == AlertStatus.valide
                ? "Vérification terminée. L'administrateur choisit maintenant le service à mobiliser."
                : alert.status == AlertStatus.enCours
                    ? "Vérifiée. L'administrateur a mobilisé un service : ce n'est plus de votre ressort."
                    : 'Alerte clôturée.',
            icon: Icons.check_circle_outline_rounded,
          ),
          const SizedBox(height: 8),
          _NoteBox(alert: alert, canPublish: false),
        ],
      );
    }

    final dup = alert.duplicateOf == null ? null : p.byId(alert.duplicateOf!);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration:
          BoxDecoration(color: const Color(0xFFF6F5FB), borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (alert.flagged && dup != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: AppColors.coral.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.copy_all_rounded, size: 18, color: AppColors.coral),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Doublon possible de « ${dup.title} » (${dup.address}).',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            SoftButton(
              'Rejeter comme doublon (fusionner)',
              AppColors.blue,
              Colors.white,
              () => _run(
                  () => p.verify(alert.id, confirm: false, reason: 'Doublon', duplicateOf: dup.id),
                  'Doublon fusionné avec l\'alerte d\'origine.'),
              busy: _busy,
            ),
          ],
          const SizedBox(height: 12),
          const Text('Corriger l\'urgence si besoin',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final u in Urgency.values)
              AppChip(u.label, selected: _urgency == u, onTap: () => setState(() => _urgency = u)),
          ]),
          const SizedBox(height: 12),
          SoftButton(
            "Confirmer : l'alerte est réelle",
            AppColors.teal,
            Colors.white,
            () => _run(
                () => p.verify(alert.id,
                    confirm: true, urgency: _urgency == alert.urgency ? null : _urgency),
                "Alerte vérifiée : l'administrateur peut la traiter."),
            busy: _busy,
          ),
          const SizedBox(height: 14),
          const Text('Ou rejeter (motif obligatoire)',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in _reasons)
              AppChip(r,
                  selected: _reason.text == r,
                  onTap: () => setState(() => _reason.text = r)),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _reason,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: _fieldDeco('Motif du rejet…'),
          ),
          const SizedBox(height: 8),
          SoftButton(
            'Rejeter cette alerte',
            const Color(0xFFE4E4F0),
            AppColors.ink,
            _reason.text.trim().isEmpty
                ? null
                : () => _run(() => p.verify(alert.id, confirm: false, reason: _reason.text),
                    'Alerte rejetée.'),
            busy: _busy,
          ),
          const SizedBox(height: 12),
          _NoteBox(alert: alert, canPublish: false),
        ],
      ),
    );
  }
}

// ============================================================================================
//  ADMINISTRATEUR : traiter
// ============================================================================================
class _AdminPanel extends StatefulWidget {
  const _AdminPanel({super.key, required this.alert});
  final CityAlert alert;

  @override
  State<_AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<_AdminPanel> {
  late AuthorityService _service = widget.alert.assignedTo ?? widget.alert.recommended;
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() call, String okMessage) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final err = await call();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) _note.clear();
    messenger.showSnackBar(SnackBar(content: Text(err ?? okMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final alert = widget.alert;
    final p = context.read<AlertsProvider>();

    if (alert.status == AlertStatus.nouveau) {
      return const _Info(
        "En attente de vérification. Le service d'authenticité doit d'abord confirmer que cette "
        "alerte est réelle : vous ne pouvez pas encore mobiliser un service.",
        icon: Icons.hourglass_top_rounded,
      );
    }
    if (!alert.isOpen) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Info('Alerte clôturée.', icon: Icons.check_circle_outline_rounded),
        const SizedBox(height: 8),
        _NoteBox(alert: alert, canPublish: true),
      ]);
    }

    final inProgress = alert.status == AlertStatus.enCours;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration:
          BoxDecoration(color: const Color(0xFFF6F5FB), borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.tips_and_updates_outlined, size: 16, color: AppColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Service conseillé : ${alert.recommended.label}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in AuthorityService.values)
              AppChip(s.label, selected: _service == s, onTap: () => setState(() => _service = s)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: _fieldDeco('Instruction ou note (visible des citoyens)…'),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            SoftButton(
              inProgress ? 'Réassigner à ${_service.label}' : 'Dépêcher ${_service.label}',
              AppColors.coral,
              Colors.white,
              () => _run(() => p.dispatch(alert.id, _service, note: _note.text),
                  '${_service.label} mobilisé(e).'),
              busy: _busy,
            ),
            SoftButton(
              'Marquer résolu',
              AppColors.teal,
              Colors.white,
              () => _run(() => p.close(alert.id, resolved: true, note: _note.text),
                  'Alerte marquée comme résolue.'),
              busy: _busy,
            ),
            SoftButton(
              'Clôturer sans suite',
              const Color(0xFFE4E4F0),
              AppColors.ink,
              _note.text.trim().isEmpty
                  ? null
                  : () => _run(() => p.close(alert.id, resolved: false, note: _note.text),
                      'Alerte rejetée.'),
              busy: _busy,
            ),
          ]),
          const SizedBox(height: 6),
          const Text('« Clôturer sans suite » demande un motif dans le champ ci-dessus.',
              style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
          const SizedBox(height: 12),
          _NoteBox(alert: alert, canPublish: true),
        ],
      ),
    );
  }
}

/// Ajout d'une note : interne (équipe) ou, pour l'administrateur, visible des citoyens.
class _NoteBox extends StatefulWidget {
  const _NoteBox({required this.alert, required this.canPublish});
  final CityAlert alert;
  final bool canPublish;

  @override
  State<_NoteBox> createState() => _NoteBoxState();
}

class _NoteBoxState extends State<_NoteBox> {
  final _text = TextEditingController();
  bool _public = false;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    final p = context.read<AlertsProvider>();
    setState(() => _busy = true);
    final err = await p.addNote(widget.alert.id, _text.text, public: _public);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) _text.clear();
    messenger.showSnackBar(SnackBar(content: Text(err ?? 'Note ajoutée.')));
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 13),
            decoration: _fieldDeco(
                widget.canPublish ? 'Ajouter une note…' : 'Ajouter une note interne (équipe)…'),
          ),
          if (widget.canPublish)
            Row(children: [
              Switch(
                value: _public,
                activeColor: AppColors.teal,
                onChanged: (v) => setState(() => _public = v),
              ),
              const Expanded(
                child: Text('Visible des citoyens', style: TextStyle(fontSize: 11.5)),
              ),
            ]),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: SoftButton('Ajouter la note', Colors.white, AppColors.ink,
                _text.text.trim().isEmpty ? null : _send,
                busy: _busy),
          ),
        ],
      );
}
