"""Point d'entrée de l'API SafeCity.

Lancer :  python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
Documentation interactive : http://localhost:8000/docs
"""
from __future__ import annotations

from typing import Optional

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .config import Settings
from .routes import alerts, auth, ingest, notifications, staff
from .store import make_store


def create_app(settings: Optional[Settings] = None) -> FastAPI:
    settings = (settings or Settings.from_env()).prepare()
    app = FastAPI(
        title="SafeCity API",
        version="1.0",
        description="Signalez, Partagez, Résolvez — API des citoyens, du service d'authenticité, "
                    "des administrateurs et des caméras intelligentes.",
    )
    app.state.settings = settings
    app.state.store = make_store(settings)
    app.state.failed_logins = {}
    app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

    @app.exception_handler(RequestValidationError)
    async def validation_error(request: Request, exc: RequestValidationError):
        fields = ", ".join(str(e["loc"][-1]) for e in exc.errors() if e.get("loc"))
        return JSONResponse(status_code=422, content={"detail": f"Champ invalide ou manquant : {fields}"})

    app.include_router(auth.router)
    app.include_router(alerts.router)
    app.include_router(notifications.router)
    app.include_router(staff.router)
    app.include_router(ingest.router)

    @app.get("/", tags=["Divers"])
    def root():
        return {"name": "SafeCity API", "docs": "/docs", "store": app.state.store.kind}

    @app.get("/health", tags=["Divers"])
    def health():
        return {"ok": True, "store": app.state.store.kind}

    return app


app = create_app()
