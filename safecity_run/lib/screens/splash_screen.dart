import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/alert_models.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 2),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOut,
                  builder: (context, v, child) => Opacity(
                    opacity: v,
                    child: Transform.translate(
                        offset: Offset(0, 20 * (1 - v)), child: child),
                  ),
                  child: Column(
                    children: [
                      const SafeCityLogo(size: 124),
                      const SizedBox(height: 12),
                      const Text.rich(
                        TextSpan(
                          style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy,
                              letterSpacing: -.5),
                          children: [
                            TextSpan(text: 'Safe'),
                            TextSpan(
                                text: 'City', style: TextStyle(color: AppColors.coral)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text('Signalez, Partagez, Résolvez',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
                const Spacer(),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: _Floating(AlertCategory.eclairage, 'Lampadaire en panne',
                      AlertStatus.enCours, -.08),
                ),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerRight,
                  child: _Floating(AlertCategory.dechets, 'Déchets sur la route',
                      AlertStatus.resolu, .06),
                ),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(left: 18),
                    child: _Floating(
                        AlertCategory.eau, "Fuite d'eau", AlertStatus.valide, -.03),
                  ),
                ),
                const Spacer(),
                PrimaryButton(label: 'Commencer', onPressed: () => context.go('/register')),
                const SizedBox(height: 18),
                GestureDetector(
                  onTap: () => context.go('/login'),
                  child: const Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: 13, color: AppColors.navy),
                      children: [
                        TextSpan(text: "J'ai déjà un compte · "),
                        TextSpan(
                            text: 'Connexion',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Floating extends StatelessWidget {
  const _Floating(this.category, this.title, this.status, this.angle);
  final AlertCategory category;
  final String title;
  final AlertStatus status;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: AppCard(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CategoryBox(category, size: 36),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  StatusBadge(status),
                ],
              ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      );
}
