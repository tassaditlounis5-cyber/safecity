"""Configuration du backend SafeCity (variables d'environnement)."""
from __future__ import annotations

import os
import secrets
from dataclasses import dataclass
from pathlib import Path


@dataclass
class Settings:
    store: str = "sqlite"  # sqlite (local, sans compte) | firestore (production)
    data_dir: Path = Path("data")
    secret: str = ""  # clé de signature des jetons ; générée et sauvegardée si absente
    firebase_credentials: str = ""  # chemin du JSON de compte de service Firebase
    token_hours: int = 72
    dedup_minutes: int = 10  # une même détection d'une caméra est regroupée pendant ce délai
    camera_online_seconds: int = 60  # une caméra sans signal depuis ce délai est « hors ligne »
    public_unverified: bool = False  # True : les alertes non vérifiées sont visibles des citoyens
    max_upload_mb: int = 5
    login_max_attempts: int = 5  # essais ratés autorisés par fenêtre de 10 minutes
    detect_min_confidence: float = 0.6  # confiance minimale pour qu'une détection du téléphone crée une alerte
    detect_radius_m: float = 150.0  # une même détection proche de ce rayon est regroupée avec l'alerte existante

    @classmethod
    def from_env(cls) -> "Settings":
        e = os.environ.get
        return cls(
            store=e("SAFECITY_STORE", "sqlite").lower(),
            data_dir=Path(e("SAFECITY_DATA", "data")),
            secret=e("SAFECITY_SECRET", ""),
            firebase_credentials=e("SAFECITY_FIREBASE_CREDENTIALS", e("GOOGLE_APPLICATION_CREDENTIALS", "")),
            public_unverified=e("SAFECITY_PUBLIC_UNVERIFIED", "false").lower() in ("1", "true", "yes"),
            detect_min_confidence=float(e("SAFECITY_DETECT_MIN", "0.6")),
        )

    def prepare(self) -> "Settings":
        """Crée les dossiers et la clé secrète (jamais codée en dur dans le programme)."""
        self.data_dir = Path(self.data_dir)
        (self.data_dir / "uploads").mkdir(parents=True, exist_ok=True)
        if not self.secret:
            key_file = self.data_dir / "secret.key"
            if key_file.exists():
                self.secret = key_file.read_text().strip()
            else:
                self.secret = secrets.token_hex(32)
                key_file.write_text(self.secret)
        return self
