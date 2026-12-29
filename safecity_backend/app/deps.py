"""Dépendances FastAPI : utilisateur connecté, rôles, caméra authentifiée."""
from __future__ import annotations

from typing import Optional

import jwt
from fastapi import Depends, Header, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .domain import full_name
from .security import decode_token, hash_key

bearer = HTTPBearer(auto_error=False)


def get_store(request: Request):
    return request.app.state.store


def get_settings(request: Request):
    return request.app.state.settings


def public_user(user: dict) -> dict:
    """Utilisateur sans données sensibles (jamais de mot de passe)."""
    return {
        "id": user["id"],
        "first_name": user.get("first_name", ""),
        "last_name": user.get("last_name", ""),
        "name": full_name(user),
        "email": user.get("email"),
        "phone": user.get("phone"),
        "role": user["role"],
        "status": user["status"],
        "created_at": user.get("created_at"),
        "last_login": user.get("last_login"),
    }


def current_user(request: Request, creds: Optional[HTTPAuthorizationCredentials] = Depends(bearer)) -> dict:
    if creds is None:
        raise HTTPException(401, "Connexion requise.")
    try:
        payload = decode_token(request.app.state.settings.secret, creds.credentials)
    except jwt.PyJWTError:
        raise HTTPException(401, "Session expirée, reconnectez-vous.")
    user = request.app.state.store.get("users", payload["sub"])
    if not user:
        raise HTTPException(401, "Compte introuvable.")
    if user["status"] != "active":
        raise HTTPException(403, "Compte suspendu. Contactez le service d'authenticité.")
    return user


def require_roles(*roles: str):
    def dependency(user: dict = Depends(current_user)) -> dict:
        if user["role"] not in roles:
            raise HTTPException(403, "Votre rôle ne permet pas cette action.")
        return user

    return dependency


def current_camera(request: Request, x_camera_key: Optional[str] = Header(None)) -> dict:
    """Authentifie une caméra grâce à sa clé secrète (en-tête X-Camera-Key)."""
    if not x_camera_key:
        raise HTTPException(401, "Clé de caméra manquante (en-tête X-Camera-Key).")
    camera = request.app.state.store.find("cameras", "key_hash", hash_key(x_camera_key))
    if not camera:
        raise HTTPException(401, "Clé de caméra invalide.")
    if not camera.get("enabled", True):
        raise HTTPException(403, "Cette caméra est désactivée.")
    return camera
