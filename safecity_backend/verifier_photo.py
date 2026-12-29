"""Analyse locale d'une image, sans signalement ni accès à la base."""
import argparse
from dataclasses import asdict
import json
from pathlib import Path
from app.detector import PoseDetector, SessionState, analyze_people


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("photo", type=Path)
    parser.add_argument("--repeter", action="store_true", help="Rejouer la même image pour tester les règles uniquement")
    args = parser.parse_args()
    detector = PoseDetector()
    state = SessionState()
    data = args.photo.read_bytes()
    out = Path("private")
    out.mkdir(exist_ok=True)
    for index in range(1 + int(args.repeter)):
        people = detector.people_in(data)
        result = detector._model.predictor.results[0]
        decision = analyze_people(people, state, now=1.0 + 1.5 * index)
        print(json.dumps({
            "image": index + 1,
            "repetition_identique": bool(index),
            "scores_personnes_yolo": result.boxes.conf.cpu().tolist() if result.boxes is not None else [],
            "postures_allongees": [p.lying() for p in people],
            "decision_regles": asdict(decision)
        }, ensure_ascii=False, indent=2))
        if index == 0:
            result.save(filename=str(out / "pose.jpg"), line_width=2, kpt_radius=4)


if __name__ == "__main__":
    main()
