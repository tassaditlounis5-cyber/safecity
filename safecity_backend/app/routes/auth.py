"""Inscription, connexion, profil."""
from __future__ import annotations

import time

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel

from ..deps import current_user, get_settings, get_store, public_user
from ..domain import EMAIL_RE, PASSWORD_HELP, PHONE_RE, new_id, normalize_phone, password_ok, utcnow
from ..security import hash_password, make_token, verify_password

router = APIRouter(prefix="/auth", tags=["Authentification"])

WINDOW_SECONDS = 600


class RegisterIn(BaseModel):
    first_name: str
    last_name: str
    phone: str
    email: str
    password: str


class LoginIn(BaseModel):
    identifier: str  # e-mail ou numéro de téléphone
    password: str


def _recent_failures(state: dict, key: str) -> list:
    now = time.time()
    state[key] = [t for t in state.get(key, []) if now - t < WINDOW_SECONDS]
    return state[key]


@router.post("/register", status_code=201)
def register(body: RegisterIn, request: Request):
    """Crée un compte CITOYEN. Les comptes du personnel sont créés par un administrateur."""
    store, settings = get_store(request), get_settings(request)
    first, last = body.first_name.strip(), body.last_name.strip()
    email, phone = body.email.strip().lower(), normalize_phone(body.phone)
    if len(first) < 2 or len(last) < 2:
        raise HTTPException(422, "Prénom et nom : 2 caractères minimum.")
    if not EMAIL_RE.match(email):
        raise HTTPException(422, "Adresse e-mail invalide.")
    if not PHONE_RE.match(phone):
        raise HTTPException(422, "Numéro de téléphone invalide (ex. 0795267448).")
    if not password_ok(body.password):
        raise HTTPException(422, PASSWORD_HELP)
    with store.lock:
        if store.find("users", "email", email):
            raise HTTPException(409, "Cette adresse e-mail est déjà utilisée.")
        if store.find("users", "phone", phone):
            raise HTTPException(409, "Ce numéro de téléphone est déjà utilisé.")
        user = {
            "id": new_id(), "first_name": first, "last_name": last, "email": email, "phone": phone,
            "password_hash": hash_password(body.password), "role": "citoyen", "status": "active",
            "created_at": utcnow(), "last_login": utcnow(),
        }
        store.put("users", user["id"], user)
    token = make_token(settings.secret, user["id"], user["role"], settings.token_hours)
    return {"token": token, "user": public_user(user)}


@router.post("/login")
def login(body: LoginIn, request: Request):
    store, settings = get_store(request), get_settings(request)
    ident = body.identifier.strip().lower()
    failures = request.app.state.failed_logins
    if len(_recent_failures(failures, ident)) >= settings.login_max_attempts:
        raise HTTPException(429, "Trop d'essais. Réessayez dans quelques minutes.")
    user = store.find("users", "email", ident) if "@" in ident else store.find("users", "phone", normalize_phone(ident))
    if not user or not verify_password(body.password, user["password_hash"]):
        failures[ident].append(time.time())  # la liste existe : créée par _recent_failures
        raise HTTPException(401, "Identifiant ou mot de passe incorrect.")
    if user["status"] != "active":
        raise HTTPException(403, "Compte suspendu. Contactez le service d'authenticité.")
    failures.pop(ident, None)
    user["last_login"] = utcnow()
    store.put("users", user["id"], user)
    token = make_token(settings.secret, user["id"], user["role"], settings.token_hours)
    return {"token": token, "user": public_user(user)}


@router.get("/me")
def me(user: dict = Depends(current_user)):
    return public_user(user)
