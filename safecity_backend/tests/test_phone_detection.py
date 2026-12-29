"""Détection IA par la caméra du téléphone : logique de décision + endpoint /ingest/phone."""
from app.detector import Detection, DetectorUnavailable, Person, SessionState, analyze_people
from conftest import JPEG


def standing(cx, cy=300, h=300, raised=False, wrist_dx=0):
    """Personne debout synthétique (tête en haut, tronc vertical)."""
    top, bottom = cy - h / 2, cy + h / 2
    k = [(cx, top + 0.1 * h, 0.9)] + [(cx, top + 0.25 * h, 0.9)] * 4
    k[5:7] = [(cx - 20, top + 0.25 * h, 0.9), (cx + 20, top + 0.25 * h, 0.9)]
    wy = top if raised else top + 0.5 * h
    k += [(cx - 30, top + 0.4 * h, 0.9), (cx + 30, top + 0.4 * h, 0.9),
          (cx - 35 + wrist_dx, wy, 0.9), (cx + 35 + wrist_dx, wy, 0.9),
          (cx - 15, top + 0.55 * h, 0.9), (cx + 15, top + 0.55 * h, 0.9),
          (cx - 15, top + 0.75 * h, 0.9), (cx + 15, top + 0.75 * h, 0.9),
          (cx - 15, bottom, 0.9), (cx + 15, bottom, 0.9)]
    return Person((cx - 40, top, cx + 40, bottom), k)


def lying(cx, cy=450, length=300):
    """Personne allongée synthétique (tronc horizontal)."""
    left, right = cx - length / 2, cx + length / 2
    k = [(left, cy, 0.9)] + [(left + 20, cy, 0.9)] * 4
    k[5:7] = [(left + 60, cy - 10, 0.9), (left + 60, cy + 10, 0.9)]
    k += [(left + 100, cy, 0.9)] * 2 + [(left + 120, cy, 0.9)] * 2
    k += [(left + 200, cy - 10, 0.9), (left + 200, cy + 10, 0.9)] + [(left + 250, cy, 0.9)] * 2
    k += [(right, cy - 10, 0.9), (right, cy + 10, 0.9)]
    return Person((left, cy - 40, right, cy + 40), k)


def test_lying_and_standing_are_told_apart():
    assert lying(300).lying()
    assert not standing(300).lying()


def test_close_up_with_wide_box_is_not_lying():
    """Cadrage à la poitrine, bras tendu : la boîte est large mais la personne est bien debout."""
    k = [(500, 100, 0.9)] + [(0, 0, 0.0)] * 4 + [(450, 200, 0.9), (550, 200, 0.9)] + [(0, 0, 0.0)] * 10
    assert not Person((200, 50, 800, 300), k).lying()


def test_head_shoulder_axis_detects_lying_without_hips():
    k = [(100, 300, 0.9)] + [(0, 0, 0.0)] * 4 + [(200, 280, 0.9), (200, 320, 0.9)] + [(0, 0, 0.0)] * 10
    assert Person((80, 250, 600, 350), k).lying()


def test_fall_detected_on_standing_then_lying():
    st = SessionState()
    assert analyze_people([standing(300)], st, now=100).kind is None
    d = analyze_people([lying(300, cy=300 + 150)], st, now=101.5)
    assert d.kind == "fall" and d.confidence >= 0.8


def test_person_down_needs_two_frames():
    st = SessionState()
    assert analyze_people([lying(300)], st, now=100).kind is None
    assert analyze_people([lying(300)], st, now=101.5).kind == "person_down"


def test_standing_person_alone_is_normal():
    st = SessionState()
    for t in (100, 101.5, 103):
        assert analyze_people([standing(300)], st, now=t).kind is None


def test_crowd_and_suspicious_crowd():
    st = SessionState()
    crowd = [standing(100 + 150 * i) for i in range(7)]
    analyze_people(crowd, st, now=100)
    assert analyze_people(crowd, st, now=101.5).kind == "crowd"
    # Foule qui marche normalement (tout le groupe se décale, gestes calmes) : simple attroupement.
    st3 = SessionState()
    analyze_people(crowd, st3, now=100)
    walking = [standing(100 + 150 * i + 140) for i in range(7)]
    assert analyze_people(walking, st3, now=101.5).kind == "crowd"
    # Gestes brusques dans toute la foule : mouvement suspect.
    st2 = SessionState()
    analyze_people(crowd, st2, now=100)
    panic = [standing(100 + 150 * i, wrist_dx=240) for i in range(7)]
    assert analyze_people(panic, st2, now=101.5).kind == "crowd"  # une seule image agitée ne suffit pas
    panic2 = [standing(100 + 150 * i, wrist_dx=-240) for i in range(7)]
    assert analyze_people(panic2, st2, now=103).kind == "suspicious_crowd"


def test_fight_needs_contact_and_agitation_on_two_frames():
    st = SessionState()
    a1, b1 = standing(300, raised=True), standing(350, raised=True)
    assert analyze_people([a1, b1], st, now=100).kind is None
    a2, b2 = standing(300, raised=True, wrist_dx=200), standing(350, raised=True, wrist_dx=-200)
    assert analyze_people([a2, b2], st, now=101.5).kind is None  # une seule image agitée ne suffit pas
    a3, b3 = standing(300, raised=True, wrist_dx=-200), standing(350, raised=True, wrist_dx=200)
    d = analyze_people([a3, b3], st, now=103)
    assert d.kind == "fight" and d.confidence >= 0.65


def test_close_people_with_arms_up_but_calm_are_not_a_fight():
    st = SessionState()
    for t in (100, 101.5, 103):
        assert analyze_people([standing(300, raised=True), standing(350, raised=True)], st, now=t).kind is None


def test_phone_shake_is_not_agitation():
    st = SessionState()
    analyze_people([standing(300, raised=True), standing(350, raised=True)], st, now=100)
    shaken = [standing(300 + 200, cy=300 + 120, raised=True), standing(350 + 200, cy=300 + 120, raised=True)]
    assert analyze_people(shaken, st, now=101.5).kind is None


def test_far_apart_people_with_raised_arms_are_not_a_fight():
    st = SessionState()
    for t in (100, 101.5, 103):
        assert analyze_people([standing(100, raised=True), standing(900, raised=True)], st, now=t).kind is None


def test_assault_when_one_down_and_other_standing_agitated():
    st = SessionState()
    pair = [lying(300, cy=480), standing(420, raised=True)]
    analyze_people(pair, st, now=100)
    assert analyze_people(pair, st, now=101.5).kind == "assault"


def test_old_state_is_forgotten():
    st = SessionState()
    analyze_people([standing(300)], st, now=100)
    d = analyze_people([lying(300, cy=450)], st, now=200)  # 100 s plus tard : plus de lien avec avant
    assert d.kind is None


# ------------------------------------------------------------------ endpoint
class FakeDetector:
    def __init__(self, *results):
        self.results, self.calls = list(results), 0

    def analyze(self, image, key):
        self.calls += 1
        return self.results.pop(0) if len(self.results) > 1 else self.results[0]


def post(ctx, headers, lat="36.71", lng="4.04", frame=JPEG):
    files = {"frame": ("f.jpg", frame, "image/jpeg")}
    return ctx.client.post("/ingest/phone", data={"lat": lat, "lng": lng}, files=files, headers=headers)


def test_phone_requires_login(ctx):
    assert post(ctx, {}).status_code == 401


def test_nothing_detected_creates_no_alert(ctx, monkeypatch):
    monkeypatch.setattr("app.routes.ingest.get_detector", lambda: FakeDetector(Detection(None, 0.0, 2)))
    h = ctx.headers(ctx.add_user("citoyen"))
    r = post(ctx, h)
    assert r.status_code == 200 and r.json() == {"detected": False, "persons": 2}
    assert ctx.store.list("camera_alerts") == []


def test_detection_creates_alert_for_verifier_then_admin(ctx, monkeypatch):
    monkeypatch.setattr("app.routes.ingest.get_detector", lambda: FakeDetector(Detection("fall", 0.9, 1)))
    citizen, verif, admin = ctx.add_user("citoyen"), ctx.add_user("authenticite"), ctx.add_user("administrateur")
    r = post(ctx, ctx.headers(citizen))
    assert r.status_code == 200
    body = r.json()
    assert body["detected"] and not body["deduplicated"] and body["kind"] == "fall"

    alert = ctx.store.get("camera_alerts", body["id"])
    assert alert["status"] == "nouveau" and alert["source"] == "camera" and alert["suggested_service"] == "protectionCivile"
    # Le service d'authenticité est prévenu.
    assert any(n["user_id"] == verif["id"] for n in ctx.store.list("notifications"))
    # Le citoyen ne voit pas une alerte non vérifiée.
    assert ctx.client.get(f"/alerts/{body['id']}", headers=ctx.headers(citizen)).status_code == 404
    # L'authenticité vérifie, puis l'administrateur mobilise un service.
    vh, ah = ctx.headers(verif), ctx.headers(admin)
    assert ctx.client.post(f"/alerts/{body['id']}/verify", json={"decision": "confirm"}, headers=vh).status_code == 200
    r = ctx.client.post(f"/alerts/{body['id']}/dispatch", json={"service": "protectionCivile"}, headers=ah)
    assert r.status_code == 200 and r.json()["status"] == "enCours"


def test_same_detection_is_merged(ctx, monkeypatch):
    monkeypatch.setattr("app.routes.ingest.get_detector", lambda: FakeDetector(Detection("fight", 0.8, 2)))
    h = ctx.headers(ctx.add_user("citoyen"))
    first, second = post(ctx, h).json(), post(ctx, h).json()
    assert second["deduplicated"] and second["id"] == first["id"]
    assert len(ctx.store.list("camera_alerts")) == 1
    assert ctx.store.get("camera_alerts", first["id"])["detections"] == 2


def test_low_confidence_is_ignored(ctx, monkeypatch):
    monkeypatch.setattr("app.routes.ingest.get_detector", lambda: FakeDetector(Detection("crowd", 0.4, 6)))
    assert post(ctx, ctx.headers(ctx.add_user("citoyen"))).json()["detected"] is False


def test_bad_image_and_missing_ai(ctx, monkeypatch):
    h = ctx.headers(ctx.add_user("citoyen"))
    assert post(ctx, h, frame=b"not an image").status_code == 422

    class Broken:
        def analyze(self, *a):
            raise DetectorUnavailable("Module d'IA non installé")

    monkeypatch.setattr("app.routes.ingest.get_detector", lambda: Broken())
    assert post(ctx, h).status_code == 503


def test_exif_rotation_is_applied_before_analysis():
    """Photo de portrait enregistrée « couchée » avec une balise de rotation : le détecteur doit la redresser."""
    import io
    from PIL import Image
    from app.detector import PoseDetector

    seen = {}

    class FakeModel:
        def predict(self, img, **kw):
            seen["size"] = img.size

            class R:
                boxes = None
                keypoints = None
            return [R()]

    det = PoseDetector()
    det._model = FakeModel()
    img = Image.new("RGB", (200, 100), "white")  # enregistrée en paysage...
    exif = Image.Exif()
    exif[0x0112] = 6  # ...avec « à tourner de 90° » : le vrai cliché est en portrait (100 × 200)
    buf = io.BytesIO()
    img.save(buf, "JPEG", exif=exif)
    det.people_in(buf.getvalue())
    assert seen["size"] == (100, 200)
