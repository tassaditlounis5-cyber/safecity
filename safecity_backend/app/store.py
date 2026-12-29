"""Stockage des données : documents JSON dans des « collections ».

Deux implémentations avec la même interface :
  - SQLiteStore    : un seul fichier local, aucun compte requis (développement, démo, tests)
  - FirestoreStore : Firebase Firestore (production, comme prévu dans la charte du projet)

Collections : users, alerts (signalements citoyens), camera_alerts (détections des caméras),
cameras, notifications.
"""
from __future__ import annotations

import json
import sqlite3
import threading
from pathlib import Path
from typing import Any, Dict, List, Optional

Doc = Dict[str, Any]


class SQLiteStore:
    kind = "sqlite"

    def __init__(self, path: Path):
        # Verrou réentrant : les services le prennent autour des « lire puis modifier ».
        self.lock = threading.RLock()
        self._c = sqlite3.connect(str(path), check_same_thread=False)
        self._c.execute("PRAGMA journal_mode=WAL")
        self._c.execute(
            "CREATE TABLE IF NOT EXISTS docs (col TEXT NOT NULL, id TEXT NOT NULL, data TEXT NOT NULL, "
            "PRIMARY KEY (col, id))"
        )
        self._c.commit()

    def put(self, col: str, doc_id: str, doc: Doc) -> None:
        with self.lock:
            self._c.execute(
                "INSERT OR REPLACE INTO docs (col, id, data) VALUES (?, ?, ?)",
                (col, doc_id, json.dumps(doc, ensure_ascii=False)),
            )
            self._c.commit()

    def get(self, col: str, doc_id: str) -> Optional[Doc]:
        with self.lock:
            row = self._c.execute("SELECT data FROM docs WHERE col=? AND id=?", (col, doc_id)).fetchone()
        return json.loads(row[0]) if row else None

    def list(self, col: str, order_by: Optional[str] = None, desc: bool = True, limit: Optional[int] = None) -> List[Doc]:
        sql, params = "SELECT data FROM docs WHERE col=?", [col]
        if order_by:
            sql += " ORDER BY json_extract(data, ?) " + ("DESC" if desc else "ASC")
            params.append("$." + order_by)
        if limit:
            sql += " LIMIT ?"
            params.append(int(limit))
        with self.lock:
            rows = self._c.execute(sql, params).fetchall()
        return [json.loads(r[0]) for r in rows]

    def find(self, col: str, field: str, value: Any) -> Optional[Doc]:
        with self.lock:
            row = self._c.execute(
                "SELECT data FROM docs WHERE col=? AND json_extract(data, ?) = ? LIMIT 1",
                (col, "$." + field, value),
            ).fetchone()
        return json.loads(row[0]) if row else None

    def delete(self, col: str, doc_id: str) -> None:
        with self.lock:
            self._c.execute("DELETE FROM docs WHERE col=? AND id=?", (col, doc_id))
            self._c.commit()


class FirestoreStore:
    """Firebase Firestore. Nécessite `pip install firebase-admin` et un compte de service.

    Le backend accède à Firestore avec le SDK « admin » : c'est lui qui applique les rôles.
    Les applications clientes n'accèdent jamais directement à la base (voir firestore.rules).
    Limite connue : le verrou ci-dessous protège un seul processus ; pour plusieurs
    instances du serveur, il faudrait des transactions Firestore.
    """

    kind = "firestore"

    def __init__(self, credentials_path: str):
        import firebase_admin
        from firebase_admin import credentials, firestore

        if not firebase_admin._apps:
            cred = credentials.Certificate(credentials_path) if credentials_path else credentials.ApplicationDefault()
            firebase_admin.initialize_app(cred)
        self._fs = firestore
        self._db = firestore.client()
        self.lock = threading.RLock()

    def put(self, col: str, doc_id: str, doc: Doc) -> None:
        self._db.collection(col).document(doc_id).set(doc)

    def get(self, col: str, doc_id: str) -> Optional[Doc]:
        snap = self._db.collection(col).document(doc_id).get()
        return snap.to_dict() if snap.exists else None

    def list(self, col: str, order_by: Optional[str] = None, desc: bool = True, limit: Optional[int] = None) -> List[Doc]:
        query = self._db.collection(col)
        if order_by:
            direction = self._fs.Query.DESCENDING if desc else self._fs.Query.ASCENDING
            query = query.order_by(order_by, direction=direction)
        if limit:
            query = query.limit(int(limit))
        return [d.to_dict() for d in query.stream()]

    def find(self, col: str, field: str, value: Any) -> Optional[Doc]:
        from google.cloud.firestore_v1.base_query import FieldFilter

        for d in self._db.collection(col).where(filter=FieldFilter(field, "==", value)).limit(1).stream():
            return d.to_dict()
        return None

    def delete(self, col: str, doc_id: str) -> None:
        self._db.collection(col).document(doc_id).delete()


def make_store(settings):
    if settings.store == "firestore":
        return FirestoreStore(settings.firebase_credentials)
    return SQLiteStore(Path(settings.data_dir) / "safecity.db")
