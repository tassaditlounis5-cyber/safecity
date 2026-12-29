"""Fonctions qui lisent/écrivent les données et appliquent les règles de domain.py."""
from __future__ import annotations

from typing import Dict, List, Optional

from fastapi import HTTPException

from .domain import (
    OPEN_STATUSES,
    PUBLIC_STATUSES,
    STATUS_LABEL,
    TRANSITIONS,
    abbreviate,
    full_name,
    haversine_m,
    new_id,
    utcnow,
)

ALERT_COLLECTIONS = ("alerts", "camera_alerts")

BASE_FIELDS = (
    "id", "source", "title", "description", "category", "urgency", "status",
    "lat", "lng", "address", "created_at", "updated_at", "confirmations", "assigned_to",
)
STAFF_FIELDS = (
    "author_id", "camera_id", "kind", "confidence", "detections", "last_detected_at",
    "suggested_service", "verification", "flagged", "duplicate_of",
)


# ---------------------------------------------------------------- alertes (stockage)
def collection_for(source: str) -> str:
    return "camera_alerts" if source == "camera" else "alerts"


def get_alert(store, alert_id: str) -> Optional[dict]:
    for col in ALERT_COLLECTIONS:
        alert = store.get(col, alert_id)
        if alert:
            return alert
    return None


def save_alert(store, alert: dict) -> None:
    alert["updated_at"] = utcnow()
    store.put(collection_for(alert["source"]), alert["id"], alert)


def list_alerts(store, limit: int = 500) -> List[dict]:
    items: List[dict] = []
    for col in ALERT_COLLECTIONS:
        items += store.list(col, order_by="created_at", desc=True, limit=limit)
    items.sort(key=lambda a: a["created_at"], reverse=True)
    return items[:limit]


# ---------------------------------------------------------------- visibilité
def can_view(alert: dict, user: dict, settings) -> bool:
    """Staff : tout. Citoyen : ses alertes, et celles des autres une fois vérifiées."""
    if user["role"] != "citoyen" or alert.get("author_id") == user["id"]:
        return True
    if alert["status"] in PUBLIC_STATUSES:
        return True
    if alert["status"] == "nouveau":
        return bool(settings.public_unverified)
    return False  # rejetée


def can_view_image(alert: dict, user: dict, settings) -> bool:
    if not alert.get("image") or not can_view(alert, user, settings):
        return False
    # Les images des caméras de surveillance sont réservées au personnel (vie privée).
    return alert["source"] != "camera" or user["role"] != "citoyen"


def view_alert(alert: dict, user: dict, settings) -> dict:
    """Version de l'alerte renvoyée à l'application, filtrée selon le rôle."""
    staff = user["role"] != "citoyen"
    mine = alert.get("author_id") == user["id"]
    out = {k: alert.get(k) for k in BASE_FIELDS}
    out["mine"] = mine
    out["i_confirmed"] = user["id"] in alert.get("confirmed_by", [])
    if alert["source"] == "camera" or staff or mine:
        out["author_name"] = alert["author_name"]
    else:
        out["author_name"] = abbreviate(alert["author_name"])
    out["image_url"] = f"/alerts/{alert['id']}/image" if can_view_image(alert, user, settings) else None
    if staff:
        for k in STAFF_FIELDS:
            out[k] = alert.get(k)
        out["notes"] = alert.get("notes", [])
        out["history"] = alert.get("history", [])
    else:
        # Un citoyen ne voit que les notes publiques (communication de l'administrateur).
        out["notes"] = [n for n in alert.get("notes", []) if n.get("public")]
        out["history"] = [
            {"status": h["status"], "date": h["date"], "note": h.get("note")} for h in alert.get("history", [])
        ]
    return out


# ---------------------------------------------------------------- notifications
def notify(store, user_id: str, kind: str, title: str, body: str, alert_id: Optional[str] = None) -> None:
    n = {
        "id": new_id(), "user_id": user_id, "kind": kind, "title": title, "body": body,
        "alert_id": alert_id, "created_at": utcnow(), "read": False,
    }
    store.put("notifications", n["id"], n)


def notify_roles(store, roles, kind: str, title: str, body: str, alert_id: Optional[str] = None) -> None:
    for u in store.list("users"):
        if u["role"] in roles and u["status"] == "active":
            notify(store, u["id"], kind, title, body, alert_id)


# ---------------------------------------------------------------- doublons
def find_similar(store, category: str, lat: float, lng: float, radius_m: float = 100.0,
                 exclude_id: Optional[str] = None) -> Optional[dict]:
    """Signalement citoyen encore ouvert, de même catégorie, à moins de `radius_m` mètres."""
    for a in store.list("alerts", order_by="created_at", desc=True, limit=500):
        if a["id"] == exclude_id or a["category"] != category or a["status"] not in OPEN_STATUSES:
            continue
        if haversine_m(lat, lng, a["lat"], a["lng"]) <= radius_m:
            return a
    return None


# ---------------------------------------------------------------- changements de statut
def _status_notifications(store, alert: dict, new_status: str, reason: Optional[str]) -> None:
    title = alert["title"]
    if alert["source"] == "citoyen" and alert.get("author_id"):
        text = {
            "valide": ("validated", "Alerte vérifiée", f"Votre signalement « {title} » a été vérifié."),
            "enCours": ("in_progress", "Intervention en cours", f"Une équipe a été assignée à « {title} »."),
            "resolu": ("resolved", "Alerte résolue ✓", f"« {title} » a été traitée par les services de la commune."),
            "rejete": ("rejected", "Alerte rejetée",
                       f"« {title} » a été rejetée" + (f" : {reason}" if reason else ".")),
        }.get(new_status)
        if text:
            notify(store, alert["author_id"], text[0], text[1], text[2], alert["id"])
    if new_status == "valide":
        notify_roles(store, {"administrateur"}, "to_process", "Alerte vérifiée à traiter",
                     f"« {title} » (urgence {alert['urgency']}) attend une intervention.", alert["id"])


def change_status(store, alert: dict, new_status: str, actor: dict, note: Optional[str] = None,
                  reason: Optional[str] = None) -> dict:
    """Applique une transition si elle existe ET si le rôle de l'acteur l'autorise."""
    old = alert["status"]
    allowed = TRANSITIONS.get((old, new_status))
    if allowed is None:
        raise HTTPException(409, f"Transition impossible : {STATUS_LABEL[old]} → {STATUS_LABEL[new_status]}")
    if actor["role"] not in allowed:
        raise HTTPException(403, "Votre rôle ne permet pas cette action sur cette alerte.")
    alert["status"] = new_status
    alert.setdefault("history", []).append(
        {"status": new_status, "date": utcnow(), "note": note, "by": full_name(actor), "role": actor["role"]}
    )
    save_alert(store, alert)
    _status_notifications(store, alert, new_status, reason)
    return alert


def add_note(alert: dict, actor: dict, text: str, service: Optional[str] = None, public: bool = False) -> None:
    alert.setdefault("notes", []).append({
        "author": full_name(actor), "role": actor["role"], "text": text.strip(),
        "date": utcnow(), "service": service, "public": public,
    })


# ---------------------------------------------------------------- statistiques
def reliability(alerts: List[dict]) -> Dict[str, Dict[str, int]]:
    """Par auteur citoyen : nombre de signalements, vérifiés, rejetés."""
    stats: Dict[str, Dict[str, int]] = {}
    for a in alerts:
        if a["source"] != "citoyen":
            continue
        s = stats.setdefault(a["author_id"], {"reports": 0, "verified": 0, "rejected": 0})
        s["reports"] += 1
        if a["status"] == "rejete":
            s["rejected"] += 1
        elif a["status"] != "nouveau":
            s["verified"] += 1
    return stats
