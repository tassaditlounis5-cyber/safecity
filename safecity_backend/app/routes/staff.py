"""Espace du personnel : équipe, caméras, statistiques."""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field

from ..deps import get_settings, get_store, public_user, require_roles
from ..domain import (
    EMAIL_RE, PASSWORD_HELP, PHONE_RE, ROLES, STAFF_ROLES, new_id, normalize_phone, parse_time,
    password_ok, utcnow,
)
from ..security import hash_key, hash_password, new_camera_key
from ..services import list_alerts, reliability

router = APIRouter(tags=["Personnel"])


# ================================================================== ÉQUIPE / COMPTES
class StaffIn(BaseModel):
    first_name: str
    last_name: str
    email: str
    password: str
    role: str
    phone: Optional[str] = None


class UserPatch(BaseModel):
    role: Optional[str] = None  # administrateur seulement
    status: Optional[str] = Field(None, pattern="^(active|suspended)$")


@router.get("/users")
def list_users(request: Request, role: Optional[str] = None,
               user: dict = Depends(require_roles("authenticite", "administrateur"))):
    """Administrateur : tous les comptes. Authenticité : uniquement les comptes citoyens."""
    store = get_store(request)
    stats = reliability(list_alerts(store, 1000))
    out = []
    for u in store.list("users", order_by="created_at", desc=True):
        if user["role"] == "authenticite" and u["role"] != "citoyen":
            continue
        if role and u["role"] != role:
            continue
        item = public_user(u)
        item["stats"] = stats.get(u["id"], {"reports": 0, "verified": 0, "rejected": 0})
        out.append(item)
    return out


@router.post("/users", status_code=201)
def create_staff(body: StaffIn, request: Request, admin: dict = Depends(require_roles("administrateur"))):
    """L'administrateur crée les comptes du personnel (authenticité ou administrateur)."""
    store = get_store(request)
    email = body.email.strip().lower()
    phone = normalize_phone(body.phone) if body.phone else None
    if body.role not in STAFF_ROLES:
        raise HTTPException(422, "Rôle invalide : authenticite ou administrateur.")
    if len(body.first_name.strip()) < 2 or len(body.last_name.strip()) < 2:
        raise HTTPException(422, "Prénom et nom : 2 caractères minimum.")
    if not EMAIL_RE.match(email):
        raise HTTPException(422, "Adresse e-mail invalide.")
    if phone and not PHONE_RE.match(phone):
        raise HTTPException(422, "Numéro de téléphone invalide.")
    if not password_ok(body.password):
        raise HTTPException(422, PASSWORD_HELP)
    with store.lock:
        if store.find("users", "email", email):
            raise HTTPException(409, "Cette adresse e-mail est déjà utilisée.")
        if phone and store.find("users", "phone", phone):
            raise HTTPException(409, "Ce numéro de téléphone est déjà utilisé.")
        user = {
            "id": new_id(), "first_name": body.first_name.strip(), "last_name": body.last_name.strip(),
            "email": email, "phone": phone, "password_hash": hash_password(body.password),
            "role": body.role, "status": "active", "created_at": utcnow(), "last_login": None,
        }
        store.put("users", user["id"], user)
    return public_user(user)


@router.patch("/users/{user_id}")
def patch_user(user_id: str, body: UserPatch, request: Request,
               actor: dict = Depends(require_roles("authenticite", "administrateur"))):
    """Administrateur : rôle et suspension de n'importe quel compte.
    Authenticité : suspension / réactivation d'un compte CITOYEN seulement."""
    store = get_store(request)
    with store.lock:
        target = store.get("users", user_id)
        if target is None:
            raise HTTPException(404, "Compte introuvable.")
        if target["id"] == actor["id"]:
            # Évite aussi de se retrouver sans administrateur actif : l'acteur en est toujours un.
            raise HTTPException(409, "Vous ne pouvez pas modifier votre propre compte.")
        if actor["role"] == "authenticite":
            if body.role is not None:
                raise HTTPException(403, "Seul un administrateur peut changer un rôle.")
            if target["role"] != "citoyen":
                raise HTTPException(403, "Le service d'authenticité ne gère que les comptes citoyens.")
        if body.role is not None:
            if body.role not in ROLES:
                raise HTTPException(422, "Rôle invalide.")
            target["role"] = body.role
        if body.status is not None:
            target["status"] = body.status
        store.put("users", target["id"], target)
    return public_user(target)


@router.delete("/users/{user_id}")
def delete_user(user_id: str, request: Request,
                actor: dict = Depends(require_roles("authenticite", "administrateur"))):
    """Supprime un compte. Authenticité : comptes CITOYENS seulement. Administrateur : tous (sauf le sien).
    Les alertes déjà envoyées restent dans le système."""
    store = get_store(request)
    with store.lock:
        target = store.get("users", user_id)
        if target is None:
            raise HTTPException(404, "Compte introuvable.")
        if target["id"] == actor["id"]:
            raise HTTPException(409, "Vous ne pouvez pas supprimer votre propre compte.")
        if actor["role"] == "authenticite" and target["role"] != "citoyen":
            raise HTTPException(403, "Le service d'authenticité ne gère que les comptes citoyens.")
        store.delete("users", target["id"])
    return {"ok": True}


# ================================================================== CAMÉRAS
class CameraIn(BaseModel):
    name: str = Field(min_length=2, max_length=80)
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    address: str = ""


class CameraPatch(BaseModel):
    name: Optional[str] = Field(None, min_length=2, max_length=80)
    address: Optional[str] = None
    lat: Optional[float] = Field(None, ge=-90, le=90)
    lng: Optional[float] = Field(None, ge=-180, le=180)
    enabled: Optional[bool] = None


def camera_view(cam: dict, settings) -> dict:
    online = False
    if cam.get("enabled", True) and cam.get("last_seen"):
        age = (datetime.now(timezone.utc) - parse_time(cam["last_seen"])).total_seconds()
        online = age <= settings.camera_online_seconds
    return {k: cam.get(k) for k in ("id", "name", "lat", "lng", "address", "enabled", "last_seen", "created_at")} | {
        "online": online
    }


@router.get("/cameras")
def list_cameras(request: Request, user: dict = Depends(require_roles("authenticite", "administrateur"))):
    settings = get_settings(request)
    cams = sorted(get_store(request).list("cameras"), key=lambda c: c["id"])
    return [camera_view(c, settings) for c in cams]


@router.post("/cameras", status_code=201)
def create_camera(body: CameraIn, request: Request, admin: dict = Depends(require_roles("administrateur"))):
    """Enregistre une caméra. La clé secrète n'est affichée qu'UNE fois (on ne stocke que son empreinte)."""
    store, settings = get_store(request), get_settings(request)
    with store.lock:
        numbers = [int(c["id"].split("-")[1]) for c in store.list("cameras") if c["id"].startswith("CAM-")]
        cam_id = f"CAM-{(max(numbers) + 1 if numbers else 1):02d}"
        key = new_camera_key()
        cam = {
            "id": cam_id, "name": body.name.strip(), "lat": body.lat, "lng": body.lng,
            "address": body.address.strip(), "enabled": True, "key_hash": hash_key(key),
            "last_seen": None, "created_at": utcnow(),
        }
        store.put("cameras", cam_id, cam)
    return camera_view(cam, settings) | {"api_key": key}


@router.patch("/cameras/{camera_id}")
def patch_camera(camera_id: str, body: CameraPatch, request: Request,
                 admin: dict = Depends(require_roles("administrateur"))):
    store, settings = get_store(request), get_settings(request)
    with store.lock:
        cam = store.get("cameras", camera_id)
        if cam is None:
            raise HTTPException(404, "Caméra introuvable.")
        for field, value in body.model_dump(exclude_none=True).items():
            cam[field] = value.strip() if isinstance(value, str) else value
        store.put("cameras", camera_id, cam)
    return camera_view(cam, settings)


@router.post("/cameras/{camera_id}/rotate-key")
def rotate_key(camera_id: str, request: Request, admin: dict = Depends(require_roles("administrateur"))):
    """Nouvelle clé (ex. si l'ancienne a fuité). L'ancienne cesse immédiatement de fonctionner."""
    store = get_store(request)
    with store.lock:
        cam = store.get("cameras", camera_id)
        if cam is None:
            raise HTTPException(404, "Caméra introuvable.")
        key = new_camera_key()
        cam["key_hash"] = hash_key(key)
        store.put("cameras", camera_id, cam)
    return {"id": camera_id, "api_key": key}


# ================================================================== STATISTIQUES
@router.get("/stats")
def stats(request: Request, user: dict = Depends(require_roles("authenticite", "administrateur"))):
    store, settings = get_store(request), get_settings(request)
    alerts = list_alerts(store, 1000)
    by_status = {s: 0 for s in ("nouveau", "valide", "enCours", "resolu", "rejete")}
    by_source = {"citoyen": 0, "camera": 0}
    for a in alerts:
        by_status[a["status"]] += 1
        by_source[a["source"]] += 1
    cam = [a for a in alerts if a["source"] == "camera"]
    confirmed = sum(1 for a in cam if a["status"] in ("valide", "enCours", "resolu"))
    rejected = sum(1 for a in cam if a["status"] == "rejete")
    decided = confirmed + rejected
    cameras = [camera_view(c, settings) for c in store.list("cameras")]
    users = store.list("users")
    return {
        "alerts": {"total": len(alerts), "by_status": by_status, "by_source": by_source},
        "pending_verification": by_status["nouveau"],
        "to_process": by_status["valide"],
        "in_progress": by_status["enCours"],
        "camera_ai": {
            "detections": len(cam), "confirmed": confirmed, "false_positives": rejected,
            # Précision réelle de l'IA mesurée sur les décisions humaines du service d'authenticité.
            "false_positive_rate": round(rejected / decided, 3) if decided else None,
        },
        "cameras": {"total": len(cameras), "online": sum(1 for c in cameras if c["online"])},
        "users": {
            "citizens": sum(1 for u in users if u["role"] == "citoyen"),
            "staff": sum(1 for u in users if u["role"] != "citoyen"),
            "suspended": sum(1 for u in users if u["status"] == "suspended"),
        },
    }
