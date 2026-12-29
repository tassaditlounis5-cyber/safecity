"""Données initiales : comptes, caméras et vos propres alertes.

    python seed.py            # ajoute les données (ne fait rien si des comptes existent déjà)
    python seed.py --reset    # repart de zéro (mode SQLite uniquement)

Les clés des caméras sont affichées une seule fois et copiées dans data/demo_camera_keys.txt.
"""
from __future__ import annotations

import sys
from datetime import datetime, timedelta, timezone

from app.config import Settings
from app.domain import CATEGORY_TITLE, DEFAULT_SERVICE, KIND_INFO, new_id
from app.security import hash_key, hash_password, new_camera_key
from app.store import make_store

# ------------------------------------------------------------------ 1. VOS COMPTES
# (prénom, nom, email, téléphone, mot de passe, rôle)
# rôles : "administrateur", "authenticite", "citoyen"
# mot de passe : 8 caractères minimum, une majuscule, un chiffre
DEMO_USERS = [
    ("Nesrine", "Admin", "nesrine@exemple.dz", None, "MotDePasse1", "administrateur"),
    ("Samy", "Verif", "samy@exemple.dz", None, "MotDePasse2", "authenticite"),
    ("Sonia", "Citoyenne", "sonia@exemple.dz", "0551234567", "MotDePasse3", "citoyen"),
]

# ------------------------------------------------------------------ 2. VOS CAMÉRAS
# (nom, latitude, longitude, adresse, activée ?)   -> identifiants CAM-01, CAM-02, ...
DEMO_CAMERAS = [
    ("Caméra Boulevard Krim Belkacem", 36.7125, 4.0475, "Boulevard Krim Belkacem", True),
    ("Caméra Hasnaoua", 36.7090, 4.0445, "Hasnaoua", True),
    ("Caméra Bastos", 36.7170, 4.0510, "Bastos", True),
]


def ago(**kw) -> str:
    return (datetime.now(timezone.utc) - timedelta(**kw)).isoformat(timespec="seconds")


def main() -> None:
    settings = Settings.from_env()
    if "--reset" in sys.argv and settings.store == "sqlite":
        for f in settings.data_dir.glob("safecity.db*"):
            f.unlink()
        print("Base réinitialisée.")
    settings.prepare()
    store = make_store(settings)

    if store.list("users"):
        print("La base contient déjà des données (utilisez --reset pour repartir de zéro).")
        return

    users = {}
    for first, last, email, phone, password, role in DEMO_USERS:
        u = {"id": new_id(), "first_name": first, "last_name": last, "email": email, "phone": phone,
             "password_hash": hash_password(password), "role": role, "status": "active",
             "created_at": ago(days=30), "last_login": None}
        store.put("users", u["id"], u)
        users[email] = u

    cam_lines, cams = [], {}
    for i, (name, lat, lng, address, enabled) in enumerate(DEMO_CAMERAS, start=1):
        key, cam_id = new_camera_key(), f"CAM-{i:02d}"
        cam = {"id": cam_id, "name": name, "lat": lat, "lng": lng, "address": address, "enabled": enabled,
               "key_hash": hash_key(key), "last_seen": None, "created_at": ago(days=30)}
        store.put("cameras", cam_id, cam)
        cams[cam_id] = cam
        cam_lines.append(f"{cam_id}  {key}" + ("" if enabled else "   (désactivée)"))

    # Variables utilisées par vos alertes (les e-mails doivent exister dans DEMO_USERS ci-dessus)
    sonia = users["sonia@exemple.dz"]

    def hist(*steps):
        return [{"status": s, "date": w, "note": n, "by": b, "role": r} for s, w, n, b, r in steps]

    def citizen_alert(author, category, urgency, status, lat, lng, address, description, created,
                      confirmations=0, assigned=None, flagged=False, duplicate_of=None, steps=None, notes=None):
        a = {"id": new_id(), "source": "citoyen", "title": CATEGORY_TITLE[category], "description": description,
             "category": category, "urgency": urgency, "status": status, "lat": lat, "lng": lng,
             "address": address, "created_at": created, "updated_at": created,
             "author_id": author["id"], "author_name": f"{author['first_name']} {author['last_name']}",
             "confirmations": confirmations, "confirmed_by": [], "image": None,
             "suggested_service": DEFAULT_SERVICE[category], "assigned_to": assigned,
             "flagged": flagged, "duplicate_of": duplicate_of, "verification": None,
             "notes": notes or [], "history": steps or hist(("nouveau", created, "Signalement citoyen", "", "citoyen"))}
        store.put("alerts", a["id"], a)
        return a

    def camera_alert(cam_id, kind, confidence, status, created, assigned=None, steps=None, notes=None,
                     detections=1, verification=None):
        title, category, urgency, service = KIND_INFO[kind]
        cam = cams[cam_id]
        a = {"id": new_id(), "source": "camera", "camera_id": cam_id, "kind": kind, "title": title,
             "description": title, "category": category, "urgency": urgency, "status": status,
             "lat": cam["lat"], "lng": cam["lng"], "address": cam["address"],
             "created_at": created, "updated_at": created, "last_detected_at": created,
             "detections": detections, "confidence": confidence, "suggested_service": service,
             "assigned_to": assigned, "author_id": f"camera:{cam_id}", "author_name": f"Caméra {cam_id}",
             "confirmations": 0, "confirmed_by": [], "image": None, "flagged": False, "duplicate_of": None,
             "verification": verification, "notes": notes or [],
             "history": steps or hist(("nouveau", created, "Détection automatique", f"Caméra {cam_id}", "camera"))}
        store.put("camera_alerts", a["id"], a)

    # ------------------------------------------------------------------ 3. VOS ALERTES
    # Alerte citoyenne : (auteur, catégorie, urgence, statut, lat, lng, adresse, description, date)
    #   catégories : eclairage dechets eau gaz securite route autre
    #   urgences   : faible moyenne urgente
    #   statuts    : "nouveau" (à vérifier) est le plus simple et le plus sûr
    #   date       : ago(minutes=5), ago(hours=2), ago(days=1)
    citizen_alert(sonia, "gaz", "urgente", "nouveau", 36.7165, 4.0440, "Cité Bouaziz",
                  "Forte odeur de gaz près des immeubles.", ago(minutes=5))

    # Alerte d'une caméra : (caméra, type, confiance, statut, date)
    #   types : fall person_down crowd abandoned_object fire smoke
    camera_alert("CAM-01", "fall", 0.93, "nouveau", ago(minutes=4))

    # (pour n'avoir AUCUNE alerte, supprimez simplement les deux appels ci-dessus)

    keys_file = settings.data_dir / "demo_camera_keys.txt"
    keys_file.write_text("\n".join(cam_lines) + "\n")
    print("\nComptes créés :")
    for first_name, last_name, email, _, password, role in DEMO_USERS:
        print(f"  {role:<14} {email:<24} {password}")
    print("\nClés des caméras (affichées une seule fois, copiées dans " + str(keys_file) + ") :")
    for line in cam_lines:
        print("  " + line)
    print(f"\nBase : {settings.store} · {len(DEMO_USERS)} comptes · {len(DEMO_CAMERAS)} caméras.")


if __name__ == "__main__":
    main()