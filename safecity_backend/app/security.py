"""Mots de passe, jetons d'accès et clés des caméras."""
from __future__ import annotations

import hashlib
import hmac
import os
import secrets
from datetime import datetime, timedelta, timezone

import jwt  # PyJWT


def hash_password(password: str) -> str:
    salt = os.urandom(16)
    digest = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1, dklen=32)
    return f"scrypt${salt.hex()}${digest.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        scheme, salt_hex, digest_hex = stored.split("$")
        if scheme != "scrypt":
            return False
        digest = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt_hex), n=2**14, r=8, p=1, dklen=32)
        return hmac.compare_digest(digest.hex(), digest_hex)
    except Exception:
        return False


def make_token(secret: str, user_id: str, role: str, hours: int) -> str:
    now = datetime.now(timezone.utc)
    payload = {"sub": user_id, "role": role, "iat": now, "exp": now + timedelta(hours=hours)}
    return jwt.encode(payload, secret, algorithm="HS256")


def decode_token(secret: str, token: str) -> dict:
    """Lève jwt.PyJWTError si le jeton est invalide ou expiré."""
    return jwt.decode(token, secret, algorithms=["HS256"])


def new_camera_key() -> str:
    return "sk_" + secrets.token_urlsafe(24)


def hash_key(key: str) -> str:
    """Les clés de caméra ne sont jamais stockées en clair."""
    return hashlib.sha256(key.encode()).hexdigest()
