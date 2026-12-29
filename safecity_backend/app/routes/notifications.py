"""Notifications de l'utilisateur connecté."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Request

from ..deps import current_user, get_store

router = APIRouter(prefix="/notifications", tags=["Notifications"])


@router.get("")
def my_notifications(request: Request, user: dict = Depends(current_user)):
    items = [n for n in get_store(request).list("notifications", order_by="created_at", desc=True, limit=500)
             if n["user_id"] == user["id"]]
    return items[:60]


@router.post("/read-all")
def read_all(request: Request, user: dict = Depends(current_user)):
    store = get_store(request)
    with store.lock:
        for n in store.list("notifications", order_by="created_at", desc=True, limit=500):
            if n["user_id"] == user["id"] and not n["read"]:
                n["read"] = True
                store.put("notifications", n["id"], n)
    return {"ok": True}
