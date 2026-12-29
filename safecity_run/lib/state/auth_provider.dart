import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_client.dart';

enum UserRole { citoyen, authenticite, administrateur }

extension UserRoleX on UserRole {
  String get label => switch (this) {
        UserRole.citoyen => 'Citoyen',
        UserRole.authenticite => "Service d'authenticité",
        UserRole.administrateur => 'Administrateur',
      };

  /// Une phrase qui dit clairement ce que ce rôle fait (affichée dans l'application).
  String get mission => switch (this) {
        UserRole.citoyen =>
          'Vous signalez les problèmes de la ville, confirmez ceux que vous voyez et suivez leur traitement.',
        UserRole.authenticite =>
          "Vous VÉRIFIEZ : une alerte (citoyenne ou détectée par une caméra) est-elle réelle ? "
              'Vous confirmez ou rejetez, et vous suspendez les comptes abusifs.',
        UserRole.administrateur =>
          'Vous TRAITEZ et GÉREZ : vous mobilisez le bon service sur les alertes vérifiées, '
              "vous clôturez, et vous gérez les caméras et l'équipe.",
      };
}

extension UserRoleRules on UserRole {
  String get can => switch (this) {
        UserRole.citoyen => 'signaler, confirmer, suivre vos alertes',
        UserRole.authenticite =>
          "confirmer ou rejeter une alerte, corriger sa catégorie et son urgence, fusionner un doublon, suspendre un compte citoyen abusif",
        UserRole.administrateur =>
          "mobiliser un service, suivre et clôturer les alertes vérifiées, gérer les caméras et l'équipe, consulter les statistiques",
      };

  String get cannot => switch (this) {
        UserRole.citoyen => 'voir les alertes non vérifiées des autres',
        UserRole.authenticite =>
          "mobiliser un service, clôturer une alerte, gérer les caméras ou l'équipe (rôle de l'administrateur)",
        UserRole.administrateur =>
          "vérifier une alerte nouvelle (rôle du service d'authenticité)",
      };
}

UserRole roleFromString(String? s) => UserRole.values.firstWhere(
      (r) => r.name == s,
      orElse: () => UserRole.citoyen,
    );

/// Utilisateur connecté (ou compte listé par l'administrateur).
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone,
    this.suspended = false,
    this.reports = 0,
    this.verified = 0,
    this.rejected = 0,
  });
  final String id;
  final String name;
  final String? email;
  final String? phone;
  final UserRole role;
  final bool suspended;
  final int reports;
  final int verified;
  final int rejected;

  factory AppUser.fromJson(Map<String, dynamic> j) {
    final stats = j['stats'] is Map ? Map<String, dynamic>.from(j['stats'] as Map) : const <String, dynamic>{};
    return AppUser(
      id: j['id'] as String,
      name: (j['name'] ?? '') as String,
      email: j['email'] as String?,
      phone: j['phone'] as String?,
      role: roleFromString(j['role'] as String?),
      suspended: j['status'] == 'suspended',
      reports: (stats['reports'] ?? 0) as int,
      verified: (stats['verified'] ?? 0) as int,
      rejected: (stats['rejected'] ?? 0) as int,
    );
  }
}

/// Connexion réelle au backend : jeton JWT mémorisé sur le téléphone.
class AuthProvider extends ChangeNotifier {
  AuthProvider() {
    ApiClient.instance.onUnauthorized = _expired;
  }

  static const _tokenKey = 'auth_token';

  AppUser? _user;
  bool _ready = false;

  bool get ready => _ready;
  bool get isLoggedIn => _user != null;
  AppUser? get user => _user;
  UserRole get role => _user?.role ?? UserRole.citoyen;
  String get name => _user?.name ?? 'Utilisateur';
  bool get isStaff => role != UserRole.citoyen;
  bool get isVerifier => role == UserRole.authenticite;
  bool get isAdmin => role == UserRole.administrateur;

  /// Chemin de départ selon le rôle : chacun arrive directement dans son espace.
  String get homeRoute => switch (role) {
        UserRole.citoyen => '/map',
        UserRole.authenticite => '/verify',
        UserRole.administrateur => '/admin',
      };

  /// Au lancement : reprend la session mémorisée si le jeton est encore valide.
  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_tokenKey);
      if (saved != null) {
        ApiClient.instance.token = saved;
        final me = await ApiClient.instance.get('/auth/me');
        _user = AppUser.fromJson(Map<String, dynamic>.from(me as Map));
      }
    } catch (_) {
      ApiClient.instance.token = null; // jeton expiré ou serveur éteint : on se reconnecte
      _user = null;
    }
    _ready = true;
    notifyListeners();
  }

  /// Retourne un message d'erreur, ou null si la connexion a réussi.
  Future<String?> login(String identifier, String password) async {
    try {
      final r = await ApiClient.instance
          .post('/auth/login', body: {'identifier': identifier, 'password': password});
      await _accept(Map<String, dynamic>.from(r as Map));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> register({
    required String firstName,
    required String lastName,
    required String phone,
    required String email,
    required String password,
  }) async {
    try {
      final r = await ApiClient.instance.post('/auth/register', body: {
        'first_name': firstName,
        'last_name': lastName,
        'phone': phone,
        'email': email,
        'password': password,
      });
      await _accept(Map<String, dynamic>.from(r as Map));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> _accept(Map<String, dynamic> data) async {
    ApiClient.instance.token = data['token'] as String;
    _user = AppUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, ApiClient.instance.token!);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> logout() async {
    ApiClient.instance.token = null;
    _user = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
    } catch (_) {}
    notifyListeners();
  }

  void _expired() {
    _user = null;
    notifyListeners();
  }
}
