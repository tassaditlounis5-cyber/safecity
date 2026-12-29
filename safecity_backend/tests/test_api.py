"""Tests de l'API SafeCity :  python -m pytest -q"""
from conftest import PNG, Ctx


def reg(client, **over):
    body = {"first_name": "Nesrine", "last_name": "Cherif", "phone": "0795267448",
            "email": "n@mail.dz", "password": "Abcdef12", **over}
    return client.post("/auth/register", json=body)


# ------------------------------------------------------------------ comptes
def test_register_and_login(ctx):
    c = ctx.client
    assert reg(c, password="abcdefgh").status_code == 422          # ni majuscule ni chiffre
    assert reg(c, phone="12345").status_code == 422
    assert reg(c, email="pas-un-mail").status_code == 422
    r = reg(c)
    assert r.status_code == 201 and r.json()["user"]["role"] == "citoyen"
    assert "password" not in str(r.json()).lower().replace("password_hash", "")
    assert reg(c, phone="0551111111").status_code == 409            # e-mail déjà pris
    assert reg(c, email="autre@mail.dz").status_code == 409         # téléphone déjà pris
    assert c.post("/auth/login", json={"identifier": "n@mail.dz", "password": "Abcdef12"}).status_code == 200
    assert c.post("/auth/login", json={"identifier": "0795267448", "password": "Abcdef12"}).status_code == 200
    assert c.post("/auth/login", json={"identifier": "n@mail.dz", "password": "faux"}).status_code == 401


def test_login_lockout(ctx):
    ctx.add_user("citoyen", email="x@mail.dz")
    for _ in range(5):
        assert ctx.client.post("/auth/login", json={"identifier": "x@mail.dz", "password": "mauvais"}).status_code == 401
    # même avec le bon mot de passe : bloqué pendant la fenêtre
    assert ctx.client.post("/auth/login", json={"identifier": "x@mail.dz", "password": "Passw0rdA"}).status_code == 429


def test_auth_required(ctx):
    assert ctx.client.get("/alerts").status_code == 401
    assert ctx.client.get("/alerts", headers={"Authorization": "Bearer nimportequoi"}).status_code == 401


# ------------------------------------------------------------------ rôles
def test_roles_are_enforced(ctx):
    citizen, verifier, admin = ctx.add_user("citoyen"), ctx.add_user("authenticite"), ctx.add_user("administrateur")
    hc, hv, ha = ctx.headers(citizen), ctx.headers(verifier), ctx.headers(admin)
    c = ctx.client
    # le citoyen n'a accès à rien du personnel
    assert c.get("/users", headers=hc).status_code == 403
    assert c.get("/stats", headers=hc).status_code == 403
    assert c.get("/cameras", headers=hc).status_code == 403
    # l'authenticité vérifie mais ne gère ni les caméras ni l'équipe
    assert c.post("/cameras", json={"name": "Cam", "lat": 36.7, "lng": 4.0}, headers=hv).status_code == 403
    assert c.post("/users", json={"first_name": "Aa", "last_name": "Bb", "email": "a@b.dz",
                                  "password": "Abcdef12", "role": "authenticite"}, headers=hv).status_code == 403
    # l'administrateur ne vérifie pas
    alert = ctx.report(hc).json()
    assert c.post(f"/alerts/{alert['id']}/verify", json={"decision": "confirm"}, headers=ha).status_code == 403
    # seuls les citoyens créent des signalements
    assert ctx.report(ha).status_code == 403
    assert ctx.report(hv).status_code == 403


# ------------------------------------------------------------------ citoyen
def test_create_alert_photo_and_visibility(ctx):
    a_user, b_user = ctx.add_user("citoyen"), ctx.add_user("citoyen")
    ha, hb = ctx.headers(a_user), ctx.headers(b_user)
    c = ctx.client
    assert ctx.report(ha, category="nimportequoi").status_code == 422
    assert ctx.report(ha, urgency="max").status_code == 422
    assert ctx.report(ha, lat=200).status_code == 422
    assert ctx.report(ha, photo=b"ceci n'est pas une image").status_code == 422
    r = ctx.report(ha, photo=PNG)
    assert r.status_code == 201
    alert = r.json()
    assert alert["status"] == "nouveau" and alert["mine"] and alert["image_url"]
    assert c.get(alert["image_url"], headers=ha).status_code == 200

    # non vérifiée : invisible pour un autre citoyen (liste, détail, image)
    assert c.get(f"/alerts/{alert['id']}", headers=hb).status_code == 404
    assert c.get(alert["image_url"], headers=hb).status_code == 404
    assert alert["id"] not in [x["id"] for x in c.get("/alerts", headers=hb).json()]
    assert alert["id"] in [x["id"] for x in c.get("/alerts?mine=true", headers=ha).json()]


def test_public_unverified_option(tmp_path):
    ctx = Ctx(tmp_path, public_unverified=True)
    ha, hb = ctx.headers(ctx.add_user("citoyen")), ctx.headers(ctx.add_user("citoyen"))
    alert = ctx.report(ha).json()
    assert ctx.client.get(f"/alerts/{alert['id']}", headers=hb).status_code == 200


def test_duplicate_flag_and_similar(ctx):
    ha, hb = ctx.headers(ctx.add_user("citoyen")), ctx.headers(ctx.add_user("citoyen"))
    hv = ctx.headers(ctx.add_user("authenticite"))
    first = ctx.report(ha, category="dechets", lat=36.7100, lng=4.0400).json()
    near = ctx.report(hb, category="dechets", lat=36.71005, lng=4.04005).json()
    far = ctx.report(hb, category="dechets", lat=36.7300, lng=4.0600).json()
    other = ctx.report(hb, category="eau", lat=36.7100, lng=4.0400).json()
    staff_view = {a["id"]: a for a in ctx.client.get("/alerts", headers=hv).json()}
    assert staff_view[near["id"]]["flagged"] and staff_view[near["id"]]["duplicate_of"] == first["id"]
    assert not staff_view[far["id"]]["flagged"] and not staff_view[other["id"]]["flagged"]
    # « similar » ne montre que ce que le citoyen a le droit de voir
    r = ctx.client.get("/alerts/similar", params={"category": "dechets", "lat": 36.7100, "lng": 4.0400}, headers=hb)
    assert r.json()["alert"] is None or r.json()["alert"]["id"] == near["id"]


# ------------------------------------------------------------------ cycle de vie complet
def test_full_lifecycle(ctx):
    author_user = ctx.add_user("citoyen")
    ver, adm = ctx.add_user("authenticite"), ctx.add_user("administrateur")
    other = ctx.add_user("citoyen")
    h_author, hv, ha, ho = ctx.headers(author_user), ctx.headers(ver), ctx.headers(adm), ctx.headers(other)
    c = ctx.client

    alert = ctx.report(h_author, category="gaz", urgency="urgente").json()
    aid = alert["id"]
    # l'authenticité est prévenue d'un signalement urgent
    assert any(n["kind"] == "to_verify" for n in c.get("/notifications", headers=hv).json())

    # l'administrateur ne peut pas traiter une alerte non vérifiée
    r = c.post(f"/alerts/{aid}/dispatch", json={"service": "sonelgaz"}, headers=ha)
    assert r.status_code == 409 and "vérifiée" in r.json()["detail"]
    assert c.post(f"/alerts/{aid}/close", json={"outcome": "resolu"}, headers=ha).status_code == 409

    # rejet sans motif refusé ; confirmation avec correction de l'urgence
    assert c.post(f"/alerts/{aid}/verify", json={"decision": "reject"}, headers=hv).status_code == 422
    r = c.post(f"/alerts/{aid}/verify", json={"decision": "confirm", "urgency": "moyenne"}, headers=hv)
    assert r.status_code == 200 and r.json()["status"] == "valide" and r.json()["urgency"] == "moyenne"
    assert r.json()["verification"]["by"].startswith("Authenticite")
    assert c.post(f"/alerts/{aid}/verify", json={"decision": "confirm"}, headers=hv).status_code == 409

    # l'auteur est notifié ; l'administrateur aussi (« à traiter »)
    assert any(n["kind"] == "validated" for n in c.get("/notifications", headers=h_author).json())
    assert any(n["kind"] == "to_process" for n in c.get("/notifications", headers=ha).json())

    # vérifiée => visible des autres citoyens, qui peuvent la confirmer (une seule fois)
    assert c.get(f"/alerts/{aid}", headers=ho).status_code == 200
    assert c.post(f"/alerts/{aid}/confirm", headers=ho).json()["confirmations"] == 1
    assert c.post(f"/alerts/{aid}/confirm", headers=ho).json()["confirmations"] == 1
    assert c.post(f"/alerts/{aid}/confirm", headers=h_author).status_code == 409   # pas son propre signalement

    # l'authenticité ne mobilise pas de service
    assert c.post(f"/alerts/{aid}/dispatch", json={"service": "sonelgaz"}, headers=hv).status_code == 403
    assert c.post(f"/alerts/{aid}/dispatch", json={"service": "pompiers"}, headers=ha).status_code == 422
    r = c.post(f"/alerts/{aid}/dispatch", json={"service": "sonelgaz", "note": "Équipe en route"}, headers=ha)
    assert r.status_code == 200 and r.json()["status"] == "enCours" and r.json()["assigned_to"] == "sonelgaz"

    # le citoyen voit la note publique de l'administrateur, mais pas les notes internes
    c.post(f"/alerts/{aid}/notes", json={"text": "note interne", "public": True}, headers=hv)   # authenticité : jamais publique
    seen = c.get(f"/alerts/{aid}", headers=ho).json()
    assert [n["text"] for n in seen["notes"]] == ["Équipe en route"]
    assert "verification" not in seen and "author_id" not in seen
    staff_seen = c.get(f"/alerts/{aid}", headers=hv).json()
    assert len(staff_seen["notes"]) == 2

    # l'authenticité ne clôture pas ; l'administrateur clôture
    assert c.post(f"/alerts/{aid}/close", json={"outcome": "resolu"}, headers=hv).status_code == 403
    r = c.post(f"/alerts/{aid}/close", json={"outcome": "resolu", "note": "Réparé"}, headers=ha)
    assert r.json()["status"] == "resolu"
    kinds = [n["kind"] for n in c.get("/notifications", headers=h_author).json()]
    assert "in_progress" in kinds and "resolved" in kinds
    assert [h["status"] for h in r.json()["history"]] == ["nouveau", "valide", "enCours", "resolu"]
    assert c.post(f"/alerts/{aid}/confirm", headers=ho).status_code == 409                  # clôturée


def test_reject_and_merge_duplicate(ctx):
    ha, hb = ctx.headers(ctx.add_user("citoyen")), ctx.headers(ctx.add_user("citoyen"))
    hv = ctx.headers(ctx.add_user("authenticite"))
    first = ctx.report(ha, category="dechets").json()
    dup = ctx.report(hb, category="dechets").json()
    r = ctx.client.post(f"/alerts/{dup['id']}/verify", json={"decision": "reject", "duplicate_of": first["id"]}, headers=hv)
    assert r.status_code == 200 and r.json()["status"] == "rejete"
    assert ctx.client.get(f"/alerts/{first['id']}", headers=hv).json()["confirmations"] == 1
    # l'auteur est informé du motif
    notif = [n for n in ctx.client.get("/notifications", headers=hb).json() if n["kind"] == "rejected"]
    assert notif and "Doublon" in notif[0]["body"]
    # alerte rejetée : visible seulement de son auteur
    assert ctx.client.get(f"/alerts/{dup['id']}", headers=ha).status_code == 404
    assert ctx.client.get(f"/alerts/{dup['id']}", headers=hb).status_code == 200


# ------------------------------------------------------------------ caméras
def test_camera_ingest_security_and_visibility(ctx):
    cam, key = ctx.add_camera()
    off, off_key = ctx.add_camera(enabled=False)
    citizen, ver, adm = ctx.add_user("citoyen"), ctx.add_user("authenticite"), ctx.add_user("administrateur")
    hc, hv, ha = ctx.headers(citizen), ctx.headers(ver), ctx.headers(adm)
    c = ctx.client

    assert ctx.detect("sk_mauvaise").status_code == 401
    assert c.post("/ingest/alerts", data={"kind": "fall", "confidence": "0.9"}).status_code == 401
    assert ctx.detect(off_key).status_code == 403                       # caméra désactivée
    assert ctx.detect(key, kind="explosion").status_code == 422         # type inconnu
    assert ctx.detect(key, confidence="1.7").status_code == 422
    assert ctx.detect(key, snapshot=b"pas une image").status_code == 422
    # une clé de caméra n'ouvre aucune route utilisateur
    assert c.get("/alerts", headers={"X-Camera-Key": key}).status_code == 401

    r = ctx.detect(key, kind="fall", confidence="0.93")
    assert r.status_code == 201 and not r.json()["deduplicated"]
    aid = r.json()["id"]

    # titre, lieu et urgence viennent du serveur (position de la caméra), pas de la caméra
    a = c.get(f"/alerts/{aid}", headers=hv).json()
    assert a["title"] == "Chute possible" and a["urgency"] == "urgente" and a["camera_id"] == cam["id"]
    assert a["lat"] == cam["lat"] and a["confidence"] == 0.93 and a["status"] == "nouveau"
    assert a["suggested_service"] == "protectionCivile" and a["image_url"]
    assert any(n["kind"] == "detection" for n in c.get("/notifications", headers=hv).json())

    # non vérifiée : invisible pour les citoyens
    assert c.get(f"/alerts/{aid}", headers=hc).status_code == 404

    # regroupement : même caméra + même type => pas de 2e alerte
    r2 = ctx.detect(key, kind="fall", confidence="0.97")
    assert r2.json() == {"id": aid, "deduplicated": True, "detections": 2}
    assert c.get(f"/alerts/{aid}", headers=hv).json()["confidence"] == 0.97
    assert ctx.detect(key, kind="crowd").json()["id"] != aid          # autre type => nouvelle alerte

    # vérifiée : le citoyen voit l'alerte, MAIS ni la caméra, ni la confiance, ni l'image
    c.post(f"/alerts/{aid}/verify", json={"decision": "confirm"}, headers=hv)
    pub = c.get(f"/alerts/{aid}", headers=hc).json()
    assert pub["source"] == "camera" and pub["title"] == "Chute possible"
    assert "camera_id" not in pub and "confidence" not in pub and pub["image_url"] is None
    assert c.get(f"/alerts/{aid}/image", headers=hc).status_code == 404
    assert c.get(f"/alerts/{aid}/image", headers=ha).status_code == 200


def test_heartbeat_and_camera_management(ctx):
    adm, ver = ctx.add_user("administrateur"), ctx.add_user("authenticite")
    ha, hv = ctx.headers(adm), ctx.headers(ver)
    c = ctx.client
    r = c.post("/cameras", json={"name": "Caméra Test", "lat": 36.7, "lng": 4.0, "address": "Rue 1"}, headers=ha)
    assert r.status_code == 201
    cam = r.json()
    assert cam["id"] == "CAM-01" and cam["api_key"].startswith("sk_") and cam["online"] is False
    key = cam["api_key"]
    assert "api_key" not in c.get("/cameras", headers=hv).json()[0]          # la clé n'est jamais relisible
    assert "key_hash" not in str(c.get("/cameras", headers=ha).json())

    assert c.post("/ingest/heartbeat", headers={"X-Camera-Key": key}).json()["camera_id"] == "CAM-01"
    assert c.get("/cameras", headers=hv).json()[0]["online"] is True

    # rotation de clé : l'ancienne ne marche plus
    new_key = c.post("/cameras/CAM-01/rotate-key", headers=ha).json()["api_key"]
    assert c.post("/ingest/heartbeat", headers={"X-Camera-Key": key}).status_code == 401
    assert c.post("/ingest/heartbeat", headers={"X-Camera-Key": new_key}).status_code == 200

    # désactivation
    assert c.patch("/cameras/CAM-01", json={"enabled": False}, headers=ha).json()["online"] is False
    assert c.post("/ingest/heartbeat", headers={"X-Camera-Key": new_key}).status_code == 403
    assert c.patch("/cameras/CAM-01", json={"enabled": True}, headers=hv).status_code == 403
    assert c.post("/cameras", json={"name": "Deux", "lat": 36.7, "lng": 4.0}, headers=ha).json()["id"] == "CAM-02"


# ------------------------------------------------------------------ équipe
def test_user_management(ctx):
    adm, ver = ctx.add_user("administrateur"), ctx.add_user("authenticite")
    cit = ctx.add_user("citoyen", email="c@mail.dz")
    ha, hv, hc = ctx.headers(adm), ctx.headers(ver), ctx.headers(cit)
    c = ctx.client

    # l'administrateur crée un compte du personnel (jamais « citoyen » par cette route)
    body = {"first_name": "Lynda", "last_name": "Tahar", "email": "lynda@safecity.dz",
            "password": "Abcdef12", "role": "authenticite"}
    r = c.post("/users", json=body, headers=ha)
    assert r.status_code == 201 and r.json()["role"] == "authenticite"
    assert c.post("/users", json={**body, "email": "z@z.dz", "role": "citoyen"}, headers=ha).status_code == 422
    assert c.post("/users", json=body, headers=ha).status_code == 409

    # l'authenticité ne voit que les citoyens, l'administrateur voit tout
    assert {u["role"] for u in c.get("/users", headers=hv).json()} == {"citoyen"}
    assert {"administrateur", "authenticite", "citoyen"} <= {u["role"] for u in c.get("/users", headers=ha).json()}

    # suspension d'un citoyen par l'authenticité : plus de connexion, plus d'accès
    assert c.patch(f"/users/{cit['id']}", json={"status": "suspended"}, headers=hv).status_code == 200
    assert c.get("/alerts", headers=hc).status_code == 403
    assert c.post("/auth/login", json={"identifier": "c@mail.dz", "password": "Passw0rdA"}).status_code == 403
    assert c.patch(f"/users/{cit['id']}", json={"status": "active"}, headers=hv).status_code == 200
    assert c.get("/alerts", headers=hc).status_code == 200

    # limites de l'authenticité
    assert c.patch(f"/users/{adm['id']}", json={"status": "suspended"}, headers=hv).status_code == 403
    assert c.patch(f"/users/{cit['id']}", json={"role": "administrateur"}, headers=hv).status_code == 403
    # personne ne modifie son propre compte
    assert c.patch(f"/users/{adm['id']}", json={"status": "suspended"}, headers=ha).status_code == 409
    assert c.patch(f"/users/{ver['id']}", json={"role": "citoyen"}, headers=hv).status_code == 409
    # l'administrateur change un rôle
    assert c.patch(f"/users/{cit['id']}", json={"role": "authenticite"}, headers=ha).json()["role"] == "authenticite"

    # suppression d'un compte : personne ne supprime le sien ; l'authenticité ne supprime que des citoyens
    assert c.delete(f"/users/{ver['id']}", headers=hv).status_code == 409
    assert c.delete(f"/users/{cit['id']}", headers=hv).status_code == 403  # devenu membre du personnel
    assert c.delete(f"/users/{cit['id']}", headers=ha).status_code == 200
    assert c.delete(f"/users/{cit['id']}", headers=ha).status_code == 404
    assert c.post("/auth/login", json={"identifier": "c@mail.dz", "password": "Passw0rdA"}).status_code in (401, 403)


def test_reliability_in_user_list(ctx):
    adm, ver = ctx.add_user("administrateur"), ctx.add_user("authenticite")
    cit = ctx.add_user("citoyen")
    hc, hv = ctx.headers(cit), ctx.headers(ver)
    a1, a2 = ctx.report(hc, category="eau").json(), ctx.report(hc, category="route", lat=36.9).json()
    ctx.client.post(f"/alerts/{a1['id']}/verify", json={"decision": "confirm"}, headers=hv)
    ctx.client.post(f"/alerts/{a2['id']}/verify", json={"decision": "reject", "reason": "Fausse alerte"}, headers=hv)
    me = next(u for u in ctx.client.get("/users", headers=hv).json() if u["id"] == cit["id"])
    assert me["stats"] == {"reports": 2, "verified": 1, "rejected": 1}


# ------------------------------------------------------------------ statistiques et notifications
def test_stats_false_positive_rate(ctx):
    cam, key = ctx.add_camera()
    hv, ha = ctx.headers(ctx.add_user("authenticite")), ctx.headers(ctx.add_user("administrateur"))
    ids = [ctx.detect(key, kind=k).json()["id"] for k in ("fall", "crowd", "fire")]
    assert ctx.client.get("/stats", headers=hv).json()["camera_ai"]["false_positive_rate"] is None
    ctx.client.post(f"/alerts/{ids[0]}/verify", json={"decision": "confirm"}, headers=hv)
    ctx.client.post(f"/alerts/{ids[1]}/verify", json={"decision": "reject", "reason": "Faux positif"}, headers=hv)
    s = ctx.client.get("/stats", headers=ha).json()
    assert s["camera_ai"] == {"detections": 3, "confirmed": 1, "false_positives": 1, "false_positive_rate": 0.5}
    assert s["pending_verification"] == 1 and s["to_process"] == 1
    assert s["cameras"] == {"total": 1, "online": 1}


def test_notifications_read_all(ctx):
    cit, ver = ctx.add_user("citoyen"), ctx.add_user("authenticite")
    hc, hv = ctx.headers(cit), ctx.headers(ver)
    a = ctx.report(hc).json()
    ctx.client.post(f"/alerts/{a['id']}/verify", json={"decision": "confirm"}, headers=hv)
    notes = ctx.client.get("/notifications", headers=hc).json()
    assert notes and not notes[0]["read"]
    ctx.client.post("/notifications/read-all", headers=hc)
    assert all(n["read"] for n in ctx.client.get("/notifications", headers=hc).json())


# ------------------------------------------------------------------ couche de stockage
def test_store_contract(tmp_path):
    from app.store import SQLiteStore

    s = SQLiteStore(tmp_path / "t.db")
    s.put("c", "1", {"id": "1", "created_at": "2026-01-01", "email": "a@a.dz"})
    s.put("c", "2", {"id": "2", "created_at": "2026-03-01", "email": "b@b.dz"})
    s.put("c", "3", {"id": "3", "created_at": "2026-02-01", "email": "c@c.dz"})
    s.put("other", "1", {"id": "x"})
    assert s.get("c", "2")["email"] == "b@b.dz" and s.get("c", "9") is None
    assert [d["id"] for d in s.list("c", order_by="created_at")] == ["2", "3", "1"]
    assert [d["id"] for d in s.list("c", order_by="created_at", desc=False, limit=2)] == ["1", "3"]
    assert s.find("c", "email", "c@c.dz")["id"] == "3" and s.find("c", "email", "z@z.dz") is None
    s.put("c", "2", {"id": "2", "created_at": "2026-03-01", "email": "new@b.dz"})     # remplacement
    assert s.get("c", "2")["email"] == "new@b.dz" and len(s.list("c")) == 3
    s.delete("c", "2")
    assert s.get("c", "2") is None
