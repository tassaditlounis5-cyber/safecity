import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/alert_models.dart';
import '../services/api_client.dart';
import 'auth_provider.dart';

/// État des alertes, notifications et comptes : tout vient du backend.
/// L'application interroge le serveur toutes les quelques secondes pour rester à jour
/// (une alerte détectée par l'IA apparaît chez le service d'authenticité sans rien faire).
class AlertsProvider extends ChangeNotifier {
  AlertsProvider(this._auth) {
    _auth.addListener(_onAuth);
    _onAuth();
  }

  final AuthProvider _auth;
  final ApiClient _api = ApiClient.instance;

  static const _pollEvery = Duration(seconds: 6);

  Timer? _timer;
  bool _wasLoggedIn = false;
  bool _refreshing = false;

  List<CityAlert> _alerts = [];
  List<AppNotification> _notifications = [];
  List<AppUser> _users = [];
  Map<String, dynamic> _stats = {};
  String? _error;
  bool _loadedOnce = false;
  AlertCategory? _filter;
  String _query = '';

  // ---------- état général ----------
  /// Dernier problème de connexion avec le serveur (null = tout va bien).
  String? get error => _error;
  bool get loadedOnce => _loadedOnce;
  Map<String, dynamic> get stats => _stats;
  List<AppUser> get users => List.unmodifiable(_users);

  void _onAuth() {
    if (_auth.isLoggedIn && !_wasLoggedIn) {
      _wasLoggedIn = true;
      refresh();
      _timer?.cancel();
      _timer = Timer.periodic(_pollEvery, (_) => refresh());
    } else if (!_auth.isLoggedIn && _wasLoggedIn) {
      _wasLoggedIn = false;
      _timer?.cancel();
      _alerts = [];
      _notifications = [];
      _users = [];
      _stats = {};
      _error = null;
      _loadedOnce = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuth);
    _timer?.cancel();
    super.dispose();
  }

  static List<Map<String, dynamic>> _list(Object? raw) => [
        for (final j in (raw as List? ?? const [])) Map<String, dynamic>.from(j as Map),
      ];

  /// Recharge les données depuis le serveur.
  Future<void> refresh() async {
    if (!_auth.isLoggedIn || _refreshing) return;
    _refreshing = true;
    try {
      final alerts = await _api.get('/alerts', query: {'limit': '500'});
      final notifs = await _api.get('/notifications');
      _alerts = [for (final j in _list(alerts)) CityAlert.fromJson(j)];
      _notifications = [for (final j in _list(notifs)) AppNotification.fromJson(j)];
      if (_auth.isStaff) {
        final st = await _api.get('/stats');
        _stats = Map<String, dynamic>.from(st as Map);
      }
      _error = null;
      _loadedOnce = true;
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Réponse inattendue du serveur.';
    }
    _refreshing = false;
    notifyListeners();
  }

  // ---------- alertes ----------
  List<CityAlert> get all => List.unmodifiable(_alerts);

  /// Alertes affichées sur la carte (hors rejetées, avec filtres).
  List<CityAlert> get visible {
    final q = _query.trim().toLowerCase();
    return _alerts.where((a) {
      if (a.status == AlertStatus.rejete) return false;
      if (_filter != null && a.category != _filter) return false;
      if (q.isEmpty) return true;
      return a.title.toLowerCase().contains(q) || a.address.toLowerCase().contains(q);
    }).toList();
  }

  List<CityAlert> get mine {
    final list = _alerts.where((a) => a.mine).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Espace authenticité : alertes à vérifier (hors doublons suspects, traités à part).
  List<CityAlert> get pendingVerification =>
      _alerts.where((a) => a.status == AlertStatus.nouveau && !a.flagged).toList();

  List<CityAlert> get duplicates =>
      _alerts.where((a) => a.status == AlertStatus.nouveau && a.flagged).toList();

  /// Espace administrateur : alertes vérifiées qui attendent un service, et celles en cours.
  List<CityAlert> get toDispatch =>
      _alerts.where((a) => a.status == AlertStatus.valide).toList();
  List<CityAlert> get inProgress =>
      _alerts.where((a) => a.status == AlertStatus.enCours).toList();
  List<CityAlert> get closed => _alerts
      .where((a) => a.status == AlertStatus.resolu || a.status == AlertStatus.rejete)
      .toList();

  AlertCategory? get filter => _filter;

  CityAlert? byId(String id) {
    for (final a in _alerts) {
      if (a.id == id) return a;
    }
    return null;
  }

  bool isConfirmed(String id) => byId(id)?.iConfirmed ?? false;

  void setFilter(AlertCategory? c) {
    _filter = c;
    notifyListeners();
  }

  void setQuery(String q) {
    _query = q;
    notifyListeners();
  }

  int countStatus(AlertStatus s) => _alerts.where((a) => a.status == s).length;
  int get flaggedCount => _alerts.where((a) => a.flagged).length;

  // ---------- notifications ----------
  List<AppNotification> get notifications => List.unmodifiable(_notifications);
  int get unread => _notifications.where((n) => !n.read).length;

  void markAllRead() {
    var changed = false;
    for (final n in _notifications) {
      if (!n.read) {
        n.read = true;
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      _api.post('/notifications/read-all').catchError((_) => null);
    }
  }

  // ---------- actions (retournent un message d'erreur, ou null si tout s'est bien passé) ----------
  void _upsert(Object? json) {
    if (json is! Map) return;
    final a = CityAlert.fromJson(Map<String, dynamic>.from(json));
    final i = _alerts.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      _alerts[i] = a;
    } else {
      _alerts.insert(0, a);
    }
  }

  Future<String?> _act(Future<dynamic> Function() call) async {
    try {
      final r = await call();
      _upsert(r);
      notifyListeners();
      unawaited(refresh()); // met à jour notifications et statistiques
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Réponse inattendue du serveur.';
    }
  }

  /// Citoyen : une alerte identique existe-t-elle déjà à moins de 100 m ?
  Future<CityAlert?> findSimilar(AlertCategory c, LatLng pos) async {
    try {
      final r = await _api.get('/alerts/similar', query: {
        'category': c.name,
        'lat': '${pos.latitude}',
        'lng': '${pos.longitude}',
      });
      final a = (r as Map)['alert'];
      return a == null ? null : CityAlert.fromJson(Map<String, dynamic>.from(a as Map));
    } catch (_) {
      return null; // en cas de souci réseau, on laisse l'utilisateur envoyer son signalement
    }
  }

  /// Citoyen : envoie un nouveau signalement (photo facultative).
  Future<String?> createAlert({
    required AlertCategory category,
    required Urgency urgency,
    required String description,
    required double lat,
    required double lng,
    String address = '',
    String? photoPath,
  }) =>
      _act(() => _api.postMultipart('/alerts', fields: {
            'category': category.name,
            'urgency': urgency.name,
            'description': description,
            'lat': '$lat',
            'lng': '$lng',
            'address': address,
          }, filePath: photoPath));

  /// Citoyen : « je vois aussi ce problème ».
  Future<String?> confirm(String id) => _act(() => _api.post('/alerts/$id/confirm'));

  /// Authenticité : confirme ou rejette (motif obligatoire pour un rejet).
  Future<String?> verify(
    String id, {
    required bool confirm,
    String? reason,
    AlertCategory? category,
    Urgency? urgency,
    String? duplicateOf,
  }) =>
      _act(() => _api.post('/alerts/$id/verify', body: {
            'decision': confirm ? 'confirm' : 'reject',
            if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
            if (category != null) 'category': category.name,
            if (urgency != null) 'urgency': urgency.name,
            if (duplicateOf != null) 'duplicate_of': duplicateOf,
          }));

  /// Administrateur : mobilise un service sur une alerte vérifiée.
  Future<String?> dispatch(String id, AuthorityService service, {String? note}) =>
      _act(() => _api.post('/alerts/$id/dispatch', body: {
            'service': service.name,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          }));

  /// Administrateur : clôture (résolu) ou rejette une alerte déjà vérifiée.
  Future<String?> close(String id, {required bool resolved, String? note}) =>
      _act(() => _api.post('/alerts/$id/close', body: {
            'outcome': resolved ? 'resolu' : 'rejete',
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          }));

  /// Personnel : ajoute une note. Publique (visible des citoyens) seulement pour l'administrateur.
  Future<String?> addNote(String id, String text, {bool public = false}) =>
      _act(() => _api.post('/alerts/$id/notes', body: {'text': text.trim(), 'public': public}));

  // ---------- détection IA (caméra du téléphone) ----------
  /// Envoie une image au serveur, qui l'analyse (chute, bagarre, attroupement…).
  /// Si un incident est détecté, une alerte est créée et le service d'authenticité est prévenu.
  Future<({String? error, DetectionResult? result})> analyzeFrame({
    required String framePath,
    required double lat,
    required double lng,
    String address = '',
  }) async {
    try {
      final r = await _api.postMultipart('/ingest/phone', fields: {
        'lat': '$lat',
        'lng': '$lng',
        'address': address,
      }, filePath: framePath, fileField: 'frame');
      final res = DetectionResult.fromJson(Map<String, dynamic>.from(r as Map));
      if (res.detected && !res.deduplicated) unawaited(refresh());
      return (error: null, result: res);
    } on ApiException catch (e) {
      return (error: e.message, result: null);
    } catch (_) {
      return (error: 'Réponse inattendue du serveur.', result: null);
    }
  }

  // ---------- comptes ----------
  Future<void> loadUsers() async {
    try {
      final r = await _api.get('/users');
      _users = [for (final j in _list(r)) AppUser.fromJson(j)];
      notifyListeners();
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  Future<String?> setUserSuspended(String id, bool suspended) async {
    try {
      await _api.patch('/users/$id', body: {'status': suspended ? 'suspended' : 'active'});
      await loadUsers();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> deleteUser(String id) async {
    try {
      await _api.delete('/users/$id');
      await loadUsers();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> setUserRole(String id, UserRole role) async {
    try {
      await _api.patch('/users/$id', body: {'role': role.name});
      await loadUsers();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> createStaff({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    try {
      await _api.post('/users', body: {
        'first_name': firstName,
        'last_name': lastName,
        'email': email,
        'password': password,
        'role': role.name,
      });
      await loadUsers();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }
}
