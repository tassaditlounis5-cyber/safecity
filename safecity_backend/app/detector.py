"""Détection intelligente d'incidents à partir de la caméra d'un téléphone.

Le téléphone envoie une image toutes les ~1,5 s (POST /ingest/phone). Ce module :
  1. repère les personnes et leurs articulations avec YOLOv8-pose (tourne sur CPU) ;
  2. analyse la scène avec des règles simples (position du corps, distance entre personnes,
     mouvement entre deux images successives) ;
  3. renvoie le type d'incident le plus probable (clés de domain.KIND_INFO) et une confiance.

Ce que l'IA sait détecter : chute, personne au sol, bagarre possible, agression possible,
attroupement, mouvement de foule. Ce sont des SUSPICIONS : toute alerte est ensuite vérifiée par
le service d'authenticité avant de parvenir à l'administration.

La logique de décision (`analyze_people`) est séparée de l'appel au modèle (`PoseDetector`) afin
d'être testable sans image ni GPU.
"""
from __future__ import annotations

import io
import math
import os
import threading
import time
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Tuple

# Indices des points du corps (format COCO, 17 points).
NOSE = 0
L_SHOULDER, R_SHOULDER = 5, 6
L_ELBOW, R_ELBOW = 7, 8
L_WRIST, R_WRIST = 9, 10
L_HIP, R_HIP = 11, 12
L_ANKLE, R_ANKLE = 15, 16

KPT_MIN_CONF = 0.3  # un point du corps est « vu » au-dessus de cette confiance
SESSION_TTL = 20.0  # secondes : au-delà, l'image précédente est oubliée
CROWD_MIN = 6  # nombre de personnes à partir duquel on parle d'attroupement
MOTION_HIGH = 0.6  # agitation des membres (en longueurs de corps entre 2 images) jugée « brusque »

# Nombre d'images consécutives nécessaires avant de lever une alerte (évite les faux positifs d'une seule image).
FRAMES_NEEDED = {
    "fall": 1, "assault": 2, "fight": 2, "person_down": 2, "crowd": 2, "suspicious_crowd": 2,
}
# Priorité quand plusieurs situations sont vraies en même temps (la plus grave d'abord).
PRIORITY = ("assault", "fight", "fall", "suspicious_crowd", "person_down", "crowd")


class DetectorUnavailable(RuntimeError):
    """Le module d'IA n'est pas installé ou le modèle n'a pas pu être chargé."""


@dataclass
class Person:
    box: Tuple[float, float, float, float]  # x1, y1, x2, y2 (pixels)
    kpts: List[Tuple[float, float, float]]  # 17 × (x, y, confiance)

    @property
    def width(self) -> float:
        return max(1.0, self.box[2] - self.box[0])

    @property
    def height(self) -> float:
        return max(1.0, self.box[3] - self.box[1])

    @property
    def center(self) -> Tuple[float, float]:
        return ((self.box[0] + self.box[2]) / 2, (self.box[1] + self.box[3]) / 2)

    @property
    def size(self) -> float:
        """Longueur du corps, qu'il soit debout ou allongé."""
        return max(self.width, self.height)

    def point(self, idx: int) -> Optional[Tuple[float, float]]:
        if idx >= len(self.kpts):
            return None
        x, y, c = self.kpts[idx]
        return (x, y) if c >= KPT_MIN_CONF else None

    def mid(self, a: int, b: int) -> Optional[Tuple[float, float]]:
        pa, pb = self.point(a), self.point(b)
        if pa and pb:
            return ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2)
        return pa or pb

    def lying(self) -> bool:
        """Personne allongée : l'axe du corps est plutôt horizontal.

        1. tronc visible (épaules + hanches) : angle du tronc ;
        2. sinon (cadrage serré, hanches cachées) : axe tête → épaules ;
        3. sinon seulement, la forme de la boîte (très large = allongée).
        Une boîte large à elle seule ne suffit pas quand on voit la tête et les épaules : un bras tendu
        ou deux personnes côte à côte élargissent la boîte sans que personne ne soit au sol."""
        sh, hip = self.mid(L_SHOULDER, R_SHOULDER), self.mid(L_HIP, R_HIP)
        if sh and hip:
            dx, dy = abs(sh[0] - hip[0]), abs(sh[1] - hip[1])
            if dx + dy > 0.15 * self.size:
                return math.degrees(math.atan2(dx, dy)) > 60
        nose = self.point(NOSE)
        if sh and nose:
            dx, dy = abs(nose[0] - sh[0]), abs(nose[1] - sh[1])
            if dx + dy > 0.05 * self.size:
                # Seuil plus strict : une tête penchée en avant donne déjà 60-70° chez une personne debout.
                return math.degrees(math.atan2(dx, dy)) > 80
        if sh or nose:
            return False  # tête ou épaules visibles mais pas de quoi conclure : on ne présume pas d'une chute
        return self.width / self.height > 1.6

    def arms_raised(self) -> bool:
        """Un poignet au-dessus de l'épaule du même côté : bras levé (coup, geste brusque)."""
        for wr, sh in ((L_WRIST, L_SHOULDER), (R_WRIST, R_SHOULDER)):
            w, s = self.point(wr), self.point(sh)
            if w and s and w[1] < s[1] - 0.1 * self.height:
                return True
        return False


@dataclass
class Detection:
    kind: Optional[str] = None  # clé de KIND_INFO, ou None si rien d'anormal
    confidence: float = 0.0
    persons: int = 0
    details: Dict[str, float] = field(default_factory=dict)


@dataclass
class SessionState:
    """Mémoire d'un téléphone entre deux images successives."""
    time: float = 0.0
    people: List[Person] = field(default_factory=list)
    lying_flags: List[bool] = field(default_factory=list)
    streaks: Dict[str, int] = field(default_factory=dict)


def _dist(a: Tuple[float, float], b: Tuple[float, float]) -> float:
    return math.hypot(a[0] - b[0], a[1] - b[1])


def _close(a: Person, b: Person) -> bool:
    """Deux personnes sont « au contact » : leurs centres sont plus proches qu'environ 1,2 corps."""
    return _dist(a.center, b.center) < 1.2 * max(a.size, b.size) * 0.75 or _overlap(a, b) > 0.05


def _overlap(a: Person, b: Person) -> float:
    ix = max(0.0, min(a.box[2], b.box[2]) - max(a.box[0], b.box[0]))
    iy = max(0.0, min(a.box[3], b.box[3]) - max(a.box[1], b.box[1]))
    inter = ix * iy
    union = a.width * a.height + b.width * b.height - inter
    return inter / union if union > 0 else 0.0


def _match(person: Person, previous: List[Person]) -> Optional[int]:
    """Retrouve la même personne dans l'image précédente (centre le plus proche)."""
    best, best_d = None, 0.9 * person.size
    for i, q in enumerate(previous):
        d = _dist(person.center, q.center)
        if d < best_d:
            best, best_d = i, d
    return best


def _limb_motion(now: Person, before: Person) -> float:
    """Agitation des membres entre deux images, en « longueurs de corps ».

    Les positions sont mesurées par rapport au centre du corps : une secousse du téléphone ou la simple
    marche de la personne ne comptent pas, seuls les gestes (bras, jambes) comptent. On garde la moyenne
    des deux plus grands mouvements (poignets, coudes, chevilles)."""
    cn, cb = now.center, before.center
    moves = []
    for idx in (L_WRIST, R_WRIST, L_ELBOW, R_ELBOW, L_ANKLE, R_ANKLE):
        a, b = now.point(idx), before.point(idx)
        if a and b:
            moves.append(_dist((a[0] - cn[0], a[1] - cn[1]), (b[0] - cb[0], b[1] - cb[1])) / now.size)
    moves.sort(reverse=True)
    return sum(moves[:2]) / 2 if len(moves) >= 2 else 0.0


def analyze_people(people: List[Person], state: SessionState, now: Optional[float] = None) -> Detection:
    """Décide s'il y a un incident. Met à jour `state` (mémoire entre deux images)."""
    now = time.time() if now is None else now
    if state.time and now - state.time > SESSION_TTL:
        state.people, state.lying_flags, state.streaks = [], [], {}

    n = len(people)
    lying = [p.lying() for p in people]
    prev, prev_lying = state.people, state.lying_flags
    matches = [_match(p, prev) if prev else None for p in people]

    # Mouvement de chaque personne par rapport à l'image précédente.
    limb = [(_limb_motion(p, prev[m]) if m is not None else 0.0) for p, m in zip(people, matches)]

    found: Dict[str, float] = {}

    # --- chute : quelqu'un était debout à l'image précédente et est maintenant allongé
    for i, p in enumerate(people):
        m = matches[i]
        if lying[i] and m is not None and not prev_lying[m]:
            found["fall"] = max(found.get("fall", 0.0), 0.9)

    # --- personne au sol (reste allongée)
    for i, p in enumerate(people):
        m = matches[i]
        if lying[i] and (m is None or prev_lying[m]):
            found["person_down"] = max(found.get("person_down", 0.0), 0.7)

    # --- bagarre / agression : personnes au contact + gestes brusques
    for i in range(n):
        for j in range(i + 1, n):
            a, b = people[i], people[j]
            if not _close(a, b):
                continue
            motion = max(limb[i], limb[j])
            arms = a.arms_raised() or b.arms_raised()
            score = 0.35  # au contact
            if motion > MOTION_HIGH:
                score += 0.35
            if arms:
                score += 0.3
            if lying[i] != lying[j] and (motion > MOTION_HIGH or arms):
                # l'une est au sol, l'autre debout et agitée : agression possible
                found["assault"] = max(found.get("assault", 0.0), min(0.95, score + 0.1))
            elif n < CROWD_MIN and not lying[i] and not lying[j] and score >= 0.7:  # en foule dense, tous sont au contact
                found["fight"] = max(found.get("fight", 0.0), min(0.95, score))

    # --- foule
    if n >= CROWD_MIN:
        base = min(0.95, 0.5 + 0.05 * n)
        found["crowd"] = base
        if sum(limb) / n > MOTION_HIGH:
            found["suspicious_crowd"] = min(0.95, base + 0.1)

    # Série d'images consécutives : on n'alerte qu'après confirmation sur plusieurs images.
    streaks = {k: (state.streaks.get(k, 0) + 1 if k in found else 0) for k in FRAMES_NEEDED}
    state.streaks = streaks
    state.time, state.people, state.lying_flags = now, people, lying

    for kind in PRIORITY:
        if kind in found and streaks[kind] >= FRAMES_NEEDED[kind]:
            return Detection(kind, round(found[kind], 3), n, {k: round(v, 2) for k, v in found.items()})
    return Detection(None, 0.0, n, {k: round(v, 2) for k, v in found.items()})


class PoseDetector:
    """Charge YOLOv8-pose au premier usage et garde un état par utilisateur."""

    # « s » repère bien mieux les personnes allongées ou de côté que « n » (0,2 s par image sur CPU).
    # Pour un serveur très faible : SAFECITY_POSE_MODEL=yolov8n-pose.pt
    MODEL = os.environ.get("SAFECITY_POSE_MODEL", "yolov8s-pose.pt")

    def __init__(self) -> None:
        self._model = None
        self._load_lock = threading.Lock()
        self._sessions: Dict[str, SessionState] = {}
        self._sessions_lock = threading.Lock()

    def _load(self):
        if self._model is not None:
            return self._model
        with self._load_lock:
            if self._model is None:
                try:
                    from ultralytics import YOLO  # import tardif : le serveur démarre même sans IA
                except ImportError as exc:  # pragma: no cover
                    raise DetectorUnavailable(
                        "Module d'IA non installé sur le serveur (pip install ultralytics)."
                    ) from exc
                try:
                    self._model = YOLO(self.MODEL)
                except Exception as exc:  # pragma: no cover
                    raise DetectorUnavailable(f"Modèle d'IA introuvable ({self.MODEL}) : {exc}") from exc
        return self._model

    def _state(self, key: str) -> SessionState:
        with self._sessions_lock:
            now = time.time()
            for k in [k for k, s in self._sessions.items() if now - s.time > 120 and s.time]:
                del self._sessions[k]
            return self._sessions.setdefault(key, SessionState())

    def people_in(self, image_bytes: bytes) -> List[Person]:
        from PIL import Image, ImageOps  # installés avec ultralytics

        model = self._load()
        # Les photos de téléphone en portrait portent souvent une rotation dans leurs métadonnées (EXIF) :
        # sans la remettre droite, les personnes debout apparaîtraient couchées (fausses chutes).
        img = ImageOps.exif_transpose(Image.open(io.BytesIO(image_bytes))).convert("RGB")
        result = model.predict(img, imgsz=640, conf=0.3, verbose=False)[0]
        people: List[Person] = []
        if result.boxes is None or result.keypoints is None:
            return people
        boxes = result.boxes.xyxy.cpu().tolist()
        kp_xy = result.keypoints.xy.cpu().tolist()
        kp_conf = result.keypoints.conf.cpu().tolist() if result.keypoints.conf is not None else None
        for i, box in enumerate(boxes):
            conf = kp_conf[i] if kp_conf else [1.0] * len(kp_xy[i])
            kpts = [(x, y, c) for (x, y), c in zip(kp_xy[i], conf)]
            people.append(Person(tuple(box), kpts))
        return people

    def analyze(self, image_bytes: bytes, session_key: str) -> Detection:
        people = self.people_in(image_bytes)
        state = self._state(session_key)
        with self._sessions_lock:  # une seule analyse à la fois par utilisateur
            return analyze_people(people, state)


_detector: Optional[PoseDetector] = None
_detector_lock = threading.Lock()


def get_detector() -> PoseDetector:
    """Détecteur unique partagé par toutes les requêtes."""
    global _detector
    with _detector_lock:
        if _detector is None:
            _detector = PoseDetector()
        return _detector
