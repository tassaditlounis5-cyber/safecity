import os
import tempfile

# L'application « globale » (app.main:app) est créée à l'import : on lui donne un dossier jetable.
os.environ.setdefault("SAFECITY_DATA", tempfile.mkdtemp(prefix="safecity_import_"))

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.config import Settings  # noqa: E402
from app.domain import new_id, utcnow  # noqa: E402
from app.main import create_app  # noqa: E402
from app.security import hash_key, hash_password, new_camera_key  # noqa: E402

PNG = b"\x89PNG\r\n\x1a\n" + b"0" * 64
JPEG = b"\xff\xd8\xff\xe0" + b"0" * 64


class Ctx:
    def __init__(self, tmp_path, **overrides):
        self.settings = Settings(store="sqlite", data_dir=tmp_path, secret="isolated-test-only-" * 3, **overrides)
        self.app = create_app(self.settings)
        self.store = self.app.state.store
        self.client = TestClient(self.app)
        self._n = 0

    def add_user(self, role, email=None, password="Passw0rdA", phone=None):
        self._n += 1
        email = email or f"{role}{self._n}@test.dz"
        user = {
            "id": new_id(), "first_name": role.capitalize(), "last_name": f"Test{self._n}", "email": email,
            "phone": phone, "password_hash": hash_password(password), "role": role, "status": "active",
            "created_at": utcnow(), "last_login": None,
        }
        self.store.put("users", user["id"], user)
        return user

    def headers(self, user, password="Passw0rdA"):
        r = self.client.post("/auth/login", json={"identifier": user["email"], "password": password})
        assert r.status_code == 200, r.text
        return {"Authorization": f"Bearer {r.json()['token']}"}

    def add_camera(self, enabled=True, lat=36.71, lng=4.04):
        key = new_camera_key()
        cam_id = f"CAM-{len(self.store.list('cameras')) + 1:02d}"
        cam = {"id": cam_id, "name": f"Caméra {cam_id}", "lat": lat, "lng": lng, "address": "Rue test",
               "enabled": enabled, "key_hash": hash_key(key), "last_seen": None, "created_at": utcnow()}
        self.store.put("cameras", cam_id, cam)
        return cam, key

    def report(self, headers, category="eau", urgency="moyenne", lat=36.71, lng=4.04, photo=None, **extra):
        data = {"category": category, "urgency": urgency, "lat": str(lat), "lng": str(lng),
                "description": "test", "address": "Rue test", **extra}
        files = {"photo": ("p.jpg", photo, "image/jpeg")} if photo else None
        return self.client.post("/alerts", data=data, files=files, headers=headers)

    def detect(self, key, kind="fall", confidence="0.9", snapshot=JPEG):
        files = {"snapshot": ("s.jpg", snapshot, "image/jpeg")} if snapshot else None
        return self.client.post("/ingest/alerts", data={"kind": kind, "confidence": confidence},
                                files=files, headers={"X-Camera-Key": key})


@pytest.fixture
def ctx(tmp_path):
    return Ctx(tmp_path)
