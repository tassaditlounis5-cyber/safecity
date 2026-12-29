# SafeCity | Signalement et vérification d’incidents

Une personne est allongée au pied d’un escalier. Peut-on conclure qu’elle est tombée ? SafeCity distingue une posture observée d’un changement de posture. L’application Flutter transmet des images au serveur FastAPI. Une équipe vérifie les alertes avant leur traitement.

## Comment une image devient une alerte

1. Le téléphone envoie une image et sa position à `POST /ingest/phone`.
2. YOLOv8s-Pose, modèle préentraîné d’Ultralytics, localise les personnes et estime 17 points corporels par personne.
3. [Les règles Python](safecity_backend/app/detector.py) utilisent notamment l’orientation du tronc et l’historique récent. Elles peuvent aussi signaler des regroupements ou des gestes à vérifier.
4. Le serveur regroupe les alertes proches et transmet les nouveaux signalements au service de vérification.

| Observation | Résultat possible |
|---|---|
| Première image avec une personne allongée | Aucune alerte immédiate |
| Posture allongée sur deux images successives | `person_down` |
| Posture classée non allongée puis allongée chez une personne rapprochée par position | `fall` |

Ces règles peuvent se tromper en cas de recadrage, de personnes proches ou d’articulations masquées. Une image dupliquée peut déclencher une alerte. Le serveur ne mesure pas l’immobilité. Ce prototype nécessite une vérification humaine.

## Essai local sur une photo

Sur un exemple de test, YOLO a repéré une personne avec un score de 0,9084. L’API a renvoyé `detected: false` au premier envoi, puis `person_down` au second envoi de la même photo. Le score 0,70 est fixé par la règle. Cet essai vérifie le fonctionnement de la chaîne sur une image, sans mesurer la précision du système sur vidéo.

### Reproduire sous Windows avec Python 3.12

Depuis la racine du dépôt, dans PowerShell :

```powershell
cd safecity_backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
.\.venv\Scripts\python.exe -m pytest -q -rs
.\.venv\Scripts\python.exe verifier_photo.py "C:\photos\exemple.jpg" --repeter
```

Remplacer le chemin par une photo locale. Le script écrit la visualisation dans `private/pose.jpg`, sans créer d’alerte. Retirer `--repeter` pour une image unique. Les poids sont exclus du dépôt. Au premier usage, Ultralytics peut télécharger `yolov8s-pose.pt`. Hors ligne, placer le modèle de confiance dans `safecity_backend` ou définir `SAFECITY_POSE_MODEL`.

### Démonstration locale avec l’émulateur Android

Dans le même terminal, sur une base de démonstration vide :

```powershell
.\.venv\Scripts\python.exe seed.py
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Dans un autre terminal à la racine du dépôt :

```powershell
cd safecity_run
flutter pub get
flutter run --dart-define=API_URL=http://10.0.2.2:8000
```

[Documentation API locale](http://127.0.0.1:8000/docs) · [Backend et stockage](safecity_backend/README.md) · [Tests de détection](safecity_backend/tests/test_phone_detection.py)

Le serveur utilise SQLite par défaut. Firestore reste optionnel. Les tests automatisés couvrent les règles et les routes avec des données de test. Le test Firestore utilise un client simulé et nécessite firebase-admin. Les tests GitHub n’exécutent pas le modèle.

## Données et diffusion

Réserver les comptes de démonstration aux essais locaux. Les images associées aux alertes et les coordonnées peuvent être enregistrées. Utiliser des images autorisées, limiter l’accès et définir une durée de conservation. Ne pas publier les fichiers de données ni les clés. Vérifier les conditions de licence d’Ultralytics avant diffusion.
