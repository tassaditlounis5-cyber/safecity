import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Cycle de vie d'une alerte : Nouveau → Validé → En cours → Résolu / Rejeté
enum AlertStatus { nouveau, valide, enCours, resolu, rejete }

extension AlertStatusX on AlertStatus {
  String get label => switch (this) {
        AlertStatus.nouveau => 'Nouveau',
        AlertStatus.valide => 'Validé',
        AlertStatus.enCours => 'En cours',
        AlertStatus.resolu => 'Résolu',
        AlertStatus.rejete => 'Rejeté',
      };

  Color get color => switch (this) {
        AlertStatus.nouveau => AppColors.blue,
        AlertStatus.valide => AppColors.purple,
        AlertStatus.enCours => AppColors.amber,
        AlertStatus.resolu => AppColors.teal,
        AlertStatus.rejete => AppColors.grey,
      };
}

enum AlertCategory { eclairage, dechets, eau, gaz, securite, route, autre }

extension AlertCategoryX on AlertCategory {
  String get label => switch (this) {
        AlertCategory.eclairage => 'Éclairage',
        AlertCategory.dechets => 'Déchets',
        AlertCategory.eau => 'Eau',
        AlertCategory.gaz => 'Gaz',
        AlertCategory.securite => 'Sécurité',
        AlertCategory.route => 'Route',
        AlertCategory.autre => 'Autre',
      };

  String get defaultTitle => switch (this) {
        AlertCategory.eclairage => 'Éclairage public en panne',
        AlertCategory.dechets => 'Déchets sur la voie publique',
        AlertCategory.eau => "Fuite d'eau",
        AlertCategory.gaz => 'Odeur / fuite de gaz',
        AlertCategory.securite => 'Problème de sécurité',
        AlertCategory.route => 'Route dégradée',
        AlertCategory.autre => 'Autre problème',
      };

  IconData get icon => switch (this) {
        AlertCategory.eclairage => Icons.bolt_rounded,
        AlertCategory.dechets => Icons.delete_outline_rounded,
        AlertCategory.eau => Icons.water_drop_outlined,
        AlertCategory.gaz => Icons.local_fire_department_outlined,
        AlertCategory.securite => Icons.warning_amber_rounded,
        AlertCategory.route => Icons.add_road_rounded,
        AlertCategory.autre => Icons.add_rounded,
      };

  Color get color => switch (this) {
        AlertCategory.eclairage => AppColors.amber,
        AlertCategory.dechets => AppColors.teal,
        AlertCategory.eau => AppColors.blue,
        AlertCategory.gaz => AppColors.purple,
        AlertCategory.securite => AppColors.coral,
        AlertCategory.route => AppColors.grey,
        AlertCategory.autre => AppColors.navy,
      };
}

enum Urgency { faible, moyenne, urgente }

extension UrgencyX on Urgency {
  String get label => switch (this) {
        Urgency.faible => 'Faible',
        Urgency.moyenne => 'Moyenne',
        Urgency.urgente => 'Urgente',
      };

  Color get color => switch (this) {
        Urgency.faible => AppColors.teal,
        Urgency.moyenne => AppColors.amber,
        Urgency.urgente => AppColors.coral,
      };
}

/// Origine d'une alerte : signalement citoyen ou détection automatique (IA sur la caméra d'un téléphone).
enum AlertSource { citoyen, camera }

/// Services / autorités pouvant intervenir sur une alerte.
enum AuthorityService { apc, protectionCivile, police, sonelgaz, ade, voirie }

extension AuthorityServiceX on AuthorityService {
  String get label => switch (this) {
        AuthorityService.apc => 'APC (Commune)',
        AuthorityService.protectionCivile => 'Protection civile',
        AuthorityService.police => 'Police',
        AuthorityService.sonelgaz => 'Sonelgaz',
        AuthorityService.ade => 'ADE (Eau)',
        AuthorityService.voirie => 'Voirie / travaux publics',
      };

  IconData get icon => switch (this) {
        AuthorityService.apc => Icons.account_balance_outlined,
        AuthorityService.protectionCivile => Icons.local_hospital_outlined,
        AuthorityService.police => Icons.local_police_outlined,
        AuthorityService.sonelgaz => Icons.local_fire_department_outlined,
        AuthorityService.ade => Icons.water_drop_outlined,
        AuthorityService.voirie => Icons.engineering_outlined,
      };
}

extension AlertCategoryService on AlertCategory {
  /// Service recommandé par défaut pour cette catégorie.
  AuthorityService get defaultService => switch (this) {
        AlertCategory.eclairage => AuthorityService.apc,
        AlertCategory.dechets => AuthorityService.apc,
        AlertCategory.eau => AuthorityService.ade,
        AlertCategory.gaz => AuthorityService.sonelgaz,
        AlertCategory.securite => AuthorityService.police,
        AlertCategory.route => AuthorityService.voirie,
        AlertCategory.autre => AuthorityService.apc,
      };
}

// ---------------------------------------------------------------- lecture du JSON de l'API
T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

T? _enumOrNull<T extends Enum>(List<T> values, Object? name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

DateTime _date(Object? v) =>
    v is String ? (DateTime.tryParse(v)?.toLocal() ?? DateTime.now()) : DateTime.now();

double _num(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;

/// Note laissée sur une alerte. `isPublic` : visible des citoyens (communication de l'administrateur).
class AuthorityNote {
  const AuthorityNote({
    required this.author,
    required this.text,
    required this.date,
    this.service,
    this.role,
    this.isPublic = false,
  });
  final String author;
  final String text;
  final DateTime date;
  final AuthorityService? service;
  final String? role;
  final bool isPublic;

  factory AuthorityNote.fromJson(Map<String, dynamic> j) => AuthorityNote(
        author: (j['author'] ?? 'Équipe SafeCity') as String,
        text: (j['text'] ?? '') as String,
        date: _date(j['date']),
        service: _enumOrNull(AuthorityService.values, j['service']),
        role: j['role'] as String?,
        isPublic: j['public'] == true,
      );
}

class StatusEvent {
  const StatusEvent(this.status, this.date, {this.note});
  final AlertStatus status;
  final DateTime date;
  final String? note;

  factory StatusEvent.fromJson(Map<String, dynamic> j) => StatusEvent(
        _enumByName(AlertStatus.values, j['status'], AlertStatus.nouveau),
        _date(j['date']),
        note: j['note'] as String?,
      );
}

/// Décision du service d'authenticité sur une alerte.
class Verification {
  const Verification({required this.confirmed, this.reason, this.by, this.at});
  final bool confirmed;
  final String? reason;
  final String? by;
  final DateTime? at;

  static Verification? fromJson(Object? j) {
    if (j is! Map) return null;
    return Verification(
      confirmed: j['decision'] == 'confirm',
      reason: j['reason'] as String?,
      by: j['by'] as String?,
      at: j['at'] == null ? null : _date(j['at']),
    );
  }
}

class CityAlert {
  const CityAlert({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.urgency,
    required this.status,
    required this.lat,
    required this.lng,
    required this.address,
    required this.createdAt,
    required this.authorName,
    this.mine = false,
    this.iConfirmed = false,
    this.confirmations = 0,
    this.imageUrl,
    this.flagged = false,
    this.duplicateOf,
    this.history = const [],
    this.source = AlertSource.citoyen,
    this.kind,
    this.confidence,
    this.detections = 1,
    this.suggestedService,
    this.assignedTo,
    this.notes = const [],
    this.verification,
  });

  final String id;
  final String title;
  final String description;
  final AlertCategory category;
  final Urgency urgency;
  final AlertStatus status;
  final double lat;
  final double lng;
  final String address;
  final DateTime createdAt;
  final String authorName;

  /// Signalement de l'utilisateur connecté / déjà confirmé par lui.
  final bool mine;
  final bool iConfirmed;
  final int confirmations;

  /// Chemin de la photo sur le serveur (à charger avec le jeton de connexion).
  final String? imageUrl;

  /// Doublon possible d'une autre alerte (calculé par le serveur ; personnel seulement).
  final bool flagged;
  final String? duplicateOf;
  final List<StatusEvent> history;

  final AlertSource source;
  /// Type d'incident détecté par l'IA (ex. fall, fight, crowd) ; null pour un signalement citoyen.
  final String? kind;
  final double? confidence;
  final int detections;
  final AuthorityService? suggestedService;
  final AuthorityService? assignedTo;
  final List<AuthorityNote> notes;
  final Verification? verification;

  bool get isCamera => source == AlertSource.camera;
  bool get isOpen =>
      status == AlertStatus.nouveau ||
      status == AlertStatus.valide ||
      status == AlertStatus.enCours;
  AuthorityService get recommended => suggestedService ?? category.defaultService;

  factory CityAlert.fromJson(Map<String, dynamic> j) => CityAlert(
        id: j['id'] as String,
        title: (j['title'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        category: _enumByName(AlertCategory.values, j['category'], AlertCategory.autre),
        urgency: _enumByName(Urgency.values, j['urgency'], Urgency.moyenne),
        status: _enumByName(AlertStatus.values, j['status'], AlertStatus.nouveau),
        lat: _num(j['lat']),
        lng: _num(j['lng']),
        address: (j['address'] ?? '') as String,
        createdAt: _date(j['created_at']),
        authorName: (j['author_name'] ?? '') as String,
        mine: j['mine'] == true,
        iConfirmed: j['i_confirmed'] == true,
        confirmations: (j['confirmations'] ?? 0) as int,
        imageUrl: j['image_url'] as String?,
        flagged: j['flagged'] == true,
        duplicateOf: j['duplicate_of'] as String?,
        history: [
          for (final h in (j['history'] as List? ?? const []))
            StatusEvent.fromJson(Map<String, dynamic>.from(h as Map)),
        ],
        source: j['source'] == 'camera' ? AlertSource.camera : AlertSource.citoyen,
        kind: j['kind'] as String?,
        confidence: j['confidence'] == null ? null : _num(j['confidence']),
        detections: (j['detections'] ?? 1) as int,
        suggestedService: _enumOrNull(AuthorityService.values, j['suggested_service']),
        assignedTo: _enumOrNull(AuthorityService.values, j['assigned_to']),
        notes: [
          for (final n in (j['notes'] as List? ?? const []))
            AuthorityNote.fromJson(Map<String, dynamic>.from(n as Map)),
        ],
        verification: Verification.fromJson(j['verification']),
      );
}

/// Résultat de l'analyse d'une image par l'IA du serveur (écran « Détection IA »).
class DetectionResult {
  const DetectionResult({
    required this.detected,
    this.persons = 0,
    this.kind,
    this.label,
    this.confidence = 0,
    this.alertId,
    this.deduplicated = false,
  });

  /// true : un incident a été détecté et signalé au service d'authenticité.
  final bool detected;
  final int persons;
  final String? kind;
  final String? label;
  final double confidence;
  final String? alertId;

  /// true : même incident déjà signalé (regroupé avec l'alerte existante).
  final bool deduplicated;

  factory DetectionResult.fromJson(Map<String, dynamic> j) => DetectionResult(
        detected: j['detected'] == true,
        persons: (j['persons'] ?? 0) as int,
        kind: j['kind'] as String?,
        label: j['label'] as String?,
        confidence: j['confidence'] == null ? 0 : _num(j['confidence']),
        alertId: j['id'] as String?,
        deduplicated: j['deduplicated'] == true,
      );
}

/// Notification reçue du serveur. Couleur et icône dépendent du type (`kind`).
class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.date,
    required this.color,
    required this.icon,
    this.alertId,
    this.read = false,
  });
  final String id;
  final String title;
  final String body;
  final DateTime date;
  final Color color;
  final IconData icon;
  final String? alertId;
  bool read;

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final (color, icon) = switch (j['kind']) {
      'validated' => (AppColors.purple, Icons.shield_outlined),
      'in_progress' => (AppColors.amber, Icons.schedule_rounded),
      'resolved' => (AppColors.teal, Icons.check_rounded),
      'rejected' => (AppColors.grey, Icons.close_rounded),
      'detection' => (AppColors.coral, Icons.videocam_outlined),
      'to_verify' => (AppColors.blue, Icons.fact_check_outlined),
      'to_process' => (AppColors.amber, Icons.assignment_outlined),
      _ => (AppColors.navy, Icons.notifications_none_rounded),
    };
    return AppNotification(
      id: (j['id'] ?? '') as String,
      title: (j['title'] ?? '') as String,
      body: (j['body'] ?? '') as String,
      date: _date(j['created_at']),
      color: color,
      icon: icon,
      alertId: j['alert_id'] as String?,
      read: j['read'] == true,
    );
  }
}
