"""Vérifie le code de FirestoreStore contre un FAUX client Firestore (en mémoire).

Ce test détecte les fautes de frappe et les erreurs d'enchaînement des appels, mais il ne remplace
PAS un essai sur un vrai projet Firebase (voir README : « Passer sur Firestore »).
"""
import pytest

pytest.importorskip("firebase_admin")

from unittest import mock  # noqa: E402


class FakeSnap:
    def __init__(self, data):
        self._d = data
        self.exists = data is not None

    def to_dict(self):
        return dict(self._d)


class FakeQuery:
    def __init__(self, docs):
        self.docs = docs

    def order_by(self, field, direction=None):
        return FakeQuery(sorted(self.docs, key=lambda d: d[field], reverse=(direction == "DESCENDING")))

    def limit(self, n):
        return FakeQuery(self.docs[:n])

    def where(self, filter=None):
        return FakeQuery([d for d in self.docs if d.get(filter.field_path) == filter.value])

    def stream(self):
        return [FakeSnap(d) for d in self.docs]


class FakeDoc:
    def __init__(self, col, doc_id):
        self.col, self.id = col, doc_id

    def set(self, doc):
        self.col.data[self.id] = dict(doc)

    def get(self):
        return FakeSnap(self.col.data.get(self.id))

    def delete(self):
        self.col.data.pop(self.id, None)


class FakeCollection(FakeQuery):
    def __init__(self):
        self.data = {}

    @property
    def docs(self):
        return list(self.data.values())

    def document(self, doc_id):
        return FakeDoc(self, doc_id)


class FakeClient:
    def __init__(self):
        self.cols = {}

    def collection(self, name):
        return self.cols.setdefault(name, FakeCollection())


def test_firestore_store_calls():
    from firebase_admin import firestore

    from app.store import FirestoreStore

    with mock.patch("firebase_admin.initialize_app"), mock.patch("firebase_admin.credentials.Certificate"), \
            mock.patch.object(firestore, "client", return_value=FakeClient()), \
            mock.patch.object(firestore.Query, "DESCENDING", "DESCENDING"), \
            mock.patch.object(firestore.Query, "ASCENDING", "ASCENDING"):
        s = FirestoreStore("fake.json")
        s.put("c", "1", {"id": "1", "created_at": "2026-01-01", "email": "a@a.dz"})
        s.put("c", "2", {"id": "2", "created_at": "2026-03-01", "email": "b@b.dz"})
        assert s.get("c", "2")["email"] == "b@b.dz" and s.get("c", "9") is None
        assert [d["id"] for d in s.list("c", order_by="created_at")] == ["2", "1"]
        assert [d["id"] for d in s.list("c", order_by="created_at", limit=1)] == ["2"]
        assert s.find("c", "email", "a@a.dz")["id"] == "1" and s.find("c", "email", "x") is None
        s.delete("c", "1")
        assert s.get("c", "1") is None
