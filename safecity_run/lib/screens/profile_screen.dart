import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../state/auth_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _push = true;
  bool _nearby = true;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return GradientBackground(
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(22, 16, 22, navInset(context) + 8),
          children: [
            const Text('Mon profil',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const SizedBox(height: 18),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                            colors: [AppColors.blue, AppColors.coral])),
                    child: Center(
                      child: Text(
                        auth.name.isEmpty ? '?' : auth.name[0].toUpperCase(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(auth.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                              color: AppColors.navy,
                              borderRadius: BorderRadius.circular(20)),
                          child: Text(auth.role.label.toUpperCase(),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionLabel('Permissions'),
            AppCard(
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.teal,
                    title: const Text('Notifications de statut',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Suivi de vos signalements',
                        style: TextStyle(fontSize: 11)),
                    value: _push,
                    onChanged: (v) => setState(() => _push = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.teal,
                    title: const Text('Alertes à proximité',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Utilise votre localisation',
                        style: TextStyle(fontSize: 11)),
                    value: _nearby,
                    onChanged: (v) => setState(() => _nearby = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (auth.isStaff) ...[
              AppCard(
                onTap: () => context.go('/admin'),
                child: const Row(
                  children: [
                    Icon(Icons.admin_panel_settings_outlined, color: AppColors.navy),
                    SizedBox(width: 12),
                    Expanded(
                        child: Text("Espace d'administration",
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            AppCard(
              onTap: () => context.read<AuthProvider>().logout(),
              child: const Row(
                children: [
                  Icon(Icons.logout_rounded, color: AppColors.coral),
                  SizedBox(width: 12),
                  Text('Se déconnecter',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.coral)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
