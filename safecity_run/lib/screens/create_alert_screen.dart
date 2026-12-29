import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';
import '../services/location_service.dart';
import '../state/alerts_provider.dart';

class CreateAlertScreen extends StatefulWidget {
  const CreateAlertScreen({super.key});

  @override
  State<CreateAlertScreen> createState() => _CreateAlertScreenState();
}

class _CreateAlertScreenState extends State<CreateAlertScreen> {
  final _desc = TextEditingController();
  final _picker = ImagePicker();
  XFile? _photo;
  AlertCategory? _cat;
  Urgency _urgency = Urgency.moyenne;
  LatLng? _pos;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    LocationService.current().then((p) {
      if (mounted) setState(() => _pos = p);
    });
  }

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text("Prendre une photo"),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final f = await _picker.pickImage(
          source: source, maxWidth: 1280, imageQuality: 80);
      if (f != null && mounted) setState(() => _photo = f);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Impossible d'accéder à la caméra / galerie.")));
    }
  }

  Future<void> _submit() async {
    final provider = context.read<AlertsProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final pos = _pos ?? LocationService.fallback;
    final cat = _cat!;

    setState(() => _sending = true);
    // Anti-doublons : une alerte similaire existe-t-elle déjà à moins de 100 m ? (vérifié par le serveur)
    final dup = await provider.findSimilar(cat, pos);
    if (!mounted) return;
    setState(() => _sending = false);
    if (dup != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Alerte similaire détectée',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          content: Text(dup.mine
              ? 'Vous avez déjà signalé « ${dup.title} » tout près d\'ici. '
                  'Voulez-vous quand même en créer une nouvelle ?'
              : '« ${dup.title} » a déjà été signalée tout près (${dup.confirmations} confirmations). '
                  'Voulez-vous la confirmer plutôt que d\'en créer une nouvelle ?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'create'),
                child: const Text('Créer quand même')),
            if (!dup.mine)
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'confirm'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
                  child: const Text("Confirmer l'existante")),
          ],
        ),
      );
      if (choice == null) return;
      if (choice == 'confirm') {
        final err = await provider.confirm(dup.id);
        messenger.showSnackBar(SnackBar(
            content: Text(err ?? 'Merci ! Votre confirmation a été ajoutée.')));
        if (err == null) router.go('/map');
        return;
      }
    }

    setState(() => _sending = true);
    final err = await provider.createAlert(
      category: cat,
      urgency: _urgency,
      description: _desc.text.trim(),
      lat: pos.latitude,
      lng: pos.longitude,
      address:
          'Tizi-Ouzou · ${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}',
      photoPath: _photo?.path,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    messenger.showSnackBar(const SnackBar(
        content: Text('Alerte envoyée ! Elle sera vérifiée puis traitée. Vous serez notifié.')));
    router.go('/my-alerts');
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 110 + bottomInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: BackBar(
                          label: 'Annuler',
                          onTap: () =>
                              context.canPop() ? context.pop() : context.go('/map')),
                    ),
                    const SizedBox(height: 4),
                    const Text('Que se passe-t-il ?',
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy)),
                    const SizedBox(height: 14),
                    _photoBox(),
                    const SectionLabel('Catégorie'),
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: .95,
                      children: [
                        for (final c in AlertCategory.values) _catTile(c),
                      ],
                    ),
                    const SectionLabel('Urgence'),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          color: Colors.white, borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        children: [
                          for (final u in Urgency.values)
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _urgency = u),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _urgency == u ? u.color : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(u.label,
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _urgency == u
                                              ? Colors.white
                                              : AppColors.ink)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    AppCard(
                      radius: 14,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      child: TextField(
                        controller: _desc,
                        maxLines: 3,
                        maxLength: 200,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          counterText: '',
                          hintText: 'Décrivez en quelques mots… (optionnel)',
                          hintStyle: TextStyle(fontSize: 12.5, color: AppColors.muted),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                            _pos == null
                                ? Icons.location_searching_rounded
                                : Icons.location_on_rounded,
                            size: 18,
                            color: AppColors.teal),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _pos == null
                                ? 'Recherche de votre position…'
                                : 'Position détectée · ${_pos!.latitude.toStringAsFixed(4)}, ${_pos!.longitude.toStringAsFixed(4)}',
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navy),
                          ),
                        ),
                        if (_pos != null)
                          const Icon(Icons.check_rounded, size: 16, color: AppColors.teal),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 28,
                right: 28,
                bottom: 20 + bottomInset,
                child: PrimaryButton(
                  label: "Envoyer l'alerte",
                  loading: _sending,
                  onPressed: _cat == null ? null : _submit,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoBox() {
    return GestureDetector(
      onTap: _pickPhoto,
      child: Container(
        height: 130,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFB9BFE6), Color(0xFFE6C9DA)]),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: _photo == null
            ? const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo_camera_outlined, color: Colors.white, size: 34),
                  SizedBox(height: 4),
                  Text('Prendre une photo',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ],
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(_photo!.path), fit: BoxFit.cover),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: GestureDetector(
                      onTap: () => setState(() => _photo = null),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                            color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.close, color: Colors.white, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _catTile(AlertCategory c) {
    final on = _cat == c;
    return GestureDetector(
      onTap: () => setState(() => _cat = c),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? AppColors.coral : Colors.transparent, width: 2),
          boxShadow: [
            BoxShadow(
                color: AppColors.navy.withOpacity(.08),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(c.icon, color: c.color, size: 24),
            const SizedBox(height: 4),
            Text(c.label,
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
