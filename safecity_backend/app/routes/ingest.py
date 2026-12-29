"""Réception des détections envoyées par les caméras intelligentes (programme Python d'IA)."""
from __future__ import annotations

from typing import Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from fastapi.concurrency import run_in_threadpool

from ..detector import DetectorUnavailable, get_detector
from ..deps import current_camera, current_user, get_settings, get_store
from ..domain import KIND_INFO, OPEN_STATUSES, full_name, haversine_m, new_id, parse_time, utcnow
from ..services import notify_roles, save_alert
from datetime import datetime, timezone
from .alerts import sniff_image

router = APIRouter(prefix="/ingest", tags=["Caméras (ingestion)"])


@router.post("/heartbeat")
def heartbeat(request: Request, camera: dict = Depends(current_camera)):
    """Signal de vie : la caméra apparaît « en ligne » dans l'espace administrateur."""
    camera["last_seen"] = utcnow()
    get_store(request).put("cameras", camera["id"], camera)
    return {"ok": True, "camera_id": camera["id"]}


@router.post("/alerts", status_code=201)
async def ingest_alert(
    request: Request,
    kind: str = Form(...),
    confidence: float = Form(...),
    description: str = Form(""),
    snapshot: Optional[UploadFile] = File(None),
    camera: dict = Depends(current_camera),
):
    """Une caméra a détecté une anomalie. Le titre, la catégorie, l'urgence et le lieu viennent du
    serveur (type de détection + position de la caméra) : la caméra n'envoie que `kind` et sa confiance."""
    store, settings = get_store(request), get_settings(request)
    if kind not in KIND_INFO:
        raise HTTPException(422, f"Type de détection inconnu : {kind}")
    if not 0.0 <= confidence <= 1.0:
        raise HTTPException(422, "La confiance doit être comprise entre 0 et 1.")
    title, category, urgency, service = KIND_INFO[kind]
    now = utcnow()
    camera["last_seen"] = now
    store.put("cameras", camera["id"], camera)

    with store.lock:
        # Même caméra + même type pendant la fenêtre de regroupement : on ne crée pas une 2e alerte.
        for a in store.list("camera_alerts", order_by="created_at", desc=True, limit=200):
            if a["camera_id"] != camera["id"] or a["kind"] != kind or a["status"] not in OPEN_STATUSES:
                continue
            age = (datetime.now(timezone.utc) - parse_time(a["last_detected_at"])).total_seconds()
            if age <= settings.dedup_minutes * 60:
                a["detections"] = a.get("detections", 1) + 1
                a["last_detected_at"] = now
                a["confidence"] = max(a["confidence"], round(confidence, 3))
                save_alert(store, a)
                return {"id": a["id"], "deduplicated": True, "detections": a["detections"]}

        alert_id, image_name = new_id(), None
        if snapshot is not None:
            data = await snapshot.read()
            if data:
                ext = sniff_image(data)
                if ext is None or len(data) > settings.max_upload_mb * 1024 * 1024:
                    raise HTTPException(422, "Capture invalide (image JPEG/PNG/WebP, 5 Mo maximum).")
                image_name = f"{alert_id}.{ext}"
                (settings.data_dir / "uploads" / image_name).write_bytes(data)

        alert = {
            "id": alert_id, "source": "camera", "camera_id": camera["id"], "kind": kind,
            "title": title, "description": description.strip() or title,
            "category": category, "urgency": urgency, "status": "nouveau",
            "lat": camera["lat"], "lng": camera["lng"], "address": camera.get("address", ""),
            "created_at": now, "updated_at": now, "last_detected_at": now, "detections": 1,
            "confidence": round(confidence, 3), "suggested_service": service, "assigned_to": None,
            "author_id": f"camera:{camera['id']}", "author_name": f"Caméra {camera['id']}",
            "confirmations": 0, "confirmed_by": [], "image": image_name,
            "flagged": False, "duplicate_of": None, "verification": None, "notes": [],
            "history": [{"status": "nouveau", "date": now, "note": "Détection automatique",
                         "by": f"Caméra {camera['id']}", "role": "camera"}],
        }
        save_alert(store, alert)
    notify_roles(store, {"authenticite"}, "detection", f"Anomalie détectée · {camera['id']}",
                 f"{title} ({round(confidence * 100)} % de confiance). À vérifier.", alert_id)
    return {"id": alert_id, "deduplicated": False, "detections": 1}


@router.post("/phone")
async def ingest_phone(
    request: Request,
    frame: UploadFile = File(...),
    lat: float = Form(...),
    lng: float = Form(...),
    address: str = Form(""),
    user: dict = Depends(current_user),
):
    """Détection IA avec la caméra d'un téléphone (tous les rôles).

    Le téléphone envoie une image environ toutes les 1,5 s. Le serveur l'analyse (personnes, postures,
    mouvements). Si un incident est détecté avec assez de confiance, une alerte « caméra » est créée
    au statut « nouveau » : le service d'authenticité est notifié, il vérifie, puis l'administrateur
    choisit le service d'intervention (même circuit que toutes les autres alertes)."""
    store, settings = get_store(request), get_settings(request)
    if not (-90 <= lat <= 90 and -180 <= lng <= 180):
        raise HTTPException(422, "Position invalide.")
    data = await frame.read()
    if not data:
        raise HTTPException(422, "Image vide.")
    ext = sniff_image(data)
    if ext is None or len(data) > settings.max_upload_mb * 1024 * 1024:
        raise HTTPException(422, "Image invalide (JPEG/PNG/WebP, 5 Mo maximum).")

    try:
        result = await run_in_threadpool(get_detector().analyze, data, user["id"])
    except DetectorUnavailable as exc:
        raise HTTPException(503, str(exc))
    except Exception:
        raise HTTPException(422, "Impossible d'analyser cette image.")

    if result.kind is None or result.confidence < settings.detect_min_confidence:
        return {"detected": False, "persons": result.persons}

    kind, confidence = result.kind, result.confidence
    title, category, urgency, service = KIND_INFO[kind]
    now = utcnow()

    with store.lock:
        # Même type d'incident, au même endroit, encore ouvert : on regroupe au lieu de créer une 2e alerte.
        for a in store.list("camera_alerts", order_by="created_at", desc=True, limit=200):
            if a.get("kind") != kind or a["status"] not in OPEN_STATUSES:
                continue
            age = (datetime.now(timezone.utc) - parse_time(a["last_detected_at"])).total_seconds()
            if age > settings.dedup_minutes * 60:
                continue
            if haversine_m(lat, lng, a["lat"], a["lng"]) > settings.detect_radius_m:
                continue
            a["detections"] = a.get("detections", 1) + 1
            a["last_detected_at"] = now
            a["confidence"] = max(a["confidence"], round(confidence, 3))
            save_alert(store, a)
            return {"detected": True, "deduplicated": True, "id": a["id"], "kind": kind, "label": title,
                    "confidence": confidence, "persons": result.persons}

        alert_id = new_id()
        image_name = f"{alert_id}.{ext}"
        (settings.data_dir / "uploads" / image_name).write_bytes(data)
        who = full_name(user)
        alert = {
            "id": alert_id, "source": "camera", "camera_id": "MOBILE", "kind": kind,
            "title": title,
            "description": f"{title} détecté par l'IA sur la caméra d'un téléphone "
                           f"({result.persons} personne(s) dans l'image).",
            "category": category, "urgency": urgency, "status": "nouveau",
            "lat": lat, "lng": lng, "address": address.strip() or f"{lat:.4f}, {lng:.4f}",
            "created_at": now, "updated_at": now, "last_detected_at": now, "detections": 1,
            "confidence": round(confidence, 3), "suggested_service": service, "assigned_to": None,
            "author_id": f"phone:{user['id']}", "author_name": "Détection IA (téléphone)",
            "confirmations": 0, "confirmed_by": [], "image": image_name,
            "flagged": False, "duplicate_of": None, "verification": None, "notes": [],
            "history": [{"status": "nouveau", "date": now, "note": "Détection automatique (téléphone)",
                         "by": who, "role": user["role"]}],
        }
        save_alert(store, alert)
    notify_roles(store, {"authenticite"}, "detection", f"Anomalie détectée par l'IA · {title}",
                 f"{title} ({round(confidence * 100)} % de confiance). À vérifier.", alert_id)
    return {"detected": True, "deduplicated": False, "id": alert_id, "kind": kind, "label": title,
            "confidence": confidence, "persons": result.persons}
