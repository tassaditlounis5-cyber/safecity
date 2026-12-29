"""Alertes : signalement, consultation, vérification, traitement."""
from __future__ import annotations

from typing import Literal, Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field

from ..deps import current_user, get_settings, get_store, require_roles
from ..domain import (
    CATEGORIES, CATEGORY_TITLE, DEFAULT_SERVICE, OPEN_STATUSES, SERVICE_LABEL,
    SERVICES, STATUS_LABEL, URGENCIES, full_name, new_id, utcnow,
)
from ..services import (
    add_note, can_view, can_view_image, change_status, find_similar, get_alert, list_alerts,
    notify_roles, save_alert, view_alert,
)

router = APIRouter(prefix="/alerts", tags=["Alertes"])

IMAGE_TYPES = {"jpg": "image/jpeg", "png": "image/png", "webp": "image/webp"}


def sniff_image(data: bytes) -> Optional[str]:
    """Reconnaît une vraie image par son contenu (pas par le nom de fichier envoyé)."""
    if data.startswith(b"\xff\xd8\xff"):
        return "jpg"
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "png"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def load_visible(request: Request, alert_id: str, user: dict) -> dict:
    alert = get_alert(get_store(request), alert_id)
    if alert is None or not can_view(alert, user, get_settings(request)):
        raise HTTPException(404, "Alerte introuvable.")  # 404 aussi si non visible : on ne révèle rien
    return alert


# ------------------------------------------------------------------ consultation
@router.get("")
def list_all(request: Request, status: Optional[str] = None, source: Optional[str] = None,
             mine: bool = False, limit: int = 300, user: dict = Depends(current_user)):
    settings = get_settings(request)
    items = [a for a in list_alerts(get_store(request), min(max(limit, 1), 1000)) if can_view(a, user, settings)]
    if status:
        items = [a for a in items if a["status"] == status]
    if source:
        items = [a for a in items if a["source"] == source]
    if mine:
        items = [a for a in items if a.get("author_id") == user["id"]]
    return [view_alert(a, user, settings) for a in items]


@router.get("/similar")
def similar(request: Request, category: str, lat: float, lng: float, user: dict = Depends(current_user)):
    """Avant d'envoyer : existe-t-il déjà une alerte identique à moins de 100 m ?"""
    found = find_similar(get_store(request), category, lat, lng)
    settings = get_settings(request)
    if found and can_view(found, user, settings):
        return {"alert": view_alert(found, user, settings)}
    return {"alert": None}


@router.get("/{alert_id}")
def get_one(alert_id: str, request: Request, user: dict = Depends(current_user)):
    return view_alert(load_visible(request, alert_id, user), user, get_settings(request))


@router.get("/{alert_id}/image")
def get_image(alert_id: str, request: Request, user: dict = Depends(current_user)):
    settings = get_settings(request)
    alert = load_visible(request, alert_id, user)
    if not can_view_image(alert, user, settings):
        raise HTTPException(404, "Image introuvable.")
    path = settings.data_dir / "uploads" / alert["image"]
    if not path.is_file():
        raise HTTPException(404, "Image introuvable.")
    return FileResponse(path, media_type=IMAGE_TYPES.get(path.suffix.lstrip("."), "application/octet-stream"))


# ------------------------------------------------------------------ citoyen
@router.post("", status_code=201)
async def create(
    request: Request,
    category: str = Form(...),
    lat: float = Form(...),
    lng: float = Form(...),
    urgency: str = Form("moyenne"),
    description: str = Form(""),
    address: str = Form(""),
    photo: Optional[UploadFile] = File(None),
    user: dict = Depends(require_roles("citoyen")),
):
    store, settings = get_store(request), get_settings(request)
    if category not in CATEGORIES:
        raise HTTPException(422, "Catégorie invalide.")
    if urgency not in URGENCIES:
        raise HTTPException(422, "Urgence invalide.")
    if not (-90 <= lat <= 90 and -180 <= lng <= 180):
        raise HTTPException(422, "Position invalide.")
    if len(description) > 500:
        raise HTTPException(422, "Description trop longue (500 caractères maximum).")

    alert_id, image_name = new_id(), None
    if photo is not None:
        data = await photo.read()
        if data:
            if len(data) > settings.max_upload_mb * 1024 * 1024:
                raise HTTPException(413, f"Photo trop lourde ({settings.max_upload_mb} Mo maximum).")
            ext = sniff_image(data)
            if ext is None:
                raise HTTPException(422, "Le fichier envoyé n'est pas une image (JPEG, PNG ou WebP).")
            image_name = f"{alert_id}.{ext}"
            (settings.data_dir / "uploads" / image_name).write_bytes(data)

    now = utcnow()
    with store.lock:
        similar_alert = find_similar(store, category, lat, lng)
        alert = {
            "id": alert_id, "source": "citoyen", "title": CATEGORY_TITLE[category],
            "description": description.strip() or "Aucune description.",
            "category": category, "urgency": urgency, "status": "nouveau",
            "lat": lat, "lng": lng, "address": address.strip() or f"{lat:.4f}, {lng:.4f}",
            "created_at": now, "updated_at": now,
            "author_id": user["id"], "author_name": full_name(user),
            "confirmations": 0, "confirmed_by": [], "image": image_name,
            "suggested_service": DEFAULT_SERVICE[category], "assigned_to": None,
            "flagged": similar_alert is not None, "duplicate_of": similar_alert["id"] if similar_alert else None,
            "verification": None, "notes": [],
            "history": [{"status": "nouveau", "date": now, "note": "Signalement citoyen",
                         "by": full_name(user), "role": "citoyen"}],
        }
        save_alert(store, alert)
    if urgency == "urgente":
        notify_roles(store, {"authenticite"}, "to_verify", "Signalement urgent à vérifier",
                     f"« {alert['title']} » signalé par un citoyen.", alert_id)
    return view_alert(alert, user, settings)


@router.post("/{alert_id}/confirm")
def confirm(alert_id: str, request: Request, user: dict = Depends(require_roles("citoyen"))):
    """« Je vois aussi ce problème » : renforce une alerte existante au lieu d'en créer une 2e."""
    store, settings = get_store(request), get_settings(request)
    with store.lock:
        alert = load_visible(request, alert_id, user)
        if alert.get("author_id") == user["id"]:
            raise HTTPException(409, "Vous ne pouvez pas confirmer votre propre signalement.")
        if alert["status"] not in OPEN_STATUSES:
            raise HTTPException(409, "Cette alerte est clôturée.")
        if user["id"] not in alert.setdefault("confirmed_by", []):
            alert["confirmed_by"].append(user["id"])
            alert["confirmations"] = len(alert["confirmed_by"])
            save_alert(store, alert)
    return view_alert(alert, user, settings)


# ------------------------------------------------------------------ authenticité : VÉRIFIER
class VerifyIn(BaseModel):
    decision: Literal["confirm", "reject"]
    reason: Optional[str] = Field(None, max_length=300)
    category: Optional[str] = None  # correction éventuelle
    urgency: Optional[str] = None
    duplicate_of: Optional[str] = None  # rejet comme doublon : fusionne dans l'alerte d'origine


@router.post("/{alert_id}/verify")
def verify(alert_id: str, body: VerifyIn, request: Request, user: dict = Depends(require_roles("authenticite"))):
    """Le service d'authenticité décide si l'alerte est réelle (voir domain.py)."""
    store, settings = get_store(request), get_settings(request)
    reason = (body.reason or "").strip()
    if body.decision == "reject" and len(reason) < 3 and not body.duplicate_of:
        raise HTTPException(422, "Un motif est obligatoire pour rejeter une alerte.")
    if body.category is not None and body.category not in CATEGORIES:
        raise HTTPException(422, "Catégorie invalide.")
    if body.urgency is not None and body.urgency not in URGENCIES:
        raise HTTPException(422, "Urgence invalide.")
    with store.lock:
        alert = load_visible(request, alert_id, user)
        if alert["status"] != "nouveau":
            raise HTTPException(409, f"Cette alerte est déjà « {STATUS_LABEL[alert['status']]} ».")
        if body.decision == "confirm":
            if body.category and alert["source"] == "citoyen":
                alert["category"] = body.category
                alert["title"] = CATEGORY_TITLE[body.category]
                alert["suggested_service"] = DEFAULT_SERVICE[body.category]
            if body.urgency:
                alert["urgency"] = body.urgency
            alert["flagged"] = False
        if body.decision == "reject" and body.duplicate_of:
            original = get_alert(store, body.duplicate_of)
            if original is None or original["id"] == alert["id"]:
                raise HTTPException(422, "Alerte d'origine introuvable.")
            original["confirmations"] = original.get("confirmations", 0) + alert.get("confirmations", 0) + 1
            save_alert(store, original)
            alert["duplicate_of"] = original["id"]
            reason = reason or f"Doublon de « {original['title']} »"
        alert["verification"] = {
            "decision": body.decision, "reason": reason or None,
            "by": full_name(user), "by_id": user["id"], "at": utcnow(),
        }
        new_status = "valide" if body.decision == "confirm" else "rejete"
        change_status(store, alert, new_status, user, note=reason or "Alerte vérifiée", reason=reason or None)
    return view_alert(alert, user, settings)


# ------------------------------------------------------------------ administrateur : TRAITER
class DispatchIn(BaseModel):
    service: str
    note: Optional[str] = Field(None, max_length=300)


@router.post("/{alert_id}/dispatch")
def dispatch(alert_id: str, body: DispatchIn, request: Request,
             user: dict = Depends(require_roles("administrateur"))):
    """Mobilise un service sur une alerte déjà vérifiée."""
    store, settings = get_store(request), get_settings(request)
    if body.service not in SERVICES:
        raise HTTPException(422, "Service invalide.")
    label = SERVICE_LABEL[body.service]
    note = (body.note or "").strip() or f"{label} dépêché(e) sur place."
    with store.lock:
        alert = load_visible(request, alert_id, user)
        if alert["status"] == "nouveau":
            raise HTTPException(409, "Cette alerte n'a pas encore été vérifiée par le service d'authenticité.")
        if alert["status"] not in ("valide", "enCours"):
            raise HTTPException(409, "Cette alerte est clôturée.")
        alert["assigned_to"] = body.service
        add_note(alert, user, note, service=body.service, public=True)
        if alert["status"] == "valide":
            change_status(store, alert, "enCours", user, note=f"Assigné : {label}")
        else:  # changement de service sur une intervention déjà en cours
            alert["history"].append({"status": "enCours", "date": utcnow(), "note": f"Réassigné : {label}",
                                     "by": full_name(user), "role": user["role"]})
            save_alert(store, alert)
    return view_alert(alert, user, settings)


class CloseIn(BaseModel):
    outcome: Literal["resolu", "rejete"]
    note: Optional[str] = Field(None, max_length=300)


@router.post("/{alert_id}/close")
def close(alert_id: str, body: CloseIn, request: Request, user: dict = Depends(require_roles("administrateur"))):
    store, settings = get_store(request), get_settings(request)
    note = (body.note or "").strip()
    if body.outcome == "rejete" and len(note) < 3:
        raise HTTPException(422, "Un motif est obligatoire pour rejeter une alerte.")
    with store.lock:
        alert = load_visible(request, alert_id, user)
        if note:
            add_note(alert, user, note, public=True)
        change_status(store, alert, body.outcome, user, note=note or "Intervention terminée",
                      reason=note or None)
    return view_alert(alert, user, settings)


# ------------------------------------------------------------------ notes du personnel
class NoteIn(BaseModel):
    text: str = Field(min_length=1, max_length=500)
    public: bool = False


@router.post("/{alert_id}/notes")
def add_staff_note(alert_id: str, body: NoteIn, request: Request,
                   user: dict = Depends(require_roles("authenticite", "administrateur"))):
    """Note interne (visible du personnel) ; l'administrateur peut la rendre publique."""
    store, settings = get_store(request), get_settings(request)
    with store.lock:
        alert = load_visible(request, alert_id, user)
        add_note(alert, user, body.text, public=body.public and user["role"] == "administrateur")
        save_alert(store, alert)
    return view_alert(alert, user, settings)
