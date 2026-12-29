import 'package:go_router/go_router.dart';

import '../screens/admin_screen.dart';
import '../screens/alert_detail_screen.dart';
import '../screens/ai_detection_screen.dart';
import '../screens/create_alert_screen.dart';
import '../screens/login_screen.dart';
import '../screens/main_shell.dart';
import '../screens/map_screen.dart';
import '../screens/my_alerts_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/register_screen.dart';
import '../screens/verifier_screen.dart';
import '../screens/splash_screen.dart';
import '../state/auth_provider.dart';

GoRouter buildRouter(AuthProvider auth) {
  const publicRoutes = ['/splash', '/login', '/register'];

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isPublic = publicRoutes.contains(loc);
      if (!auth.isLoggedIn) return isPublic ? null : '/login';
      // Connecté : chacun arrive directement dans son espace.
      if (isPublic) return auth.homeRoute;
      // Chaque rôle n'accède qu'à ses écrans (le serveur applique aussi ces règles).
      if (loc.startsWith('/verify') && !auth.isVerifier) return auth.homeRoute;
      if (loc.startsWith('/admin') && !auth.isAdmin) return auth.homeRoute;
      if ((loc.startsWith('/create') || loc.startsWith('/my-alerts')) && auth.isStaff) {
        return auth.homeRoute;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
      ShellRoute(
        builder: (context, state, child) =>
            MainShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/map', builder: (_, __) => const MapScreen()),
          GoRoute(path: '/my-alerts', builder: (_, __) => const MyAlertsScreen()),
          GoRoute(
              path: '/notifications',
              builder: (_, __) => const NotificationsScreen()),
          GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
        ],
      ),
      GoRoute(path: '/create', builder: (_, __) => const CreateAlertScreen()),
      GoRoute(
        path: '/alert/:id',
        builder: (_, state) => AlertDetailScreen(id: state.pathParameters['id']!),
      ),
      // Détection IA avec la caméra du téléphone (tous les rôles).
      GoRoute(path: '/detect', builder: (_, __) => const AiDetectionScreen()),
      GoRoute(path: '/verify', builder: (_, __) => const VerifierScreen()),
      GoRoute(path: '/admin', builder: (_, __) => const AdminScreen()),
    ],
  );
}
