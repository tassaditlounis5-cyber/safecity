"""Règles métier de SafeCity : rôles, statuts, qui peut faire quoi.

Séparation des tâches (le cœur du système de rôles) :

  citoyen        signale, confirme, suit ses signalements, consulte la carte
  authenticite   VÉRIFIE : une alerte (citoyenne ou détectée par une caméra) est-elle réelle ?
                 -> confirmer / rejeter (faux positif, doublon...), corriger catégorie et urgence,
                    suspendre ou réactiver un compte citoyen abusif
  administrateur TRAITE et GÈRE : mobiliser un service, suivre, clôturer ; gérer les caméras
                 et l'équipe (comptes du personnel), consulter les statistiques

Cycle de vie d'une alerte :
  nouveau (à vérifier) --authenticité--> valide --administrateur--> enCours --administrateur--> resolu
        \\--authenticité--> rejete       (l'administrateur peut aussi rejeter une alerte déjà validée)
"""
from __future__ import annotations

import math
import re
import uuid
from datetime import datetime, timezone

ROLES = ("citoyen", "authenticite", "administrateur")
STAFF_ROLES = ("authenticite", "administrateur")
CATEGORIES = ("eclairage", "dechets", "eau", "gaz", "securite", "route", "autre")
URGENCIES = ("faible", "moyenne", "urgente")
STATUSES = ("nouveau", "valide", "enCours", "resolu", "rejete")
SERVICES = ("apc", "protectionCivile", "police", "sonelgaz", "ade", "voirie")

STATUS_LABEL = {
    "nouveau": "À vérifier",
    "valide": "Vérifié",
    "enCours": "En cours",
    "resolu": "Résolu",
    "rejete": "Rejeté",
}
OPEN_STATUSES = ("nouveau", "valide", "enCours")
PUBLIC_STATUSES = ("valide", "enCours", "resolu")  # visibles de tous les citoyens

SERVICE_LABEL = {
    "apc": "APC (Commune)",
    "protectionCivile": "Protection civile",
    "police": "Police",
    "sonelgaz": "Sonelgaz",
    "ade": "ADE (Eau)",
    "voirie": "Voirie / travaux publics",
}
DEFAULT_SERVICE = {
    "eclairage": "apc",
    "dechets": "apc",
    "eau": "ade",
    "gaz": "sonelgaz",
    "securite": "police",
    "route": "voirie",
    "autre": "apc",
}
CATEGORY_TITLE = {
    "eclairage": "Éclairage public en panne",
    "dechets": "Déchets sur la voie publique",
    "eau": "Fuite d'eau",
    "gaz": "Odeur / fuite de gaz",
    "securite": "Problème de sécurité",
    "route": "Route dégradée",
    "autre": "Autre problème",
}

# Types de détection envoyés par les caméras : (titre, catégorie, urgence, service conseillé).
# Définis ici (côté serveur) : une caméra n'envoie que le « type » et sa confiance.
KIND_INFO = {
    "fall": ("Chute possible", "securite", "urgente", "protectionCivile"),
    "person_down": ("Personne allongée à vérifier", "securite", "moyenne", "protectionCivile"),
    "crowd": ("Attroupement inhabituel", "securite", "moyenne", "police"),
    "abandoned_object": ("Objet abandonné", "securite", "moyenne", "police"),
    "fire": ("Feu détecté", "securite", "urgente", "protectionCivile"),
    "smoke": ("Fumée détectée", "securite", "urgente", "protectionCivile"),
    # Détections de l'IA sur la caméra du téléphone (POST /ingest/phone).
    "fight": ("Bagarre possible", "securite", "urgente", "police"),
    "assault": ("Agression possible", "securite", "urgente", "police"),
    "suspicious_crowd": ("Mouvement de foule suspect", "securite", "urgente", "police"),
}

# (statut actuel, nouveau statut) -> rôles autorisés
TRANSITIONS = {
    ("nouveau", "valide"): {"authenticite"},
    ("nouveau", "rejete"): {"authenticite"},
    ("valide", "enCours"): {"administrateur"},
    ("valide", "resolu"): {"administrateur"},
    ("valide", "rejete"): {"administrateur"},
    ("enCours", "resolu"): {"administrateur"},
    ("enCours", "rejete"): {"administrateur"},
}

PASSWORD_HELP = "Le mot de passe doit contenir au moins 8 caractères, une majuscule et un chiffre."
PHONE_RE = re.compile(r"^0[5-7][0-9]{8}$")  # numéros mobiles algériens
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def utcnow() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def parse_time(value: str) -> datetime:
    return datetime.fromisoformat(value)


def new_id() -> str:
    return uuid.uuid4().hex[:12]


def haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def full_name(user: dict) -> str:
    return f"{user.get('first_name', '')} {user.get('last_name', '')}".strip() or user.get("email", "Utilisateur")


def abbreviate(name: str) -> str:
    parts = name.split()
    return f"{parts[0]} {parts[-1][0]}." if len(parts) >= 2 else name


def password_ok(password: str) -> bool:
    return len(password) >= 8 and any(c.isupper() for c in password) and any(c.isdigit() for c in password)


def normalize_phone(phone: str) -> str:
    return re.sub(r"[\s.\-]", "", phone or "")
