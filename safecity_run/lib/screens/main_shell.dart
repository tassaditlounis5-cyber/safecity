import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/alerts_provider.dart';
import '../state/auth_provider.dart';

/// Coque des 4 onglets principaux avec la barre de navigation et le bouton « + ».
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child, required this.location});
  final Widget child;
  final String location;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: child),
          Positioned(left: 0, right: 0, bottom: 0, child: _NavBar(location: location)),
        ],
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final unread = context.watch<AlertsProvider>().unread;
    final auth = context.watch<AuthProvider>();
    final staff = auth.isStaff;

    return SizedBox(
      height: 96 + bottom,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 66 + bottom,
            child: Container(
              padding: EdgeInsets.only(bottom: bottom),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.navy.withOpacity(.1),
                      blurRadius: 20,
                      offset: const Offset(0, -6)),
                ],
              ),
              child: Row(
                children: [
                  _Item(Icons.map_outlined, 'Carte', '/map', location),
                  if (staff)
                    _Item(Icons.dashboard_outlined, 'Mon espace', auth.homeRoute, location)
                  else ...[
                    _Item(Icons.list_alt_rounded, 'Mes alertes', '/my-alerts', location),
                    const SizedBox(width: 72),
                  ],
                  // Détection IA avec la caméra du téléphone (ouvre un écran plein écran).
                  _Item(Icons.videocam_outlined, 'Détection', '/detect', location, push: true),
                  _Item(Icons.notifications_none_rounded, 'Notifs', '/notifications',
                      location,
                      badge: unread),
                  _Item(Icons.person_outline_rounded, 'Profil', '/profile', location),
                ],
              ),
            ),
          ),
          if (!staff)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: () => context.push('/create'),
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFF5557A), AppColors.coralDark],
                    ),
                    border: Border.all(color: Colors.white, width: 4),
                    boxShadow: [
                      BoxShadow(
                          color: AppColors.coral.withOpacity(.45),
                          blurRadius: 18,
                          offset: const Offset(0, 8)),
                    ],
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 30),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.label, this.route, this.location, {this.badge = 0, this.push = false});
  final IconData icon;
  final String label;
  final String route;
  final String location;
  final int badge;

  /// true : ouvre l'écran par-dessus (retour possible) au lieu de remplacer l'onglet.
  final bool push;

  @override
  Widget build(BuildContext context) {
    final on = location == route;
    final color = on ? AppColors.coral : AppColors.muted;
    return Expanded(
      child: InkWell(
        onTap: () => push ? context.push(route) : context.go(route),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, color: color, size: 24),
                if (badge > 0)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                          color: AppColors.coral,
                          borderRadius: BorderRadius.circular(10)),
                      child: Text('$badge',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 9.5,
                    color: color,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
